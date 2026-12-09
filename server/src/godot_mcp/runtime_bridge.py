"""WebSocket server that accepts connections from the Godot runtime agent."""

from __future__ import annotations

import asyncio
import contextlib
import json
import uuid
from collections import deque
from typing import Any

from websockets.asyncio.server import Server, serve
from websockets.protocol import State

from .config import MAX_FRAME, Settings
from .errors import BridgeError, BridgeTimeout, RuntimeNotConnected

RUNTIME_HELP = (
    "runtime Godot no conectado en ws://{host}:{port}. "
    "Activa godot_mcp/runtime/enabled en Project Settings y ejecuta el juego."
)
MAX_LOGS = 2000


class RuntimeBridge:
    """Accepts Godot game peers and routes runtime.* commands to them."""

    def __init__(self, settings: Settings | None = None) -> None:
        self.settings = settings or Settings.from_env()
        self._server: Server | None = None
        self._peers: dict[Any, dict[str, Any]] = {}
        self._pending: dict[str, asyncio.Future[dict[str, Any]]] = {}
        self._logs: deque[dict[str, Any]] = deque(maxlen=MAX_LOGS)
        self._log_seq = 0
        self.last_error: str | None = None

    @property
    def uri(self) -> str:
        return f"ws://{self.settings.host}:{self.settings.runtime_port}"

    @property
    def connected(self) -> bool:
        return bool(self._peers)

    @property
    def bound_port(self) -> int | None:
        if self._server is None:
            return None
        sockets = getattr(self._server, "sockets", None)
        if not sockets:
            return None
        return int(sockets[0].getsockname()[1])

    async def start(self) -> None:
        if self._server is not None:
            return
        try:
            self._server = await serve(
                self._handle,
                self.settings.host,
                self.settings.runtime_port,
                max_size=MAX_FRAME,
            )
            self.last_error = None
        except OSError as exc:
            self.last_error = f"no se pudo escuchar en {self.uri}: {exc}"

    async def stop(self) -> None:
        server, self._server = self._server, None
        if server is not None:
            server.close()
            with contextlib.suppress(Exception):
                await server.wait_closed()
        for ws in list(self._peers):
            with contextlib.suppress(Exception):
                await ws.close()
        self._peers.clear()

    # ------------------------------------------------------------------ peers

    async def _handle(self, ws: Any) -> None:
        self._peers[ws] = {"hello": {}}
        try:
            async for raw in ws:
                try:
                    message = json.loads(raw)
                except (TypeError, ValueError):
                    continue
                if not isinstance(message, dict):
                    continue
                event = message.get("event")
                if event == "hello":
                    self._peers[ws]["hello"] = message
                    continue
                if event == "log":
                    self._append_log(message)
                    continue
                future = self._pending.pop(str(message.get("id")), None)
                if future is not None and not future.done():
                    future.set_result(message)
        except Exception as exc:
            self.last_error = f"{type(exc).__name__}: {exc}"
        finally:
            self._peers.pop(ws, None)

    def _pick_peer(self) -> Any | None:
        for ws in reversed(list(self._peers)):
            if ws.state is State.OPEN:
                return ws
        return None

    def status(self) -> dict[str, Any]:
        peers = []
        for info in self._peers.values():
            hello = info.get("hello") or {}
            peers.append(
                {
                    "project_path": hello.get("project_path"),
                    "godot_version": hello.get("godot_version"),
                    "pid": hello.get("pid"),
                    "scene": hello.get("scene"),
                }
            )
        return {
            "listening": self._server is not None,
            "uri": self.uri,
            "peers": peers,
            "last_error": self.last_error,
            "last_log_seq": self._log_seq,
        }

    # ------------------------------------------------------------------- logs

    def _append_log(self, message: dict[str, Any]) -> None:
        self._log_seq += 1
        self._logs.append(
            {
                "seq": self._log_seq,
                "level": str(message.get("level", "info")),
                "message": str(message.get("message", "")),
                "time": message.get("time"),
            }
        )

    def get_logs(self, since_seq: int = 0, limit: int = 200) -> dict[str, Any]:
        entries = [entry for entry in self._logs if entry["seq"] > since_seq]
        return {"entries": entries[-limit:], "last_seq": self._log_seq}

    # --------------------------------------------------------------- commands

    async def execute(
        self,
        command: str,
        params: dict[str, Any] | None = None,
        timeout: float | None = None,
    ) -> dict[str, Any]:
        ws = self._pick_peer()
        if ws is None:
            help_text = RUNTIME_HELP.format(
                host=self.settings.host, port=self.settings.runtime_port
            )
            raise RuntimeNotConnected(help_text)

        request_id = str(uuid.uuid4())
        future: asyncio.Future[dict[str, Any]] = asyncio.get_running_loop().create_future()
        self._pending[request_id] = future
        wait = timeout or self.settings.timeout
        try:
            payload = {"id": request_id, "command": command, "params": params or {}}
            await ws.send(json.dumps(payload))
            message = await asyncio.wait_for(future, timeout=wait)
        except TimeoutError:
            raise BridgeTimeout(f"runtime no respondió a '{command}' en {wait:.0f}s") from None
        finally:
            self._pending.pop(request_id, None)

        if not message.get("success"):
            raise BridgeError(str(message.get("error") or f"fallo del runtime en '{command}'"))
        data = message.get("data")
        return data if isinstance(data, dict) else {"value": data}
