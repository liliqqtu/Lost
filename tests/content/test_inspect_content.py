"""Read-only authoring inspector/catalog smoke and boundary checks."""
from __future__ import annotations

import json
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[2]
SAMPLE = ROOT / "examples/content/first_pack"
CLI = ROOT / "tools/content/inspect_content.py"


class InspectContentTests(unittest.TestCase):
    def run_cli(self, *args):
        return subprocess.run([sys.executable, "-B", str(CLI), *map(str, args)],
                              capture_output=True, encoding="utf-8", timeout=30)

    def result(self, *args):
        result = self.run_cli(*args)
        self.assertEqual(result.returncode, 0, result.stderr)
        return json.loads(result.stdout)

    def test_character_record_and_typed_references(self):
        data = self.result(SAMPLE, "character", "lin")
        self.assertEqual(data["source"], "characters/lin.json")
        self.assertEqual(data["record"]["id"], "lin")
        refs = {(x["to_kind"], x["to_id"]) for x in data["references"]}
        self.assertIn(("classes", "road_warden"), refs)
        self.assertIn(("skills", "resolve"), refs)
        self.assertIn(("items", "legacy_iron_sword"), refs)
        self.assertIn("first_watch", [x["from_id"] for x in data["referenced_by"]])

    def test_invalid_id_and_invalid_pack_never_return_partial_record(self):
        missing = self.run_cli(SAMPLE, "skill", "nonexistent")
        self.assertNotEqual(missing.returncode, 0)
        self.assertFalse(missing.stdout)
        self.assertIn("E_REF", missing.stderr)
        with tempfile.TemporaryDirectory() as tmp:
            pack = Path(tmp) / "pack"
            shutil.copytree(SAMPLE, pack)
            record = pack / "characters/lin.json"
            record.write_text("{}", encoding="utf-8")
            result = self.run_cli(pack, "character", "lin")
            self.assertNotEqual(result.returncode, 0)
            self.assertFalse(result.stdout)
            self.assertIn("E_SCHEMA", result.stderr)
            self.assertEqual(record.read_text(encoding="utf-8"), "{}")

    def test_catalog_preserves_duplicate_native_ids_and_omitted_defaults(self):
        data = self.result("catalog", "items", "--query", "iron_sword")
        paths = data["duplicate_native_ids"]["iron_sword"]
        self.assertIn("data/items/weapon_iron_sword.tres", paths)
        self.assertIn("data/items/fe8/iron_sword.tres", paths)
        items = {i["path"]: i for i in data["items"]}
        legacy = items["data/items/weapon_iron_sword.tres"]
        self.assertEqual(legacy["explicit_fields"]["might"], 5)
        self.assertNotIn("required_rank", legacy["explicit_fields"])
        self.assertEqual(items["data/items/fe8/iron_sword.tres"]["explicit_fields"]["required_rank"], 0)

    def test_catalog_actual_atlas_tile_ids(self):
        data = self.result("catalog", "tilesets", "--query", "chapter_2_tileset")
        tile_set = next(x for x in data["tilesets"] if x["path"] == "data/terrain/chapter_2_tileset.tres")
        tiles = {t["id"]: t for t in tile_set["tiles"]}
        self.assertEqual(tiles["fe8_fort_00_08"]["atlas"], [0, 0, 8, 0])
        self.assertEqual(tiles["fe8_fort_00_08"]["terrain_name"], "森林")
        self.assertEqual(tile_set["tile_count"], len(tiles))

    def test_catalog_does_not_follow_external_symlink(self):
        # Test the function against a tiny isolated repo, not actual assets.
        sys.path.insert(0, str(ROOT))
        from tools.content.inspect_content import catalog
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)/"repo"
            (root/"data/items").mkdir(parents=True)
            outside = Path(tmp)/"private.tres"
            outside.write_text('[gd_resource type="Resource" script_class="Item" format=3]\n\n[resource]\nitem_id = &"secret"\n', encoding="utf-8")
            try:
                (root/"data/items/link.tres").symlink_to(outside)
            except (OSError, NotImplementedError):
                self.skipTest("symlink unavailable")
            data = catalog(root, "items")
            self.assertEqual(data["items"], [])
            self.assertNotIn("secret", json.dumps(data))


if __name__ == "__main__":
    unittest.main()
