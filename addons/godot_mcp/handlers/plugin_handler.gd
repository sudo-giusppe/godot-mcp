@tool
extends "res://addons/godot_mcp/handlers/base_handler.gd"



func category() -> String:
	return "godot"


func get_commands() -> Dictionary:
	return {
		"ping": {"method": "_cmd_ping", "description": "Bridge handshake and project info."},
		"list_commands": {"method": "_cmd_list_commands", "description": "List plugin commands."},
	}


func _cmd_ping(_params: Dictionary) -> Dictionary:
	var info := Util.project_info()
	info["pong"] = true
	info["editor"] = true
	return ok(info)


func _cmd_list_commands(_params: Dictionary) -> Dictionary:
	if dispatcher == null:
		return err("Dispatcher no disponible")
	return ok({"commands": dispatcher.all_commands()})
