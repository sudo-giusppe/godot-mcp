"""Exceptions shared by the bridge and the MCP tools."""

from __future__ import annotations


class BridgeError(RuntimeError):
    """The Godot side rejected a command or the transport failed."""


class BridgeTimeout(BridgeError):
    """Godot did not answer a command in time."""


class NotConnected(BridgeError):
    """No Godot peer is reachable."""


class RuntimeNotConnected(NotConnected):
    """No Godot runtime (game) peer is reachable."""
