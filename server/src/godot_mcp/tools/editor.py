"""editor.* tools: run the game, selection, undo/redo and activity log."""

from __future__ import annotations

from typing import Any

from mcp.server.fastmcp import FastMCP

from ..bridge import GodotBridge
from ._shared import call


def register(mcp: FastMCP, bridge: GodotBridge) -> None:
    @mcp.tool()
    async def editor_play(mode: str = "main") -> dict[str, Any]:
        """Start the game from the editor. mode: main (main scene) or current (edited scene)."""
        return await call(bridge, "editor.play", {"mode": mode})

    @mcp.tool()
    async def editor_stop() -> dict[str, Any]:
        """Stop the running game."""
        return await call(bridge, "editor.stop")

    @mcp.tool()
    async def editor_is_playing() -> dict[str, Any]:
        """Report whether the game is running from the editor."""
        return await call(bridge, "editor.is_playing")

    @mcp.tool()
    async def editor_select_node(path: str) -> dict[str, Any]:
        """Select a node in the editor scene dock."""
        return await call(bridge, "editor.select_node", {"path": path})

    @mcp.tool()
    async def editor_get_selected_node() -> dict[str, Any]:
        """Return the currently selected node."""
        return await call(bridge, "editor.get_selected_node")

    @mcp.tool()
    async def editor_undo() -> dict[str, Any]:
        """Undo the last editor action."""
        return await call(bridge, "editor.undo")

    @mcp.tool()
    async def editor_redo() -> dict[str, Any]:
        """Redo the last undone editor action."""
        return await call(bridge, "editor.redo")

    @mcp.tool()
    async def editor_get_activity_log(since_seq: int = 0, limit: int = 100) -> dict[str, Any]:
        """Read the plugin activity log (commands executed, warnings, errors).

        Godot 4.5 exposes no API to read the Output panel, so this log only
        contains MCP activity, not the game's print() output.
        """
        return await call(
            bridge,
            "editor.get_activity_log",
            {"since_seq": since_seq, "limit": limit},
        )

    @mcp.tool()
    async def editor_get_project_info() -> dict[str, Any]:
        """Return project name, path, Godot version and plugin version."""
        return await call(bridge, "editor.get_project_info")
