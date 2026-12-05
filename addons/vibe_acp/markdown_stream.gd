class_name MarkdownStream
extends RefCounted
## Streaming front-end for MarkdownBlocks, used by the dock for "Vibe:" messages.
## The transcript RichTextLabel is strictly append-only (rewriting proved
## unreliable), so this streamer never lets the renderer rewind: push() returns
## only the blocks that are safe to render NOW and keeps the rest buffered.
##
## Held back: the trailing partial line (no "\n" yet) and any unresolved run of
## pipe lines at the end (it may still become a table — a table is only confirmed
## once a separator row followed by a non-pipe line arrives). Fence content
## streams line by line (a closing fence is deterministic), with pipe lines
## inside fences protected from table detection. flush() at block end renders
## whatever is left, best-effort (an unterminated table still renders as a
## table; an unterminated fence as raw lines).

var _pending := ""
var _in_fence := false

## Feed one agent chunk; returns {"blocks": Array, "in_fence": bool,
## "ends_with_newline": bool} for the newly renderable region ("blocks" empty
## when nothing is safe to render yet).
func push(text: String) -> Dictionary:
	_pending += text
	var cut := _cut_offset()
	if cut <= 0:
		return {"blocks": [], "in_fence": _in_fence, "ends_with_newline": true}
	var ready := _pending.substr(0, cut)
	_pending = _pending.substr(cut)
	var res := MarkdownBlocks.parse_blocks(ready, _in_fence)
	_in_fence = bool(res["in_fence"])
	return res

## Block ended: render everything left. Returns the same shape as push().
func flush() -> Dictionary:
	if _pending == "" and not _in_fence:
		return {"blocks": [], "in_fence": false, "ends_with_newline": true}
	var res := MarkdownBlocks.parse_blocks(_pending, _in_fence, true)
	_pending = ""
	_in_fence = false
	return res

## Char offset up to which _pending is safe to render: every complete line is
## included except lines held back by an unresolved pipe-run (hold starts at the
## first pipe line and is only released when a non-pipe line proves where the
## run ended). The trailing partial line (after the last "\n") is also rendered
## immediately when no hold is active and it cannot still turn into markup, so
## plain prose streams live; a partial line that could still gain markup waits
## for its newline.
func _cut_offset() -> int:
	var last_nl := _pending.rfind("\n")
	if last_nl < 0:
		# no complete line yet: only the plain-prose shortcut applies
		return _pending.length() if not _partial_needs_hold(_pending) else 0
	var complete := _pending.substr(0, last_nl + 1)
	var lines: Array = Array(complete.split("\n"))
	lines.pop_back()  # split of a trailing "\n" yields a final ""
	var offset := 0  # char offset just past the line currently examined
	var cut := 0
	var in_fence := _in_fence
	var hold_start := -1  # offset where the unresolved pipe-run began
	var i := 0
	while i < lines.size():
		var line: String = lines[i]
		var line_start := offset
		offset += line.length() + 1
		if in_fence:
			if MarkdownBlocks.is_fence_delim(line):
				in_fence = false
			cut = offset
			i += 1
			continue
		if MarkdownBlocks.is_fence_delim(line):
			in_fence = true
			cut = offset
			i += 1
			continue
		if hold_start >= 0:
			if MarkdownBlocks.pipe_count(line) > 0:
				i += 1
				continue  # pipe-run continues; cut stays before it
			# run ended at the previous line: resolved (table or plain), both
			# are renderable — cut through the last held line, reprocess this one
			cut = offset - line.length() - 1
			hold_start = -1
			offset = line_start
			continue
		if MarkdownBlocks.pipe_count(line) > 0:
			hold_start = line_start  # maybe a table; wait for the next line
			i += 1
			continue
		cut = offset
		i += 1
	if hold_start < 0 and cut < _pending.length():
		var partial := _pending.substr(cut)
		if not _partial_needs_hold(partial):
			return _pending.length()
	return cut

static var _ordered_re: RegEx

## True if a partial line could still turn into markdown when completed: inline
## chars anywhere (code span, emphasis, table pipe) or a line-start construct
## (ATX header, bullet, ordered-list marker). Such a line waits for its newline
## before it is rendered.
static func _partial_needs_hold(s: String) -> bool:
	if s.contains("`") or s.contains("*") or s.contains("_") or s.contains("|"):
		return true
	var l := s.lstrip(" \t")
	if l.begins_with("#") or l.begins_with("-") or l.begins_with("+"):
		return true
	if _ordered_re == null:
		_ordered_re = RegEx.new()
		_ordered_re.compile("^\\d{1,3}[.)][ \\t]")
	return _ordered_re.search(l) != null
