class_name MarkdownBlocks
extends RefCounted
## UI-free parser for the markdown subset that Vibe's "Vibe:" messages actually
## use (measured on real session logs in ~/.vibe/logs/session: pipe tables ~2% of
## messages, inline `code` ~52%, **bold** ~18%, *italic* and lists ~15%, fenced
## code ~5%). Fenced code blocks are recognized only to protect their contents
## from table/emphasis parsing — they render as raw lines (styling is a later
## phase).
##
## The transcript RichTextLabel is append-only and bbcode stays OFF (agent text
## contains literal '['), so this class never produces bbcode: parse_blocks()
## returns plain data (blocks of lines / tables / fences, each line a list of
## inline segments) and emit() renders blocks with balanced push_*/pop() calls.
## MarkdownStream (markdown_stream.gd) feeds it chunk by chunk during streaming.

static var _alnum_re: RegEx
static var _hr_re: RegEx
static var _header_re: RegEx
static var _header_close_re: RegEx
static var _list_re: RegEx

static func _alnum() -> RegEx:
	if _alnum_re == null:
		_alnum_re = RegEx.new()
		_alnum_re.compile("^[A-Za-z0-9]$")
	return _alnum_re

static func _regexes() -> void:
	if _hr_re != null:
		return
	_hr_re = RegEx.new()
	_hr_re.compile("^\\s{0,3}((\\*\\s*){3,}|(-\\s*){3,}|(_\\s*){3,})$")
	_header_re = RegEx.new()
	_header_re.compile("^ {0,3}(#{1,6})[ \\t]+(.*)$")
	_header_close_re = RegEx.new()
	_header_close_re.compile("^(.*?)[ \\t]+#+[ \\t]*$")
	_list_re = RegEx.new()
	_list_re.compile("^(\\s*)([-+*]|\\d{1,3}[.)])([ \\t]+)(.*)$")

## Thematic break: a line of only --- / *** / ___ (3+), at most 3 spaces indent.
static func is_hr(line: String) -> bool:
	_regexes()
	return _hr_re.search(line) != null

## ATX header: 0-3 spaces, 1-6 '#', whitespace, text (trailing closing #s stripped).
## Returns {"level": int, "text": String} or {} when the line is not a header.
static func header_of(line: String) -> Dictionary:
	_regexes()
	var m := _header_re.search(line)
	if m == null:
		return {}
	var text := m.get_string(2).strip_edges()
	var close := _header_close_re.search(text)
	if close != null:
		text = close.get_string(1).strip_edges()
	return {"level": m.get_string(1).length(), "text": text}

## List item: leading indent, marker (-, +, *, or 1.-9.), whitespace, text.
## Returns {"ordered": bool, "indent": String, "marker": String, "text": String} or {}.
static func list_of(line: String) -> Dictionary:
	_regexes()
	var m := _list_re.search(line)
	if m == null:
		return {}
	var marker := m.get_string(2)
	return {"ordered": marker.contains(".") or marker.contains(")"),
		"indent": m.get_string(1), "marker": marker, "text": m.get_string(4)}

# ---------------------------------------------------------------- line predicates

## Fence delimiter: a line whose first non-space chars are ``` or ~~~ (the
## opening fence may carry an info string like ```bash; closing is bare).
static func is_fence_delim(line: String) -> bool:
	var t := line.strip_edges()
	return t.begins_with("```") or t.begins_with("~~~")

## Number of table-relevant pipes: unescaped (not \|) and outside `code` spans.
static func pipe_count(line: String) -> int:
	var n := 0
	var in_code := false
	var i := 0
	while i < line.length():
		var ch := line.substr(i, 1)
		if ch == "\\":
			i += 2  # escaped char (e.g. \|) does not count
			continue
		if ch == "`":
			in_code = not in_code
		elif ch == "|" and not in_code:
			n += 1
		i += 1
	return n

## Table delimiter row: only spaces/colons/dashes/pipes and at least one pipe
## and two dashes (matches |---|---|, :--- | ---:, but not "---" or "a | b").
static func is_separator(line: String) -> bool:
	if pipe_count(line) <= 0:
		return false
	var dashes := 0
	for i in line.length():
		var ch := line.substr(i, 1)
		if ch == "-":
			dashes += 1
		elif ch != " " and ch != "\t" and ch != ":" and ch != "|":
			return false
	return dashes >= 2

