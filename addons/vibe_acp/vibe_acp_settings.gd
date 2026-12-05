class_name VibeAcpSettings
extends RefCounted
## Configuration for the Vibe ACP addon, with two interchangeable backends:
##   - inside the Godot editor: EditorSettings (Project → Editor Settings),
##   - in a standalone app embedding the dock: a JSON file in user:// — but only
##     when `runtime_persistence` is enabled (default off, so headless tests
##     keep the volatile no-backend behavior: getters return defaults, setters
##     are no-ops).
## EditorInterface is only touched inside _settings(); auto_detect_executable()
## is pure OS probing so tests can call it headless.

const KEY_EXECUTABLE := "vibe_acp/executable"
const KEY_AUTO_CONNECT := "vibe_acp/auto_connect"
const KEY_AUTO_RESUME := "vibe_acp/auto_resume"
const KEY_LAST_SESSION := "vibe_acp/last_session_id"
const KEY_LAST_SESSION_BUSY := "vibe_acp/last_session_busy"
const KEY_MODE := "vibe_acp/approval_mode"
const KEY_RENDER_MARKDOWN := "vibe_acp/render_markdown"

const RUNTIME_STORE_PATH := "user://vibe_acp_settings.json"

## Enable to persist settings to user://vibe_acp_settings.json when running
## outside the editor (e.g. a standalone tool embedding VibeAcpDock). Off by
## default so headless test runs stay volatile and isolated.
static var runtime_persistence := false

static var _runtime_cache: Dictionary = {}
static var _runtime_loaded := false

## EditorSettings in the editor, null outside (headless runs, game builds).
static func _settings() -> EditorSettings:
	if not Engine.is_editor_hint():
		return null
	return EditorInterface.get_editor_settings()

## The runtime JSON store (empty unless runtime_persistence is on). Loaded once.
static func _runtime_store() -> Dictionary:
	if not runtime_persistence:
		return {}
	if not _runtime_loaded:
		_runtime_loaded = true
		_runtime_cache = {}
		if FileAccess.file_exists(RUNTIME_STORE_PATH):
			var f := FileAccess.open(RUNTIME_STORE_PATH, FileAccess.READ)
			if f != null:
				var parsed: Variant = JSON.parse_string(f.get_as_text())
				f.close()
				if parsed is Dictionary:
					_runtime_cache = parsed
	return _runtime_cache

static func _save_runtime_store() -> void:
	if not runtime_persistence:
		return
	var f := FileAccess.open(RUNTIME_STORE_PATH, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(_runtime_cache, "  "))
		f.close()

static func _has_setting(key: String) -> bool:
	var s := _settings()
	if s != null:
		return s.has_setting(key)
	return _runtime_store().has(key)

static func _get_setting(key: String, default: Variant) -> Variant:
	var s := _settings()
	if s != null:
		if s.has_setting(key):
			return s.get_setting(key)
		return default
	var store := _runtime_store()
	if store.has(key):
		return store[key]
	return default

static func _set_setting(key: String, value: Variant) -> void:
	var s := _settings()
	if s != null:
		s.set_setting(key, value)
		return
	if not runtime_persistence:
		return  # volatile headless mode: setters are no-ops
	_runtime_store()[key] = value
	_save_runtime_store()

static func get_executable() -> String:
	var v := str(_get_setting(KEY_EXECUTABLE, ""))
	if v != "":
		return v
	return auto_detect_executable()

static func set_executable(value: String) -> void:
	_set_setting(KEY_EXECUTABLE, value)

## Probe well-known locations for the vibe-acp binary. Returns "" if absent.
static func auto_detect_executable() -> String:
	var candidates: Array[String] = []
	var home := OS.get_environment("HOME")
	if home != "":
		candidates.append(home + "/.local/bin/vibe-acp")
	for dir in OS.get_environment("PATH").split(":"):
		if dir != "":
			candidates.append(dir + "/vibe-acp")
			candidates.append(dir + "/vibe-acp.exe")
	var userprofile := OS.get_environment("USERPROFILE")  # Windows
	if userprofile != "":
		candidates.append(userprofile + "/.local/bin/vibe-acp.exe")
	for c in candidates:
		if FileAccess.file_exists(c):
			return c
	return ""

static func is_auto_connect() -> bool:
	return bool(_get_setting(KEY_AUTO_CONNECT, true))

static func set_auto_connect(value: bool) -> void:
	_set_setting(KEY_AUTO_CONNECT, value)

## Auto-resume of the last session on editor start is OFF by default: quitting
## the editor mid-turn used to make the agent silently "pick up where it left
## off" on the next start. Users who want it can set vibe_acp/auto_resume=true.
static func is_auto_resume() -> bool:
	return bool(_get_setting(KEY_AUTO_RESUME, false))

static func set_auto_resume(value: bool) -> void:
	_set_setting(KEY_AUTO_RESUME, value)

static func get_last_session() -> String:
	return str(_get_setting(KEY_LAST_SESSION, ""))

static func set_last_session(value: String) -> void:
	_set_setting(KEY_LAST_SESSION, value)

## True while a prompt for the stored last session was sent but its
## prompt_finished never arrived (the editor or the agent process went away
## mid-turn). Persisted on purpose: if the editor is quit mid-turn, the flag
## is still true on the next start and the session counts as interrupted.
static func get_last_session_busy() -> bool:
	return bool(_get_setting(KEY_LAST_SESSION_BUSY, false))

static func set_last_session_busy(value: bool) -> void:
	_set_setting(KEY_LAST_SESSION_BUSY, value)

## Whether the stored last session must NOT be auto-resumed. If the busy key
## does not exist yet (first editor start after this feature shipped) we cannot
## prove the session was idle, so we conservatively treat it as interrupted —
## one skipped auto-resume is safe, a wrongly resumed runaway session is not.
static func is_last_session_interrupted() -> bool:
	if _settings() == null and not runtime_persistence:
		return false  # volatile headless mode (tests): nothing is persisted
	if _has_setting(KEY_LAST_SESSION_BUSY):
		return bool(_get_setting(KEY_LAST_SESSION_BUSY, false))
	return get_last_session() != ""

## Pure resume decision used by the dock on startup; kept free of any settings
## backend so tests can drive the whole matrix headless.
static func should_auto_resume(last_session: String, interrupted: bool, auto_resume_enabled: bool) -> bool:
	if last_session.is_empty() or not auto_resume_enabled:
		return false
	return not interrupted

static func get_mode() -> String:
	return str(_get_setting(KEY_MODE, ""))

static func set_mode(value: String) -> void:
	_set_setting(KEY_MODE, value)

## Whether "Vibe:" messages and thought dialogs render the markdown subset
## (tables, inline code/bold/italic, headers, lists, fences). ON by default;
## set vibe_acp/render_markdown=false in the settings for raw text.
static func is_render_markdown() -> bool:
	return bool(_get_setting(KEY_RENDER_MARKDOWN, true))

static func set_render_markdown(value: bool) -> void:
	_set_setting(KEY_RENDER_MARKDOWN, value)
