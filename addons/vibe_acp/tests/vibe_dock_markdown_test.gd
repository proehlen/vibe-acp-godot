extends GdUnitTestSuite
## Dock-level markdown rendering for "Vibe:" messages: agent chunks stream
## through MarkdownStream, so tables/inline markup render only once complete,
## the transcript stays append-only, and user messages / thoughts stay raw.
## Same _build_ui()-only pattern as the other vibe_dock_* suites.

func _agent(mid: String, text: String) -> Dictionary:
	return {"sessionUpdate": "agent_message_chunk", "messageId": mid,
		"content": {"type": "text", "text": text}}

func _user(mid: String, text: String) -> Dictionary:
	return {"sessionUpdate": "user_message_chunk", "messageId": mid,
		"content": {"type": "text", "text": text}}

func _thought(mid: String, text: String) -> Dictionary:
	return {"sessionUpdate": "agent_thought_chunk", "messageId": mid,
		"content": {"type": "text", "text": text}}

func _find_dialog(dock: VibeAcpDock) -> VibeThoughtDialog:
	for c in dock.get_children():
		if c is VibeThoughtDialog:
			return c as VibeThoughtDialog
	return null

func test_agent_table_streaming_across_chunks_renders_without_pipes() -> void:
	var dock := VibeAcpDock.new()
	dock._build_ui()
	dock._render_update("sid", _agent("a1", "| Key | Dir |\n|---|---|\n| W | up |\n"))
	dock._render_update("sid", _agent("a1", "| S | down |\ndone\n"))
	dock._close_block()
	var parsed := dock._transcript.get_parsed_text()
	# rendered as a real table: no pipe characters survive; cells concatenate
	# in the parsed text ("Key","Dir","W","up","S","down"), plain text around it
	# is intact
	assert_that(parsed.contains("|")).is_false()
	assert_that(parsed.contains("KeyDirWupSdown")).is_true()
	assert_that(parsed.contains("done")).is_true()
	assert_that(parsed.begins_with("Vibe: ")).is_true()
	dock.free()

func test_agent_inline_markup_markers_are_not_shown() -> void:
	var dock := VibeAcpDock.new()
	dock._build_ui()
	dock._render_update("sid", _agent("a1", "this is **bold** and `code` done"))
	dock._close_block()
	assert_that(dock._transcript.get_parsed_text()).is_equal("Vibe: this is bold and code done\n")
	dock.free()

func test_agent_plain_multiline_matches_previous_raw_rendering() -> void:
	var dock := VibeAcpDock.new()
	dock._build_ui()
	dock._render_update("sid", _agent("a1", "line one\nline two\nline three"))
	dock._close_block()
	assert_that(dock._transcript.get_parsed_text()).is_equal("Vibe: line one\nline two\nline three\n")
	dock.free()

func test_agent_brackets_stay_literal() -> void:
	var dock := VibeAcpDock.new()
	dock._build_ui()
	dock._render_update("sid", _agent("a1", "arr[0] stays"))
	dock._close_block()
	assert_that(dock._transcript.get_parsed_text()).is_equal("Vibe: arr[0] stays\n")
	dock.free()

func test_agent_fence_content_is_not_table_parsed() -> void:
	var dock := VibeAcpDock.new()
	dock._build_ui()
	dock._render_update("sid", _agent("a1", "```\n| a |\n|---|\n```\nafter"))
	dock._close_block()
	var parsed := dock._transcript.get_parsed_text()
	# fence body renders raw (pipes intact), and no table was built from it
	assert_that(parsed.contains("| a |")).is_true()
	assert_that(parsed.contains("after")).is_true()
	dock.free()

func test_user_message_stays_raw() -> void:
	var dock := VibeAcpDock.new()
	dock._build_ui()
	dock._render_update("sid", _user("u1", "**not bold** | not | a table"))
	assert_that(dock._transcript.get_parsed_text()).is_equal("You: **not bold** | not | a table\n")
	dock.free()

func test_table_then_more_agent_text_in_same_block() -> void:
	var dock := VibeAcpDock.new()
	dock._build_ui()
	dock._render_update("sid", _agent("a1", "| A |\n|---|\n| 1 |\n"))
	dock._render_update("sid", _agent("a1", "and `tail`"))
	dock._close_block()
	var parsed := dock._transcript.get_parsed_text()
	assert_that(parsed.contains("|")).is_false()
	assert_that(parsed.contains("A1")).is_true()
	assert_that(parsed.contains("and tail")).is_true()
	dock.free()

func test_agent_header_list_fence_render() -> void:
	var dock := VibeAcpDock.new()
	dock._build_ui()
	dock._render_update("sid", _agent("a1", "## Summary\n\n- one\n- two `x`\n1. first\n\n```gdscript\nvar y := 2\n```\n"))
	dock._close_block()
	var parsed := dock._transcript.get_parsed_text()
	assert_that(parsed.contains("##")).is_false()
	assert_that(parsed.contains("```")).is_false()
	assert_that(parsed.contains("Summary")).is_true()
	assert_that(parsed.contains("• one")).is_true()
	assert_that(parsed.contains("• two x")).is_true()
	assert_that(parsed.contains("1. first")).is_true()
	assert_that(parsed.contains("var y := 2")).is_true()
	dock.free()

