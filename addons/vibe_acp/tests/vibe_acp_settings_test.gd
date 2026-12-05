extends GdUnitTestSuite
## Resume-decision logic for the Vibe dock startup. The pure
## should_auto_resume() needs no EditorSettings; the EditorSettings-backed
## accessors are exercised in their headless (null settings) defaults.

func test_should_auto_resume_matrix() -> void:
	# no stored session -> nothing to resume
	assert_that(VibeAcpSettings.should_auto_resume("", false, true)).is_false()
	assert_that(VibeAcpSettings.should_auto_resume("", true, true)).is_false()
	# idle stored session + auto-resume explicitly enabled -> resume
	assert_that(VibeAcpSettings.should_auto_resume("abc", false, true)).is_true()
	# interrupted (editor closed mid-turn) -> never auto-resume, even if enabled
	assert_that(VibeAcpSettings.should_auto_resume("abc", true, true)).is_false()
	# auto-resume disabled (the default) -> never resume
	assert_that(VibeAcpSettings.should_auto_resume("abc", false, false)).is_false()
	assert_that(VibeAcpSettings.should_auto_resume("abc", true, false)).is_false()

func test_headless_defaults_are_safe() -> void:
	# Outside the editor EditorSettings is null: accessors must return the
	# safe defaults and setters must be no-ops, not errors.
	assert_that(VibeAcpSettings.is_auto_resume()).is_false()  # auto-resume OFF by default
	assert_that(VibeAcpSettings.get_last_session()).is_equal("")
	assert_that(VibeAcpSettings.get_last_session_busy()).is_false()
	assert_that(VibeAcpSettings.is_last_session_interrupted()).is_false()
	VibeAcpSettings.set_auto_resume(true)
	VibeAcpSettings.set_last_session("x")
	VibeAcpSettings.set_last_session_busy(true)
	assert_that(VibeAcpSettings.is_auto_resume()).is_false()
	assert_that(VibeAcpSettings.get_last_session()).is_equal("")
	assert_that(VibeAcpSettings.get_last_session_busy()).is_false()

func test_render_markdown_defaults_true_headless() -> void:
	# Outside the editor EditorSettings is null: default is ON, setter a no-op
	assert_that(VibeAcpSettings.is_render_markdown()).is_true()
	VibeAcpSettings.set_render_markdown(false)
	assert_that(VibeAcpSettings.is_render_markdown()).is_true()

func test_runtime_persistence_roundtrip_when_enabled() -> void:
	# With runtime_persistence on (standalone app mode), settings persist to
	# user://vibe_acp_settings.json instead of being volatile. Start from a
	# clean store file so the test is independent of previous runs.
	VibeAcpSettings.runtime_persistence = true
	if FileAccess.file_exists(VibeAcpSettings.RUNTIME_STORE_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(VibeAcpSettings.RUNTIME_STORE_PATH))
	VibeAcpSettings._runtime_loaded = false
	VibeAcpSettings._runtime_cache = {}

	assert_that(VibeAcpSettings.is_auto_resume()).is_false()  # default before any write
	VibeAcpSettings.set_auto_resume(true)
	VibeAcpSettings.set_last_session("sess-1")
	VibeAcpSettings.set_last_session_busy(true)
	assert_that(VibeAcpSettings.is_auto_resume()).is_true()
	assert_that(VibeAcpSettings.get_last_session()).is_equal("sess-1")
	assert_that(VibeAcpSettings.get_last_session_busy()).is_true()
	assert_that(VibeAcpSettings.is_last_session_interrupted()).is_true()
	assert_that(FileAccess.file_exists(VibeAcpSettings.RUNTIME_STORE_PATH)).is_true()

	# a fresh load (new process / cleared cache) reads the persisted values back
	VibeAcpSettings._runtime_loaded = false
	VibeAcpSettings._runtime_cache = {}
	assert_that(VibeAcpSettings.is_auto_resume()).is_true()
	assert_that(VibeAcpSettings.get_last_session()).is_equal("sess-1")

	# cleanup: back to volatile mode and remove the store file
	VibeAcpSettings.runtime_persistence = false
	VibeAcpSettings._runtime_loaded = false
	VibeAcpSettings._runtime_cache = {}
	if FileAccess.file_exists(VibeAcpSettings.RUNTIME_STORE_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(VibeAcpSettings.RUNTIME_STORE_PATH))
