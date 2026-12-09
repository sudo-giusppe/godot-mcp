"""Fake Godot peers used by the unit tests."""

from __future__ import annotations

import asyncio
import json
import socket
from collections.abc import Awaitable, Callable
from typing import Any

from websockets.asyncio.client import connect as ws_connect
from websockets.asyncio.server import serve

PROJECT_PATH = "/tmp/godot-mcp-demo/"
Responder = Callable[[dict[str, Any]], dict[str, Any] | Awaitable[dict[str, Any]]]


class FakeEditor:
    """Minimal stand-in for the Godot editor plugin."""

    def __init__(
        self,
        *,
        project_path: str = PROJECT_PATH,
        responder: Responder | None = None,
        send_hello: bool = True,
    ) -> None:
        self.project_path = project_path
        self.responder = responder
        self.send_hello = send_hello
        self.requests: list[dict[str, Any]] = []
        self.events: list[dict[str, Any]] = []
        self.server: Any = None
        self.port = 0

    async def __aenter__(self) -> FakeEditor:
        self.server = await serve(self._handle, "127.0.0.1", 0)
        self.port = self.server.sockets[0].getsockname()[1]
        return self

    async def __aexit__(self, *_exc: object) -> None:
        self.server.close()
        await self.server.wait_closed()

    async def _handle(self, ws: Any) -> None:
        if self.send_hello:
            await ws.send(
                json.dumps(
                    {
                        "event": "hello",
                        "kind": "editor",
                        "project_path": self.project_path,
                        "godot_version": "4.5.stable",
                        "plugin_version": "0.1.0",
                    }
                )
            )
        async for raw in ws:
            message = json.loads(raw)
            if "event" in message:
                self.events.append(message)
                continue
            self.requests.append(message)
            if self.responder is None:
                reply: dict[str, Any] = {"success": True, "data": {"echo": message["params"]}}
            else:
                reply = self.responder(message)
                if asyncio.iscoroutine(reply):
                    reply = await reply
            reply = dict(reply)
            reply["id"] = message["id"]
            await ws.send(json.dumps(reply))


class FakeRuntime:
    """Stand-in for the in-game runtime agent (connects as a client)."""

    def __init__(self, project_path: str = PROJECT_PATH) -> None:
        self.project_path = project_path
        self.ws: Any = None
        self.requests: list[dict[str, Any]] = []

    async def connect(self, port: int) -> None:
        self.ws = await ws_connect(f"ws://127.0.0.1:{port}")
        await self.ws.send(
            json.dumps(
                {
                    "event": "hello",
                    "kind": "runtime",
                    "project_path": self.project_path,
                    "godot_version": "4.5.stable",
                    "pid": 4242,
                }
            )
        )

    async def serve_until_closed(self, data: dict[str, Any] | None = None) -> None:
        payload = data or {"ok": True}
        try:
            async for raw in self.ws:
                message = json.loads(raw)
                if "event" in message:
                    continue
                self.requests.append(message)
                await self.ws.send(
                    json.dumps({"id": message["id"], "success": True, "data": payload})
                )
        except Exception:
            return

    async def push_log(self, message: str, level: str = "info", seq: int = 1) -> None:
        await self.ws.send(
            json.dumps({"event": "log", "level": level, "message": message, "seq": seq})
        )

    async def close(self) -> None:
        if self.ws is not None:
            await self.ws.close()


async def wait_for(predicate: Callable[[], bool], timeout: float = 2.0) -> None:
    deadline = asyncio.get_running_loop().time() + timeout
    while asyncio.get_running_loop().time() < deadline:
        if predicate():
            return
        await asyncio.sleep(0.01)
    raise AssertionError("condición no alcanzada en el tiempo esperado")


def free_port() -> int:
    sock = socket.socket()
    sock.bind(("127.0.0.1", 0))
    port = sock.getsockname()[1]
    sock.close()
    return port