func test_agent_header_streams_in_chunks() -> void:
	var dock := VibeAcpDock.new()
	dock._build_ui()
	dock._render_update("sid", _agent("a1", "## Sum"))
	dock._render_update("sid", _agent("a1", "mary\n"))
	dock._render_update("sid", _agent("a1", "body text"))
	dock._close_block()
	var parsed := dock._transcript.get_parsed_text()
	assert_that(parsed.contains("##")).is_false()
	assert_that(parsed.contains("Summary")).is_true()
	assert_that(parsed.contains("body text")).is_true()
	dock.free()

func test_in_tree_transcript_has_visible_table_border() -> void:
	# in a real (in-tree) editor the transcript's table_border theme override is
	# derived from the label font color, so markdown table cells get visible lines
	var dock := VibeAcpDock.new()
	add_child(dock)  # _ready runs (spawns vibe-acp briefly, like the layout tests) ...
	dock.shutdown()  # ... kill it immediately: no client -> no pump, no real updates
	await get_tree().process_frame
	assert_that(dock._transcript.get_theme_color("table_border", "RichTextLabel").a > 0.0).is_true()
	dock._render_update("sid", _agent("a1", "| A | B |\n|---|---|\n| 1 | 2 |\n"))
	dock._close_block()
	var parsed := dock._transcript.get_parsed_text()
	assert_that(parsed.contains("|")).is_false()
	assert_that(parsed.contains("A1")).is_false()  # 2 columns: cells A,B then 1,2
	assert_that(parsed.contains("AB12")).is_true()
	dock.queue_free()
	await get_tree().process_frame

func test_render_markdown_disabled_renders_raw() -> void:
	var dock := VibeAcpDock.new()
	dock._build_ui()
	dock.render_markdown = false  # simulates vibe_acp/render_markdown=false
	dock._render_update("sid", _agent("a1", "| A |\n|---|\n| 1 |\n**bold**"))
	dock._close_block()
	var parsed := dock._transcript.get_parsed_text()
	assert_that(parsed.contains("| A |")).is_true()  # raw pipes stay
	assert_that(parsed.contains("**bold**")).is_true()
	dock.free()

func test_toggle_off_mid_block_flushes_buffered_markdown_first() -> void:
	var dock := VibeAcpDock.new()
	dock._build_ui()
	dock._render_update("sid", _agent("a1", "**bo"))  # held in the markdown buffer
	dock.render_markdown = false
	dock._render_update("sid", _agent("a1", "ld**\nplain"))
	dock._close_block()
	# the buffered "**bo" was flushed (best-effort, unclosed marker stays literal)
	# BEFORE the raw tail — ordering preserved across the toggle
	assert_that(dock._transcript.get_parsed_text()).is_equal("Vibe: **bold**\nplain\n")
	dock.free()

func test_thought_dialog_renders_markdown() -> void:
	var dock := VibeAcpDock.new()
	dock._build_ui()
	dock._render_update("sid", _thought("m1", "thinking **hard** about `x`"))
	dock._open_thought_dialog("m1")
	var dlg := _find_dialog(dock)
	assert_that(dlg).is_not_null()
	assert_that(dlg.render_markdown).is_true()
	assert_that(dlg._label.get_parsed_text()).is_equal("thinking hard about x")
	dock.free()

func test_thought_dialog_raw_when_markdown_disabled() -> void:
	var dock := VibeAcpDock.new()
	dock._build_ui()
	dock.render_markdown = false
	dock._render_update("sid", _thought("m1", "thinking **hard** about `x`"))
	dock._open_thought_dialog("m1")
	var dlg := _find_dialog(dock)
	assert_that(dlg.render_markdown).is_false()
	assert_that(dlg._label.get_parsed_text()).is_equal("thinking **hard** about `x`")
	dock.free()

func test_code_spans_render_content_never_internal_indices() -> void:
	# Regression: seen in the editor as "clean 0" instead of "clean `main`" — a
	# code span's internal index leaked into the transcript. The parser is now
	# single-pass with no sentinel chars, so this cannot happen; pin it both
	# char-by-char (streaming) and single-shot (session/load replay sends each
	# message as one chunk). Real sentence from session cf400928.
	var msg := "no code changes made (we're on a clean `main`; per our repo rules, `Player` and `enemy.gd`)"
	for chunked in [true, false]:
		var dock := VibeAcpDock.new()
		dock._build_ui()
		if chunked:
			for i in msg.length():
				dock._render_update("sid", _agent("a1", msg.substr(i, 1)))
		else:
			dock._render_update("sid", _agent("a1", msg))
		dock._close_block()
		var parsed := dock._transcript.get_parsed_text()
		assert_that(parsed).is_equal("Vibe: no code changes made (we're on a clean main; per our repo rules, Player and enemy.gd)\n")
		assert_that(parsed.contains("clean 0")).is_false()
		dock.free()

func test_new_session_drops_buffered_markdown() -> void:
	var dock := VibeAcpDock.new()
	dock._build_ui()
	dock._render_update("sid", _agent("a1", "partial line no newline"))
	dock._on_new_session()
	dock._render_update("sid", _agent("a2", "fresh"))
	dock._close_block()
	var parsed := dock._transcript.get_parsed_text()
	assert_that(parsed.contains("partial line")).is_false()
	assert_that(parsed.contains("Vibe: fresh")).is_true()
	dock.free()
