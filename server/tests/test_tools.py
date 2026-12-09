from __future__ import annotations

import pytest

from godot_mcp.config import Settings
from godot_mcp.server import build_server
from godot_mcp.tools._shared import call
from godot_mcp.tools.dynamic import refresh_dynamic_tools

from .helpers import FakeEditor


def test_tools_are_registered_without_a_live_editor() -> None:
    settings = Settings(port=0, runtime_port=0)
    mcp, bridge, runtime = build_server(settings)
    assert bridge is not None
    assert runtime is not None
    names = {tool.name for tool in mcp._tool_manager.list_tools()}
    for expected in (
        "scene_get_tree",
        "node_create",
        "script_attach",
        "asset_list",
        "editor_play",
        "runtime_get_logs",
        "godot_ping",
    ):
        assert expected in names


async def test_call_merges_data_and_reports_errors() -> None:
    editor = FakeEditor()
    async with editor:
        settings = Settings(port=editor.port, runtime_port=0, timeout=1.0, connect_timeout=0.5)
        _mcp, bridge, _runtime = build_server(settings)

        result = await call(bridge, "scene.get_tree", {"max_depth": 1})
        assert result == {"ok": True, "echo": {"max_depth": 1}}

        # A lazy bridge reconnects after an explicit close.
        await bridge.close()
        reconnected = await call(bridge, "scene.get_tree", {"max_depth": 2})
        assert reconnected["ok"] is True

    unavailable = await call(bridge, "scene.get_tree")
    assert unavailable["ok"] is False
    assert "addon godot_mcp" in unavailable["error"]


async def test_dynamic_tools_follow_plugin_commands() -> None:
    def responder(_message):
        return {
            "success": True,
            "data": {
                "commands": {
                    "scene.get_tree": {"description": "built in"},
                    "custom.ping": {"description": "Custom command"},
                }
            },
        }

    async with FakeEditor(responder=responder) as editor:
        settings = Settings(port=editor.port, runtime_port=0, timeout=1.0, connect_timeout=0.5)
        mcp, bridge, _runtime = build_server(settings)
        result = await refresh_dynamic_tools(mcp, bridge)
        assert result["ok"] is True
        assert "custom_ping" in result["registered"]
        names = [tool.name for tool in mcp._tool_manager.list_tools()]
        assert "custom_ping" in names
        assert names.count("scene_get_tree") == 1
        await bridge.close()


async def test_dynamic_refresh_without_editor() -> None:
    settings = Settings(port=1, runtime_port=0, timeout=0.2, connect_timeout=0.2)
    mcp, bridge, _runtime = build_server(settings)
    result = await refresh_dynamic_tools(mcp, bridge)
    assert result["ok"] is False
    assert result["registered"] == []


@pytest.mark.parametrize("command", ["scene.open", "node.create", "script.write"])
async def test_generic_command_passthrough(command: str) -> None:
    async with FakeEditor() as editor:
        settings = Settings(port=editor.port, runtime_port=0, timeout=1.0, connect_timeout=0.5)
        _mcp, bridge, _runtime = build_server(settings)
        result = await call(bridge, command, {"probe": True})
        assert result["ok"] is True
        assert result["echo"] == {"probe": True}
        await bridge.close()
