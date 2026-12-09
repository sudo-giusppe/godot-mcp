"""WebSocket client that talks to the Godot editor plugin."""

from __future__ import annotations

import asyncio
import contextlib
import json
import os
import uuid
from collections.abc import Callable
from pathlib import Path
from typing import Any

from websockets.exceptions import ConnectionClosed
from websockets.protocol import State

try:  # websockets >= 13
    from websockets.asyncio.client import connect as ws_connect
except ImportError:  # websockets 12
    from websockets.legacy.client import connect as ws_connect

from . import __version__
from .config import MAX_FRAME, Settings
from .errors import BridgeError, BridgeTimeout, NotConnected

NOT_CONNECTED_HELP = (
    "Godot editor no conectado en ws://{host}:{port}. "
    "Abre el proyecto en Godot con el addon godot_mcp activado "
    "(Project > Project Settings > Plugins) y reintenta."
)


class GodotBridge:
    """Single editor connection with lazy connect and request pipelining."""

    def __init__(self, settings: Settings | None = None) -> None:
        self.settings = settings or Settings.from_env()
        self.last_error: str | None = None
        self._ws: Any | None = None
        self._reader: asyncio.Task[None] | None = None
        self._pending: dict[str, asyncio.Future[dict[str, Any]]] = {}
        self._listeners: list[Callable[[dict[str, Any]], None]] = []
        self._lock = asyncio.Lock()
        self._hello: dict[str, Any] = {}
        self._hello_event = asyncio.Event()

    # ------------------------------------------------------------------ state

    @property
    def connected(self) -> bool:
        return self._ws is not None and self._ws.state is State.OPEN

    @property
    def hello(self) -> dict[str, Any]:
        return dict(self._hello)

    @property
    def uri(self) -> str:
        return f"ws://{self.settings.host}:{self.settings.port}"

    def add_listener(self, callback: Callable[[dict[str, Any]], None]) -> None:
        self._listeners.append(callback)

    # ---------------------------------------------------------------- connect

    async def connect(self) -> bool:
        """Open the socket if needed. Returns False instead of raising."""
        async with self._lock:
            if self.connected:
                return True
            self.last_error = None
            try:
                ws = await asyncio.wait_for(
                    ws_connect(
                        self.uri,
                        max_size=MAX_FRAME,
                        open_timeout=self.settings.connect_timeout,
                    ),
                    timeout=self.settings.connect_timeout + 1.0,
                )
            except Exception as exc:  # transport failures vary across websockets versions
                self.last_error = f"{type(exc).__name__}: {exc}"
                return False

            self._ws = ws
            self._hello = {}
            self._hello_event.clear()
            self._reader = asyncio.create_task(self._read_loop(ws), name="godot-mcp-reader")
            await self._wait_hello()
            mismatch = self._check_project()
            if mismatch:
                self.last_error = mismatch
                await self.close()
                return False
            await self._announce_client(ws)
            return True

    async def _announce_client(self, ws: Any) -> None:
        """Tell the editor plugin which MCP client just connected."""
        with contextlib.suppress(Exception):
            await ws.send(
                json.dumps(
                    {
                        "event": "client",
                        "name": "godot-mcp",
                        "version": __version__,
                        "pid": os.getpid(),
                        "uri": self.uri,
                    }
                )
            )

    async def _wait_hello(self) -> None:
        # The plugin sends its hello frame right after the WebSocket opens.
        with contextlib.suppress(TimeoutError):
            await asyncio.wait_for(self._hello_event.wait(), timeout=2.0)

    def _check_project(self) -> str | None:
        expected = self.settings.project_path
        actual = str(self._hello.get("project_path", ""))
        if not expected or not actual:
            return None
        try:
            same = Path(actual).resolve() == Path(expected).resolve()
        except OSError:
            same = actual.rstrip("/") == expected.rstrip("/")
        if same:
            return None
        return (
            f"El editor conectado pertenece a otro proyecto: {actual!r} "
            f"(esperado {expected!r}). Revisa el puerto o abre el proyecto correcto."
        )

    # ------------------------------------------------------------------ reader

    async def _read_loop(self, ws: Any) -> None:
        try:
            async for raw in ws:
                try:
                    message = json.loads(raw)
                except (TypeError, ValueError):
                    continue
                if not isinstance(message, dict):
                    continue
                if "event" in message:
                    self._handle_event(message)
                    continue
                future = self._pending.pop(str(message.get("id")), None)
                if future is not None and not future.done():
                    future.set_result(message)
        except ConnectionClosed:
            pass
        except Exception as exc:  # keep the bridge usable after transport errors
            self.last_error = f"{type(exc).__name__}: {exc}"
        finally:
            if self._ws is ws:
                self._ws = None
                self._hello = {}
            for future in self._pending.values():
                if not future.done():
                    future.set_exception(BridgeError("conexión con Godot cerrada"))
            self._pending.clear()

    def _handle_event(self, message: dict[str, Any]) -> None:
        if message.get("event") == "hello":
            self._hello = message
            self._hello_event.set()
        for callback in list(self._listeners):
            try:
                callback(message)
            except Exception:
                continue

    # ---------------------------------------------------------------- commands

    async def execute(
        self,
        command: str,
        params: dict[str, Any] | None = None,
        timeout: float | None = None,
    ) -> dict[str, Any]:
        """Send one command and return its `data` dictionary."""
        if not self.connected and not await self.connect():
            detail = self.last_error or "socket cerrado"
            help_text = NOT_CONNECTED_HELP.format(host=self.settings.host, port=self.settings.port)
            raise NotConnected(f"{help_text} [{detail}]")

        request_id = str(uuid.uuid4())
        future: asyncio.Future[dict[str, Any]] = asyncio.get_running_loop().create_future()
        self._pending[request_id] = future
        wait = timeout or self.settings.timeout
        try:
            await self._ws.send(
                json.dumps({"id": request_id, "command": command, "params": params or {}})
            )
            message = await asyncio.wait_for(future, timeout=wait)
        except TimeoutError:
            self._pending.pop(request_id, None)
            raise BridgeTimeout(f"Godot no respondió a '{command}' en {wait:.0f}s") from None
        finally:
            self._pending.pop(request_id, None)

        if not message.get("success"):
            raise BridgeError(str(message.get("error") or f"fallo de Godot en '{command}'"))
        data = message.get("data")
        return data if isinstance(data, dict) else {"value": data}

    async def close(self) -> None:
        ws, self._ws = self._ws, None
        reader, self._reader = self._reader, None
        if ws is not None:
            with contextlib.suppress(Exception):
                await ws.close()
        if reader is not None and reader is not asyncio.current_task():
            reader.cancel()
            with contextlib.suppress(asyncio.CancelledError, Exception):
                await reader
