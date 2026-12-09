from __future__ import annotations

import asyncio
import os
import shutil
import subprocess
from pathlib import Path

import pytest

from godot_mcp.bridge import GodotBridge
from godot_mcp.config import Settings
from godot_mcp.errors import BridgeError
from godot_mcp.runtime_bridge import RuntimeBridge

from ..helpers import free_port, wait_for

pytestmark = pytest.mark.e2e

REPO = Path(__file__).resolve().parents[3]
DEMO = REPO / "examples" / "demo_project"
ADDON = REPO / "addons" / "godot_mcp"


def godot_binary() -> Path:
    override = os.environ.get("GODOT_BIN")
    if override:
        return Path(override)
    candidates = sorted((REPO / ".tools").glob("Godot_v4*"))
    if not candidates:
        pytest.skip("Godot no encontrado: define GODOT_BIN o deja el binario en .tools/")
    return candidates[0]


def make_project(tmp_path: Path) -> Path:
    destination = tmp_path / "project"
    shutil.copytree(DEMO, destination, ignore=shutil.ignore_patterns("addons", ".godot"))
    shutil.copytree(ADDON, destination / "addons" / "godot_mcp")
    return destination


def launch(
    binary: Path,
    project: Path,
    log_path: Path,
    env_overrides: dict[str, str],
    *args: str,
) -> tuple[subprocess.Popen, object]:
    env = os.environ.copy()
    env.update(env_overrides)
    handle = log_path.open("w")
    process = subprocess.Popen(
        [str(binary), "--headless", *args, "--path", str(project)],
        env=env,
        stdout=handle,
        stderr=subprocess.STDOUT,
        text=True,
    )
    return process, handle


def stop(process: subprocess.Popen, handle: object) -> None:
    if process.poll() is None:
        process.terminate()
        try:
            process.wait(timeout=10)
        except subprocess.TimeoutExpired:
            process.kill()
            process.wait(timeout=5)
    handle.close()


async def connect_editor(bridge: GodotBridge, log_path: Path, timeout: float = 40.0) -> None:
    deadline = asyncio.get_running_loop().time() + timeout
    while asyncio.get_running_loop().time() < deadline:
        if await bridge.connect():
            return
        await asyncio.sleep(0.5)
    raise AssertionError(f"el editor no abrió el bridge; log:\n{log_path.read_text()[-3000:]}")


