"""MCP tool registration."""

from __future__ import annotations

from mcp.server.fastmcp import FastMCP

from ..bridge import GodotBridge
from ..runtime_bridge import RuntimeBridge
from . import asset as asset_tools
from . import editor as editor_tools
from . import generic as generic_tools
from . import node as node_tools
from . import runtime as runtime_tools
from . import scene as scene_tools
from . import script as script_tools


def register_all_tools(mcp: FastMCP, bridge: GodotBridge, runtime_bridge: RuntimeBridge) -> None:
    scene_tools.register(mcp, bridge)
    node_tools.register(mcp, bridge)
    script_tools.register(mcp, bridge)
    asset_tools.register(mcp, bridge)
    editor_tools.register(mcp, bridge)
    runtime_tools.register(mcp, bridge, runtime_bridge)
    generic_tools.register(mcp, bridge)
