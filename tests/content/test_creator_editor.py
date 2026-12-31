"""P9 round trips, stale draft detection, and file publication failures."""
from pathlib import Path
import json
import tempfile
import unittest
from unittest.mock import patch

from tools.creator import editor
from tools.creator.workshop import Workshop
from tools.content.new import create_pack

REPO = Path(__file__).resolve().parents[2]


class MapEditorTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.temp = tempfile.TemporaryDirectory()
        cls.addClassCleanup(cls.temp.cleanup)
        cls.app = Workshop(REPO)
        cls.app.root = Path(cls.temp.name)
        cls.pack = create_pack(REPO, cls.app.root, "editor_test", "渡口")
        cls.before = editor.snapshot(cls.pack)
        cls.request = dict(folder=cls.pack.name, chapter="first_watch")
        cls.view = editor.edit(cls.app, dict(cls.request, action="map"))

    def setUp(self):
        self.data = dict(rows=self.view["board"]["rows"], units=self.view["chapter"]["units"],
                         objective=self.view["chapter"]["objectives"], turns={"watch_reinforcement": 2})
        self.data = json.loads(json.dumps(self.data))
        self.addCleanup(self.reset)

    def reset(self):
        for key, body in self.before.items():
            path = self.pack / key
            if path.read_bytes() != body:
                path.write_bytes(body)

    def save(self):
        return editor.edit(self.app, dict(self.request, action="save_map", revision=self.view["revision"],
                                           patch=json.dumps(self.data)))

    def test_atlas_and_noop(self):
        self.assertTrue(self.view["png"].startswith("iVBOR"))
        self.assertEqual(self.view["tiles"]["fe8_fort_06_00"]["x"], 6)
        self.assertFalse(self.save()["changed"])
        self.assertEqual(self.before, editor.snapshot(self.pack))

    def test_round_trip(self):
        self.data["rows"][0][0] = "fe8_fort_00_08"
        self.data["rows"].append(self.data["rows"][-1][:])
        self.data["units"][0]["cell"] = [1, 2]
        self.data["units"].append(dict(id="extra", team="enemy", character="guard", cell=[3, 5]))
        self.data["objective"] = dict(victory="seize", cell=[0, 1], defeat="loss_all_players")
        self.data["turns"]["watch_reinforcement"] = 3
        result = self.save()
        after = editor.snapshot(self.pack)
        self.assertEqual(set(result["changed"]), {"maps/roadside.json", "chapters/first_watch.json",
                                                  "events/watch_reinforcement.json"})
        self.assertEqual(editor.revision(after), result["revision"])
        for path in set(after) - set(result["changed"]):
            self.assertEqual(after[path], self.before[path])
        event = "events/watch_reinforcement.json"
        expected = json.loads(self.before[event])
        expected["trigger"]["turn"] = 3
        self.assertEqual(json.loads(after[event]), expected)
        chapter = json.loads(after["chapters/first_watch.json"])
        self.assertEqual(chapter["units"], self.data["units"])
        self.assertEqual(chapter["objectives"], self.data["objective"])
        self.assertEqual(json.loads(after["maps/roadside.json"])["rows"], self.data["rows"])

    def test_invalid_draft_leaves_all_sources_intact(self):
        self.data["units"][0]["cell"] = [4, 2]
        self.data["turns"]["watch_reinforcement"] = 3
        with self.assertRaisesRegex(ValueError, "E_OCCUPIED"):
            self.save()
        self.assertEqual(editor.snapshot(self.pack), self.before)

    def test_rejects_other_events(self):
        self.data["turns"]["../x"] = 2
        with self.assertRaisesRegex(ValueError, "不属于"):
            self.save()

    def test_external_edit_wins(self):
        path = self.pack / "manifest.json"
        edited = self.before["manifest.json"] + b"\n"
        path.write_bytes(edited)
        with self.assertRaisesRegex(ValueError, "重新加载"):
            self.save()
        self.assertEqual(path.read_bytes(), edited)

    def test_mid_save_rollback(self):
        original = editor.replace_file
        calls = []

        def interrupt(target, data):
            calls.append(target)
            if len(calls) == 2:
                raise OSError("locked")
            original(target, data)

        after = {k: v + b" " for k, v in self.before.items()}
        with patch.object(editor, "replace_file", side_effect=interrupt):
            with self.assertRaisesRegex(ValueError, "locked"):
                editor.publish(REPO, self.pack, self.before, after)
        self.assertEqual(len(calls), 3)
        self.assertEqual(editor.snapshot(self.pack), self.before)
