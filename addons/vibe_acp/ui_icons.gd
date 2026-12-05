class_name VibeAcpIcons
extends RefCounted
## Bundled icons from this addon's icons/ directory, used everywhere — in the
## Godot editor and in standalone apps (e.g. Geedee) alike — so the UI looks
## identical in both. EditorIcons is deliberately NOT consulted:
## get_theme_icon() returns Godot's fallback "broken image" texture (not null)
## when the theme type doesn't exist, which is what happens outside the editor.
##
## Bundled SVGs use a neutral mid-gray so they read on dark and light themes;
## replace them with proper artwork later — the lookup contract stays the same.

const ICONS_DIR := "res://addons/vibe_acp/icons/"

## Returns the bundled icon texture, or null if the file is missing.
static func icon(bundled_file: String) -> Texture2D:
	if bundled_file == "":
		return null
	var path := ICONS_DIR + bundled_file
	if ResourceLoader.exists(path):
		return load(path)
	return null
