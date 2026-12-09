extends Node

## Runtime agent: connects the running game to the godot-mcp server.
##
## Enable it by adding this script as an autoload singleton and setting
## `godot_mcp/runtime/enabled` to true in Project Settings. It only listens
## out to 127.0.0.1, so exported games stay offline unless that setting is on.

const Util := preload("res://addons/godot_mcp/handlers/util.gd")

const MAX_LOGS := 500
const RETRY_INTERVAL := 2.0
const MONITORS := {
	"fps": Performance.TIME_FPS,
	"process_time": Performance.TIME_PROCESS,
	"physics_time": Performance.TIME_PHYSICS_PROCESS,
	"static_memory": Performance.MEMORY_STATIC,
	"objects": Performance.OBJECT_COUNT,
	"nodes": Performance.OBJECT_NODE_COUNT,
	"draw_calls": Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME,
	"primitives": Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME,
}

var _ws := WebSocketPeer.new()
var _url := ""
var _enabled := false
var _connected := false
var _retry := 0.0
var _seq := 0
var _logs: Array[Dictionary] = []
var _allowed_methods: PackedStringArray = PackedStringArray()


func _ready() -> void:
	_enabled = bool(ProjectSettings.get_setting("godot_mcp/runtime/enabled", false))
	if not _enabled:
		set_process(false)
		return

	var port := int(ProjectSettings.get_setting("godot_mcp/runtime/port", 20001))
	var env_port := OS.get_environment("GODOT_MCP_RUNTIME_PORT").strip_edges()
	if env_port.is_valid_int():
		port = int(env_port)
	_url = "ws://127.0.0.1:%d" % port
	for entry in ProjectSettings.get_setting("godot_mcp/runtime/allowed_methods", []):
		_allowed_methods.append(str(entry))

	log_message("info", "runtime agent activo (pid %d)" % OS.get_process_id())
	_open_socket()


func _process(delta: float) -> void:
	var state := _ws.get_ready_state()
	if state == WebSocketPeer.STATE_CLOSED:
		if _connected:
			_connected = false
			log_message("warning", "runtime desconectado del servidor MCP")
		_retry += delta
		if _retry >= RETRY_INTERVAL:
			_retry = 0.0
			_open_socket()
		return

	_ws.poll()
	state = _ws.get_ready_state()
	if state == WebSocketPeer.STATE_OPEN:
		if not _connected:
			_connected = true
			_send(
				{
					"event": "hello",
					"kind": "runtime",
					"project_path": ProjectSettings.globalize_path("res://"),
					"godot_version": str(Engine.get_version_info().get("string", "")),
					"pid": OS.get_process_id(),
					"scene": _scene_path(),
				}
			)
			_flush_logs()
		while _ws.get_available_packet_count() > 0:
			_handle_request(_ws.get_packet().get_string_from_utf8())


func _open_socket() -> void:
	_ws = WebSocketPeer.new()
	_ws.connect_to_url(_url)


func _send(payload: Dictionary) -> void:
	if _ws.get_ready_state() != WebSocketPeer.STATE_OPEN:
		return
	var encoded := JSON.stringify(payload)
	if not encoded.is_empty():
		_ws.send_text(encoded)


func _flush_logs() -> void:
	for entry in _logs:
		var payload := entry.duplicate()
		payload["event"] = "log"
		_send(payload)


func log_message(level: String, message: String) -> void:
	_seq += 1
	var entry := {
		"seq": _seq,
		"level": level,
		"message": message,
		"time": Time.get_datetime_string_from_system(),
	}
	_logs.append(entry)
	if _logs.size() > MAX_LOGS:
		_logs.pop_front()
	if _connected:
		var payload := entry.duplicate()
		payload["event"] = "log"
		_send(payload)


func _handle_request(text: String) -> void:
	var parsed = JSON.parse_string(text)
	if not (parsed is Dictionary):
		return
	var request_id := str(parsed.get("id", ""))
	var command := str(parsed.get("command", ""))
	var params = parsed.get("params", {})
	if not (params is Dictionary):
		params = {}
	var result := _dispatch(command, params)
	result["id"] = request_id
	_send(result)


