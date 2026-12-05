extends GdUnitTestSuite
## Local "You:" echo of sent prompts (vibe-acp >= 3.2.0 only echoes
## user_message_chunk to the Mistral VS Code client, so the dock renders sent
## prompts itself):
## - _send_text appends the "You:" line to the transcript immediately.
## - If the agent nevertheless echoes the prompt as user_message_chunk, the
##   duplicate is skipped (dedupe against the pending local echo).
## - user_message_chunk for prompts NOT sent this run (e.g. history replayed on
##   session/load) still renders normally.

class FakeTransport extends AcpTransport:
	var written: Array = []
	var _open := true

	func open() -> Error:
		return OK

	func is_open() -> bool:
		return _open

	func close() -> void:
		_open = false

	func write_bytes(data: PackedByteArray) -> Error:
		for line in data.get_string_from_utf8().split("\n"):
			if line.strip_edges() != "":
				written.append(JSON.parse_string(line))
		return OK

	func read_available() -> PackedByteArray:
		return PackedByteArray()


func _make_dock() -> Dictionary:
	var dock := VibeAcpDock.new()
	dock._build_ui()  # controls exist, but _ready()/auto-connect never runs
	var t := FakeTransport.new()
	var client := AcpClient.new(AcpConnection.new(t), "/tmp/fake-project")
	dock.client = client
	client.session_id = "sid-abc123"
	dock._on_session_ready("sid-abc123", {})
	return {"dock": dock, "transport": t, "client": client}


func _user_chunk(text: String) -> Dictionary:
	return {"sessionUpdate": "user_message_chunk", "messageId": "m-1",
		"content": {"type": "text", "text": text}}


func after_test() -> void:
	VibeAcpSettings.set_last_session("")
	VibeAcpSettings.set_last_session_busy(false)


func test_send_renders_you_line_locally() -> void:
	var f := _make_dock()
	var dock: VibeAcpDock = f["dock"]
	dock._send_text("hello vibe")
	assert_that(dock._transcript.get_parsed_text()).contains("You:")
	assert_that(dock._transcript.get_parsed_text()).contains("hello vibe")
	auto_free(dock)


func test_agent_echo_of_sent_prompt_is_deduped() -> void:
	var f := _make_dock()
	var dock: VibeAcpDock = f["dock"]
	dock._send_text("hello vibe")
	var before := dock._transcript.get_parsed_text()
	dock._render_update("sid-abc123", _user_chunk("hello vibe"))  # agent echo (old vibe-acp)
	assert_that(dock._transcript.get_parsed_text()).is_equal(before)  # no duplicate "You:" line
	assert_that(dock._pending_user_echoes).is_empty()
	auto_free(dock)


func test_replayed_user_chunk_still_renders() -> void:
	# history replayed on session/load contains user chunks the dock did not
	# send this run — they must render (not be eaten by the dedupe queue)
	var f := _make_dock()
	var dock: VibeAcpDock = f["dock"]
	dock._render_update("sid-abc123", _user_chunk("old prompt from a previous run"))
	assert_that(dock._transcript.get_parsed_text()).contains("old prompt from a previous run")
	# and a sent prompt after that still renders + dedupes correctly
	dock._send_text("new prompt")
	assert_that(dock._transcript.get_parsed_text().count("new prompt")).is_equal(1)
	dock._render_update("sid-abc123", _user_chunk("new prompt"))
	assert_that(dock._transcript.get_parsed_text().count("new prompt")).is_equal(1)
	auto_free(dock)
