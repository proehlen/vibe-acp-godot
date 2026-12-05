extends GdUnitTestSuite
## open_file_handler hook of VibeAcpDock: clicking a res://path:line link in the
## transcript routes to the handler when one is set (standalone apps), and is a
## safe no-op without one outside the editor (headless/game runtime), where the
## old code would have called EditorInterface.


func _make_dock() -> VibeAcpDock:
	var dock := VibeAcpDock.new()
	dock._build_ui()  # controls exist, but _ready()/auto-connect never runs
	return dock


func test_meta_click_routes_to_open_file_handler() -> void:
	var dock := _make_dock()
	var calls: Array = []
	dock.open_file_handler = func(path: String, line: int) -> void:
		calls.append([path, line])

	dock._on_transcript_meta_clicked({"path": "res://scripts/main.gd", "line": 42})

	assert_that(calls).has_size(1)
	assert_that(calls[0][0]).is_equal("res://scripts/main.gd")
	assert_that(calls[0][1]).is_equal(42)
	auto_free(dock)


func test_meta_click_without_handler_is_noop_outside_editor() -> void:
	var dock := _make_dock()
	# no handler set; headless (not editor hint) must not touch EditorInterface
	dock._on_transcript_meta_clicked({"path": "res://scripts/main.gd", "line": 7})
	dock._on_transcript_meta_clicked({"path": "", "line": 0})  # empty path: ignored
	dock._on_transcript_meta_clicked("not a dictionary")  # ignored
	auto_free(dock)


func test_auto_connect_hook_suppresses_settings_default() -> void:
	var dock := _make_dock()
	# headless: the persisted setting defaults to true, the embedder hook wins
	assert_that(dock._should_auto_connect()).is_true()
	dock.auto_connect = false
	assert_that(dock._should_auto_connect()).is_false()
	auto_free(dock)
