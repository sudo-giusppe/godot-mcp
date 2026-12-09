"""scene.* tools: inspect, open, save and create scenes."""

from __future__ import annotations

from typing import Any

from mcp.server.fastmcp import FastMCP

from ..bridge import GodotBridge
from ._shared import call


def register(mcp: FastMCP, bridge: GodotBridge) -> None:
    @mcp.tool()
    async def scene_get_tree(max_depth: int = 8) -> dict[str, Any]:
        """Read the scene open in the editor as a nested tree.

        Each node carries name, type, path, script and children.
        """
        return await call(bridge, "scene.get_tree", {"max_depth": max_depth})

    @mcp.tool()
    async def scene_get_open_scenes() -> dict[str, Any]:
        """List every scene currently open in the editor."""
        return await call(bridge, "scene.get_open_scenes")

    @mcp.tool()
    async def scene_open(path: str) -> dict[str, Any]:
        """Open a scene by resource path, for example res://scenes/Main.tscn."""
        return await call(bridge, "scene.open", {"path": path})

    @mcp.tool()
    async def scene_save() -> dict[str, Any]:
        """Save the scene that is currently open."""
        return await call(bridge, "scene.save")

    @mcp.tool()
    async def scene_save_as(path: str) -> dict[str, Any]:
        """Save the current scene to a new res:// path."""
        return await call(bridge, "scene.save_as", {"path": path})

    @mcp.tool()
    async def scene_create(
        path: str, root_type: str = "Node2D", open_after_save: bool = True
    ) -> dict[str, Any]:
        """Create a new .tscn file with a single root node of root_type."""
        return await call(
            bridge,
            "scene.create",
            {"path": path, "root_type": root_type, "open": open_after_save},
        )

    @mcp.tool()
    async def scene_reload(path: str = "") -> dict[str, Any]:
        """Reload a scene from disk, discarding unsaved editor changes."""
        return await call(bridge, "scene.reload", {"path": path})
