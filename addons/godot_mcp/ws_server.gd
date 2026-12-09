@tool
extends Node

signal command_received(request_id: String, command: String, params: Dictionary, peer_id: int)

const DEFAULT_PORT := 20000
const BIND_HOST := "127.0.0.1"
const MAX_FRAME := 32 * 1024 * 1024
const RETRY_INTERVAL := 5.0
const LOG_PREFIX := "[GodotMCP] "

var activity_log: RefCounted
var plugin_version := "0.0.0"
var port := DEFAULT_PORT

var _tcp := TCPServer.new()
var _peers: Dictionary = {}
var _greeted: Dictionary = {}
var _clients: Dictionary = {}
var _next_peer_id := 1
var _retry_timer := 0.0
var _listening := false
var _last_error := ""
var _reported_error := false


func _ready() -> void:
	port = _resolve_port()
	_try_bind()


func _process(delta: float) -> void:
	if not _listening:
		_retry_timer += delta
		if _retry_timer >= RETRY_INTERVAL:
			_retry_timer = 0.0
			_try_bind()
		return

	while _tcp.is_connection_available():
		var tcp := _tcp.take_connection()
		if tcp == null:
			continue
		var ws := WebSocketPeer.new()
		ws.inbound_buffer_size = MAX_FRAME
		ws.outbound_buffer_size = MAX_FRAME
		if ws.accept_stream(tcp) != OK:
			continue
		var peer_id := _next_peer_id
		_next_peer_id += 1
		_peers[peer_id] = ws

	for peer_id in _peers.keys():
		var ws: WebSocketPeer = _peers[peer_id]
		ws.poll()
		var state := ws.get_ready_state()
		if state == WebSocketPeer.STATE_OPEN:
			if not _greeted.has(peer_id):
				_greeted[peer_id] = true
				send_payload(peer_id, _hello_payload())
				if activity_log != null:
					activity_log.info("Cliente MCP conectado (peer %d)" % peer_id)
			while ws.get_available_packet_count() > 0:
				_handle_message(peer_id, ws.get_packet().get_string_from_utf8())
		elif state == WebSocketPeer.STATE_CLOSED:
			_drop_peer(peer_id)


func send_response(peer_id: int, request_id: String, result: Dictionary) -> void:
	var payload := {"id": request_id}
	if result.has("success"):
		payload["success"] = bool(result.get("success"))
	else:
		payload["success"] = false
	if result.has("data"):
		payload["data"] = result.get("data")
	if result.has("error"):
		payload["error"] = str(result.get("error"))
	send_payload(peer_id, payload)


func send_payload(peer_id: int, payload: Dictionary) -> void:
	var ws: WebSocketPeer = _peers.get(peer_id)
	if ws == null or ws.get_ready_state() != WebSocketPeer.STATE_OPEN:
		return
	var encoded := JSON.stringify(payload)
	if encoded.is_empty():
		return
	ws.send_text(encoded)


# --------------------------------------------------------------------- status


func status() -> Dictionary:
	return {
		"listening": _listening,
		"port": port,
		"error": _last_error,
		"peers": _peers.size(),
		"clients": _client_list(),
		"plugin_version": plugin_version,
	}


func peer_count() -> int:
	return _peers.size()


func _client_list() -> Array:
	var out: Array = []
	for peer_id in _clients.keys():
		if not _peers.has(peer_id):
			continue
		var info: Dictionary = _clients[peer_id]
		out.append(
			{
				"peer": peer_id,
				"name": str(info.get("name", "cliente")),
				"version": str(info.get("version", "")),
				"pid": info.get("pid", null),
			}
		)
	return out


# -------------------------------------------------------------------- control


func start_listening() -> void:
	if _listening:
		return
	_try_bind()


func stop_listening() -> void:
	if not _listening and _peers.is_empty():
		return
	_listening = false
	for peer_id in _peers.keys():
		var ws: WebSocketPeer = _peers[peer_id]
		ws.close()
	_peers.clear()
	_greeted.clear()
	_clients.clear()
	_tcp.stop()
	_tcp = TCPServer.new()
	_last_error = ""
	_reported_error = false
	if activity_log != null:
		activity_log.info("Listener detenido manualmente")
	print(LOG_PREFIX + "listener detenido")