async def test_editor_scene_and_node_flow(tmp_path: Path) -> None:
    project = make_project(tmp_path)
    log_path = tmp_path / "editor.log"
    port = free_port()
    process, handle = launch(
        godot_binary(), project, log_path, {"GODOT_MCP_PORT": str(port)}, "--editor"
    )
    bridge = GodotBridge(Settings(port=port, runtime_port=0, timeout=20.0, connect_timeout=1.0))
    try:
        await connect_editor(bridge, log_path)

        info = await bridge.execute("godot.ping")
        assert info["project_name"] == "Godot MCP Demo"
        assert info["editor"] is True

        opened = await bridge.execute("scene.open", {"path": "res://scenes/Main.tscn"})
        assert opened["opened"] is True

        tree = await bridge.execute("scene.get_tree", {"max_depth": 3})
        assert tree["root"]["name"] == "Main"
        player = tree["root"]["children"][0]
        assert player["name"] == "Player"
        assert player["path"] == "/root/Main/Player"

        created = await bridge.execute(
            "node.create",
            {"parent_path": player["path"], "type": "Sprite2D", "name": "Hero"},
        )
        assert created["path"] == "/root/Main/Player/Hero"

        updated = await bridge.execute(
            "node.set_property",
            {"path": created["path"], "property": "position", "value": [42, 24]},
        )
        assert updated["value"] == [42.0, 24.0]

        props = await bridge.execute(
            "node.get_properties", {"path": created["path"], "include": "position"}
        )
        assert props["properties"]["position"] == [42.0, 24.0]

        duplicate = await bridge.execute("node.duplicate", {"path": created["path"]})
        assert duplicate["path"] == "/root/Main/Player/HeroCopy"
        await bridge.execute("node.delete", {"path": duplicate["path"]})

        children = await bridge.execute("node.get_children", {"path": player["path"]})
        assert [child["name"] for child in children["children"]] == ["Label", "Hero"]

        await bridge.execute(
            "script.create",
            {
                "path": "res://scripts/hero.gd",
                "content": 'extends Sprite2D\n\n\nfunc ping() -> String:\n\treturn "pong"\n',
            },
        )
        await bridge.execute(
            "script.attach",
            {"node_path": created["path"], "script_path": "res://scripts/hero.gd"},
        )
        node_script = await bridge.execute("node.get_script", {"path": created["path"]})
        assert node_script["script"] == "res://scripts/hero.gd"

        assets = await bridge.execute(
            "asset.list", {"directory": "res://scripts", "extensions": "gd"}
        )
        paths = {entry["path"] for entry in assets["files"]}
        assert {"res://scripts/hero.gd", "res://scripts/main.gd"} <= paths

        await bridge.execute("editor.select_node", {"path": created["path"]})
        selected = await bridge.execute("editor.get_selected_node")
        assert selected["selected"]["name"] == "Hero"

        await bridge.execute("scene.save")
        scene_text = (project / "scenes" / "Main.tscn").read_text()
        assert "Hero" in scene_text
        assert "hero.gd" in scene_text

        undo = await bridge.execute("editor.undo")
        assert undo["changed"] is True

        activity = await bridge.execute("editor.get_activity_log", {"limit": 5})
        assert activity["entries"]

        playing = await bridge.execute("editor.is_playing")
        assert playing["playing"] is False
    finally:
        await bridge.close()
        stop(process, handle)


async def test_runtime_game_flow(tmp_path: Path) -> None:
    project = make_project(tmp_path)
    log_path = tmp_path / "game.log"
    runtime_port = free_port()
    runtime = RuntimeBridge(
        Settings(port=0, runtime_port=runtime_port, timeout=20.0, connect_timeout=2.0)
    )
    await runtime.start()
    process, handle = launch(
        godot_binary(), project, log_path, {"GODOT_MCP_RUNTIME_PORT": str(runtime_port)}
    )
    try:
        await wait_for(lambda: runtime.connected, timeout=40.0)

        tree = await runtime.execute("runtime.get_tree", {"max_depth": 3})
        assert tree["root"]["name"] == "Main"

        node = await runtime.execute("runtime.get_node", {"path": "/root/Main/Player"})
        assert node["type"] == "Node2D"

        props = await runtime.execute(
            "runtime.get_properties", {"path": "/root/Main/Player", "include": "position"}
        )
        assert props["properties"]["position"] == [160.0, 120.0]

        await runtime.execute(
            "runtime.set_property",
            {"path": "/root/Main/Player", "property": "position", "value": [1, 2]},
        )
        updated = await runtime.execute(
            "runtime.get_properties", {"path": "/root/Main/Player", "include": "position"}
        )
        assert updated["properties"]["position"] == [1.0, 2.0]

        greeting = await runtime.execute(
            "runtime.call_method",
            {"path": "/root/Main", "method": "greet", "args": ["mcp"]},
        )
        assert greeting["result"] == "Hola mcp"

        with pytest.raises(BridgeError, match="no permitido"):
            await runtime.execute(
                "runtime.call_method",
                {"path": "/root/Main", "method": "_ready", "args": []},
            )

        await runtime.execute("runtime.log", {"message": "hola runtime", "level": "warning"})
        await wait_for(lambda: bool(runtime.get_logs()["entries"]), timeout=5.0)
        logs = runtime.get_logs()["entries"]
        assert any(entry["message"] == "hola runtime" for entry in logs)

        perf = await runtime.execute("runtime.get_performance")
        assert perf["monitors"]["fps"] >= 0

        paused = await runtime.execute("runtime.pause", {"paused": True})
        assert paused["paused"] is True
    finally:
        await runtime.stop()
        stop(process, handle)
