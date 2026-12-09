@tool
extends RefCounted

const Util := preload("res://addons/godot_mcp/handlers/util.gd")

var editor_interface: EditorInterface
var activity_log: RefCounted
var dispatcher: RefCounted


func category() -> String:
	return ""


func get_commands() -> Dictionary:
	return {}


func execute(action: String, params: Dictionary) -> Dictionary:
	var table := get_commands()
	if not table.has(action):
		return err("Acción desconocida: %s.%s" % [category(), action])
	var spec: Dictionary = table[action]
	var method := str(spec.get("method", ""))
	if method.is_empty() or not has_method(method):
		return err("Handler mal configurado para %s.%s" % [category(), action])
	return call(method, params)


func ok(data: Dictionary = {}) -> Dictionary:
	return {"success": true, "data": data}


func err(message: String) -> Dictionary:
	return {"success": false, "error": message}


func scene_root() -> Node:
	if editor_interface == null:
		return null
	return editor_interface.get_edited_scene_root()


func path_of(node: Node) -> String:
	return Util.node_path(node, scene_root())


func resolve_node(path: String) -> Node:
	return Util.resolve_node(scene_root(), path)


func undo_redo() -> EditorUndoRedoManager:
	if editor_interface == null:
		return null
	return editor_interface.get_editor_undo_redo()


func resource_filesystem() -> EditorFileSystem:
	if editor_interface == null:
		return null
	return editor_interface.get_resource_filesystem()
