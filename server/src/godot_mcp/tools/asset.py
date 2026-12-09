"""asset.* tools: browse and reimport project files."""

from __future__ import annotations

from typing import Any

from mcp.server.fastmcp import FastMCP

from ..bridge import GodotBridge
from ._shared import call


def register(mcp: FastMCP, bridge: GodotBridge) -> None:
    @mcp.tool()
    async def asset_list(
        directory: str = "res://",
        extensions: str = "",
        recursive: bool = False,
    ) -> dict[str, Any]:
        """List files under a res:// directory, optionally filtered by extensions ("tscn,gd")."""
        return await call(
            bridge,
            "asset.list",
            {"directory": directory, "extensions": extensions, "recursive": recursive},
        )

    @mcp.tool()
    async def asset_get_metadata(path: str) -> dict[str, Any]:
        """Read the .import metadata (importer, settings) of an imported asset."""
        return await call(bridge, "asset.get_metadata", {"path": path})

    @mcp.tool()
    async def asset_import(path: str) -> dict[str, Any]:
        """Force a reimport of an asset and rescan the filesystem."""
        return await call(bridge, "asset.import", {"path": path})

    @mcp.tool()
    async def asset_exists(path: str) -> dict[str, Any]:
        """Check whether a res:// path exists and report what kind of resource it is."""
        return await call(bridge, "asset.exists", {"path": path})
