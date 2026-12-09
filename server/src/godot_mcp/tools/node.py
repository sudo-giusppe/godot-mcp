"""node.* tools: create, inspect, edit and rearrange nodes."""

from __future__ import annotations

from typing import Any

from mcp.server.fastmcp import FastMCP

from ..bridge import GodotBridge
from ._shared import call


def register(mcp: FastMCP, bridge: GodotBridge) -> None:
    @mcp.tool()
    async def node_create(
        parent_path: str = "",
        type: str = "Node2D",
        name: str = "",
        index: int = -1,
    ) -> dict[str, Any]:
        """Create a node under parent_path (empty means the scene root).

        The node is registered in the editor undo history.
        """
        return await call(
            bridge,
            "node.create",
            {"parent_path": parent_path, "type": type, "name": name, "index": index},
        )

    @mcp.tool()
    async def node_delete(path: str) -> dict[str, Any]:
        """Delete a node (never the scene root). Undoable."""
        return await call(bridge, "node.delete", {"path": path})

    @mcp.tool()
    async def node_get_children(path: str = "", max_depth: int = 1) -> dict[str, Any]:
        """List the direct children of a node, optionally deeper."""
        return await call(bridge, "node.get_children", {"path": path, "max_depth": max_depth})

    @mcp.tool()
    async def node_get_properties(
        path: str,
        include: str = "",
        max_properties: int = 150,
    ) -> dict[str, Any]:
        """Read stored/editor-visible properties of a node.

        `include` is a comma-separated list of names or globs (e.g. "position,size,modulate*").
        """
        return await call(
            bridge,
            "node.get_properties",
            {"path": path, "include": include, "max_properties": max_properties},
        )

    @mcp.tool()
    async def node_set_property(path: str, property: str, value: Any) -> dict[str, Any]:
        """Set one property. JSON values are converted to the property's real type. Undoable."""
        return await call(
            bridge, "node.set_property", {"path": path, "property": property, "value": value}
        )

    @mcp.tool()
    async def node_move(path: str, index: int, parent_path: str = "") -> dict[str, Any]:
        """Reorder a node inside its parent, or reparent it to parent_path. Undoable."""
        return await call(
            bridge, "node.move", {"path": path, "index": index, "parent_path": parent_path}
        )

    @mcp.tool()
    async def node_duplicate(path: str, name: str = "") -> dict[str, Any]:
        """Duplicate a node under the same parent. Undoable."""
        return await call(bridge, "node.duplicate", {"path": path, "name": name})

    @mcp.tool()
    async def node_rename(path: str, name: str) -> dict[str, Any]:
        """Rename a node. Undoable."""
        return await call(bridge, "node.rename", {"path": path, "name": name})

    @mcp.tool()
    async def node_get_script(path: str) -> dict[str, Any]:
        """Return the script attached to a node, if any."""
        return await call(bridge, "node.get_script", {"path": path})
