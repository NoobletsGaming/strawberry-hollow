"""Exercise Godot's test selection in disposable Git repositories.

Set GODOT to the installed Godot executable before running this file.
No game scenes or test scripts are launched.
"""
import json
import os
from pathlib import Path
import shutil
import subprocess
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[2]
GODOT = os.environ.get("GODOT", "godot")


class SelectionTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.root = Path(self.tmp.name)
        for name in ("tests/run_all.gd", "tools/sandbox/user_dir_sandbox.gd"):
            dest = self.root / name
            dest.parent.mkdir(parents=True, exist_ok=True)
            shutil.copy(ROOT / name, dest)
        self.write("project.godot", 'config_version=5\n[application]\nconfig/name="Selection fixture"\n')
        self.write("tests/run_all.json", json.dumps({
            "diagnostics": ["res://tests/test_pose.gd"],
            "lan": ["res://tests/test_network.gd"],
            "addon_dependencies": {
                "sh_character": ["sh_fsm"],
                "sh_stations": ["sh_character", "sh_fsm"],
                "sh_terrain": ["terrain_3d"],
                "sh_fsm": [],
                "sh_grass": [],
            },
        }))
        for name in ("test_game", "test_pose", "test_network"):
            self.write(f"tests/{name}.gd", "extends SceneTree\n")
        for addon in ("sh_fsm", "sh_character", "sh_stations", "sh_terrain", "sh_grass"):
            self.write(f"addons/{addon}/tests/test_{addon}.gd", "extends SceneTree\n")
            self.write(f"addons/{addon}/code.gd", "extends RefCounted\n")
        self.write("addons/terrain_3d/plugin.cfg", "fixture\n")
        self.git("init", "-b", "main")
        self.git("config", "user.email", "fixture@example.invalid")
        self.git("config", "user.name", "Fixture")
        self.git("add", ".")
        self.git("commit", "-m", "Initial")
        self.base = self.git("rev-parse", "HEAD").strip()
        self.git("update-ref", "refs/remotes/origin/main", self.base)

    def write(self, name, content):
        p = self.root / name
        p.parent.mkdir(parents=True, exist_ok=True)
        p.write_text(content)

    def git(self, *args):
        return subprocess.check_output(["git", "-C", str(self.root), *args], text=True)

    def selection(self, *args):
        env = os.environ.copy()
        home = tempfile.TemporaryDirectory()
        self.addCleanup(home.cleanup)
        env["HOME"] = home.name
        result = subprocess.run(
            [GODOT, "--headless", "--path", str(self.root), "--script",
             "res://tests/run_all.gd", "--", "--list", *args],
            text=True, capture_output=True, env=env, check=True,
        )
        if "SCRIPT ERROR" in result.stderr or "Parse Error" in result.stderr:
            self.fail(result.stderr)
        return {line for line in result.stdout.splitlines() if line.startswith("res://")}

    def test_clean_game_and_explicit_selection(self):
        self.assertEqual(self.selection(), {"res://tests/test_game.gd"})
        self.write("features/game.gd", "extends Node\n")
        self.assertEqual(self.selection(), {"res://tests/test_game.gd"})
        self.assertEqual(len(self.selection("--all")), 8)
        self.assertEqual(len(self.selection("--addons")), 5)
        self.assertEqual(self.selection("--diagnostics"), {"res://tests/test_pose.gd"})
        self.assertEqual(self.selection("--lan"), {"res://tests/test_network.gd"})
        self.assertEqual(self.selection("--only", "test_network"), {"res://tests/test_network.gd"})
        self.assertEqual(self.selection("--only", "test_sh_fsm"), {"res://addons/sh_fsm/tests/test_sh_fsm.gd"})

    def test_transitive_staged_and_untracked(self):
        self.write("addons/sh_fsm/code.gd", "extends Node\n")
        self.git("add", "addons/sh_fsm/code.gd")
        # Reverse the working tree change while retaining the staged change.
        self.write("addons/sh_fsm/code.gd", "extends RefCounted\n")
        self.assertEqual(len(self.selection()), 4)
        self.git("reset", "--", "addons/sh_fsm/code.gd")
        self.write("addons/terrain_3d/new_file.gd", "extends Node\n")
        self.assertEqual(self.selection(), {
            "res://tests/test_game.gd", "res://addons/sh_terrain/tests/test_sh_terrain.gd"
        })

    def test_shared_and_missing_history(self):
        self.write("tests/run_all.gd", (self.root / "tests/run_all.gd").read_text() + "\n")
        self.assertEqual(len(self.selection()), 6)
        self.assertNotIn("res://tests/test_network.gd", self.selection())
        self.git("checkout", "--", "tests/run_all.gd")
        self.write("project.godot", 'config_version=5\n[application]\nconfig/name="Changed"\n')
        self.assertEqual(len(self.selection()), 6)
        self.git("checkout", "--", "project.godot")
        self.git("update-ref", "-d", "refs/remotes/origin/main")
        self.assertEqual(len(self.selection()), 6)
        self.assertEqual(self.selection("--base", self.base), {"res://tests/test_game.gd"})
        self.assertEqual(len(self.selection("--base", "deadbeef")), 6)
        self.assertNotIn("res://tests/test_network.gd", self.selection("--base", "deadbeef"))

    def test_rename_and_committed_change(self):
        self.git("mv", "addons/sh_fsm/code.gd", "addons/sh_grass/moved.gd")
        self.assertEqual(len(self.selection()), 5)
        self.git("commit", "-m", "Move")
        self.assertEqual(len(self.selection("--base", self.base)), 5)


if __name__ == "__main__":
    unittest.main()