## Split a table row into cell strings: pipes outside code spans delimit cells,
## a leading/trailing pipe produces no empty edge cell, \| unescapes to |.
static func split_row(line: String) -> Array:
	var cells: Array = []
	var cur := ""
	var in_code := false
	var i := 0
	while i < line.length():
		var ch := line.substr(i, 1)
		if ch == "\\" and i + 1 < line.length():
			cur += line.substr(i + 1, 1)
			i += 2
			continue
		if ch == "`":
			in_code = not in_code
			cur += ch
		elif ch == "|" and not in_code:
			cells.append(cur.strip_edges())
			cur = ""
		else:
			cur += ch
		i += 1
	cells.append(cur.strip_edges())
	if not cells.is_empty() and str(cells[0]) == "":
		cells.pop_front()
	if not cells.is_empty() and str(cells[cells.size() - 1]) == "":
		cells.pop_back()
	return cells

# ---------------------------------------------------------------- inline segments

## Segment: {"text": String, "bold": bool, "italic": bool, "mono": bool}.
## Single-pass scan with NO sentinel characters: `code` spans become mono
## segments (their content is never emphasis-parsed), then **bold**/__bold__,
## then *italic*/_italic_ with CommonMark-ish guards — an opening delimiter
## must not be followed by whitespace, a closing one must not be preceded by
## whitespace, and _-delimiters are not intraword (so input_to_direction and
## 2 * 3 stay literal). No internal encoding means nothing internal can ever
## leak into the rendered text (an earlier sentinel-char version leaked the
## code-span index as a bare digit in the editor).
static func parse_inline(line: String) -> Array:
	return _parse_runs(line, true, false, false)

static func _parse_runs(s: String, allow_bold: bool, bold: bool, italic: bool) -> Array:
	var out: Array = []
	var plain := ""
	var i := 0
	while i < s.length():
		var ch := s.substr(i, 1)
		if ch == "`":
			var j := s.find("`", i + 1)
			if j > i + 1:
				if plain != "":
					out.append({"text": plain, "bold": bold, "italic": italic, "mono": false})
					plain = ""
				out.append({"text": s.substr(i + 1, j - i - 1), "bold": bold, "italic": italic, "mono": true})
				i = j + 1
				continue
		var two := s.substr(i, 2)
		var delim := ""
		var is_bold := false
		if allow_bold and (two == "**" or two == "__"):
			delim = two
			is_bold = true
		elif ch == "*" or ch == "_":
			delim = ch
		if delim != "" and _valid_open(s, i, delim):
			var close := s.find(delim, i + delim.length())
			if close > i + delim.length() and _valid_close(s, close, delim):
				if plain != "":
					out.append({"text": plain, "bold": bold, "italic": italic, "mono": false})
					plain = ""
				var inner := s.substr(i + delim.length(), close - i - delim.length())
				for sub in _parse_runs(inner, false, bold or is_bold, italic or not is_bold):
					out.append(sub)
				i = close + delim.length()
				continue
		plain += ch
		i += 1
	if plain != "":
		out.append({"text": plain, "bold": bold, "italic": italic, "mono": false})
	return out

static func _valid_open(s: String, i: int, delim: String) -> bool:
	var after := s.substr(i + delim.length(), 1)
	if after == "" or after == " " or after == "\t":
		return false
	if delim.contains("_") and i > 0 and _alnum().search(s.substr(i - 1, 1)) != null:
		return false
	return true

static func _valid_close(s: String, close: int, delim: String) -> bool:
	var before := s.substr(close - 1, 1)
	if before == " " or before == "\t":
		return false
	if delim.contains("_"):
		var after := s.substr(close + delim.length(), 1)
		if after != "" and _alnum().search(after) != null:
			return false
	return true

## Plain text of a segment list (for tests and column-width measurement).
static func seg_text(segments: Array) -> String:
	var s := ""
	for seg in segments:
		s += str(seg.get("text", ""))
	return s

# ---------------------------------------------------------------- block parsing

