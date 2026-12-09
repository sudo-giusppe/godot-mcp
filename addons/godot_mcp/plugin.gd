@tool
extends EditorPlugin

const WsServerScript := preload("res://addons/godot_mcp/ws_server.gd")
const CommandHandlerScript := preload("res://addons/godot_mcp/command_handler.gd")
const LogRingScript := preload("res://addons/godot_mcp/log_ring.gd")
const DockScript := preload("res://addons/godot_mcp/ui/mcp_dock.gd")
const PLUGIN_CFG := "res://addons/godot_mcp/plugin.cfg"

var _ws_server: Node
var _handler: RefCounted
var _activity_log: RefCounted
var _dock


func _enter_tree() -> void:
	_activity_log = LogRingScript.new()
	_handler = CommandHandlerScript.new()
	_handler.editor_interface = get_editor_interface()
	_handler.activity_log = _activity_log

	_ws_server = WsServerScript.new()
	_ws_server.name = "GodotMCPWebSocket"
	_ws_server.activity_log = _activity_log
	_ws_server.plugin_version = _plugin_version()
	add_child(_ws_server)
	_ws_server.command_received.connect(_on_command_received)

	_dock = DockScript.new()
	_dock.name = "Godot MCP"
	_dock.ws_server = _ws_server
	_dock.command_handler = _handler
	_dock.activity_log = _activity_log
	_dock.plugin_version = _ws_server.plugin_version
	add_control_to_dock(DOCK_SLOT_RIGHT_BL, _dock)

	_activity_log.info("Godot MCP %s iniciado" % _ws_server.plugin_version)


func _exit_tree() -> void:
	if _dock != null:
		remove_control_from_docks(_dock)
		_dock.queue_free()
		_dock = null
	if _ws_server != null:
		_ws_server.queue_free()
		_ws_server = null
	print("[GodotMCP] plugin detenido")


func _on_command_received(request_id: String, command: String, params: Dictionary, peer_id: int) -> void:
	var result: Dictionary = _handler.dispatch(command, params)
	_ws_server.send_response(peer_id, request_id, result)


func _plugin_version() -> String:
	var cfg := ConfigFile.new()
	if cfg.load(PLUGIN_CFG) == OK:
		return str(cfg.get_value("plugin", "version", "0.0.0"))
	return "0.0.0"
