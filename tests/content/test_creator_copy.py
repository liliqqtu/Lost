"""Cloning must preserve author content without taking unrelated local files."""
from pathlib import Path
import json
import tempfile
import unittest
from unittest.mock import patch

from tools.content.validate import validate_pack
from tools.creator import sources
from tools.creator.assets import update
from tools.creator.workshop import Workshop

REPO = Path(__file__).resolve().parents[2]


class CopyCampaignTests(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.app = Workshop(REPO)
        self.app.root = Path(temp.name)
        self.original = self.app.root / "original"
        for relative, body in sources.snapshot(REPO / "examples/content/frost_bell").items():
            dest = self.original / relative
            dest.parent.mkdir(parents=True, exist_ok=True)
            dest.write_bytes(body)

    def test_copy_campaign_and_bound_media_only(self):
        update(self.app, dict(folder="original", action="import_media", revision=""),
               (REPO / "examples/media/dusk-cover.zip").read_bytes())
        before = sources.snapshot(self.original)
        for name in ("private.txt", "maps/draft.json", "media/unbound.png", "slot_1.json"):
            (self.original / name).write_bytes(b"private")
        copy = self.app.create("另一条路", "another_road", copy_from="original")
        self.assertEqual(sources.snapshot(self.original), before)
        self.assertEqual(validate_pack(copy, REPO), [])
        after = sources.snapshot(copy)
        manifest = json.loads(before.pop("manifest.json"))
        manifest.update(id="another_road", name="另一条路")
        self.assertEqual(json.loads(after.pop("manifest.json")), manifest)
        self.assertEqual(len(manifest["campaign"]["chapters"]), 3)
        self.assertEqual(before, after)
        self.assertEqual(update(self.app, dict(folder="original", action="media")),
                         {**update(self.app, dict(folder=copy.name, action="media")), "id": "frost_bell"})
        self.assertTrue((copy / "media/.gdignore").exists())
        for name in ("private.txt", "maps/draft.json", "media/unbound.png", "slot_1.json"):
            self.assertFalse((copy / name).exists())
        (copy / "maps/chain.json").write_bytes(b"edit")
        self.assertEqual((self.original / "maps/chain.json").read_bytes(), before["maps/chain.json"])

    def test_invalid_or_conflicting_source_never_publishes(self):
        target = self.app.root / "other"
        for key in ("frost_bell", "original", "../other"):
            with self.assertRaises(ValueError):
                self.app.create("副本", key, copy_from="original")
        before = sources.snapshot(self.original)
        with patch.object(sources, "snapshot", side_effect=[before, {}]):
            with self.assertRaisesRegex(ValueError, "重新加载"):
                self.app.create("副本", "other", copy_from="original")
        self.assertFalse(target.exists())
        (self.original / "maps/chain.json").write_text("{}")
        with self.assertRaises(ValueError):
            self.app.create("副本", "other", copy_from="original")
        self.assertEqual(list(self.app.root.iterdir()), [self.original])
