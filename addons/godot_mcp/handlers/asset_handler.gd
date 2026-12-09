@tool
extends "res://addons/godot_mcp/handlers/base_handler.gd"



func category() -> String:
	return "asset"


func get_commands() -> Dictionary:
	return {
		"list": {"method": "_cmd_list", "description": "List files under a res:// directory."},
		"get_metadata": {"method": "_cmd_get_metadata", "description": "Read .import metadata."},
		"import": {"method": "_cmd_import", "description": "Reimport an asset."},
		"exists": {"method": "_cmd_exists", "description": "Check whether a path exists."},
	}


func _cmd_list(params: Dictionary) -> Dictionary:
	var directory := str(params.get("directory", "res://")).strip_edges()
	if not directory.begins_with("res://"):
		return err("directory debe empezar con res://")
	if not DirAccess.dir_exists_absolute(directory):
		return err("No existe el directorio: " + directory)

	var extensions := PackedStringArray()
	for raw in str(params.get("extensions", "")).split(",", false):
		var ext := raw.strip_edges().to_lower().trim_prefix(".")
		if not ext.is_empty():
			extensions.append(ext)

	var files: Array = []
	_list_dir(directory, extensions, bool(params.get("recursive", false)), files)
	files.sort_custom(func(a, b): return str(a.get("path", "")) < str(b.get("path", "")))
	return ok({"directory": directory, "count": files.size(), "files": files})


func _list_dir(
	directory: String, extensions: PackedStringArray, recursive: bool, out: Array
) -> void:
	var dir := DirAccess.open(directory)
	if dir == null:
		return
	for name in dir.get_files():
		var full := directory.path_join(name)
		if not extensions.is_empty() and not extensions.has(full.get_extension().to_lower()):
			continue
		out.append({"path": full, "size": _file_size(full)})
	if recursive:
		for name in dir.get_directories():
			if name.begins_with("."):
				continue
			_list_dir(directory.path_join(name), extensions, recursive, out)


func _file_size(path: String) -> int:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return 0
	var size := file.get_length()
	file.close()
	return size


func _cmd_get_metadata(params: Dictionary) -> Dictionary:
	var path := str(params.get("path", "")).strip_edges()
	if not path.begins_with("res://"):
		return err("El path debe empezar con res://")
	var import_path := path + ".import"
	if not FileAccess.file_exists(import_path):
		return err("No hay metadatos de importación para " + path)
	var cfg := ConfigFile.new()
	var load_error := cfg.load(import_path)
	if load_error != OK:
		return err("No se pudo leer %s (error %d)" % [import_path, load_error])
	var sections := {}
	for section in cfg.get_sections():
		var values := {}
		for key in cfg.get_section_keys(section):
			values[key] = Util.to_json_safe(cfg.get_value(section, key))
		sections[section] = values
	return ok({"path": path, "import_file": import_path, "sections": sections})


func _cmd_import(params: Dictionary) -> Dictionary:
	var path := str(params.get("path", "")).strip_edges()
	if not path.begins_with("res://"):
		return err("El path debe empezar con res://")
	if not FileAccess.file_exists(path):
		return err("No existe el asset: " + path)
	var filesystem := resource_filesystem()
	if filesystem == null:
		return err("EditorFileSystem no disponible")
	filesystem.reimport_files(PackedStringArray([path]))
	filesystem.scan()
	return ok({"path": path, "reimported": true})


func _cmd_exists(params: Dictionary) -> Dictionary:
	var path := str(params.get("path", "")).strip_edges()
	if path.is_empty():
		return err("Falta el parámetro path")
	var kind := "missing"
	if DirAccess.dir_exists_absolute(path):
		kind = "directory"
	elif FileAccess.file_exists(path):
		kind = "file"
	elif ResourceLoader.exists(path):
		kind = "resource"
	return ok({"path": path, "exists": kind != "missing", "kind": kind})
