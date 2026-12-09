@tool
extends "res://addons/godot_mcp/handlers/base_handler.gd"



func category() -> String:
	return "script"


func get_commands() -> Dictionary:
	return {
		"create": {"method": "_cmd_create", "description": "Create a .gd file."},
		"read": {"method": "_cmd_read", "description": "Read a script file."},
		"write": {"method": "_cmd_write", "description": "Overwrite a script file."},
		"attach": {"method": "_cmd_attach", "description": "Attach a script to a node. Undoable."},
		"detach": {"method": "_cmd_detach", "description": "Remove a node script. Undoable."},
		"get_errors": {"method": "_cmd_get_errors", "description": "Check whether a script parses."},
	}


func _cmd_create(params: Dictionary) -> Dictionary:
	var path := str(params.get("path", "")).strip_edges()
	if not path.begins_with("res://") or not path.ends_with(".gd"):
		return err("El path debe ser res://...gd")
	if FileAccess.file_exists(path) and not bool(params.get("overwrite", false)):
		return err("Ya existe el script %s (usa overwrite=true)" % path)

	var content := str(params.get("content", ""))
	if content.is_empty():
		var base_type := str(params.get("base_type", "Node")).strip_edges()
		content = "extends %s\n" % (base_type if not base_type.is_empty() else "Node")

	var directory := path.get_base_dir()
	if not DirAccess.dir_exists_absolute(directory):
		DirAccess.make_dir_recursive_absolute(directory)
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return err("No se pudo escribir %s (error %d)" % [path, FileAccess.get_open_error()])
	file.store_string(content)
	file.close()
	if resource_filesystem() != null:
		resource_filesystem().scan()
	return ok({"path": path, "bytes": content.length()})


func _cmd_read(params: Dictionary) -> Dictionary:
	var path := str(params.get("path", "")).strip_edges()
	if not path.begins_with("res://"):
		return err("El path debe empezar con res://")
	if not FileAccess.file_exists(path):
		return err("No existe el script: " + path)
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return err("No se pudo leer %s (error %d)" % [path, FileAccess.get_open_error()])
	var content := file.get_as_text()
	file.close()
	return ok({"path": path, "content": content})


func _cmd_write(params: Dictionary) -> Dictionary:
	var path := str(params.get("path", "")).strip_edges()
	if not path.begins_with("res://") or not path.ends_with(".gd"):
		return err("El path debe ser res://...gd")
	if not FileAccess.file_exists(path):
		return err("No existe el script %s; usa script.create" % path)
	var content := str(params.get("content", ""))
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return err("No se pudo escribir %s (error %d)" % [path, FileAccess.get_open_error()])
	file.store_string(content)
	file.close()
	if resource_filesystem() != null:
		resource_filesystem().scan()
	return ok({"path": path, "bytes": content.length()})


func _cmd_attach(params: Dictionary) -> Dictionary:
	var node := resolve_node(str(params.get("node_path", "")))
	if node == null:
		return err("Nodo no encontrado: " + str(params.get("node_path", "")))
	var script_path := str(params.get("script_path", "")).strip_edges()
	if not script_path.begins_with("res://") or not script_path.ends_with(".gd"):
		return err("script_path debe ser res://...gd")
	if not FileAccess.file_exists(script_path):
		return err("No existe el script: " + script_path)

	var script = load(script_path)
	if not (script is GDScript):
		return err("No se pudo cargar como GDScript: " + script_path)

	var previous = node.get_script()
	var manager := undo_redo()
	manager.create_action("MCP: script en " + String(node.name))
	manager.add_do_method(node, "set_script", script)
	manager.add_undo_method(node, "set_script", previous)
	manager.commit_action()
	return ok({"path": path_of(node), "script": script_path})


func _cmd_detach(params: Dictionary) -> Dictionary:
	var node := resolve_node(str(params.get("node_path", "")))
	if node == null:
		return err("Nodo no encontrado: " + str(params.get("node_path", "")))
	var previous = node.get_script()
	if previous == null:
		return ok({"path": path_of(node), "script": ""})
	var manager := undo_redo()
	manager.create_action("MCP: quitar script de " + String(node.name))
	manager.add_do_method(node, "set_script", null)
	manager.add_undo_method(node, "set_script", previous)
	manager.commit_action()
	return ok({"path": path_of(node), "script": ""})


func _cmd_get_errors(params: Dictionary) -> Dictionary:
	var path := str(params.get("path", "")).strip_edges()
	if not FileAccess.file_exists(path):
		return err("No existe el script: " + path)
	var script = ResourceLoader.load(path, "GDScript", ResourceLoader.CACHE_MODE_IGNORE)
	if script == null:
		return ok(
			{
				"valid": false,
				"note": "ResourceLoader no pudo compilar el script; revisa la sintaxis en Godot.",
			}
		)
	var reload_error: int = script.reload()
	return ok(
		{
			"valid": reload_error == OK,
			"reload_error": reload_error,
			"note": "Godot no expone diagnósticos del parser; solo se valida la carga.",
		}
	)
