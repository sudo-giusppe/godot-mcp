@tool
extends "res://addons/godot_mcp/handlers/base_handler.gd"


const FORBIDDEN_PROPERTIES := ["script", "owner", "name"]


func category() -> String:
	return "node"


func get_commands() -> Dictionary:
	return {
		"create": {"method": "_cmd_create", "description": "Create a node. Undoable."},
		"delete": {"method": "_cmd_delete", "description": "Delete a node. Undoable."},
		"get_children": {"method": "_cmd_get_children", "description": "List child nodes."},
		"get_properties": {"method": "_cmd_get_properties", "description": "Read node properties."},
		"set_property": {"method": "_cmd_set_property", "description": "Set one property. Undoable."},
		"move": {"method": "_cmd_move", "description": "Reorder or reparent a node. Undoable."},
		"duplicate": {"method": "_cmd_duplicate", "description": "Duplicate a node. Undoable."},
		"rename": {"method": "_cmd_rename", "description": "Rename a node. Undoable."},
		"get_script": {"method": "_cmd_get_script", "description": "Read the node script path."},
	}


func _cmd_create(params: Dictionary) -> Dictionary:
	var root := scene_root()
	if root == null:
		return err("No hay escena abierta")
	var parent := resolve_node(str(params.get("parent_path", "")))
	if parent == null:
		return err("Padre no encontrado: " + str(params.get("parent_path", "")))

	var type := str(params.get("type", "Node2D")).strip_edges()
	if not ClassDB.class_exists(type):
		return err("Tipo desconocido: " + type)
	if not ClassDB.is_parent_class(type, "Node"):
		return err("%s no es un Node" % type)

	var node: Node = ClassDB.instantiate(type)
	if node == null:
		return err("No se pudo instanciar " + type)
	var requested := str(params.get("name", "")).strip_edges()
	node.name = Util.unique_name(parent, requested if not requested.is_empty() else type)

	var index := int(params.get("index", -1))
	var manager := undo_redo()
	if manager == null:
		return err("UndoRedo no disponible")
	manager.create_action("MCP: crear " + type)
	manager.add_do_method(self, "apply_add_child", parent, node, index, root)
	manager.add_undo_method(self, "apply_remove_child", parent, node)
	manager.commit_action()

	return ok({"path": path_of(node), "type": node.get_class(), "name": String(node.name)})


func apply_add_child(parent: Node, node: Node, index: int, owner_root: Node) -> void:
	if node.get_parent() != null:
		node.get_parent().remove_child(node)
	parent.add_child(node, true)
	if index >= 0 and index < parent.get_child_count():
		parent.move_child(node, index)
	if owner_root != null:
		node.owner = owner_root


func apply_remove_child(parent: Node, node: Node) -> void:
	if node.get_parent() == parent:
		parent.remove_child(node)


func _cmd_delete(params: Dictionary) -> Dictionary:
	var root := scene_root()
	var node := resolve_node(str(params.get("path", "")))
	if node == null:
		return err("Nodo no encontrado: " + str(params.get("path", "")))
	if node == root:
		return err("No se puede borrar el nodo raíz de la escena")
	var parent := node.get_parent()
	if parent == null:
		return err("El nodo no tiene padre")

	var manager := undo_redo()
	manager.create_action("MCP: eliminar " + String(node.name))
	manager.add_do_method(self, "apply_remove_child", parent, node)
	manager.add_undo_method(self, "apply_add_child", parent, node, node.get_index(), root)
	manager.commit_action()
	return ok({"deleted": String(node.name)})


func _cmd_get_children(params: Dictionary) -> Dictionary:
	var node := resolve_node(str(params.get("path", "")))
	if node == null:
		return err("Nodo no encontrado: " + str(params.get("path", "")))
	var max_depth := clampi(int(params.get("max_depth", 1)), 0, 16)
	var children: Array = []
	for child in node.get_children():
		children.append(Util.node_tree(child, 0, max_depth, scene_root()))
	return ok({"path": path_of(node), "children": children})


func _cmd_get_properties(params: Dictionary) -> Dictionary:
	var node := resolve_node(str(params.get("path", "")))
	if node == null:
		return err("Nodo no encontrado: " + str(params.get("path", "")))
	var max_properties := clampi(int(params.get("max_properties", 150)), 1, 1000)
	var info := Util.property_params(node, str(params.get("include", "")), max_properties)
	info["path"] = path_of(node)
	info["type"] = node.get_class()
	return ok(info)


