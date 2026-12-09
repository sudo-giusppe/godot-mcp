"""Register MCP tools for plugin commands discovered at runtime."""

from __future__ import annotations

from typing import Any

from mcp.server.fastmcp import FastMCP

from ..bridge import GodotBridge
from ..errors import BridgeError
from ._shared import call

RESERVED_PREFIXES = ("godot_",)


def tool_name_for(command: str) -> str:
    return command.replace(".", "_").replace("-", "_")


async def refresh_dynamic_tools(mcp: FastMCP, bridge: GodotBridge) -> dict[str, Any]:
    """Ask the plugin for its command table and expose one tool per command."""
    try:
        data = await bridge.execute("godot.list_commands", timeout=5.0)
    except BridgeError as exc:
        return {"ok": False, "error": str(exc), "registered": []}

    commands: dict[str, Any] = data.get("commands") or {}
    try:
        existing = {tool.name for tool in await mcp.list_tools()}
    except Exception:  # FastMCP internals changed; registering duplicates is worse than skipping
        existing = set()

    added: list[str] = []
    for command, meta in commands.items():
        if not isinstance(command, str) or "." not in command:
            continue
        name = tool_name_for(command)
        if name in existing or name.startswith(RESERVED_PREFIXES):
            continue
        description = ""
        if isinstance(meta, dict):
            description = str(meta.get("description", ""))
        description = description or f"Run the Godot plugin command {command}."

        def make_tool(cmd: str = command, doc: str = description):
            async def tool(params: dict[str, Any] | None = None) -> dict[str, Any]:
                return await call(bridge, cmd, params or {})

            tool.__name__ = tool_name_for(cmd)
            tool.__doc__ = doc
            return tool

        try:
            mcp.add_tool(make_tool(), name=name, description=description)
        except Exception:
            continue
        existing.add(name)
        added.append(name)

    return {"ok": True, "registered": added, "available": len(commands)}
