# Godot-MCP — Plan de Implementación

> Integración del Model Context Protocol (MCP) con el Godot Engine, inspirada en [Unity-MCP](https://github.com/IvanMurzak/Unity-MCP).

**Estado: implementado (Fases 1-4 + runtime).** Este documento describe el
sistema tal como está construido; el código manda si hay divergencia.

---

## 🗺️ Visión General

Godot-MCP conecta clientes de IA (OpenCode, Claude Code, Cursor, Windsurf, etc.)
con el **Godot Editor** y el runtime del juego a través del protocolo MCP. Un
agente puede inspeccionar, crear y modificar escenas, nodos, scripts y recursos
en tiempo real, y luego inspeccionar el juego en ejecución.

```
┌──────────────────────────┐
│  AI Client               │  OpenCode / Claude Code / Cursor / Windsurf
└────────────┬─────────────┘
             │  stdio (MCP)
             ▼
┌──────────────────────────┐
│  godot-mcp               │  Proceso Python (MCP SDK + FastMCP)
│  ├ editor bridge (cliente WS)  ── ws://127.0.0.1:20000 ─┐
│  └ runtime bridge (servidor WS) ◄─ ws://127.0.0.1:20001 ┤
└──────────────────────────┘                             │
                                                         ▼
┌──────────────────────────┐                  ┌───────────────────────────┐
│  Godot Editor Plugin     │                  │  Runtime agent (autoload) │
│  addons/godot_mcp        │                  │  juego en ejecución       │
└────────────┬─────────────┘                  └───────────────────────────┘
             │  EditorInterface / SceneTree
             ▼
┌──────────────────────────┐
│  Godot Engine            │  Escenas, Nodos, Scripts, Recursos, UndoRedo
└──────────────────────────┘
```

---

## 📦 Componentes

### 1. `server/` — Servidor MCP (Python)
Proceso externo que implementa MCP con FastMCP (`mcp>=1.2,<2`).
- `bridge.py`: cliente WebSocket hacia el plugin, con reconexión perezosa,
  verificación de `project_path`, timeout por comando y futures pendientes.
- `runtime_bridge.py`: servidor WebSocket :20001 que acepta al runtime del juego,
  enruta `runtime.*` y guarda un ring buffer de logs.
- `tools/`: un módulo por categoría + `dynamic.py` (tools generados desde
  `godot.list_commands`) + `generic.py` (`godot_run_command` como escape hatch).

### 2. `addons/godot_mcp/` — Plugin del Editor (GDScript)
Addon `@tool` que escucha en `127.0.0.1:20000`, autentica por handshake y
ejecuta comandos sobre el engine.
- `ws_server.gd`: TCPServer + WebSocketPeer, hello, peers, reintento de bind,
  `status()`/`restart()`/`stop_listening()` y registro del cliente MCP (nombre,
  versión, pid) que envía el servidor Python.
- `ui/mcp_dock.gd`: dock del editor con estado, puertos, clientes, fragmentos de
  configuración y log de actividad en vivo.
- `command_handler.gd`: descubrimiento de handlers y **allowlist explícita** de
  acciones (`get_commands()`), nunca `has_method()` sobre input externo.
- `handlers/`: `scene`, `node`, `script`, `asset`, `editor`, `godot`, más
  `base_handler.gd` y `util.gd` (serialización JSON-safe y resolución de nodos).
- `runtime/runtime_agent.gd`: autoload opcional que conecta el juego a :20001.

### 3. Protocolo
Todos los mensajes son JSON. Handshake al conectar:

```json
{"event": "hello", "kind": "editor", "project_path": "/abs/project/",
 "godot_version": "4.5-stable", "plugin_version": "0.1.0", "port": 20000}
```

Request y response:

```json
{"id": "uuid", "command": "node.create",
 "params": {"parent_path": "/root/Main", "type": "Sprite2D", "name": "Player"}}

{"id": "uuid", "success": true,
 "data": {"path": "/root/Main/Player", "type": "Sprite2D"}}

{"id": "uuid", "success": false, "error": "Nodo no encontrado: /root/Main"}
```

El runtime usa el mismo formato de request/response y añade eventos
`{"event": "log", "level": "info", "message": "...", "seq": 12}`.

---

## 🛠️ Stack Tecnológico

| Componente | Tecnología | Justificación |
|---|---|---|
| MCP Server | Python + `mcp` SDK (FastMCP) | SDK oficial, stdio/HTTP nativos |
| Comunicación bridge | WebSocket (JSON) | Nativo en Godot 4, sin dependencias extra |
| Plugin del editor | GDScript `@tool` | Sin C#, válido para todo Godot 4.5+ |
| Puertos | Fijos 20000 / 20001 + override | Predecible; override para varias instancias |
| Tests | pytest + pytest-asyncio + fake peers | Unitarios sin Godot |
| E2E | Godot headless editor + game | Prueba real del GDScript |

---

## 📁 Estructura del Repositorio

```
godot-mcp/
├── server/
│   ├── pyproject.toml
│   ├── src/godot_mcp/
│   │   ├── server.py            # FastMCP, CLI serve/doctor, lifespan
│   │   ├── bridge.py            # cliente WS al editor
│   │   ├── runtime_bridge.py    # servidor WS para el runtime
│   │   ├── config.py            # puertos, timeouts, env
│   │   ├── errors.py            # BridgeError / BridgeTimeout / NotConnected
│   │   └── tools/
│   │       ├── scene.py  node.py  script.py  asset.py  editor.py
│   │       ├── runtime.py       # runtime.*
│   │       ├── generic.py       # godot_run_command / refresh
│   │       └── dynamic.py       # tools desde godot.list_commands
│   └── tests/
│       ├── test_bridge.py  test_runtime_bridge.py  test_tools.py
│       ├── test_cli.py
│       └── e2e/test_godot_e2e.py
├── addons/godot_mcp/
│   ├── plugin.cfg  plugin.gd
│   ├── ws_server.gd  command_handler.gd  log_ring.gd
│   ├── ui/mcp_dock.gd           # dock: estado, puertos, clientes, logs
│   ├── handlers/
│   │   ├── base_handler.gd  util.gd
│   │   ├── scene_handler.gd  node_handler.gd  script_handler.gd
│   │   ├── asset_handler.gd  editor_handler.gd  plugin_handler.gd
│   └── runtime/runtime_agent.gd
├── examples/demo_project/        # proyecto Godot de pruebas E2E
├── docs/tools.md  docs/clients.md
├── opencode.json
├── .github/workflows/ci.yml
├── PLAN.md  README.md  LICENSE
```

---

## ⚙️ Fase 1 — Plugin del Editor (GDScript)

Implementado en `addons/godot_mcp/`:

- `plugin.cfg` + `plugin.gd`: `EditorPlugin` que instancia el log, el dispatcher
  y el servidor WS; conecta la señal `command_received`.
- `ws_server.gd`:
  - `TCPServer.listen(20000, "127.0.0.1")` — solo localhost.
  - Override: `GODOT_MCP_PORT` o `godot_mcp/port` en Project Settings.
  - Si el puerto está ocupado: error en el log del editor y reintento cada 5 s.
  - Hello inmediato al abrir cada peer; una respuesta solo al peer que pidió.
  - Evento `client` del servidor Python: nombre, versión y pid del cliente MCP.
  - `status()`, `restart(port)`, `start_listening()`, `stop_listening()` para el
    dock; el error de bind se repite en consola con `push_error` una sola vez.
  - Buffers de 32 MB y cierre limpio en `_exit_tree`.
- `ui/mcp_dock.gd`: dock abajo a la derecha con estado, puerto del editor,
  puerto runtime, clientes conectados, contadores, configuración lista para
  copiar de siete clientes y log de actividad con filtros. Sondea cada 0.5 s.
- `command_handler.gd`:
  - Instancia los handlers por `category()` y despacha `categoria.accion`.
  - **Allowlist**: cada handler declara `get_commands()` con acción → método.
    Un comando inventado como `node.free` no puede invocar métodos del engine.
  - Inyecta `editor_interface`, `activity_log` y `dispatcher` antes de ejecutar.
  - Registra duración y errores en el log de actividad.
- `handlers/`:
  - `scene`: get_tree, get_open_scenes, open, save, save_as, create, reload.
  - `node`: create, delete, get_children, get_properties, set_property, move,
    duplicate, rename, get_script. Todas las mutaciones usan `UndoRedo` del
    editor; los nodos creados reciben `owner` para serializarse con la escena.
  - `script`: create, read, write, attach, detach, get_errors.
  - `asset`: list, get_metadata, import, exists.
  - `editor`: play, stop, is_playing, select_node, get_selected_node, undo,
    redo, get_activity_log, get_project_info. `undo/redo` usan el `UndoRedo`
    del historial de la escena (`EditorUndoRedoManager`).
  - `godot`: ping, list_commands.
  - `util.gd`: convierte Variant ↔ JSON (`Vector2`, `Color`, `Transform`,
    `Packed*`, `Resource`, `NodePath`...), resuelve paths (`/root/Main/X`,
    `X`, `""`) y filtra propiedades (`PROPERTY_USAGE_EDITOR|STORAGE`).
- `runtime/runtime_agent.gd`: autoload opt-in, cliente WS a :20001, comandos
  `runtime.*`, ring buffer de logs y allowlist de métodos
  (`godot_mcp/runtime/allowed_methods`, denegado por defecto).

---

## ⚙️ Fase 2 — MCP Server (Python)

`pyproject.toml`:

```toml
[project]
name = "godot-mcp"
version = "0.1.0"
requires-python = ">=3.11"
dependencies = ["mcp>=1.2,<2", "websockets>=12.0", "anyio>=4.0"]

[project.scripts]
godot-mcp = "godot_mcp.server:main"
```

`server.py` usa `FastMCP` (no la API low-level `Server`, que no tiene
`@app.tool()`), con `lifespan` que arranca el runtime bridge y registra los
tools dinámicos si el editor ya está conectado.

Semántica del bridge:
- Conexión perezosa: el server arranca aunque Godot esté cerrado.
- `execute()` reconecta si el socket cayó; si no hay editor devuelve
  `{"ok": false, "error": "Godot editor no conectado ..."}` (nunca bloquea).
- Timeout por comando (10 s por defecto, `--timeout`), futures pendientes se
  cancelan si el peer se desconecta.
- `--project-path` verifica el `project_path` del hello y rechaza otro proyecto.
- `godot-mcp doctor` imprime estado del bridge, versión del plugin, número de
  comandos y peers runtime.

---

## 🧰 Catálogo de Tools MCP

Los nombres expuestos a MCP usan `_` (los clientes normalizan `-`/`.`); el
comando interno equivalente va entre paréntesis. Todos devuelven un objeto
JSON con `ok: true` o `ok: false, error`.

### 🌲 `scene.*`
| Tool | Comando | Descripción |
|---|---|---|
| `scene_get_tree` | `scene.get_tree` | Árbol de la escena editada |
| `scene_get_open_scenes` | `scene.get_open_scenes` | Escenas abiertas |
| `scene_open` | `scene.open` | Abre una escena por path |
| `scene_save` | `scene.save` | Guarda la escena actual |
| `scene_save_as` | `scene.save_as` | Guarda con otro path |
| `scene_create` | `scene.create` | Crea una escena nueva |
| `scene_reload` | `scene.reload` | Recarga desde disco |

### 🔷 `node.*`
| Tool | Comando | Descripción |
|---|---|---|
| `node_create` | `node.create` | Crea nodo (undoable, con owner) |
| `node_delete` | `node.delete` | Elimina nodo (undoable) |
| `node_get_children` | `node.get_children` | Lista hijos |
| `node_get_properties` | `node.get_properties` | Props editor/storage |
| `node_set_property` | `node.set_property` | Convierte tipo y aplica undo |
| `node_move` | `node.move` | Reordena o reparenta |
| `node_duplicate` | `node.duplicate` | Duplica nodo |
| `node_rename` | `node.rename` | Renombra nodo |
| `node_get_script` | `node.get_script` | Script adjunto |

### 📄 `script.*`
| Tool | Comando | Descripción |
|---|---|---|
| `script_create` | `script.create` | Crea `.gd` |
| `script_read` | `script.read` | Lee contenido |
| `script_write` | `script.write` | Sobrescribe |
| `script_attach` | `script.attach` | Adjunta script (undoable) |
| `script_detach` | `script.detach` | Quita script (undoable) |
| `script_get_errors` | `script.get_errors` | Valida carga/parseo |

### 📁 `asset.*`
| Tool | Comando | Descripción |
|---|---|---|
| `asset_list` | `asset.list` | Lista archivos |
| `asset_get_metadata` | `asset.get_metadata` | Lee `.import` |
| `asset_import` | `asset.import` | Reimporta |
| `asset_exists` | `asset.exists` | Comprueba path |

### 🖥️ `editor.*`
| Tool | Comando | Descripción |
|---|---|---|
| `editor_play` | `editor.play` | Inicia el juego |
| `editor_stop` | `editor.stop` | Detiene el juego |
| `editor_is_playing` | `editor.is_playing` | Estado de ejecución |
| `editor_select_node` | `editor.select_node` | Selecciona en el dock |
| `editor_get_selected_node` | `editor.get_selected_node` | Nodo seleccionado |
| `editor_undo` | `editor.undo` | Deshacer |
| `editor_redo` | `editor.redo` | Rehacer |
| `editor_get_activity_log` | `editor.get_activity_log` | Log de actividad MCP |
| `editor_get_project_info` | `editor.get_project_info` | Info del proyecto |

### 🎮 `runtime.*`
| Tool | Comando | Descripción |
|---|---|---|
| `runtime_status` | — (Python) | Peers del runtime |
| `runtime_get_tree` | `runtime.get_tree` | Árbol en ejecución |
| `runtime_get_node` | `runtime.get_node` | Nodo vivo |
| `runtime_get_properties` | `runtime.get_properties` | Props del nodo vivo |
| `runtime_set_property` | `runtime.set_property` | Escribe en vivo |
| `runtime_call_method` | `runtime.call_method` | Llama método (allowlist) |
| `runtime_log` | `runtime.log` | Empuja mensaje al buffer |
| `runtime_get_logs` | — (Python) | Lee el buffer de logs |
| `runtime_get_performance` | `runtime.get_performance` | Monitores `Performance` |
| `runtime_pause` | `runtime.pause` | Pausa/reanuda |
| `runtime_quit` | `runtime.quit` | Cierra el juego |

### 🔌 Genéricos
| Tool | Descripción |
|---|---|
| `godot_ping` | Handshake y versión |
| `godot_list_commands` | Todos los comandos del plugin |
| `godot_run_command` | Ejecuta cualquier comando por id |
| `godot_refresh_tools` | Registra tools nuevos sin reiniciar |

Handlers GDScript nuevos aparecen como tools MCP al reiniciar el server (o con
`godot_refresh_tools`), sin tocar Python.

---

## 🗓️ Hoja de Ruta

```
Fase 1 — Fundamentos (MVP)  ✅
├── [x] WebSocket server en plugin GDScript
├── [x] MCP server Python con bridge
├── [x] Tools: scene.*, node.* básicos
└── [x] Instalación con `pipx install ./server`

Fase 2 — Herramientas de desarrollo  ✅
├── [x] Tools: script.*, editor.*
├── [x] Undo/redo en todas las operaciones de nodo
├── [x] Reconexión automática del bridge
└── [x] Puertos 20000/20001 con override

Fase 3 — Runtime & Avanzado  ✅
├── [x] Runtime agent (autoload, juegos exportados)
├── [x] Logs del runtime (push + ring buffer)
├── [x] Tools: asset.*, performance
└── [x] Extensibilidad: handlers GDScript → tools MCP

Fase 4 — DX & Distribución
├── [ ] Asset Library de Godot
├── [~] PyPI package (entry point y sdist listos, sin publicar)
├── [x] Documentación completa (README, docs/tools.md, docs/clients.md)
└── [ ] Demo en video
```

---

## 🚀 Instalación

### 1. Instalar el MCP Server
```bash
pipx install ./server
godot-mcp doctor
```

### 2. Configurar el cliente MCP (ej. OpenCode)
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

Ver `docs/clients.md` para Claude Code, Claude Desktop, Cursor, Windsurf,
Codex CLI y Gemini CLI.

### 3. Instalar el plugin en tu proyecto Godot
```bash
cp -r addons/godot_mcp /ruta/a/tu/proyecto/addons/
```
Activar en **Project → Project Settings → Plugins**.

### 4. Listo
El plugin abre `ws://127.0.0.1:20000`; el MCP server conecta al primer comando.
`godot-mcp doctor` confirma la cadena completa.

---

## 🔐 Consideraciones de Seguridad

- Los WebSockets escuchan/conectan solo en `127.0.0.1`.
- El plugin usa allowlist de acciones; un comando desconocido no puede invocar
  métodos arbitrarios del engine.
- El handshake incluye `project_path`; `--project-path` evita operar sobre el
  proyecto equivocado.
- En runtime, `runtime.call_method` está denegado salvo coincidencia explícita
  con `godot_mcp/runtime/allowed_methods`.
- Las operaciones destructivas del editor pasan por `UndoRedo` (Ctrl+Z real).
- El runtime agent solo se activa con `godot_mcp/runtime/enabled=true`.

---

## ⚠️ Limitaciones Conocidas

- Godot 4.5 no expone el Output panel ni permite registrar un `Logger`
  (`Engine.add_logger` no existe en 4.5/4.7). `editor_get_activity_log` contiene
  solo actividad MCP; para logs del juego usar `runtime_log`.
- `script_get_errors` valida carga/parseo, no devuelve diagnósticos del parser.
- Puerto fijo: dos editores simultáneos necesitan `GODOT_MCP_PORT` distinto.

---

## 📚 Referencias

- [Model Context Protocol](https://modelcontextprotocol.io)
- [MCP Python SDK](https://github.com/modelcontextprotocol/python-sdk)
- [Unity-MCP (inspiración)](https://github.com/IvanMurzak/Unity-MCP)
- [Godot EditorPlugin docs](https://docs.godotengine.org/en/stable/classes/class_editorplugin.html)
- [Godot WebSocketPeer](https://docs.godotengine.org/en/stable/classes/class_websocketpeer.html)
