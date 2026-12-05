class_name VibeAcpIcons
extends RefCounted
## Icon loading that works both inside the Godot editor and in a standalone
## app (e.g. Geedee): prefer the editor's native theme icon when available
## (EditorIcons only exists in the editor), otherwise fall back to the SVG
## bundled in this addon's icons/ directory, which renders identically in both.
##
## Bundled SVGs use a neutral mid-gray so they read on dark and light themes;
## replace them with proper artwork later — the lookup contract stays the same.

const ICONS_DIR := "res://addons/vibe_acp/icons/"

## editor_icon_name: EditorIcons theme item ("" to skip the theme lookup).
## bundled_file: file name inside icons/. Returns null if neither exists.
static func icon(c: Control, editor_icon_name: String, bundled_file: String) -> Texture2D:
	if editor_icon_name != "":
		var t := c.get_theme_icon(editor_icon_name, "EditorIcons")
		if t != null:
			return t
	if bundled_file != "":
		var path := ICONS_DIR + bundled_file
		if ResourceLoader.exists(path):
			return load(path)
	return null
