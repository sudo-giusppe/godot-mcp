@tool
extends VBoxContainer

## Godot MCP dock: connection status, port configuration, client config
## snippets and the plugin activity log.

const COLOR_OK := Color("#6ee7a8")
const COLOR_WARN := Color("#ffd166")
const COLOR_ERROR := Color("#ff6b6b")
const POLL_INTERVAL := 0.5

var ws_server
var command_handler
var activity_log
var plugin_version := "0.0.0"

var _status_dot: Label
var _status_label: Label
var _version_label: Label
var _clients_label: Label
var _clients_list: Label
var _commands_label: Label
var _port_spin: SpinBox
var _runtime_spin: SpinBox
var _toggle_button: Button
var _config_selector: OptionButton
var _config_edit: TextEdit
var _log_view: RichTextLabel
var _log_filter: OptionButton
var _toast_label: Label
var _toast_timer: Timer

var _last_log_seq := 0
var _poll_timer := 0.0


func _ready() -> void:
	_build_ui()
	_on_client_selected(0)
	_refresh_status()


func _process(delta: float) -> void:
	_poll_timer += delta
	if _poll_timer < POLL_INTERVAL:
		return
	_poll_timer = 0.0
	_refresh_status()
	_append_logs()


func _build_ui() -> void:
	custom_minimum_size = Vector2(280, 320)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 10)
	margin.add_theme_constant_override("margin_right", 10)
	margin.add_theme_constant_override("margin_top", 10)
	margin.add_theme_constant_override("margin_bottom", 10)
	margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	margin.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(margin)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	margin.add_child(box)

	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 6)
	box.add_child(header)
	_status_dot = Label.new()
	_status_dot.text = "●"
	_status_dot.add_theme_font_size_override("font_size", 18)
	_status_dot.add_theme_color_override("font_color", COLOR_WARN)
	header.add_child(_status_dot)
	var title := Label.new()
	title.text = "Godot MCP"
	title.add_theme_font_size_override("font_size", 16)
	header.add_child(title)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(spacer)
	_version_label = Label.new()
	_version_label.text = "v" + plugin_version
	header.add_child(_version_label)

	_status_label = Label.new()
	_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(_status_label)

	box.add_child(HSeparator.new())

	var ports := GridContainer.new()
	ports.columns = 3
	ports.add_theme_constant_override("h_separation", 6)
	ports.add_theme_constant_override("v_separation", 4)
	box.add_child(ports)

	ports.add_child(_make_label("Puerto editor"))
	_port_spin = SpinBox.new()
	_port_spin.min_value = 1024
	_port_spin.max_value = 65535
	_port_spin.step = 1
	_port_spin.value = int(ProjectSettings.get_setting("godot_mcp/port", 20000))
	_port_spin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ports.add_child(_port_spin)
	var apply := Button.new()
	apply.text = "Aplicar"
	apply.tooltip_text = "Guardar el puerto y reiniciar el listener"
	apply.pressed.connect(_on_apply_port)
	ports.add_child(apply)

	ports.add_child(_make_label("Puerto runtime"))
	_runtime_spin = SpinBox.new()
	_runtime_spin.min_value = 1024
	_runtime_spin.max_value = 65535
	_runtime_spin.step = 1
	_runtime_spin.value = int(ProjectSettings.get_setting("godot_mcp/runtime/port", 20001))
	_runtime_spin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ports.add_child(_runtime_spin)
	var save_runtime := Button.new()
	save_runtime.text = "Guardar"
	save_runtime.tooltip_text = "Se usa la próxima vez que arranque el juego"
	save_runtime.pressed.connect(_on_save_runtime_port)
	ports.add_child(save_runtime)

	var controls := HBoxContainer.new()
	controls.add_theme_constant_override("separation", 6)
	box.add_child(controls)
	_toggle_button = Button.new()
	_toggle_button.text = "Detener"
	_toggle_button.pressed.connect(_on_toggle_listener)
	controls.add_child(_toggle_button)
	var refresh := Button.new()
	refresh.text = "Refrescar"
	refresh.pressed.connect(_on_refresh)
	controls.add_child(refresh)

	_clients_label = Label.new()
	box.add_child(_clients_label)
	_clients_list = Label.new()
	_clients_list.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_clients_list.add_theme_color_override("font_color", Color("#9fb3c8"))
	box.add_child(_clients_list)
	_commands_label = Label.new()
	box.add_child(_commands_label)

	box.add_child(HSeparator.new())

	var config_title := Label.new()
	config_title.text = "Configuración del cliente"
	box.add_child(config_title)
	_config_selector = OptionButton.new()
	for name in ["OpenCode", "Claude Code", "Claude Desktop", "Cursor", "Windsurf", "Codex CLI", "Gemini CLI"]:
		_config_selector.add_item(name)
	_config_selector.item_selected.connect(_on_client_selected)
	box.add_child(_config_selector)
	_config_edit = TextEdit.new()
	_config_edit.editable = false
	_config_edit.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	_config_edit.custom_minimum_size = Vector2(0, 130)
	box.add_child(_config_edit)
	var config_actions := HBoxContainer.new()
	config_actions.add_theme_constant_override("separation", 6)
	box.add_child(config_actions)
	var copy_button := Button.new()
	copy_button.text = "Copiar configuración"
	copy_button.pressed.connect(_on_copy_config)
	config_actions.add_child(copy_button)
	_toast_label = Label.new()
	_toast_label.add_theme_color_override("font_color", COLOR_OK)
	config_actions.add_child(_toast_label)
	_toast_timer = Timer.new()
	_toast_timer.one_shot = true
	_toast_timer.wait_time = 2.0
	_toast_timer.timeout.connect(func() -> void: _toast_label.text = "")
	add_child(_toast_timer)

	box.add_child(HSeparator.new())

	var log_header := HBoxContainer.new()
	log_header.add_theme_constant_override("separation", 6)
	box.add_child(log_header)
	var log_title := Label.new()
	log_title.text = "Actividad"
	log_header.add_child(log_title)
	_log_filter = OptionButton.new()
	for name in ["Todo", "Info", "Warnings", "Errors"]:
		_log_filter.add_item(name)
	_log_filter.item_selected.connect(func(_index: int) -> void: _reload_logs())
	log_header.add_child(_log_filter)
	var log_spacer := Control.new()
	log_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	log_header.add_child(log_spacer)
	var clear := Button.new()
	clear.text = "Limpiar"
	clear.pressed.connect(_on_clear_logs)
	log_header.add_child(clear)

	_log_view = RichTextLabel.new()
	_log_view.bbcode_enabled = true
	_log_view.scroll_following = true
	_log_view.selection_enabled = true
	_log_view.custom_minimum_size = Vector2(0, 170)
	_log_view.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(_log_view)


