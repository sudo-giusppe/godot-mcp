@tool
extends RefCounted

const HANDLER_SCRIPTS := [
	preload("res://addons/godot_mcp/handlers/plugin_handler.gd"),
	preload("res://addons/godot_mcp/handlers/scene_handler.gd"),
	preload("res://addons/godot_mcp/handlers/node_handler.gd"),
	preload("res://addons/godot_mcp/handlers/script_handler.gd"),
	preload("res://addons/godot_mcp/handlers/asset_handler.gd"),
	preload("res://addons/godot_mcp/handlers/editor_handler.gd"),
]

var editor_interface: EditorInterface
var activity_log: RefCounted

var _handlers: Dictionary = {}


func _init() -> void:
	for script in HANDLER_SCRIPTS:
		var handler: RefCounted = script.new()
		_handlers[handler.category()] = handler


func dispatch(command: String, params: Dictionary) -> Dictionary:
	var parts := command.split(".", false, 1)
	if parts.size() != 2:
		return _error("Formato de comando inválido: " + command)

	var category := parts[0]
	var action := parts[1]
	if not _handlers.has(category):
		return _error("Categoría desconocida: " + category)

	var handler: RefCounted = _handlers[category]
	handler.editor_interface = editor_interface
	handler.activity_log = activity_log
	handler.dispatcher = self

	var started := Time.get_ticks_msec()
	var result = handler.execute(action, params)
	var elapsed := Time.get_ticks_msec() - started
	if not (result is Dictionary):
		return _error("El handler %s devolvió un tipo inválido" % category)

	if activity_log != null:
		if bool(result.get("success", false)):
			activity_log.info("%s ok (%d ms)" % [command, elapsed])
		else:
			activity_log.warn("%s falló (%d ms): %s" % [command, elapsed, result.get("error", "")])
	return result


func all_commands() -> Dictionary:
	var commands := {}
	for category in _handlers.keys():
		var handler: RefCounted = _handlers[category]
		var table: Dictionary = handler.get_commands()
		for action in table.keys():
			var spec: Dictionary = table[action]
			commands["%s.%s" % [category, action]] = {
				"description": str(spec.get("description", "")),
			}
	return commands


func handlers() -> Dictionary:
	return _handlers


static func _error(message: String) -> Dictionary:
	return {"success": false, "error": message}
