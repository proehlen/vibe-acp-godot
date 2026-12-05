extends GdUnitTestSuite
## MarkdownStream: the streaming hold-back in front of MarkdownBlocks. The
## transcript is append-only, so push() may only return blocks that are safe to
## render now: the trailing partial line and any unresolved pipe-run (possible
## table) stay buffered; flush() renders the rest at block end.

func test_plain_partial_line_streams_live() -> void:
	# no newline and no markup char: rendered immediately, like the old raw path
	var s := MarkdownStream.new()
	var r := s.push("hel")
	assert_that((r["blocks"] as Array).size()).is_equal(1)
	assert_that(r["blocks"][0]["type"]).is_equal("line")
	assert_that(MarkdownBlocks.seg_text(r["blocks"][0]["segments"])).is_equal("hel")
	assert_that(bool(r["ends_with_newline"])).is_false()

func test_markup_partial_line_waits_for_newline() -> void:
	# a partial line that could still gain markup is held back until complete
	var s := MarkdownStream.new()
	assert_that((s.push("**bo")["blocks"] as Array).size()).is_equal(0)
	var r := s.push("ld** done\n")
	var blocks: Array = r["blocks"]
	assert_that(blocks.size()).is_equal(1)
	assert_that(blocks[0]["type"]).is_equal("line")
	var segs: Array = blocks[0]["segments"]
	assert_that(segs.size()).is_equal(2)
	assert_that(segs[0]["text"]).is_equal("bold")
	assert_that(segs[0]["bold"]).is_true()
	assert_that(segs[1]["text"]).is_equal(" done")

func test_table_is_held_until_a_non_pipe_line_resolves_it() -> void:
	var s := MarkdownStream.new()
	# header + partial separator: nothing renderable yet
	assert_that((s.push("| a |\n|--")["blocks"] as Array).size()).is_equal(0)
	# separator completes, one row arrives: the run is still unresolved
	assert_that((s.push("|\n| b |\n")["blocks"] as Array).size()).is_equal(0)
	# a plain line proves the run ended -> the whole table flushes at once
	var r := s.push("done\n")
	var blocks: Array = r["blocks"]
	assert_that(blocks.size()).is_equal(2)
	assert_that(blocks[0]["type"]).is_equal("table")
	assert_that(MarkdownBlocks.seg_text((blocks[0]["header"] as Array)[0])).is_equal("a")
	assert_that((blocks[0]["rows"] as Array).size()).is_equal(1)
	assert_that(blocks[1]["type"]).is_equal("line")
	assert_that(MarkdownBlocks.seg_text(blocks[1]["segments"])).is_equal("done")

func test_single_pipe_line_is_not_a_table() -> void:
	var s := MarkdownStream.new()
	assert_that((s.push("a | b\n")["blocks"] as Array).size()).is_equal(0)  # held: maybe a table
	var r := s.push("next\n")
	var blocks: Array = r["blocks"]
	# both lines flush as plain lines (no separator followed the pipe line)
	assert_that(blocks.size()).is_equal(2)
	assert_that(blocks[0]["type"]).is_equal("line")
	assert_that(MarkdownBlocks.seg_text(blocks[0]["segments"])).is_equal("a | b")

func test_fence_content_streams_and_pipes_inside_are_not_tables() -> void:
	var s := MarkdownStream.new()
	var r := s.push("```\n| not |\n")
	# fence opener + body line are complete lines: flushed as an OPEN fence
	assert_that((r["blocks"] as Array).size()).is_equal(1)
	assert_that(r["blocks"][0]["type"]).is_equal("fence")
	assert_that(r["blocks"][0]["closed"]).is_false()
	assert_that(bool(r["in_fence"])).is_true()
	r = s.push("| a |\n```\nnext\n")
	var blocks: Array = r["blocks"]
	assert_that(blocks.size()).is_equal(2)
	assert_that(blocks[0]["type"]).is_equal("fence")
	assert_that(blocks[0]["closed"]).is_true()
	assert_that((blocks[0]["lines"] as Array)).is_equal(["| a |"])
	assert_that(blocks[1]["type"]).is_equal("line")
	assert_that(bool(r["in_fence"])).is_false()

func test_flush_renders_unterminated_table_best_effort() -> void:
	var s := MarkdownStream.new()
	s.push("| a | b |\n|---|---|\n| 1 |")
	var r := s.flush()
	var blocks: Array = r["blocks"]
	assert_that(blocks.size()).is_equal(1)
	assert_that(blocks[0]["type"]).is_equal("table")
	assert_that((blocks[0]["header"] as Array).size()).is_equal(2)
	assert_that((blocks[0]["rows"] as Array).size()).is_equal(1)
	assert_that(MarkdownBlocks.seg_text(((blocks[0]["rows"] as Array)[0] as Array)[0])).is_equal("1")

func test_flush_with_nothing_buffered_returns_empty() -> void:
	var s := MarkdownStream.new()
	s.push("hello\n")
	var r := s.flush()
	assert_that((r["blocks"] as Array).size()).is_equal(0)

func test_header_partial_line_is_held() -> void:
	var s := MarkdownStream.new()
	assert_that((s.push("## He")["blocks"] as Array).size()).is_equal(0)
	var r := s.push("ad\n")
	assert_that((r["blocks"] as Array).size()).is_equal(1)
	assert_that(r["blocks"][0]["type"]).is_equal("header")
	assert_that(r["blocks"][0]["level"]).is_equal(2)

func test_list_partial_line_is_held() -> void:
	var s := MarkdownStream.new()
	assert_that((s.push("- it")["blocks"] as Array).size()).is_equal(0)
	assert_that((s.push("1. it")["blocks"] as Array).size()).is_equal(0)
	var r := s.push("em\n")
	# pending is now the single complete line "- it1. item\n" -> one list block
	assert_that((r["blocks"] as Array).size()).is_equal(1)
	assert_that(r["blocks"][0]["type"]).is_equal("list")

func test_hash_inside_prose_partial_still_streams() -> void:
	# '#' only matters at line start; "C# rocks" streams live
	var s := MarkdownStream.new()
	var r := s.push("C# rocks")
	assert_that((r["blocks"] as Array).size()).is_equal(1)
