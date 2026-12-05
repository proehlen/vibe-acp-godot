@tool
extends EditorPlugin
## Editor entry point for the Vibe ACP plugin.
## The addon is self-contained under addons/vibe_acp/; this file only registers the dock.

var _dock: VibeAcpDock = null

func _enter_tree() -> void:
	_dock = VibeAcpDock.new()
	_dock.client_info = {
		"name": "pandei-godot-acp",
		"title": "pandei (Godot editor)",
		"version": "0.1.0",
	}
	add_control_to_bottom_panel(_dock, "Vibe")

func _exit_tree() -> void:
	if _dock != null:
		_dock.shutdown()
		remove_control_from_bottom_panel(_dock)
		# free(), not queue_free(): at editor shutdown the deferred queue is no
		# longer flushed, and remove_control_from_bottom_panel() has already taken
		# the dock out of the tree — a queue_free()'d dock then leaks (CanvasItem
		# RID + the whole client stack it owns), which the engine reports as
		# leaked ObjectDB instances / resources at exit.
		if _dock.is_inside_tree():
			_dock.get_parent().remove_child(_dock)
		_dock.free()
		_dock = null

func get_plugin_name() -> String:
	return "Vibe ACP"