## Parse a text region into blocks. `in_fence_start` continues a fence opened in
## an earlier region (streaming). Returns {"blocks": Array, "in_fence": bool,
## "ends_with_newline": bool}. Block shapes:
##   {"type": "line",  "segments": Array}
##   {"type": "blank"}
##   {"type": "hr"}
##   {"type": "header", "level": int, "segments": Array}
##   {"type": "list", "ordered": bool, "indent": String, "marker": String, "segments": Array}
##   {"type": "fence", "lang": String, "lines": Array, "closed": bool}
##   {"type": "table", "header": Array of cells, "rows": Array of rows of cells}
## where each cell is an Array of inline segments.
## A pipe line starts a table only when the NEXT line is a separator row.
static func parse_blocks(text: String, in_fence_start: bool, flush_all: bool = false) -> Dictionary:
	var blocks: Array = []
	var in_fence := in_fence_start
	var fence_lines: Array = []
	var fence_lang := ""
	var ends_nl := text.ends_with("\n")
	var lines: Array = Array(text.split("\n"))
	if ends_nl:
		lines.pop_back()
	var idx := 0
	while idx < lines.size():
		var line: String = lines[idx]
		if in_fence:
			if is_fence_delim(line):
				blocks.append({"type": "fence", "lang": fence_lang, "lines": fence_lines, "closed": true})
				fence_lines = []
				fence_lang = ""
				in_fence = false
			else:
				fence_lines.append(line)
			idx += 1
			continue
		if is_fence_delim(line):
			in_fence = true
			fence_lang = line.strip_edges().substr(3).strip_edges()
			fence_lines = []
			idx += 1
			continue
		if pipe_count(line) > 0 and idx + 1 < lines.size() and is_separator(lines[idx + 1]):
			var header := _row_segments(lines[idx])
			var rows: Array = []
			var j := idx + 2
			while j < lines.size() and pipe_count(lines[j]) > 0:
				rows.append(_row_segments(lines[j]))
				j += 1
			blocks.append({"type": "table", "header": header, "rows": rows})
			idx = j
			continue
		if is_hr(line):
			blocks.append({"type": "hr"})
			idx += 1
			continue
		var hdr := header_of(line)
		if not hdr.is_empty():
			blocks.append({"type": "header", "level": hdr["level"], "segments": parse_inline(str(hdr["text"]))})
			idx += 1
			continue
		var lst := list_of(line)
		if not lst.is_empty():
			blocks.append({"type": "list", "ordered": lst["ordered"], "indent": lst["indent"],
				"marker": lst["marker"], "segments": parse_inline(str(lst["text"]))})
			idx += 1
			continue
		if line == "":
			blocks.append({"type": "blank"})
		else:
			blocks.append({"type": "line", "segments": parse_inline(line)})
		idx += 1
	if in_fence and (not fence_lines.is_empty() or flush_all):
		blocks.append({"type": "fence", "lang": fence_lang, "lines": fence_lines, "closed": false})
	return {"blocks": blocks, "in_fence": in_fence, "ends_with_newline": ends_nl}

static func _row_segments(line: String) -> Array:
	var out: Array = []
	for cell in split_row(line):
		out.append(parse_inline(str(cell)))
	return out

# ---------------------------------------------------------------- rendering

## Render blocks into a RichTextLabel with balanced push_*/pop() calls (works
## with bbcode_enabled = false; the base text color is whatever the caller left
## on the tag stack). `ends_with_newline` must match the parsed region so the
## emitted text reconstructs the input exactly (the dock appends the block's
## terminating "\n" itself on close).
static func emit(rtl: RichTextLabel, blocks: Array, ends_with_newline: bool, code_color: Color) -> void:
	var n := blocks.size()
	for i in n:
		var b := blocks[i] as Dictionary
		if b == null:
			continue
		var last := i == n - 1
		match str(b.get("type", "")):
			"blank":
				rtl.append_text("\n")
			"line":
				_emit_segments(rtl, b.get("segments", []), code_color)
				if not last or ends_with_newline:
					rtl.append_text("\n")
			"fence":
				_emit_fence(rtl, b, last and not ends_with_newline, code_color)
				# no trailing "\n": the fence's own lines carry their newlines
			"header":
				_emit_header(rtl, b, code_color)
				if not last or ends_with_newline:
					rtl.append_text("\n")
			"hr":
				_emit_hr(rtl)
				if not last or ends_with_newline:
					rtl.append_text("\n")
			"list":
				_emit_list(rtl, b, code_color)
				if not last or ends_with_newline:
					rtl.append_text("\n")
			"table":
				_emit_table(rtl, b, code_color)
				if not last or ends_with_newline:
					rtl.append_text("\n")

