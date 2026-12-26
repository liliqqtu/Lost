"""P6.1 P2-03: native resources/scripts are part of runtime build identity."""
from __future__ import annotations

import hashlib
import json
from pathlib import Path
import shutil
import sys
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT))
from tools.content.build import BuildError, compile_pack

PACK = ROOT / "examples/content/nameless_banner"
ITEM = "data/items/weapon_iron_sword.tres"
WEAPON_SCRIPT = "scripts/weapon.gd"
MARKER = "content_build_manifest.json"


class NativeIdentityTests(unittest.TestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory(prefix="lost-native-identity-")
        self.addCleanup(folder.cleanup)
        self.repo = Path(folder.name) / "repo"
        self.repo.mkdir()
        shutil.copytree(ROOT / "schemas", self.repo / "schemas")
        manifest = json.loads((PACK / "manifest.json").read_text(encoding="utf-8"))
        paths = {p for group in manifest["resources"].values() for p in group.values()}
        # Not a manifest alias: Weapon is a transitive dependency of the item.
        paths.add(WEAPON_SCRIPT)
        for path in paths:
            target = self.repo / path
            target.parent.mkdir(parents=True, exist_ok=True)
            shutil.copy2(ROOT / path, target)
        self.output = self.repo / "content_runtime/nameless_banner"

    def build(self, *, check=False):
        output, _, changed = compile_pack(PACK, self.repo, runtime=True, check=check)
        self.assertEqual(output, self.output)
        self.marker = (self.output / MARKER).read_bytes()
        return hashlib.sha256(self.marker).hexdigest(), changed

    def test_item_might_change_invalidates_runtime_build(self):
        original_identity, changed = self.build()
        self.assertTrue(changed)
        data = json.loads(self.marker)
        self.assertEqual(data["format"], 2)
        item = self.repo / ITEM
        self.assertEqual(data["native_sha256"][ITEM], hashlib.sha256(item.read_bytes()).hexdigest())
        item.write_text(item.read_text(encoding="utf-8").replace("might = 5\n", "might = 50\n"),
                        encoding="utf-8")
        self.assertIn("might = 50\n", item.read_text(encoding="utf-8"))
        with self.assertRaisesRegex(BuildError, "missing or stale"):
            self.build(check=True)
        new_identity, changed = self.build()
        self.assertTrue(changed)
        self.assertNotEqual(original_identity, new_identity)
        self.assertEqual(data["sha256"], json.loads(self.marker)["sha256"])
        self.assertEqual(self.build(check=True), (new_identity, False))
        self.assertEqual(self.build(), (new_identity, False))

    def test_transitive_weapon_script_and_terrain_data(self):
        identity, _ = self.build()
        data = json.loads(self.marker)
        self.assertIn(WEAPON_SCRIPT, data["native_sha256"])
        script = self.repo / WEAPON_SCRIPT
        script.write_bytes(script.read_bytes() + b"\n# native dependency drift\n")
        with self.assertRaisesRegex(BuildError, "missing or stale"):
            self.build(check=True)
        newer, _ = self.build()
        self.assertNotEqual(identity, newer)
        terrain_path = next(key for key in data["native_sha256"] if key.endswith("_tileset.tres"))
        terrain = self.repo / terrain_path
        terrain.write_bytes(terrain.read_bytes() + b"\n")
        with self.assertRaisesRegex(BuildError, "missing or stale"):
            self.build(check=True)
        self.assertNotEqual(newer, self.build()[0])

    def test_v1_runtime_marker_allows_rebuild_not_check(self):
        identity, _ = self.build()
        marker = json.loads(self.marker)
        marker["format"] = 1
        del marker["native_sha256"]
        old = (json.dumps(marker, sort_keys=True, indent=2, ensure_ascii=False) + "\n").encode()
        (self.output / MARKER).write_bytes(old)
        with self.assertRaisesRegex(BuildError, "missing or stale"):
            self.build(check=True)
        rebuilt, changed = self.build()
        self.assertTrue(changed)
        self.assertEqual(rebuilt, identity)
        self.assertNotEqual(rebuilt, hashlib.sha256(old).hexdigest())

    def test_symlink_is_not_followed(self):
        self.build()
        item = self.repo / ITEM
        external = self.repo.parent / "outside.tres"
        external.write_bytes(item.read_bytes())
        item.unlink()
        try:
            item.symlink_to(external)
        except (OSError, NotImplementedError):
            self.skipTest("file symlink unavailable")
        # Validation or native dependency scan may reject this first.
        with self.assertRaises(BuildError):
            self.build()
        self.assertEqual(external.read_bytes(), (ROOT / ITEM).read_bytes())


if __name__ == "__main__":
    unittest.main()
