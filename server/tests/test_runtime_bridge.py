from __future__ import annotations

import asyncio

import pytest

from godot_mcp.config import Settings
from godot_mcp.errors import RuntimeNotConnected
from godot_mcp.runtime_bridge import RuntimeBridge

from .helpers import FakeRuntime, wait_for


def runtime_settings(port: int = 0) -> Settings:
    return Settings(
        host="127.0.0.1",
        port=0,
        runtime_port=port,
        timeout=1.0,
        connect_timeout=0.2,
    )


async def test_runtime_command_roundtrip() -> None:
    bridge = RuntimeBridge(runtime_settings())
    await bridge.start()
    assert bridge.bound_port
    fake = FakeRuntime()
    await fake.connect(bridge.bound_port)
    server_task = asyncio.create_task(fake.serve_until_closed({"root": {"name": "Main"}}))
    await wait_for(lambda: bridge.connected)

    data = await bridge.execute("runtime.get_tree", {"max_depth": 2})
    assert data == {"root": {"name": "Main"}}
    assert fake.requests[0]["command"] == "runtime.get_tree"
    assert bridge.status()["peers"][0]["pid"] == 4242

    await fake.close()
    server_task.cancel()
    await bridge.stop()


async def test_no_runtime_peer_message() -> None:
    bridge = RuntimeBridge(runtime_settings())
    await bridge.start()
    with pytest.raises(RuntimeNotConnected, match="runtime Godot no conectado"):
        await bridge.execute("runtime.get_tree")
    await bridge.stop()


async def test_runtime_logs_are_buffered() -> None:
    bridge = RuntimeBridge(runtime_settings())
    await bridge.start()
    fake = FakeRuntime()
    await fake.connect(bridge.bound_port)
    await wait_for(lambda: bridge.connected)

    await fake.push_log("hola", "warning", seq=1)
    await wait_for(lambda: len(bridge.get_logs()["entries"]) == 1)
    logs = bridge.get_logs()
    assert logs["entries"][0]["message"] == "hola"
    assert logs["entries"][0]["level"] == "warning"
    assert logs["last_seq"] == 1
    assert bridge.get_logs(since_seq=1)["entries"] == []

    await fake.close()
    await bridge.stop()


async def test_start_reports_port_in_use() -> None:
    first = RuntimeBridge(runtime_settings())
    await first.start()
    second = RuntimeBridge(runtime_settings(first.bound_port))
    await second.start()
    assert second.status()["listening"] is False
    assert "no se pudo escuchar" in (second.last_error or "")
    await first.stop()
