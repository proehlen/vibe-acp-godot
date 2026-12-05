extends GdUnitTestSuite
## MarkdownBlocks: the UI-free parser behind the transcript's markdown subset —
## inline segments (`code`, **bold**, *italic* with intraword/whitespace guards),
## table row splitting (escaped pipes, code-span pipes), block parsing (lines,
## blanks, tables, fences; fences protect their contents) and emit() into a
## bbcode-off RichTextLabel.

func test_parse_inline_plain_text_is_one_segment() -> void:
	var segs := MarkdownBlocks.parse_inline("hello world")
	assert_that(segs.size()).is_equal(1)
	assert_that(segs[0]["text"]).is_equal("hello world")
	assert_that(segs[0]["mono"]).is_false()
	assert_that(segs[0]["bold"]).is_false()

func test_parse_inline_code_span_is_mono() -> void:
	var segs := MarkdownBlocks.parse_inline("run `make test` now")
	assert_that(segs.size()).is_equal(3)
	assert_that(segs[0]["text"]).is_equal("run ")
	assert_that(segs[1]["text"]).is_equal("make test")
	assert_that(segs[1]["mono"]).is_true()
	assert_that(segs[2]["text"]).is_equal(" now")

func test_parse_inline_code_span_protects_emphasis_chars() -> void:
	var segs := MarkdownBlocks.parse_inline("`**not bold**`")
	assert_that(segs.size()).is_equal(1)
	assert_that(segs[0]["mono"]).is_true()
	assert_that(segs[0]["text"]).is_equal("**not bold**")

func test_parse_inline_bold_and_italic() -> void:
	var segs := MarkdownBlocks.parse_inline("**bold** and *it*")
	var got := []
	for s in segs:
		got.append([s["text"], s["bold"], s["italic"]])
	assert_that(got).is_equal([["bold", true, false], [" and ", false, false], ["it", false, true]])

func test_parse_inline_underscore_words_stay_literal() -> void:
	# intraword _ must not italicize snake_case identifiers
	var segs := MarkdownBlocks.parse_inline("input_to_direction stays")
	assert_that(segs.size()).is_equal(1)
	assert_that(segs[0]["text"]).is_equal("input_to_direction stays")

func test_parse_inline_star_with_spaces_stays_literal() -> void:
	var segs := MarkdownBlocks.parse_inline("2 * 3 = 6")
	assert_that(segs.size()).is_equal(1)
	assert_that(segs[0]["text"]).is_equal("2 * 3 = 6")

func test_parse_inline_unclosed_backtick_is_literal() -> void:
	var segs := MarkdownBlocks.parse_inline("a ` b")
	assert_that(segs.size()).is_equal(1)
	assert_that(segs[0]["text"]).is_equal("a ` b")

func test_split_row_strips_edge_pipes() -> void:
	assert_that(MarkdownBlocks.split_row("| a | b |")).is_equal(["a", "b"])
	assert_that(MarkdownBlocks.split_row("a | b")).is_equal(["a", "b"])

func test_split_row_escaped_and_code_pipes() -> void:
	assert_that(MarkdownBlocks.split_row("a \\| b | c")).is_equal(["a | b", "c"])
	assert_that(MarkdownBlocks.split_row("`a|b` | c")).is_equal(["`a|b`", "c"])

func test_is_separator() -> void:
	assert_that(MarkdownBlocks.is_separator("|---|---|")).is_true()
	assert_that(MarkdownBlocks.is_separator(":--- | ---:")).is_true()
	assert_that(MarkdownBlocks.is_separator("---")).is_false()  # no pipe: hr, not a table row
	assert_that(MarkdownBlocks.is_separator("a | b")).is_false()
	assert_that(MarkdownBlocks.is_separator("| a |")).is_false()

func test_pipe_count_ignores_escaped_and_code_pipes() -> void:
	assert_that(MarkdownBlocks.pipe_count("| a | b |")).is_equal(3)
	assert_that(MarkdownBlocks.pipe_count("a \\| b")).is_equal(0)
	assert_that(MarkdownBlocks.pipe_count("`a|b` | c")).is_equal(1)

func test_parse_blocks_table() -> void:
	var res := MarkdownBlocks.parse_blocks("| Key | Dir |\n|---|---|\n| W | up |\n| S | down |\n", false)
	var blocks: Array = res["blocks"]
	assert_that(blocks.size()).is_equal(1)
	assert_that(blocks[0]["type"]).is_equal("table")
	assert_that((blocks[0]["header"] as Array).size()).is_equal(2)
	assert_that(MarkdownBlocks.seg_text((blocks[0]["header"] as Array)[0])).is_equal("Key")
	var rows: Array = blocks[0]["rows"]
	assert_that(rows.size()).is_equal(2)
	assert_that(MarkdownBlocks.seg_text((rows[1] as Array)[0])).is_equal("S")
	assert_that(MarkdownBlocks.seg_text((rows[1] as Array)[1])).is_equal("down")

