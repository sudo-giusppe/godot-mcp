from __future__ import annotations

import pytest

from godot_mcp.server import main


def test_help_exits_cleanly(capsys: pytest.CaptureFixture[str]) -> None:
    with pytest.raises(SystemExit) as excinfo:
        main(["--help"])
    assert excinfo.value.code == 0
    output = capsys.readouterr().out
    assert "doctor" in output
    assert "--runtime-port" in output
