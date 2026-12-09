@tool
extends "res://addons/godot_mcp/handlers/base_handler.gd"



func category() -> String:
	return "editor"


func get_commands() -> Dictionary:
	return {
		"play": {"method": "_cmd_play", "description": "Run the game from the editor."},
		"stop": {"method": "_cmd_stop", "description": "Stop the running game."},
		"is_playing": {"method": "_cmd_is_playing", "description": "Check whether the game runs."},
		"select_node": {"method": "_cmd_select_node", "description": "Select a node in the editor."},
		"get_selected_node":
		{"method": "_cmd_get_selected_node", "description": "Read the selected node."},
		"undo": {"method": "_cmd_undo", "description": "Undo the last editor action."},
		"redo": {"method": "_cmd_redo", "description": "Redo the last undone editor action."},
		"get_activity_log":
		{"method": "_cmd_get_activity_log", "description": "Read the plugin activity log."},
		"get_project_info":
		{"method": "_cmd_get_project_info", "description": "Project, engine and plugin info."},
	}


func _cmd_play(params: Dictionary) -> Dictionary:
	var mode := str(params.get("mode", "main")).strip_edges().to_lower()
	if mode == "current":
		editor_interface.play_current_scene()
	elif mode == "main":
		editor_interface.play_main_scene()
	else:
		return err("mode debe ser 'main' o 'current'")
	return ok({"playing": editor_interface.is_playing_scene(), "mode": mode})


func _cmd_stop(_params: Dictionary) -> Dictionary:
	editor_interface.stop_playing_scene()
	return ok({"playing": editor_interface.is_playing_scene()})


func _cmd_is_playing(_params: Dictionary) -> Dictionary:
	return ok({"playing": editor_interface.is_playing_scene()})


func _cmd_select_node(params: Dictionary) -> Dictionary:
	var node := resolve_node(str(params.get("path", "")))
	if node == null:
		return err("Nodo no encontrado: " + str(params.get("path", "")))
	var selection := editor_interface.get_selection()
	selection.clear()
	selection.add_node(node)
	return ok({"path": path_of(node)})


func _cmd_get_selected_node(_params: Dictionary) -> Dictionary:
	var selection := editor_interface.get_selection()
	var nodes := selection.get_selected_nodes()
	if nodes.is_empty():
		return ok({"selected": null})
	return ok({"selected": Util.describe_node(nodes[0], scene_root())})


func _cmd_undo(_params: Dictionary) -> Dictionary:
	return _history_step(false)


func _cmd_redo(_params: Dictionary) -> Dictionary:
	return _history_step(true)


func _history_step(is_redo: bool) -> Dictionary:
	var root := scene_root()
	if root == null:
		return err("No hay escena abierta")
	var manager := undo_redo()
	if manager == null:
		return err("UndoRedo no disponible")
	var history := manager.get_history_undo_redo(manager.get_object_history_id(root))
	if history == null:
		return err("No hay historial para la escena actual")
	if is_redo:
		if not history.has_redo():
			return ok({"changed": false, "action": ""})
		history.redo()
	else:
		if not history.has_undo():
			return ok({"changed": false, "action": ""})
		history.undo()
	return ok({"changed": true, "action": history.get_current_action_name()})


func _cmd_get_activity_log(params: Dictionary) -> Dictionary:
	if activity_log == null:
		return ok({"entries": [], "last_seq": 0})
	var since_seq := int(params.get("since_seq", 0))
	var limit := clampi(int(params.get("limit", 100)), 1, 1000)
	return ok(activity_log.list_entries(since_seq, limit))


func _cmd_get_project_info(_params: Dictionary) -> Dictionary:
	return ok(Util.project_info())