func _cmd_set_property(params: Dictionary) -> Dictionary:
	var node := resolve_node(str(params.get("path", "")))
	if node == null:
		return err("Nodo no encontrado: " + str(params.get("path", "")))
	var property := str(params.get("property", "")).strip_edges()
	if property.is_empty():
		return err("Falta el parámetro property")
	if property in FORBIDDEN_PROPERTIES:
		return err("Usa node.rename o script.attach para '%s'" % property)
	if Util.find_property(node, property).is_empty():
		return err("Propiedad inexistente en %s: %s" % [node.get_class(), property])

	var current = node.get(property)
	var new_value = Util.from_json_value(params.get("value"), current)
	var manager := undo_redo()
	manager.create_action("MCP: %s.%s" % [node.name, property])
	manager.add_do_property(node, property, new_value)
	manager.add_undo_property(node, property, current)
	manager.commit_action()
	return ok(
		{
			"path": path_of(node),
			"property": property,
			"value": Util.to_json_safe(node.get(property)),
		}
	)


func _cmd_move(params: Dictionary) -> Dictionary:
	var node := resolve_node(str(params.get("path", "")))
	if node == null:
		return err("Nodo no encontrado: " + str(params.get("path", "")))
	var root := scene_root()
	if node == root:
		return err("No se puede mover el nodo raíz")
	var parent := node.get_parent()
	var target_path := str(params.get("parent_path", "")).strip_edges()
	var target := resolve_node(target_path) if not target_path.is_empty() else parent
	if target == null:
		return err("Padre destino no encontrado: " + target_path)
	if target == node or node.is_ancestor_of(target):
		return err("No se puede mover un nodo dentro de sí mismo")
	if not target.is_inside_tree():
		return err("El padre destino no está en el árbol")

	var index := int(params.get("index", 0))
	var previous_parent := parent
	var previous_index := node.get_index()
	var manager := undo_redo()
	manager.create_action("MCP: mover " + String(node.name))
	manager.add_do_method(self, "apply_reparent", node, target, index, root)
	manager.add_undo_method(self, "apply_reparent", node, previous_parent, previous_index, root)
	manager.commit_action()
	return ok({"path": path_of(node), "index": node.get_index()})


func apply_reparent(node: Node, target: Node, index: int, owner_root: Node) -> void:
	var parent := node.get_parent()
	if parent != null:
		parent.remove_child(node)
	target.add_child(node, true)
	var limit := maxi(target.get_child_count() - 1, 0)
	target.move_child(node, clampi(index, 0, limit))
	if owner_root != null:
		node.owner = owner_root


func _cmd_duplicate(params: Dictionary) -> Dictionary:
	var node := resolve_node(str(params.get("path", "")))
	if node == null:
		return err("Nodo no encontrado: " + str(params.get("path", "")))
	var root := scene_root()
	if node == root:
		return err("No se puede duplicar el nodo raíz; duplica sus hijos")
	var parent := node.get_parent()

	var copy := node.duplicate()
	if copy == null:
		return err("No se pudo duplicar el nodo")
	var requested := str(params.get("name", "")).strip_edges()
	var base_name := requested if not requested.is_empty() else String(node.name) + "Copy"
	copy.name = Util.unique_name(parent, base_name)

	var manager := undo_redo()
	manager.create_action("MCP: duplicar " + String(node.name))
	manager.add_do_method(self, "apply_add_child", parent, copy, node.get_index() + 1, root)
	manager.add_undo_method(self, "apply_remove_child", parent, copy)
	manager.commit_action()
	return ok({"path": path_of(copy), "source": path_of(node)})


func _cmd_rename(params: Dictionary) -> Dictionary:
	var node := resolve_node(str(params.get("path", "")))
	if node == null:
		return err("Nodo no encontrado: " + str(params.get("path", "")))
	var name := str(params.get("name", "")).strip_edges()
	if name.is_empty():
		return err("Falta el parámetro name")
	if name == String(node.name):
		return ok({"path": path_of(node), "name": name})
	var parent := node.get_parent()
	if parent != null and parent.has_node(NodePath(name)):
		return err("Ya existe un hermano llamado " + name)
	var previous := node.name
	var manager := undo_redo()
	manager.create_action("MCP: renombrar " + String(previous))
	manager.add_do_property(node, "name", name)
	manager.add_undo_property(node, "name", previous)
	manager.commit_action()
	return ok({"path": path_of(node), "name": String(node.name)})


func _cmd_get_script(params: Dictionary) -> Dictionary:
	var node := resolve_node(str(params.get("path", "")))
	if node == null:
		return err("Nodo no encontrado: " + str(params.get("path", "")))
	var attached := node.get_script()
	var path := ""
	if attached is Resource:
		path = attached.resource_path
	return ok({"path": path_of(node), "script": path})
