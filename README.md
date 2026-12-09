# Godot MCP

[![CI](https://github.com/sudo-giusppe/godot-mcp/actions/workflows/ci.yml/badge.svg)](https://github.com/sudo-giusppe/godot-mcp/actions/workflows/ci.yml)

Model Context Protocol bridge between AI clients (OpenCode, Claude Code, Cursor,
Windsurf, Codex, ...) and the **Godot 4.5 editor** plus the running game.

```
AI client ──stdio/MCP──> godot-mcp (Python) ──WebSocket :20000──> Godot editor plugin
                                            └─WebSocket :20001──> Godot runtime agent
```

The agent can read the scene tree, create/edit/delete nodes, set properties
(undoable in the editor), read and write GDScript, browse and reimport assets,
run the game, and inspect the live game through the runtime agent.

## Requirements

- Python 3.11+
- Godot 4.5+ (the plugin uses `EditorUndoRedoManager` and typed arrays)
- A Godot project

## Install

```bash
pipx install ./server          # or: pip install ./server
godot-mcp --help
```

Copy the addon into your project and enable it:

```bash
cp -r addons/godot_mcp /path/to/your/project/addons/
```

Then open the project in Godot and enable **Project > Project Settings >
Plugins > Godot MCP**. The editor log shows:

```
[GodotMCP] escuchando en ws://127.0.0.1:20000
```

and a **Godot MCP** dock appears in the bottom-right dock slot.

Check the whole chain:

```bash
godot-mcp doctor --project-path /path/to/your/project
```

## Connect the AI client

### OpenCode (V2)

`opencode.json` in the project root:

```json
{
  "$schema": "https://opencode.ai/config.json",
  "mcp": {
    "servers": {
      "godot": { "type": "local", "command": ["godot-mcp"] }
    }
  }
}
```

Or from the CLI:

```bash
opencode mcp add godot -- godot-mcp
opencode mcp list
```

### Claude Code

```bash
claude mcp add godot -- godot-mcp
```

### Claude Desktop / Cursor / Windsurf / others

```json
{
  "mcpServers": {
    "godot": { "command": "godot-mcp" }
  }
}
```

More clients, environment variables and troubleshooting: [docs/clients.md](docs/clients.md).
Tool reference: [docs/tools.md](docs/tools.md).

## Typical flow

1. `scene_get_tree` / `node_get_properties` to understand the project.
2. `node_create`, `node_set_property`, `script_attach`, ... to edit it.
3. `scene_save` when the result is right, `editor_undo` when it is not.
4. `editor_play` + `runtime_*` to inspect the running game.

Every node mutation goes through the editor `UndoRedo`, so a human can press
Ctrl+Z and get the same result.

## Editor dock

The plugin adds a dock with everything needed to run the bridge without an AI
client:

- **Status**: listening / stopped, `ws://127.0.0.1:<port>`, last bind error.
- **Ports**: editor port (applies immediately) and runtime port (saved for the
  next run).
- **Clients**: number of connected MCP clients and their name, version and PID.
- **Config snippets**: ready-to-paste configuration for OpenCode, Claude Code,
  Claude Desktop, Cursor, Windsurf, Codex CLI and Gemini CLI, with a copy
  button.
- **Activity log**: live commands, durations, warnings and errors, with level
  filters and a clear button.

It reads the plugin state every 0.5 s, so it stays in sync with commands sent by
an agent. Like any dock, it can be dragged to another slot or hidden.

## Runtime agent (game inspection)

Add the autoload and enable the setting in your project:

```ini
[autoload]
GodotMCPRuntime="*res://addons/godot_mcp/runtime/runtime_agent.gd"

[godot_mcp]
runtime/enabled=true
runtime/allowed_methods=PackedStringArray("Player.take_damage", "*.greet")
```

`runtime.call_method` is denied unless a pattern in `allowed_methods` matches.
Nothing listens in the game: it connects out to `127.0.0.1:20001` only.

## Ports

| Port | Direction | Purpose |
|---|---|---|
| 20000 | server → editor plugin | commands and responses |
| 20001 | runtime agent → server | live game inspection and logs |

Both are overridable: `--port` / `--runtime-port` on the server, `GODOT_MCP_PORT`
/ `GODOT_MCP_RUNTIME_PORT` on the Godot side, and `godot_mcp/port` /
`godot_mcp/runtime/port` in Project Settings. If two editors run at the same
time, give each one a different `GODOT_MCP_PORT`.

## Known limitations

- **Logs**: Godot 4.5 exposes no API to read the Output panel or to register a
  `Logger`, so `editor_get_activity_log` only contains MCP activity. Game code
  can push messages with `runtime_log`.
- **Script errors**: only load/parse validity is reported; Godot does not expose
  parser diagnostics.
- **Fixed ports**: default 20000/20001, no per-project hashing. Use the override
  when running several editors.

## Development

```bash
python -m venv .venv && . .venv/bin/activate
pip install -e './server[dev]'
ruff check server
pytest server/tests          # unit tests with fake Godot peers
GODOT_BIN=.tools/Godot_v4.5-stable_linux.x86_64 pytest server/tests -m e2e
```

The E2E suite copies the demo project to a temp directory, starts a headless
editor, and later a headless game, then exercises the real GDScript handlers.

## License

MIT
