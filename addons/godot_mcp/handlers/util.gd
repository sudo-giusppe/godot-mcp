@tool
extends RefCounted

## Helpers shared by the editor handlers and the runtime agent.


static func to_json_safe(value: Variant, depth: int = 0) -> Variant:
	if depth > 8:
		return "<max depth>"
	match typeof(value):
		TYPE_NIL, TYPE_BOOL, TYPE_INT, TYPE_FLOAT, TYPE_STRING:
			return value
		TYPE_STRING_NAME:
			return String(value)
		TYPE_VECTOR2:
			return [value.x, value.y]
		TYPE_VECTOR2I:
			return [value.x, value.y]
		TYPE_VECTOR3:
			return [value.x, value.y, value.z]
		TYPE_VECTOR3I:
			return [value.x, value.y, value.z]
		TYPE_VECTOR4:
			return [value.x, value.y, value.z, value.w]
		TYPE_VECTOR4I:
			return [value.x, value.y, value.z, value.w]
		TYPE_RECT2:
			return [value.position.x, value.position.y, value.size.x, value.size.y]
		TYPE_RECT2I:
			return [value.position.x, value.position.y, value.size.x, value.size.y]
		TYPE_COLOR:
			return value.to_html()
		TYPE_NODE_PATH:
			return String(value)
		TYPE_TRANSFORM2D:
			return [
				value.x.x, value.x.y, value.y.x, value.y.y, value.origin.x, value.origin.y
			]
		TYPE_TRANSFORM3D:
			return [
				value.basis.x.x,
				value.basis.x.y,
				value.basis.x.z,
				value.basis.y.x,
				value.basis.y.y,
				value.basis.y.z,
				value.basis.z.x,
				value.basis.z.y,
				value.basis.z.z,
				value.origin.x,
				value.origin.y,
				value.origin.z,
			]
		TYPE_PLANE:
			return [value.normal.x, value.normal.y, value.normal.z, value.d]
		TYPE_QUATERNION:
			return [value.x, value.y, value.z, value.w]
		TYPE_AABB:
			return [
				value.position.x,
				value.position.y,
				value.position.z,
				value.size.x,
				value.size.y,
				value.size.z,
			]
		TYPE_DICTIONARY:
			var dict_out := {}
			for key in value.keys():
				dict_out[str(key)] = to_json_safe(value[key], depth + 1)
			return dict_out
		TYPE_ARRAY:
			var array_out: Array = []
			for item in value:
				array_out.append(to_json_safe(item, depth + 1))
			return array_out
		TYPE_PACKED_BYTE_ARRAY:
			return Marshalls.raw_to_base64(value)
		TYPE_PACKED_INT32_ARRAY, TYPE_PACKED_INT64_ARRAY, TYPE_PACKED_FLOAT32_ARRAY, TYPE_PACKED_FLOAT64_ARRAY, TYPE_PACKED_STRING_ARRAY:
			var packed_out: Array = []
			for item in value:
				packed_out.append(item)
			return packed_out
		TYPE_PACKED_VECTOR2_ARRAY:
			var v2_out: Array = []
			for item in value:
				v2_out.append([item.x, item.y])
			return v2_out
		TYPE_PACKED_VECTOR3_ARRAY:
			var v3_out: Array = []
			for item in value:
				v3_out.append([item.x, item.y, item.z])
			return v3_out
		TYPE_PACKED_COLOR_ARRAY:
			var colors_out: Array = []
			for item in value:
				colors_out.append(item.to_html())
			return colors_out
		TYPE_OBJECT:
			if value == null:
				return null
			if value is Resource:
				var path: String = str(value.resource_path)
				return path if not path.is_empty() else "<%s>" % value.get_class()
			if value is Node:
				return str(value.get_path())
			return "<%s>" % value.get_class()
		_:
			return str(value)