func test_parse_blocks_pipe_line_without_separator_is_plain() -> void:
	var res := MarkdownBlocks.parse_blocks("a | b\nnext\n", false)
	var blocks: Array = res["blocks"]
	assert_that(blocks.size()).is_equal(2)
	assert_that(blocks[0]["type"]).is_equal("line")
	assert_that(MarkdownBlocks.seg_text(blocks[0]["segments"])).is_equal("a | b")

func test_parse_blocks_fence_protects_table_like_lines() -> void:
	var res := MarkdownBlocks.parse_blocks("```\n| a |\n|---|\n```\nafter\n", false)
	var blocks: Array = res["blocks"]
	assert_that(blocks.size()).is_equal(2)
	assert_that(blocks[0]["type"]).is_equal("fence")
	assert_that(blocks[0]["closed"]).is_true()
	assert_that((blocks[0]["lines"] as Array)).is_equal(["| a |", "|---|"])
	assert_that(blocks[1]["type"]).is_equal("line")
	assert_that(bool(res["in_fence"])).is_false()

func test_parse_blocks_open_fence_at_end() -> void:
	var res := MarkdownBlocks.parse_blocks("```gdscript\nvar x := 1\n", false)
	assert_that(bool(res["in_fence"])).is_true()
	var blocks: Array = res["blocks"]
	assert_that(blocks.size()).is_equal(1)
	assert_that(blocks[0]["type"]).is_equal("fence")
	assert_that(blocks[0]["closed"]).is_false()
	assert_that(blocks[0]["lang"]).is_equal("gdscript")

func test_parse_blocks_blank_and_line_mix() -> void:
	var res := MarkdownBlocks.parse_blocks("one\n\ntwo", false)
	var blocks: Array = res["blocks"]
	assert_that(blocks.size()).is_equal(3)
	assert_that(blocks[0]["type"]).is_equal("line")
	assert_that(blocks[1]["type"]).is_equal("blank")
	assert_that(blocks[2]["type"]).is_equal("line")
	assert_that(bool(res["ends_with_newline"])).is_false()

func test_emit_reconstructs_text_and_renders_table() -> void:
	var rtl := RichTextLabel.new()
	rtl.bbcode_enabled = false
	# as the dock sets it: visible cell borders via the table_border theme item
	rtl.add_theme_color_override("table_border", Color(0.5, 0.5, 0.55, 0.5))
	var res := MarkdownBlocks.parse_blocks("before\n| a | b |\n|---|---|\n| 1 | 2 |\nafter\n", false)
	MarkdownBlocks.emit(rtl, res["blocks"], bool(res["ends_with_newline"]), Color(0.7, 0.9, 0.8))
	var parsed := rtl.get_parsed_text()
	# table cells concatenate in parsed text and the pipes are gone; the per-cell
	# padding/border calls after push_cell must not error or change the text
	assert_that(parsed.contains("|")).is_false()
	assert_that(parsed.contains("before")).is_true()
	assert_that(parsed.contains("ab12")).is_true()
	assert_that(parsed.contains("after")).is_true()
	assert_that(rtl.get_theme_color("table_border").a > 0.0).is_true()
	rtl.free()

func test_emit_inline_markers_are_styled_not_shown() -> void:
	var rtl := RichTextLabel.new()
	rtl.bbcode_enabled = false
	var res := MarkdownBlocks.parse_blocks("this is **bold** and `code` done", false)
	MarkdownBlocks.emit(rtl, res["blocks"], bool(res["ends_with_newline"]), Color(0.7, 0.9, 0.8))
	assert_that(rtl.get_parsed_text()).is_equal("this is bold and code done")
	rtl.free()

func test_emit_italic_span_keeps_the_rest_of_the_line() -> void:
	# regression: emit() called push_italic(), which does not exist in Godot 4
	# (push_italics() does) — the bad call aborted _emit_segments at the italic
	# segment, silently dropping everything after the first *...* marker (seen
	# in session c95f3782: bullets truncated right where *italic* began).
	var rtl := RichTextLabel.new()
	rtl.bbcode_enabled = false
	var res := MarkdownBlocks.parse_blocks("- `SwingPivot` rotates *only* this node (`_swing_pivot.rotation.y`) during a swing, so the hand orbits.\n", false)
	MarkdownBlocks.emit(rtl, res["blocks"], bool(res["ends_with_newline"]), Color(0.7, 0.9, 0.8))
	assert_that(rtl.get_parsed_text()).is_equal("• SwingPivot rotates only this node (_swing_pivot.rotation.y) during a swing, so the hand orbits.\n")
	rtl.free()

