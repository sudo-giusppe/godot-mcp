"""Helpers shared by the tool modules."""

from __future__ import annotations

from typing import Any

from ..bridge import GodotBridge
from ..errors import BridgeError
from ..runtime_bridge import RuntimeBridge


def ok(data: dict[str, Any] | None = None) -> dict[str, Any]:
    payload: dict[str, Any] = {"ok": True}
    if data:
        payload.update(data)
    return payload


def fail(exc: Exception | str) -> dict[str, Any]:
    return {"ok": False, "error": str(exc)}


async def call(
    bridge: GodotBridge, command: str, params: dict[str, Any] | None = None
) -> dict[str, Any]:
    try:
        return ok(await bridge.execute(command, params or {}))
    except BridgeError as exc:
        return fail(exc)


async def call_runtime(
    runtime: RuntimeBridge, command: str, params: dict[str, Any] | None = None
) -> dict[str, Any]:
    try:
        return ok(await runtime.execute(command, params or {}))
    except BridgeError as exc:
        return fail(exc)