func _dispatch(command: String, params: Dictionary) -> Dictionary:
	match command:
		"runtime.get_tree":
			return _ok(_tree(params))
		"runtime.get_node":
			var node := _node(params)
			if node == null:
				return _error("Nodo no encontrado: " + str(params.get("path", "")))
			return _ok(Util.describe_node(node, _root()))
		"runtime.get_properties":
			var target := _node(params)
			if target == null:
				return _error("Nodo no encontrado: " + str(params.get("path", "")))
			var limit := clampi(int(params.get("max_properties", 150)), 1, 1000)
			var info := Util.property_params(target, str(params.get("include", "")), limit)
			info["path"] = Util.node_path(target, _root())
			info["type"] = target.get_class()
			return _ok(info)
		"runtime.set_property":
			return _set_property(params)
		"runtime.call_method":
			return _call_method(params)
		"runtime.log":
			log_message(str(params.get("level", "info")), str(params.get("message", "")))
			return _ok({"logged": true})
		"runtime.get_performance":
			var values := {}
			for name in MONITORS.keys():
				values[name] = Performance.get_monitor(MONITORS[name])
			return _ok({"monitors": values})
		"runtime.pause":
			get_tree().paused = bool(params.get("paused", true))
			return _ok({"paused": get_tree().paused})
		"runtime.quit":
			get_tree().quit()
			return _ok({"quitting": true})
	return _error("Comando runtime desconocido: " + command)


func _tree(params: Dictionary) -> Dictionary:
	var root := _root()
	var max_depth := clampi(int(params.get("max_depth", 8)), 0, 32)
	return {
		"scene_path": root.scene_file_path if root == get_tree().current_scene else "",
		"root": Util.node_tree(root, 0, max_depth, root),
	}


func _root() -> Node:
	var root := get_tree().current_scene
	return root if root != null else get_tree().root


func _node(params: Dictionary) -> Node:
	return Util.resolve_node(_root(), str(params.get("path", "")))


func _set_property(params: Dictionary) -> Dictionary:
	var node := _node(params)
	if node == null:
		return _error("Nodo no encontrado: " + str(params.get("path", "")))
	var property := str(params.get("property", "")).strip_edges()
	if property.is_empty():
		return _error("Falta el parámetro property")
	if Util.find_property(node, property).is_empty():
		return _error("Propiedad inexistente en %s: %s" % [node.get_class(), property])
	var current = node.get(property)
	node.set(property, Util.from_json_value(params.get("value"), current))
	return _ok(
		{
			"path": Util.node_path(node, _root()),
			"property": property,
			"value": Util.to_json_safe(node.get(property)),
		}
	)


func _call_method(params: Dictionary) -> Dictionary:
	var node := _node(params)
	if node == null:
		return _error("Nodo no encontrado: " + str(params.get("path", "")))
	var method := str(params.get("method", "")).strip_edges()
	if method.is_empty():
		return _error("Falta el parámetro method")
	if not _method_allowed(node, method):
		return _error(
			"Método no permitido: %s.%s (añádelo a godot_mcp/runtime/allowed_methods)"
			% [node.name, method]
		)
	if not node.has_method(method):
		return _error("El nodo %s no tiene el método %s" % [node.name, method])
	var args: Array = params.get("args", [])
	var value = node.callv(method, args)
	return _ok({"result": Util.to_json_safe(value)})


func _method_allowed(node: Node, method: String) -> bool:
	var full := "%s.%s" % [node.name, method]
	for pattern in _allowed_methods:
		if full.match(pattern):
			return true
	return false


func _scene_path() -> String:
	var current := get_tree().current_scene
	return current.scene_file_path if current != null else ""


func _ok(data: Dictionary) -> Dictionary:
	return {"success": true, "data": data}


func _error(message: String) -> Dictionary:
	return {"success": false, "error": message}