func _make_label(text: String) -> Label:
	var label := Label.new()
	label.text = text
	return label


# ------------------------------------------------------------------ actions


func _on_apply_port() -> void:
	var port := int(_port_spin.value)
	ProjectSettings.set_setting("godot_mcp/port", port)
	ProjectSettings.save()
	if ws_server != null:
		ws_server.restart(port)
	_toast("Puerto %d aplicado" % port)
	_refresh_status()


func _on_save_runtime_port() -> void:
	var port := int(_runtime_spin.value)
	ProjectSettings.set_setting("godot_mcp/runtime/port", port)
	ProjectSettings.save()
	_toast("Puerto runtime %d guardado" % port)


func _on_toggle_listener() -> void:
	if ws_server == null:
		return
	if bool(ws_server.status().get("listening", false)):
		ws_server.stop_listening()
	else:
		ws_server.start_listening()
	_refresh_status()


func _on_refresh() -> void:
	_reload_logs()
	_refresh_status()
	_toast("Actualizado")


func _on_copy_config() -> void:
	DisplayServer.clipboard_set(_config_edit.text)
	_toast("Copiado")


func _on_clear_logs() -> void:
	if activity_log != null:
		activity_log.clear()
	_last_log_seq = 0
	_log_view.clear()
	_toast("Log limpiado")


func _on_client_selected(_index: int) -> void:
	_refresh_config()


func _toast(message: String) -> void:
	_toast_label.text = message
	if _toast_timer != null:
		_toast_timer.start()


