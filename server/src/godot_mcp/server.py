"""Entry point: MCP server over stdio plus the runtime WebSocket listener."""

from __future__ import annotations

import argparse
import asyncio
import contextlib
import sys
from collections.abc import AsyncIterator, Sequence

from mcp.server.fastmcp import FastMCP

from . import __version__
from .bridge import GodotBridge
from .config import Settings
from .runtime_bridge import RuntimeBridge
from .tools import register_all_tools
from .tools.dynamic import refresh_dynamic_tools

INSTRUCTIONS = """\
Godot editor bridge. Inspect the project before editing it: call scene_get_tree and
node_get_properties first, then mutate with node_* / script_* tools. All node and
property changes are undoable in the editor. Use runtime_* tools only while the game
is running with godot_mcp/runtime/enabled in Project Settings.
"""


def build_server(settings: Settings | None = None) -> tuple[FastMCP, GodotBridge, RuntimeBridge]:
    resolved = settings or Settings.from_env()
    bridge = GodotBridge(resolved)
    runtime = RuntimeBridge(resolved)

    @contextlib.asynccontextmanager
    async def lifespan(_: FastMCP) -> AsyncIterator[None]:
        await runtime.start()
        if await bridge.connect():
            with contextlib.suppress(Exception):
                await refresh_dynamic_tools(mcp, bridge)
        try:
            yield
        finally:
            await runtime.stop()
            await bridge.close()

    mcp = FastMCP("godot-mcp", instructions=INSTRUCTIONS, lifespan=lifespan)
    register_all_tools(mcp, bridge, runtime)
    return mcp, bridge, runtime


async def doctor(settings: Settings) -> int:
    bridge = GodotBridge(settings)
    runtime = RuntimeBridge(settings)
    print(f"godot-mcp {__version__}")
    print(f"editor bridge  {settings.host}:{settings.port}")

    connected = await bridge.connect()
    if connected:
        hello = bridge.hello
        print(
            "  connected     "
            f"{hello.get('project_name', '?')} | Godot {hello.get('godot_version', '?')} "
            f"| plugin {hello.get('plugin_version', '?')}"
        )
        try:
            data = await bridge.execute("godot.list_commands", timeout=5.0)
            print(f"  commands      {len(data.get('commands') or {})}")
        except Exception as exc:
            print(f"  commands      error: {exc}")
        await bridge.close()
    else:
        print(f"  not connected {bridge.last_error or 'socket cerrado'}")
        print("  hint          abre el proyecto en Godot y activa el plugin godot_mcp")

    await runtime.start()
    status = runtime.status()
    print(
        f"runtime bridge {runtime.uri} listening={status['listening']} "
        f"peers={len(status['peers'])}"
    )
    if status["last_error"]:
        print(f"  error         {status['last_error']}")
    for peer in status["peers"]:
        print(f"  peer          {peer.get('project_path')} pid={peer.get('pid')}")
    await runtime.stop()
    return 0 if connected else 1


def _add_common(parser: argparse.ArgumentParser) -> None:
    parser.add_argument("--host", default=None, help="bind/connect host (default 127.0.0.1)")
    parser.add_argument("--port", type=int, default=None, help="editor plugin port (default 20000)")
    parser.add_argument(
        "--runtime-port", type=int, default=None, help="runtime listener port (default 20001)"
    )
    parser.add_argument("--timeout", type=float, default=None, help="command timeout in seconds")
    parser.add_argument(
        "--project-path",
        default=None,
        help="reject the editor if it belongs to another project (path checking)",
    )


def main(argv: Sequence[str] | None = None) -> None:
    parser = argparse.ArgumentParser(prog="godot-mcp", description=__doc__)
    _add_common(parser)
    subparsers = parser.add_subparsers(dest="mode")
    for name, text in (
        ("serve", "run the MCP stdio server (default)"),
        ("doctor", "diagnose the bridge"),
    ):
        sub = subparsers.add_parser(name, help=text)
        _add_common(sub)
    args = parser.parse_args(argv)

    defaults = Settings.from_env()
    settings = defaults.with_overrides(
        host=args.host,
        port=args.port,
        runtime_port=args.runtime_port,
        timeout=args.timeout,
        project_path=args.project_path,
    )

    if args.mode == "doctor":
        sys.exit(asyncio.run(doctor(settings)))

    mcp, _, _ = build_server(settings)
    mcp.run(transport="stdio")


if __name__ == "__main__":
    main()
