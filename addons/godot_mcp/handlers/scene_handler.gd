@tool
extends "res://addons/godot_mcp/handlers/base_handler.gd"



func category() -> String:
	return "scene"


func get_commands() -> Dictionary:
	return {
		"get_tree":
		{"method": "_cmd_get_tree", "description": "Read the edited scene tree."},
		"get_open_scenes":
		{"method": "_cmd_get_open_scenes", "description": "List scenes open in the editor."},
		"open":
		{"method": "_cmd_open", "description": "Open a scene by res:// path."},
		"save":
		{"method": "_cmd_save", "description": "Save the current scene."},
		"save_as":
		{"method": "_cmd_save_as", "description": "Save the current scene to a new path."},
		"create":
		{"method": "_cmd_create", "description": "Create a new .tscn with one root node."},
		"reload":
		{"method": "_cmd_reload", "description": "Reload a scene from disk."},
	}


func _cmd_get_tree(params: Dictionary) -> Dictionary:
	var root := scene_root()
	if root == null:
		return err("No hay escena abierta en el editor")
	var max_depth := clampi(int(params.get("max_depth", 8)), 0, 32)
	return ok({"scene_path": root.scene_file_path, "root": Util.node_tree(root, 0, max_depth, root)})


func _cmd_get_open_scenes(_params: Dictionary) -> Dictionary:
	var scenes: Array = []
	for path in editor_interface.get_open_scenes():
		scenes.append(str(path))
	var current := scene_root()
	return ok({"scenes": scenes, "current": current.scene_file_path if current != null else ""})


func _cmd_open(params: Dictionary) -> Dictionary:
	var path := str(params.get("path", "")).strip_edges()
	if path.is_empty():
		return err("Falta el parámetro path")
	if not path.begins_with("res://"):
		return err("El path debe empezar con res://")
	if not ResourceLoader.exists(path):
		return err("No existe la escena: " + path)
	editor_interface.open_scene_from_path(path)
	var root := scene_root()
	if root == null:
		return err("Godot no pudo abrir la escena (revisa el Output: recursos rotos o script inválido)")
	return ok({"scene_path": path, "opened": root.scene_file_path == path})


func _cmd_save(_params: Dictionary) -> Dictionary:
	var root := scene_root()
	if root == null:
		return err("No hay escena abierta")
	if root.scene_file_path.is_empty():
		return err("La escena no tiene path en disco; usa scene.save_as")
	var code := editor_interface.save_scene()
	if code != OK:
		return err("No se pudo guardar la escena (error %d)" % code)
	return ok({"scene_path": root.scene_file_path})


func _cmd_save_as(params: Dictionary) -> Dictionary:
	var path := str(params.get("path", "")).strip_edges()
	if not path.begins_with("res://") or not path.ends_with(".tscn"):
		return err("El path debe ser res://...tscn")
	var root := scene_root()
	if root == null:
		return err("No hay escena abierta")
	editor_interface.save_scene_as(path)
	return ok({"scene_path": path})


func _cmd_create(params: Dictionary) -> Dictionary:
	var path := str(params.get("path", "")).strip_edges()
	var root_type := str(params.get("root_type", "Node2D")).strip_edges()
	if root_type.is_empty():
		root_type = "Node2D"
	if not path.begins_with("res://") or not path.ends_with(".tscn"):
		return err("El path debe ser res://...tscn")
	if FileAccess.file_exists(path):
		return err("Ya existe un archivo en " + path)
	if not ClassDB.class_exists(root_type):
		return err("Tipo desconocido: " + root_type)
	if not ClassDB.is_parent_class(root_type, "Node"):
		return err("%s no es un Node" % root_type)

	var root: Node = ClassDB.instantiate(root_type)
	if root == null:
		return err("No se pudo instanciar " + root_type)
	root.name = path.get_file().get_basename()
	if root.name.is_empty():
		root.name = "Main"

	var packed := PackedScene.new()
	var pack_error := packed.pack(root)
	if pack_error != OK:
		root.free()
		return err("No se pudo empaquetar la escena (error %d)" % pack_error)

	var directory := path.get_base_dir()
	if not DirAccess.dir_exists_absolute(directory):
		DirAccess.make_dir_recursive_absolute(directory)
	var save_error := ResourceSaver.save(packed, path)
	root.free()
	if save_error != OK:
		return err("No se pudo escribir la escena (error %d)" % save_error)

	if resource_filesystem() != null:
		resource_filesystem().scan()
	var should_open := bool(params.get("open", true))
	if should_open:
		editor_interface.open_scene_from_path(path)
	return ok({"path": path, "root_type": root_type, "opened": should_open})


func _cmd_reload(params: Dictionary) -> Dictionary:
	var root := scene_root()
	var path := str(params.get("path", "")).strip_edges()
	if path.is_empty() and root != null:
		path = root.scene_file_path
	if path.is_empty():
		return err("Falta path y la escena actual no tiene archivo")
	editor_interface.reload_scene_from_path(path)
	return ok({"scene_path": path})
