from __future__ import annotations

import asyncio
import socket

import pytest

from godot_mcp.bridge import GodotBridge
from godot_mcp.config import Settings
from godot_mcp.errors import BridgeError, BridgeTimeout, NotConnected

from .helpers import PROJECT_PATH, FakeEditor, wait_for


def free_port() -> int:
    sock = socket.socket()
    sock.bind(("127.0.0.1", 0))
    port = sock.getsockname()[1]
    sock.close()
    return port


def settings_for(port: int, **overrides) -> Settings:
    values = {
        "host": "127.0.0.1",
        "port": port,
        "runtime_port": 0,
        "timeout": 1.0,
        "connect_timeout": 0.5,
        "project_path": None,
    }
    values.update(overrides)
    return Settings(**values)


async def test_execute_roundtrip() -> None:
    async with FakeEditor() as editor:
        bridge = GodotBridge(settings_for(editor.port))
        data = await bridge.execute("scene.get_tree", {"max_depth": 2})
        assert data == {"echo": {"max_depth": 2}}
        assert bridge.connected
        assert bridge.hello["project_path"] == PROJECT_PATH
        assert editor.requests[0]["command"] == "scene.get_tree"
        await bridge.close()


async def test_error_response_is_raised() -> None:
    def responder(message):
        return {"success": False, "error": "nodo no encontrado"}

    async with FakeEditor(responder=responder) as editor:
        bridge = GodotBridge(settings_for(editor.port))
        with pytest.raises(BridgeError, match="nodo no encontrado"):
            await bridge.execute("node.get_properties", {"path": "Nope"})
        await bridge.close()


async def test_timeout_is_reported() -> None:
    async def responder(_message):
        await asyncio.sleep(0.5)
        return {"success": True, "data": {}}

    async with FakeEditor(responder=responder) as editor:
        bridge = GodotBridge(settings_for(editor.port, timeout=0.15))
        with pytest.raises(BridgeTimeout, match="no respondió"):
            await bridge.execute("scene.save")
        await bridge.close()


async def test_not_connected_has_actionable_message() -> None:
    bridge = GodotBridge(settings_for(free_port(), connect_timeout=0.2))
    with pytest.raises(NotConnected, match="addon godot_mcp"):
        await bridge.execute("scene.get_tree")
    assert not bridge.connected


async def test_project_mismatch_is_rejected() -> None:
    async with FakeEditor(project_path="/tmp/otro-proyecto/") as editor:
        bridge = GodotBridge(settings_for(editor.port, project_path="/tmp/demo/"))
        assert await bridge.connect() is False
        assert "otro proyecto" in (bridge.last_error or "")
        assert not bridge.connected


async def test_pending_requests_fail_when_peer_closes() -> None:
    async def responder(_message):
        raise AssertionError("no debería responder")

    editor = FakeEditor(responder=responder)
    async with editor:
        bridge = GodotBridge(settings_for(editor.port, timeout=2.0))
        assert await bridge.connect()
        task = asyncio.create_task(bridge.execute("scene.get_tree"))
        await asyncio.sleep(0.1)
        for connection in list(editor.server.connections):
            await connection.close()
        with pytest.raises(BridgeError, match="cerrada"):
            await task
        await bridge.close()


async def test_hello_event_reaches_listeners() -> None:
    async with FakeEditor() as editor:
        bridge = GodotBridge(settings_for(editor.port))
        events: list[str] = []
        bridge.add_listener(lambda message: events.append(str(message["event"])))
        await bridge.connect()
        await asyncio.sleep(0.05)
        assert "hello" in events
        await wait_for(lambda: any(item.get("event") == "client" for item in editor.events))
        client = next(item for item in editor.events if item["event"] == "client")
        assert client["name"] == "godot-mcp"
        assert client["version"]
        await bridge.close()