func test_emit_keeps_brackets_literal() -> void:
	# note: get_parsed_text() strips valid bbcode-looking tags like [b] even with
	# bbcode off (pre-existing RTL behavior); [0] is not a valid tag and stays
	var rtl := RichTextLabel.new()
	rtl.bbcode_enabled = false
	var res := MarkdownBlocks.parse_blocks("arr[0] stays", false)
	MarkdownBlocks.emit(rtl, res["blocks"], bool(res["ends_with_newline"]), Color(0.7, 0.9, 0.8))
	assert_that(rtl.get_parsed_text()).is_equal("arr[0] stays")
	rtl.free()

func test_header_of() -> void:
	assert_that(MarkdownBlocks.header_of("## Resulting controls")).is_equal({"level": 2, "text": "Resulting controls"})
	assert_that(MarkdownBlocks.header_of("# Title ##")).is_equal({"level": 1, "text": "Title"})
	assert_that(MarkdownBlocks.header_of("#hashtag no space")).is_empty()  # not a header
	assert_that(MarkdownBlocks.header_of("plain")).is_empty()

func test_is_hr() -> void:
	assert_that(MarkdownBlocks.is_hr("---")).is_true()
	assert_that(MarkdownBlocks.is_hr("***")).is_true()
	assert_that(MarkdownBlocks.is_hr("  - - -")).is_true()
	assert_that(MarkdownBlocks.is_hr("a - b")).is_false()
	assert_that(MarkdownBlocks.is_hr("--")).is_false()

func test_list_of() -> void:
	var u := MarkdownBlocks.list_of("- item one")
	assert_that(u["ordered"]).is_false()
	assert_that(u["marker"]).is_equal("-")
	assert_that(u["text"]).is_equal("item one")
	var o := MarkdownBlocks.list_of("12. ordered")
	assert_that(o["ordered"]).is_true()
	assert_that(o["marker"]).is_equal("12.")
	var n := MarkdownBlocks.list_of("  - nested")
	assert_that(n["indent"]).is_equal("  ")
	assert_that(MarkdownBlocks.list_of("-5 degrees")).is_empty()  # no space after marker: plain text
	assert_that(MarkdownBlocks.list_of("plain")).is_empty()

func test_parse_blocks_header_hr_list() -> void:
	var res := MarkdownBlocks.parse_blocks("## Head\n- a\n- b\n---\nplain\n", false)
	var blocks: Array = res["blocks"]
	assert_that(blocks.size()).is_equal(5)
	assert_that(blocks[0]["type"]).is_equal("header")
	assert_that(blocks[0]["level"]).is_equal(2)
	assert_that(MarkdownBlocks.seg_text(blocks[0]["segments"])).is_equal("Head")
	assert_that(blocks[1]["type"]).is_equal("list")
	assert_that(blocks[1]["ordered"]).is_false()
	assert_that(blocks[2]["type"]).is_equal("list")
	assert_that(blocks[3]["type"]).is_equal("hr")
	assert_that(blocks[4]["type"]).is_equal("line")

func test_parse_blocks_fence_is_not_header_or_list() -> void:
	var res := MarkdownBlocks.parse_blocks("```\n## not a header\n- not a list\n```\n", false)
	var blocks: Array = res["blocks"]
	assert_that(blocks.size()).is_equal(1)
	assert_that(blocks[0]["type"]).is_equal("fence")
	assert_that((blocks[0]["lines"] as Array)).is_equal(["## not a header", "- not a list"])

func test_emit_header_list_hr() -> void:
	var rtl := RichTextLabel.new()
	rtl.bbcode_enabled = false
	var res := MarkdownBlocks.parse_blocks("## Head\n- a `x`\n1. one\n---\n", false)
	MarkdownBlocks.emit(rtl, res["blocks"], bool(res["ends_with_newline"]), Color(0.7, 0.9, 0.8))
	var parsed := rtl.get_parsed_text()
	# markers consumed: no "##", bullets for unordered, ordered marker kept, hr rule drawn
	assert_that(parsed.contains("##")).is_false()
	assert_that(parsed.contains("• a x")).is_true()
	assert_that(parsed.contains("1. one")).is_true()
	assert_that(parsed.contains("─")).is_true()
	rtl.free()

func test_emit_fence_is_mono_block_without_delimiters() -> void:
	var rtl := RichTextLabel.new()
	rtl.bbcode_enabled = false
	var res := MarkdownBlocks.parse_blocks("before\n```gdscript\nvar x := 1\n```\nafter\n", false)
	MarkdownBlocks.emit(rtl, res["blocks"], bool(res["ends_with_newline"]), Color(0.7, 0.9, 0.8))
	var parsed := rtl.get_parsed_text()
	assert_that(parsed.contains("```")).is_false()
	assert_that(parsed.contains("var x := 1")).is_true()
	assert_that(parsed.contains("before")).is_true()
	assert_that(parsed.contains("after")).is_true()
	rtl.free()
