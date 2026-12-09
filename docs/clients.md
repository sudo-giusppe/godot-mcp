# Connecting MCP clients

`godot-mcp` speaks MCP over **stdio**. Any stdio-capable client works. The Godot
editor must be open with the plugin enabled; otherwise tools answer with an
actionable "Godot editor no conectado" error instead of hanging.

Diagnose first:

```bash
godot-mcp doctor --project-path /path/to/project
```

The same state is visible inside Godot: the **Godot MCP** dock shows the
listening port, connected clients, the activity log and a copy-ready config
snippet for each client below.

```
godot-mcp 0.1.0
editor bridge  127.0.0.1:20000
  connected     My Game | Godot 4.5-stable (official) | plugin 0.1.0
  commands      37
runtime bridge ws://127.0.0.1:20001 listening=True peers=0
```

## OpenCode (V2)

Project `opencode.json` (or `.opencode/opencode.json`):

```json
{
  "$schema": "https://opencode.ai/config.json",
  "mcp": {
    "servers": {
      "godot": {
        "type": "local",
        "command": ["godot-mcp"],
        "timeout": { "execution": 120000 }
      }
    }
  }
}
```

CLI equivalent:

```bash
opencode mcp add godot -- godot-mcp
opencode mcp list          # expects: godot  connected
```

With Code Mode (default) the tools appear as `tools.godot.<tool_name>`; set
`"codemode": false` on the server entry to keep them in the native tool list.

To reject an editor from another project, add arguments:

```json
"command": ["godot-mcp", "--project-path", "/home/me/my-game"]
```

## Claude Code

```bash
claude mcp add godot -- godot-mcp
```

Project-scoped `.mcp.json`:

```json
{
  "mcpServers": {
    "godot": { "command": "godot-mcp", "args": [] }
  }
}
```

## Claude Desktop

`claude_desktop_config.json`:

```json
{
  "mcpServers": {
    "godot": {
      "command": "godot-mcp",
      "args": ["--project-path", "/home/me/my-game"]
    }
  }
}
```

## Cursor

`~/.cursor/mcp.json` (global) or `.cursor/mcp.json` (project):

```json
{
  "mcpServers": {
    "godot": { "command": "godot-mcp" }
  }
}
```

## Windsurf

`~/.codeium/windsurf/mcp_config.json`:

```json
{
  "mcpServers": {
    "godot": { "command": "godot-mcp" }
  }
}
```

## Codex CLI

`~/.codex/config.toml`:

```toml
[mcp_servers.godot]
command = "godot-mcp"
args = ["--project-path", "/home/me/my-game"]
```

## Gemini CLI

`~/.gemini/settings.json`:

```json
{
  "mcpServers": {
    "godot": { "command": "godot-mcp" }
  }
}
```

## Any other client

The server is a normal MCP stdio process:

- command: `godot-mcp`
- args: `--port 20000 --runtime-port 20001 [--project-path PATH] [--timeout 10]`
- environment: `GODOT_MCP_PORT`, `GODOT_MCP_RUNTIME_PORT`, `GODOT_MCP_TIMEOUT`,
  `GODOT_PROJECT_PATH`

`godot-mcp serve` is the explicit subcommand; running without arguments is the
same thing.

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `Godot editor no conectado` | Editor closed or plugin disabled | Open the project, enable the plugin, run `doctor` |
| `El editor conectado pertenece a otro proyecto` | Two editors, one port | Give each editor its own `GODOT_MCP_PORT` and server `--port` |
| Port already in use in the plugin log | Another process holds 20000 | `GODOT_MCP_PORT=20100` + `--port 20100` |
| Tools listed but no `runtime_*` peers | Game not started / runtime disabled | `editor_play`, set `godot_mcp/runtime/enabled=true` |
| Method call denied | Not in `godot_mcp/runtime/allowed_methods` | Add `"NodeName.method"` or `"*.method"` |
| New custom handler missing | Server started before the handler | `godot_refresh_tools` |