static func _emit_segments(rtl: RichTextLabel, segments: Array, code_color: Color) -> void:
	for seg in segments:
		var s := seg as Dictionary
		if s == null:
			continue
		var bold := bool(s.get("bold", false))
		var italic := bool(s.get("italic", false))
		var mono := bool(s.get("mono", false))
		if bold:
			rtl.push_bold()
		if italic:
			rtl.push_italics()  # Godot 4 name; push_italic() does not exist and would abort _emit_segments mid-line, truncating the rest of the line
		if mono:
			rtl.push_mono()
			rtl.push_color(code_color)
		rtl.append_text(str(s.get("text", "")))
		if mono:
			rtl.pop()  # color
			rtl.pop()  # mono
		if italic:
			rtl.pop()
		if bold:
			rtl.pop()

## Fenced code renders monospace in the code color (no inline parsing inside);
## the delimiter lines themselves are consumed.
static func _emit_fence(rtl: RichTextLabel, b: Dictionary, last_line_unterminated: bool, code_color: Color) -> void:
	var fl: Array = b.get("lines", [])
	rtl.push_mono()
	rtl.push_color(code_color)
	for k in fl.size():
		rtl.append_text(str(fl[k]))
		if not (last_line_unterminated and k == fl.size() - 1):
			rtl.append_text("\n")
	rtl.pop()  # color
	rtl.pop()  # mono

## ATX header: bold at a level-scaled font size (h1 1.40x … h4+ 1.05x of the
## label's default font size).
static func _emit_header(rtl: RichTextLabel, b: Dictionary, code_color: Color) -> void:
	var level := int(b.get("level", 2))
	var factors := {1: 1.40, 2: 1.25, 3: 1.15}
	var factor := float(factors.get(level, 1.05))
	var base := rtl.get_theme_default_font_size()
	rtl.push_bold()
	rtl.push_font_size(maxi(8, int(round(base * factor))))
	_emit_segments(rtl, b.get("segments", []), code_color)
	rtl.pop()  # font size
	rtl.pop()  # bold

## Thematic break: a dimmed rule line.
static func _emit_hr(rtl: RichTextLabel) -> void:
	rtl.push_color(Color(0.55, 0.55, 0.60))
	rtl.append_text("─".repeat(30))
	rtl.pop()

## List item: original indent, then a bullet for unordered items (the - / + / *
## marker is replaced) or the original marker for ordered ones, then the text.
static func _emit_list(rtl: RichTextLabel, b: Dictionary, code_color: Color) -> void:
	var indent: String = b.get("indent", "")
	var marker: String = b.get("marker", "-")
	var bullet := marker + " " if bool(b.get("ordered", false)) else "• "
	rtl.append_text(indent + bullet)
	_emit_segments(rtl, b.get("segments", []), code_color)

## Pipe table -> push_table: bold header row, one push_cell/pop per cell, a
## final pop for the table, and content-width-proportional column ratios.
static func _emit_table(rtl: RichTextLabel, b: Dictionary, code_color: Color) -> void:
	var header: Array = b.get("header", [])
	var rows: Array = b.get("rows", [])
	var cols := header.size()
	for row in rows:
		cols = maxi(cols, (row as Array).size())
	if cols <= 0:
		return
	var all: Array = [header]
	for row in rows:
		all.append(row)
	for row in all:
		while (row as Array).size() < cols:
			(row as Array).append([{"text": "", "bold": false, "italic": false, "mono": false}])
	rtl.push_table(cols)
	for c in cols:
		var w := 1
		for row in all:
			w = maxi(w, seg_text((row as Array)[c]).length())
		rtl.set_table_column_expand(c, true, mini(w, 30), true)
	for ri in all.size():
		var is_header := ri == 0
		for c in cols:
			rtl.push_cell()
			# per-cell setters must run while the cell is the current item (right
			# after push_cell): a horizontal gutter plus the label's table_border
			# theme color as the cell line color, so columns are visually separated
			rtl.set_cell_padding(Rect2(8, 2, 8, 2))
			rtl.set_cell_border_color(rtl.get_theme_color("table_border", "RichTextLabel"))
			if is_header:
				rtl.push_bold()
			_emit_segments(rtl, (all[ri] as Array)[c], code_color)
			if is_header:
				rtl.pop()  # bold
			rtl.pop()  # cell
	rtl.pop()  # table
