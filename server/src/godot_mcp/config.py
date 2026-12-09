"""Runtime configuration for the MCP server."""

from __future__ import annotations

import os
from dataclasses import dataclass

HOST = "127.0.0.1"
DEFAULT_PORT = 20000
DEFAULT_RUNTIME_PORT = 20001
DEFAULT_TIMEOUT = 10.0
DEFAULT_CONNECT_TIMEOUT = 3.0
MAX_FRAME = 32 * 1024 * 1024


def _int_env(name: str, default: int) -> int:
    raw = os.environ.get(name, "").strip()
    return int(raw) if raw else default


def _float_env(name: str, default: float) -> float:
    raw = os.environ.get(name, "").strip()
    return float(raw) if raw else default


@dataclass(slots=True)
class Settings:
    """Connection settings, resolved from CLI flags or environment."""

    host: str = HOST
    port: int = DEFAULT_PORT
    runtime_port: int = DEFAULT_RUNTIME_PORT
    timeout: float = DEFAULT_TIMEOUT
    connect_timeout: float = DEFAULT_CONNECT_TIMEOUT
    project_path: str | None = None

    @classmethod
    def from_env(cls) -> Settings:
        project = os.environ.get("GODOT_PROJECT_PATH", "").strip() or None
        return cls(
            host=os.environ.get("GODOT_MCP_HOST", HOST),
            port=_int_env("GODOT_MCP_PORT", DEFAULT_PORT),
            runtime_port=_int_env("GODOT_MCP_RUNTIME_PORT", DEFAULT_RUNTIME_PORT),
            timeout=_float_env("GODOT_MCP_TIMEOUT", DEFAULT_TIMEOUT),
            connect_timeout=_float_env("GODOT_MCP_CONNECT_TIMEOUT", DEFAULT_CONNECT_TIMEOUT),
            project_path=project,
        )

    def with_overrides(
        self,
        *,
        host: str | None = None,
        port: int | None = None,
        runtime_port: int | None = None,
        timeout: float | None = None,
        project_path: str | None = None,
    ) -> Settings:
        return Settings(
            host=host or self.host,
            port=port or self.port,
            runtime_port=runtime_port or self.runtime_port,
            timeout=timeout or self.timeout,
            connect_timeout=self.connect_timeout,
            project_path=project_path or self.project_path,
        )
