"""runtime.* tools: inspect and drive the running game."""

from __future__ import annotations

from typing import Any

from mcp.server.fastmcp import FastMCP

from ..bridge import GodotBridge
from ..runtime_bridge import RuntimeBridge
from ._shared import call_runtime


def register(mcp: FastMCP, bridge: GodotBridge, runtime: RuntimeBridge) -> None:
    @mcp.tool()
    async def runtime_status() -> dict[str, Any]:
        """Report whether a running game is connected to the runtime bridge."""
        return {"ok": True, **runtime.status()}

    @mcp.tool()
    async def runtime_get_tree(max_depth: int = 8) -> dict[str, Any]:
        """Read the live scene tree of the running game."""
        return await call_runtime(runtime, "runtime.get_tree", {"max_depth": max_depth})

    @mcp.tool()
    async def runtime_get_node(path: str) -> dict[str, Any]:
        """Return type, script and path of a live node."""
        return await call_runtime(runtime, "runtime.get_node", {"path": path})

    @mcp.tool()
    async def runtime_get_properties(
        path: str, include: str = "", max_properties: int = 150
    ) -> dict[str, Any]:
        """Read properties of a live node. include accepts names or globs ("hp,modulate*")."""
        return await call_runtime(
            runtime,
            "runtime.get_properties",
            {"path": path, "include": include, "max_properties": max_properties},
        )

    @mcp.tool()
    async def runtime_set_property(path: str, property: str, value: Any) -> dict[str, Any]:
        """Set a property on a live node."""
        return await call_runtime(
            runtime, "runtime.set_property", {"path": path, "property": property, "value": value}
        )

    @mcp.tool()
    async def runtime_call_method(
        path: str, method: str, args: list[Any] | None = None
    ) -> dict[str, Any]:
        """Call a method on a live node.

        Denied unless the project setting godot_mcp/runtime/allowed_methods matches
        ("Player.take_damage" or "*.heal").
        """
        return await call_runtime(
            runtime, "runtime.call_method", {"path": path, "method": method, "args": args or []}
        )

    @mcp.tool()
    async def runtime_log(message: str, level: str = "info") -> dict[str, Any]:
        """Append a message to the runtime log buffer (visible through runtime_get_logs)."""
        return await call_runtime(runtime, "runtime.log", {"message": message, "level": level})

    @mcp.tool()
    async def runtime_get_logs(since_seq: int = 0, limit: int = 200) -> dict[str, Any]:
        """Read log lines pushed by the runtime agent, oldest first."""
        return {"ok": True, **runtime.get_logs(since_seq=since_seq, limit=limit)}

    @mcp.tool()
    async def runtime_get_performance() -> dict[str, Any]:
        """Read live Performance monitors (fps, memory, draw calls, physics)."""
        return await call_runtime(runtime, "runtime.get_performance")

    @mcp.tool()
    async def runtime_pause(paused: bool = True) -> dict[str, Any]:
        """Pause or resume the running game."""
        return await call_runtime(runtime, "runtime.pause", {"paused": paused})

    @mcp.tool()
    async def runtime_quit() -> dict[str, Any]:
        """Ask the running game to exit."""
        return await call_runtime(runtime, "runtime.quit")