func restart(new_port: int = 0) -> void:
	if new_port > 0 and new_port != port:
		port = new_port
	stop_listening()
	_try_bind()


# ------------------------------------------------------------------- messages


func _handle_message(peer_id: int, text: String) -> void:
	var parsed = JSON.parse_string(text)
	if not (parsed is Dictionary):
		send_payload(peer_id, {"id": "", "success": false, "error": "JSON inválido"})
		return
	if parsed.has("event"):
		_handle_event(peer_id, parsed)
		return
	var request_id := str(parsed.get("id", ""))
	var command := str(parsed.get("command", ""))
	var params = parsed.get("params", {})
	if request_id.is_empty() or command.is_empty():
		send_payload(peer_id, {"id": request_id, "success": false, "error": "Falta id o command"})
		return
	if not (params is Dictionary):
		params = {}
	command_received.emit(request_id, command, params, peer_id)


func _handle_event(peer_id: int, message: Dictionary) -> void:
	var event := str(message.get("event", ""))
	if event != "client":
		return
	_clients[peer_id] = {
		"name": str(message.get("name", "cliente")),
		"version": str(message.get("version", "")),
		"pid": message.get("pid", null),
	}
	if activity_log != null:
		activity_log.info(
			"Cliente %s %s conectado (peer %d)"
			% [_clients[peer_id]["name"], _clients[peer_id]["version"], peer_id]
		)


func _drop_peer(peer_id: int) -> void:
	var had_client := _clients.has(peer_id)
	_peers.erase(peer_id)
	_greeted.erase(peer_id)
	_clients.erase(peer_id)
	if activity_log != null:
		activity_log.info("Cliente MCP desconectado (peer %d)" % peer_id)
	if had_client:
		print(LOG_PREFIX + "cliente MCP desconectado (peer %d)" % peer_id)


func _hello_payload() -> Dictionary:
	return {
		"event": "hello",
		"kind": "editor",
		"project_name": str(ProjectSettings.get_setting("application/config/name", "")),
		"project_path": ProjectSettings.globalize_path("res://"),
		"godot_version": Engine.get_version_info().get("string", ""),
		"plugin_version": plugin_version,
		"port": port,
		"pid": OS.get_process_id(),
	}


# --------------------------------------------------------------------- listen


func _resolve_port() -> int:
	var override := OS.get_environment("GODOT_MCP_PORT").strip_edges()
	if override.is_valid_int():
		return int(override)
	if ProjectSettings.has_setting("godot_mcp/port"):
		var configured := int(ProjectSettings.get_setting("godot_mcp/port", DEFAULT_PORT))
		if configured > 0:
			return configured
	return DEFAULT_PORT


func _try_bind() -> void:
	var err := _tcp.listen(port, BIND_HOST)
	_listening = err == OK
	if _listening:
		_last_error = ""
		_reported_error = false
	else:
		_last_error = "puerto %d no disponible (error %d)" % [port, err]
	if activity_log != null:
		if _listening:
			activity_log.info("WebSocket escuchando en ws://%s:%d" % [BIND_HOST, port])
		else:
			activity_log.error(
				"No se pudo abrir el puerto %d (error %d). Reintento en %ss"
				% [port, err, RETRY_INTERVAL]
			)
	if _listening:
		print(LOG_PREFIX + "escuchando en ws://%s:%d" % [BIND_HOST, port])
	elif not _reported_error:
		_reported_error = true
		push_error(
			LOG_PREFIX
			+ "no se pudo abrir el puerto %d (error %d). Reintentando cada %ss."
			% [port, err, RETRY_INTERVAL]
		)


func _exit_tree() -> void:
	for peer_id in _peers.keys():
		var ws: WebSocketPeer = _peers[peer_id]
		ws.close()
	_peers.clear()
	_greeted.clear()
	_clients.clear()
	_tcp.stop()
	_listening = false
