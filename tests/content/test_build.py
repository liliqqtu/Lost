"""P2/P3 compiler checks, isolated from the real project and generated output.

Copies only source text required by the offline tools; never starts Godot.
"""
from __future__ import annotations

import hashlib
import json
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[2]
SAMPLE = ROOT / "examples/content/first_pack"
PACK_ID = "independent_build_audit"
MARKER = ".lost-content-build.json"
OUTPUT_PREFIX = Path("tests/.runtime_saves/content_build")
CHARACTER = "characters/lin.json"
CLASS = "classes/road_warden.json"
CHAPTER = "chapters/first_watch.json"
TILESET = "data/terrain/chapter_2_tileset.tres"


def snapshot(root: Path) -> dict:
    """Record output contents and mtimes, omitting directory mtimes."""
    return {
        p.relative_to(root).as_posix(): (
            hashlib.sha256(p.read_bytes()).hexdigest(),
            p.stat().st_mtime_ns,
        ) if p.is_file() else "<dir>"
        for p in sorted(root.rglob("*"))
    }


class BuildContentTests(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory(prefix="lost-content-build-test-")
        self.addCleanup(tmp.cleanup)
        self.temp = Path(tmp.name)
        self.repo = self.temp / "repo"
        self.repo.mkdir()
        self.pack = self.temp / "pack"
        shutil.copytree(SAMPLE, self.pack)
        manifest = self.read("manifest.json")
        manifest["id"] = PACK_ID
        self.write("manifest.json", manifest)
        for directory in ("tools/content", "schemas", "data/skills"):
            shutil.copytree(ROOT / directory, self.repo / directory,
                            ignore=shutil.ignore_patterns("__pycache__", "*.pyc"))
        paths = [path for group in manifest["resources"].values() for path in group.values()]
        paths.extend(("data/items/fe8/iron_sword.tres", "scripts/item.gd",
                      "scripts/skill.gd", "scripts/class_data.gd",
                      "scene/character/units/enemy/myrmidon_m.tscn"))
        for relative in set(paths):
            destination = self.repo / relative
            destination.parent.mkdir(parents=True, exist_ok=True)
            shutil.copy2(ROOT / relative, destination)
        (self.repo / "tests").mkdir()
        self.output = self.repo / OUTPUT_PREFIX / PACK_ID

    def read(self, relative):
        return json.loads((self.pack / relative).read_text(encoding="utf-8"))

    def write(self, relative, value):
        (self.pack / relative).write_text(json.dumps(value, ensure_ascii=False, indent=2) + "\n",
                                        encoding="utf-8")

    def run_cli(self, *, check=False):
        return subprocess.run(
            [sys.executable, "-B", str(self.repo / "tools/content/build.py"),
             str(self.pack), *(["--check"] if check else [])],
            cwd=self.temp, capture_output=True, text=True, encoding="utf-8",
            timeout=30, check=False,
        )

    def build(self):
        result = self.run_cli()
        self.assertEqual(result.returncode, 0, result.stderr)
        return result

    def assert_failure(self, expected, *, check=False):
        result = self.run_cli(check=check)
        self.assertNotEqual(result.returncode, 0)
        self.assertIn(expected, result.stderr)
        self.assertNotIn("Traceback", result.stderr)
        return result

    def test_check_missing_creates_nothing(self):
        before = snapshot(self.repo)
        self.assert_failure("missing or stale", check=True)
        self.assertEqual(snapshot(self.repo), before)
        self.assertFalse((self.repo / "tests/.runtime_saves").exists())

    def test_first_build_marker_matches_generated_bytes(self):
        self.assertIn("CONTENT BUILD WRITTEN", self.build().stdout)
        marker = json.loads((self.output / MARKER).read_text(encoding="utf-8"))
        self.assertEqual(marker["pack_id"], PACK_ID)
        self.assertEqual(marker["format"], 1)
        expected = {
            "skills/resolve.tres", "classes/road_warden.tres",
            "characters/lin.tscn", "characters/guard.tscn",
            "chapters/first_watch.json", "events/watch_reinforcement.json",
            "dialogues/watch_warning.json"
        }
        self.assertEqual(expected, set(marker["sha256"]))
        actual = {f.relative_to(self.output).as_posix() for f in self.output.rglob("*") if f.is_file()}
        self.assertEqual(actual, set(marker["sha256"]) | {MARKER})
        for relative, digest in marker["sha256"].items():
            self.assertEqual(hashlib.sha256((self.output / relative).read_bytes()).hexdigest(), digest)

    def test_unchanged_build_and_check_never_rewrite(self):
        source_before = snapshot(self.pack)
        self.build()
        before = snapshot(self.output)
        self.assertIn("CONTENT BUILD UNCHANGED", self.build().stdout)
        matched = self.run_cli(check=True)
        self.assertEqual(matched.returncode, 0, matched.stderr)
        self.assertIn("CONTENT BUILD CHECK PASSED", matched.stdout)
        self.assertEqual(snapshot(self.output), before)
        self.assertEqual(snapshot(self.pack), source_before)

    def test_changed_input_is_stale_then_rebuilds(self):
        self.build()
        original = snapshot(self.output)
        data = self.read(CHARACTER)
        data["name"] = "林，新的名字"
        self.write(CHARACTER, data)
        self.assert_failure("missing or stale", check=True)
        self.assertEqual(snapshot(self.output), original)
        self.assertIn("CONTENT BUILD WRITTEN", self.build().stdout)
        self.assertNotEqual(snapshot(self.output), original)
        self.assertIn('unit_name = "林，新的名字"', (self.output / "characters/lin.tscn").read_text(encoding="utf-8"))
        self.assertEqual(self.run_cli(check=True).returncode, 0)

    def test_unknown_output_directory_is_preserved(self):
        self.output.mkdir(parents=True)
        (self.output / "manual.txt").write_text("user data", encoding="utf-8")
        before = snapshot(self.output)
        self.assert_failure("not owned")
        self.assertEqual(snapshot(self.output), before)

    def test_unknown_extra_file_is_preserved(self):
        self.build()
        (self.output / "manual.txt").write_text("user data", encoding="utf-8")
        before = snapshot(self.output)
        self.assert_failure("unknown output path")
        self.assert_failure("unknown output path", check=True)
        self.assertEqual(snapshot(self.output), before)

    def test_modified_or_missing_generated_file_is_not_replaced(self):
        self.build()
        target = self.output / "classes/road_warden.tres"
        original = target.read_bytes()
        target.write_bytes(original + b"\n# manual edit")
        self.assert_failure("changed or is incomplete")
        self.assertEqual(target.read_bytes(), original + b"\n# manual edit")
        target.unlink()
        self.assert_failure("changed or is incomplete")
        self.assertFalse(target.exists())

    def test_unknown_symlink_is_not_traversed(self):
        self.build()
        target = self.repo / "schemas"
        link = self.output / "manual_link"
        try:
            link.symlink_to(target, target_is_directory=True)
        except (OSError, NotImplementedError):
            self.skipTest("platform cannot create a directory symlink")
        before = snapshot(target)
        self.assert_failure("unsafe symbolic link or reparse point")
        self.assertTrue(link.is_symlink())
        self.assertEqual(snapshot(target), before)

    def test_parent_symlink_is_not_traversed(self):
        target = self.temp / "external"
        target.mkdir()
        (target / "untouched.txt").write_text("external", encoding="utf-8")
        link = self.repo / "tests/.runtime_saves"
        try:
            link.symlink_to(target, target_is_directory=True)
        except (OSError, NotImplementedError):
            self.skipTest("platform cannot create a directory symlink")
        before = snapshot(target)
        self.assert_failure("unsafe symbolic link or reparse point")
        self.assertTrue(link.is_symlink())
        self.assertEqual(snapshot(target), before)

    def test_owned_marker_cannot_reference_external_file(self):
        self.build()
        marker = self.output / MARKER
        data = json.loads(marker.read_text(encoding="utf-8"))
        data["sha256"]["../manual.txt"] = "0" * 64
        marker.write_text(json.dumps(data), encoding="utf-8")
        sentinel = self.output.parent / "manual.txt"
        sentinel.write_text("outside pack", encoding="utf-8")
        self.assert_failure("unexpected output ownership file entry")
        self.assertEqual(sentinel.read_text(encoding="utf-8"), "outside pack")

    def test_foreign_lock_is_never_removed(self):
        self.output.parent.mkdir(parents=True)
        lock = self.output.parent / f".{PACK_ID}.lock"
        lock.mkdir()
        self.assert_failure("another build or stale lock")
        self.assertTrue(lock.is_dir())
        self.assertFalse(self.output.exists())

    def test_invalid_source_never_changes_owned_output(self):
        self.build()
        before = snapshot(self.output)
        data = self.read(CHARACTER)
        data["inventory"] = ["invalid_alias"]
        self.write(CHARACTER, data)
        self.assert_failure("E_ALIAS")
        self.assertEqual(snapshot(self.output), before)

    def test_native_character_serialization_preserves_order_ids_and_string_escapes(self):
        manifest = self.read("manifest.json")
        manifest["resources"]["items"]["fe8_iron_sword"] = "data/items/fe8/iron_sword.tres"
        self.write("manifest.json", manifest)
        data = self.read(CHARACTER)
        name = '中文 "引号" \\斜线\n换行\t制表'
        data.update(name=name,
                    inventory=["legacy_iron_sword", "fe8_iron_sword", "legacy_iron_sword"],
                    weapon_ranks={"sword": "S", "bow": "B"},
                    weapon_xp={"sword": 31, "bow": 0})
        self.write(CHARACTER, data)
        self.build()
        scene = (self.output / "characters/lin.tscn").read_text(encoding="utf-8")
        self.assertIn(f"unit_name = {json.dumps(name, ensure_ascii=False)}", scene)
        self.assertIn('unit_id = &"lin"', scene)
        self.assertIn('res://data/items/weapon_iron_sword.tres', scene)
        self.assertIn('res://data/items/fe8/iron_sword.tres', scene)
        self.assertIn('inventory = Array[ExtResource("item_type")]([ExtResource("item_0"), ExtResource("item_1"), ExtResource("item_0")])', scene)
        self.assertIn("rank_sword = 5", scene)
        self.assertIn("rank_bow = 3", scene)
        self.assertIn("weapon_xp = {0: 31, 3: 0}", scene)
        self.assertIn("current_weapon = null", scene)

    def test_generated_class_opts_in_to_explicit_traits(self):
        self.build()
        content = (self.output / "classes/road_warden.tres").read_text(encoding="utf-8")
        self.assertIn("explicit_traits_only = true", content)
        self.assertIn('class_traits = Array[StringName]([&"swordsman"])', content)
        self.assertIn("growths_hp = 75", content)
        self.assertIn("cap_def_h = 20", content)
        native_script = (self.repo / "scripts/class_data.gd").read_text(encoding="utf-8")
        self.assertIn("@export var explicit_traits_only: bool = false", native_script)

    def test_normalized_descriptor_keeps_template_and_instance_ids_distinct(self):
        self.build()
        descriptor = json.loads((self.output / CHAPTER).read_text(encoding="utf-8"))
        self.assertEqual(descriptor["id"], "first_watch")
        self.assertEqual(descriptor["tileset"], "res://" + TILESET)
        self.assertEqual(len(descriptor["cells"]), 5)
        self.assertTrue(all(len(row) == 5 for row in descriptor["cells"]))
        self.assertEqual(descriptor["cells"][0][0], [0, 6, 0, 0])
        self.assertEqual(descriptor["cells"][1][1], [0, 0, 8, 0])
        units = {u["id"]: u for u in descriptor["units"]}
        self.assertEqual(set(units), {"lin_1", "guard_1", "guard_2"})
        prefix = f"res://{OUTPUT_PREFIX.as_posix()}/{PACK_ID}/characters/"
        self.assertEqual(units["lin_1"], dict(id="lin_1", scene_path=prefix+"lin.tscn",
                                                  team=0, cell=[0, 2], hidden=False))
        self.assertEqual(units["guard_1"]["scene_path"], prefix+"guard.tscn")
        self.assertEqual(units["guard_2"]["scene_path"], units["guard_1"]["scene_path"])
        self.assertEqual(units["guard_1"]["team"], 1)
        self.assertTrue(units["guard_2"]["hidden"])
        self.assertEqual(descriptor["events"], ["watch_reinforcement"])
        self.assertEqual(descriptor["objectives"], {"victory": "rout", "defeat": "loss_all_players"})

    def test_event_descriptor_resolves_item_alias_and_preserves_order(self):
        self.build()
        event = json.loads((self.output / "events/watch_reinforcement.json").read_text(encoding="utf-8"))
        self.assertEqual([op["type"] for op in event["actions"]],
                         ["dialogue", "reinforce", "give_item", "set_flag"])
        self.assertEqual(event["actions"][2],
                         {"type":"give_item","item_path":"res://data/items/fe8/vulnerary.tres","unit":"lin_1"})
        dialogue = json.loads((self.output / "dialogues/watch_warning.json").read_text(encoding="utf-8"))
        self.assertEqual(dialogue["lines"][0]["speaker"], "narrator")
        self.assertEqual(dialogue["lines"][1]["speaker"], "lin_1")

    def test_descriptor_resolves_actual_atlas_source_not_assumed_zero(self):
        path = self.repo / TILESET
        native = path.read_text(encoding="utf-8")
        self.assertIn('sources/0 = SubResource("Atlas0")', native)
        path.write_text(native.replace('sources/0 = SubResource("Atlas0")',
                                       'sources/7 = SubResource("Atlas0")'), encoding="utf-8")
        self.build()
        descriptor = json.loads((self.output / CHAPTER).read_text(encoding="utf-8"))
        self.assertTrue(all(tile[0] == 7 for row in descriptor["cells"] for tile in row))
        self.assertEqual(descriptor["cells"][1][1], [7, 0, 8, 0])


if __name__ == "__main__":
    unittest.main()

