# MCP tool reference

Every tool returns a JSON object. Successful calls start with `"ok": true`;
failures return `{"ok": false, "error": "<message>"}` without raising, so the
agent can read the reason. Node paths accept `"/root/Main/Player"`, `"Player"`,
or `""` (scene root).

Internal command ids are shown in parentheses for `godot_run_command`.

## scene.*

| Tool | Parameters | Notes |
|---|---|---|
| `scene_get_tree` | `max_depth=8` | Nested tree with name, type, path, script, children. |
| `scene_get_open_scenes` | - | Scenes open in the editor plus the current one. |
| `scene_open` | `path` | `res://...tscn`; fails if Godot cannot load it. |
| `scene_save` | - | Saves the current scene. |
| `scene_save_as` | `path` | Requires `res://...tscn`. |
| `scene_create` | `path`, `root_type="Node2D"`, `open_after_save=true` | Writes a new `.tscn`. |
| `scene_reload` | `path=""` | Empty means the current scene. Discards editor changes. |

Commands: `scene.get_tree`, `scene.get_open_scenes`, `scene.open`, `scene.save`,
`scene.save_as`, `scene.create`, `scene.reload`.

## node.*

| Tool | Parameters | Notes |
|---|---|---|
| `node_create` | `parent_path=""`, `type="Node2D"`, `name=""`, `index=-1` | Sets `owner`, so the node is saved with the scene. Undoable. |
| `node_delete` | `path` | Never the scene root. Undoable. |
| `node_get_children` | `path=""`, `max_depth=1` | Descriptions only, no properties. |
| `node_get_properties` | `path`, `include=""`, `max_properties=150` | Editor/stored properties only; JSON-safe values. `include` accepts `"position,modulate*"`. |
| `node_set_property` | `path`, `property`, `value` | Converts JSON to the current property type. Undoable. |
| `node_move` | `path`, `index`, `parent_path=""` | Reorder or reparent. Undoable. |
| `node_duplicate` | `path`, `name=""` | Undoable. |
| `node_rename` | `path`, `name` | Undoable. |
| `node_get_script` | `path` | `""` when no script. |

Commands: `node.create`, `node.delete`, `node.get_children`,
`node.get_properties`, `node.set_property`, `node.move`, `node.duplicate`,
`node.rename`, `node.get_script`.

`script`, `owner` and `name` cannot be set through `node_set_property`; use
`script_attach`, `node_create` and `node_rename`.

## script.*

| Tool | Parameters | Notes |
|---|---|---|
| `script_create` | `path`, `content=""`, `base_type="Node"`, `overwrite=false` | Creates missing directories and rescans. |
| `script_read` | `path` | Raw file text. |
| `script_write` | `path` | Overwrite only; the file must exist. |
| `script_attach` | `node_path`, `script_path` | Undoable. |
| `script_detach` | `node_path` | Undoable. |
| `script_get_errors` | `path` | Load with a cold cache; reports `valid` only. |

Commands: `script.create`, `script.read`, `script.write`, `script.attach`,
`script.detach`, `script.get_errors`.

## asset.*

| Tool | Parameters | Notes |
|---|---|---|
| `asset_list` | `directory="res://"`, `extensions=""`, `recursive=false` | `extensions="tscn,gd"`. |
| `asset_get_metadata` | `path` | Parses `<path>.import` when it exists. |
| `asset_import` | `path` | `EditorFileSystem.reimport_files` + `scan`. |
| `asset_exists` | `path` | Reports `file`, `directory`, `resource` or `missing`. |

Commands: `asset.list`, `asset.get_metadata`, `asset.import`, `asset.exists`.

## editor.*

| Tool | Parameters | Notes |
|---|---|---|
| `editor_play` | `mode="main"` | `main` or `current`. |
| `editor_stop` | - | Stops the running game. |
| `editor_is_playing` | - | Boolean. |
| `editor_select_node` | `path` | Updates the scene dock selection. |
| `editor_get_selected_node` | - | `null` when nothing is selected. |
| `editor_undo` | - | Uses the scene undo history. |
| `editor_redo` | - | Uses the scene undo history. |
| `editor_get_activity_log` | `since_seq=0`, `limit=100` | MCP activity only, not `print()` output. |
| `editor_get_project_info` | - | Name, path, main scene, Godot and plugin versions. |

Commands: `editor.play`, `editor.stop`, `editor.is_playing`,
`editor.select_node`, `editor.get_selected_node`, `editor.undo`, `editor.redo`,
`editor.get_activity_log`, `editor.get_project_info`.

## runtime.*

Requires the runtime autoload and `godot_mcp/runtime/enabled=true`.

| Tool | Parameters | Notes |
|---|---|---|
| `runtime_status` | - | Listener state and connected peers. |
| `runtime_get_tree` | `max_depth=8` | Live tree, paths relative to the current scene. |
| `runtime_get_node` | `path` | Type, script, path. |
| `runtime_get_properties` | `path`, `include=""`, `max_properties=150` | Same filtering as the editor. |
| `runtime_set_property` | `path`, `property`, `value` | Direct write, no undo. |
| `runtime_call_method` | `path`, `method`, `args=[]` | Allowlist: `godot_mcp/runtime/allowed_methods`. |
| `runtime_log` | `message`, `level="info"` | Pushes a line into the server buffer. |
| `runtime_get_logs` | `since_seq=0`, `limit=200` | Server-side ring buffer, newest last. |
| `runtime_get_performance` | - | fps, process/physics time, memory, objects, draw calls. |
| `runtime_pause` | `paused=true` | `SceneTree.paused`. |
| `runtime_quit` | - | Asks the game to exit. |

Commands: `runtime.get_tree`, `runtime.get_node`, `runtime.get_properties`,
`runtime.set_property`, `runtime.call_method`, `runtime.log`,
`runtime.get_performance`, `runtime.pause`, `runtime.quit`.

`runtime_get_logs` is served by the Python bridge, not by a Godot command.

## godot.* (generic)

| Tool | Parameters | Notes |
|---|---|---|
| `godot_ping` | - | Handshake and project info. |
| `godot_list_commands` | - | Every command the plugin exposes. |
| `godot_run_command` | `command`, `params={}` | Escape hatch for any command id. |
| `godot_refresh_tools` | - | Registers MCP tools for commands added after startup. |

## Custom tools from GDScript

Add a handler that extends `handlers/base_handler.gd`, implement
`category()`, `get_commands()` and the methods, then preload it in
`command_handler.gd`. Each entry becomes:

- a command reachable with `godot_run_command`,
- an MCP tool registered at server start (or after `godot_refresh_tools`),
- a line in `godot_list_commands`.

```gdscript
@tool
extends "res://addons/godot_mcp/handlers/base_handler.gd"


func category() -> String:
	return "project"


func get_commands() -> Dictionary:
	return {
		"stats": {"method": "_cmd_stats", "description": "Project file counts."},
	}


func _cmd_stats(_params: Dictionary) -> Dictionary:
	return ok({"scenes": 3})
```
