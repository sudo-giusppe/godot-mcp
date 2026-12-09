"""Godot-side command discovery and the generic escape hatch."""

from __future__ import annotations

from typing import Any

from mcp.server.fastmcp import FastMCP

from ..bridge import GodotBridge
from ._shared import call
from .dynamic import refresh_dynamic_tools


def register(mcp: FastMCP, bridge: GodotBridge) -> None:
    @mcp.tool()
    async def godot_ping() -> dict[str, Any]:
        """Check the editor bridge and return the plugin/project handshake."""
        return await call(bridge, "godot.ping")

    @mcp.tool()
    async def godot_list_commands() -> dict[str, Any]:
        """List plugin commands, including custom GDScript handlers."""
        return await call(bridge, "godot.list_commands")

    @mcp.tool()
    async def godot_run_command(
        command: str, params: dict[str, Any] | None = None
    ) -> dict[str, Any]:
        """Run any plugin command by id, e.g. "scene.get_tree" or a custom command."""
        return await call(bridge, command, params or {})

    @mcp.tool()
    async def godot_refresh_tools() -> dict[str, Any]:
        """Register MCP tools for commands added to the plugin since the server started."""
        return await refresh_dynamic_tools(mcp, bridge)