# ------------------------------------------------------------------- status


func _refresh_status() -> void:
	if ws_server == null:
		return
	var status: Dictionary = ws_server.status()
	var listening := bool(status.get("listening", false))
	var port := int(status.get("port", 0))
	var error_text := str(status.get("error", ""))

	_status_dot.add_theme_color_override("font_color", COLOR_OK if listening else COLOR_ERROR)
	if listening:
		_status_label.text = "Escuchando en ws://127.0.0.1:%d" % port
		_status_label.add_theme_color_override("font_color", COLOR_OK)
	else:
		_status_label.text = "Detenido"
		if not error_text.is_empty():
			_status_label.text += " · " + error_text
		_status_label.add_theme_color_override("font_color", COLOR_ERROR)

	var peers := int(status.get("peers", 0))
	_clients_label.text = "Clientes MCP: %d" % peers
	var clients: Array = status.get("clients", [])
	if clients.is_empty():
		_clients_list.text = "Sin clientes conectados"
	else:
		var lines: Array[String] = []
		for client in clients:
			lines.append("• %s %s (pid %s)" % [client.get("name", "?"), client.get("version", ""), client.get("pid", "?")])
		_clients_list.text = "\n".join(lines)

	if command_handler != null:
		_commands_label.text = "Comandos del plugin: %d · Runtime 127.0.0.1:%d" % [
			command_handler.all_commands().size(),
			int(_runtime_spin.value),
		]
	_toggle_button.text = "Detener" if listening else "Iniciar"
	_version_label.text = "v" + plugin_version


func _refresh_config() -> void:
	var client := _config_selector.get_item_text(_config_selector.selected)
	var port := int(_port_spin.value)
	_config_edit.text = _build_config(client, port)


func _build_config(client: String, port: int) -> String:
	match client:
		"OpenCode":
			return JSON.stringify(
				{
					"$schema": "https://opencode.ai/config.json",
					"mcp":
					{
						"servers":
						{
							"godot":
							{
								"type": "local",
								"command": ["godot-mcp", "--port", str(port)],
								"timeout": {"execution": 120000},
							}
						}
					},
				},
				"  "
			)
		"Claude Code":
			return "claude mcp add godot -- godot-mcp --port %d" % port
		"Claude Desktop", "Cursor", "Windsurf", "Gemini CLI":
			return JSON.stringify(
				{"mcpServers": {"godot": {"command": "godot-mcp", "args": ["--port", str(port)]}}},
				"  "
			)
		"Codex CLI":
			return "[mcp_servers.godot]\ncommand = \"godot-mcp\"\nargs = [\"--port\", \"%d\"]\n" % port
	return ""


# --------------------------------------------------------------------- logs


func _append_logs() -> void:
	if activity_log == null:
		return
	var data: Dictionary = activity_log.list_entries(_last_log_seq, 200)
	var entries: Array = data.get("entries", [])
	if entries.is_empty():
		return
	for entry in entries:
		_append_entry(entry)
	_last_log_seq = int(data.get("last_seq", _last_log_seq))


func _append_entry(entry: Dictionary) -> void:
	var level := str(entry.get("level", "info"))
	if not _level_visible(level):
		return
	var color := "#8bd5ff"
	if level == "warning":
		color = "#ffd166"
	elif level == "error":
		color = "#ff6b6b"
	var stamp := str(entry.get("time", ""))
	if stamp.length() >= 19:
		stamp = stamp.substr(11, 8)
	_log_view.append_text("[color=#7f8c9a]%s[/color] [color=%s]%s[/color]\n" % [stamp, color, str(entry.get("message", ""))])


func _level_visible(level: String) -> bool:
	match _log_filter.selected:
		1:
			return level == "info"
		2:
			return level == "warning"
		3:
			return level == "error"
	return true


func _reload_logs() -> void:
	if activity_log == null:
		return
	_log_view.clear()
	_last_log_seq = 0
	var data: Dictionary = activity_log.list_entries(0, 500)
	for entry in data.get("entries", []):
		_append_entry(entry)
	_last_log_seq = int(data.get("last_seq", 0))