static func from_json_value(value: Variant, current: Variant) -> Variant:
	match typeof(current):
		TYPE_VECTOR2:
			if value is Array and value.size() >= 2:
				return Vector2(float(value[0]), float(value[1]))
		TYPE_VECTOR2I:
			if value is Array and value.size() >= 2:
				return Vector2i(int(value[0]), int(value[1]))
		TYPE_VECTOR3:
			if value is Array and value.size() >= 3:
				return Vector3(float(value[0]), float(value[1]), float(value[2]))
		TYPE_VECTOR3I:
			if value is Array and value.size() >= 3:
				return Vector3i(int(value[0]), int(value[1]), int(value[2]))
		TYPE_VECTOR4:
			if value is Array and value.size() >= 4:
				return Vector4(float(value[0]), float(value[1]), float(value[2]), float(value[3]))
		TYPE_VECTOR4I:
			if value is Array and value.size() >= 4:
				return Vector4i(int(value[0]), int(value[1]), int(value[2]), int(value[3]))
		TYPE_COLOR:
			if value is String:
				return Color.from_string(value, Color.WHITE)
			if value is Array and value.size() >= 3:
				var alpha := 1.0 if value.size() < 4 else float(value[3])
				return Color(float(value[0]), float(value[1]), float(value[2]), alpha)
		TYPE_NODE_PATH:
			return NodePath(str(value))
		TYPE_STRING_NAME:
			return StringName(str(value))
		TYPE_TRANSFORM2D:
			if value is Array and value.size() >= 6:
				return Transform2D(
					Vector2(float(value[0]), float(value[1])),
					Vector2(float(value[2]), float(value[3])),
					Vector2(float(value[4]), float(value[5]))
				)
		TYPE_TRANSFORM3D:
			if value is Array and value.size() >= 12:
				var basis := Basis(
					Vector3(float(value[0]), float(value[1]), float(value[2])),
					Vector3(float(value[3]), float(value[4]), float(value[5])),
					Vector3(float(value[6]), float(value[7]), float(value[8]))
				)
				return Transform3D(
					basis, Vector3(float(value[9]), float(value[10]), float(value[11]))
				)
		TYPE_INT:
			if value is bool:
				return 1 if value else 0
			if value is float:
				return int(value)
			if value is String and value.is_valid_int():
				return int(value)
		TYPE_FLOAT:
			if value is int or value is float:
				return float(value)
			if value is String and value.is_valid_float():
				return float(value)
		TYPE_BOOL:
			return bool(value)
		TYPE_OBJECT:
			if value is String and (value.begins_with("res://") or value.begins_with("user://")):
				return load(value)
		TYPE_DICTIONARY:
			if value is Dictionary:
				return value
		TYPE_ARRAY:
			if value is Array:
				return value
	return value


static func resolve_node(root: Node, path: String) -> Node:
	if root == null:
		return null
	var cleaned := path.strip_edges()
	if cleaned.is_empty() or cleaned == ".":
		return root
	var root_name := String(root.name)
	if cleaned == root_name:
		return root
	if cleaned.begins_with("/root/"):
		cleaned = cleaned.substr("/root/".length())
		if cleaned == root_name:
			return root
		if cleaned.begins_with(root_name + "/"):
			cleaned = cleaned.substr(root_name.length() + 1)
	return root.get_node_or_null(NodePath(cleaned))


static func describe_node(node: Node, root: Node = null) -> Dictionary:
	var script_path := ""
	var attached = node.get_script()
	if attached is Resource:
		script_path = attached.resource_path
	return {
		"name": String(node.name),
		"type": node.get_class(),
		"path": node_path(node, root),
		"script": script_path,
	}


static func node_path(node: Node, root: Node = null) -> String:
	if root == null:
		return String(node.get_path())
	var relative := String(root.get_path_to(node))
	var base := "/root/%s" % String(root.name)
	return base if relative.is_empty() else base + "/" + relative


static func unique_name(parent: Node, base_name: String) -> String:
	var candidate := base_name if not base_name.is_empty() else "Node"
	var counter := 1
	while parent.has_node(NodePath(candidate)):
		candidate = "%s%d" % [base_name, counter]
		counter += 1
	return candidate


static func matches_any(name: String, patterns: Array) -> bool:
	if patterns.is_empty():
		return true
	for pattern in patterns:
		if name == pattern or name.match(String(pattern)):
			return true
	return false


static func find_property(node: Node, name: String) -> Dictionary:
	for prop in node.get_property_list():
		if str(prop.get("name", "")) == name:
			return prop
	return {}


static func property_params(node: Node, include: String, max_properties: int) -> Dictionary:
	var patterns: Array = []
	for raw in include.split(",", false):
		var pattern := raw.strip_edges()
		if not pattern.is_empty():
			patterns.append(pattern)

	var props := {}
	var count := 0
	var truncated := false
	for prop in node.get_property_list():
		var usage := int(prop.get("usage", 0))
		if usage & PROPERTY_USAGE_INTERNAL:
			continue
		if not (usage & PROPERTY_USAGE_EDITOR) and not (usage & PROPERTY_USAGE_STORAGE):
			continue
		var prop_name := str(prop.get("name", ""))
		if prop_name.is_empty() or prop_name.begins_with("_") or prop_name.contains(":"):
			continue
		if not matches_any(prop_name, patterns):
			continue
		if count >= max_properties:
			truncated = true
			break
		props[prop_name] = to_json_safe(node.get(prop_name))
		count += 1
	return {"properties": props, "count": count, "truncated": truncated}


static func node_tree(node: Node, depth: int, max_depth: int, root: Node = null) -> Dictionary:
	var info := describe_node(node, root)
	if depth < max_depth:
		var children: Array = []
		for child in node.get_children():
			children.append(node_tree(child, depth + 1, max_depth, root))
		info["children"] = children
	return info


static func project_info() -> Dictionary:
	var cfg := ConfigFile.new()
	var plugin_version := "0.0.0"
	if cfg.load("res://addons/godot_mcp/plugin.cfg") == OK:
		plugin_version = str(cfg.get_value("plugin", "version", "0.0.0"))
	return {
		"project_name": str(ProjectSettings.get_setting("application/config/name", "")),
		"project_path": ProjectSettings.globalize_path("res://"),
		"main_scene": str(ProjectSettings.get_setting("application/run/main_scene", "")),
		"godot_version": str(Engine.get_version_info().get("string", "")),
		"plugin_version": plugin_version,
	}

