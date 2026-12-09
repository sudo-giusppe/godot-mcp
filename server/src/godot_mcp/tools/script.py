"""script.* tools: create, read, write and attach GDScript files."""

from __future__ import annotations

from typing import Any

from mcp.server.fastmcp import FastMCP

from ..bridge import GodotBridge
from ._shared import call


def register(mcp: FastMCP, bridge: GodotBridge) -> None:
    @mcp.tool()
    async def script_create(
        path: str, content: str = "", base_type: str = "Node", overwrite: bool = False
    ) -> dict[str, Any]:
        """Create a .gd file. If content is empty a minimal template is written."""
        return await call(
            bridge,
            "script.create",
            {"path": path, "content": content, "base_type": base_type, "overwrite": overwrite},
        )

    @mcp.tool()
    async def script_read(path: str) -> dict[str, Any]:
        """Read a script file from disk."""
        return await call(bridge, "script.read", {"path": path})

    @mcp.tool()
    async def script_write(path: str, content: str) -> dict[str, Any]:
        """Overwrite a script file and rescan the filesystem."""
        return await call(bridge, "script.write", {"path": path, "content": content})

    @mcp.tool()
    async def script_attach(node_path: str, script_path: str) -> dict[str, Any]:
        """Attach (or replace) the script of a node. Undoable."""
        return await call(
            bridge, "script.attach", {"node_path": node_path, "script_path": script_path}
        )

    @mcp.tool()
    async def script_detach(node_path: str) -> dict[str, Any]:
        """Remove the script from a node. Undoable."""
        return await call(bridge, "script.detach", {"node_path": node_path})

    @mcp.tool()
    async def script_get_errors(path: str) -> dict[str, Any]:
        """Load a script with a cold cache and report whether it parses.

        Godot exposes no parser diagnostics through scripting, so only validity is reported.
        """
        return await call(bridge, "script.get_errors", {"path": path})
