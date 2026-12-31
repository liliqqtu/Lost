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
        self.base = json.dumps(self.data)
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

    def test_read_only_dialogue_requires_current_chapter_and_revision(self):
        request = dict(self.request, action="read_dialogue", dialogue="watch_warning",
                       revision=self.view["revision"])
        script = editor.edit(self.app, request)
        self.assertEqual(script["file"], "dialogues/watch_warning.json")
        self.assertEqual(script["lines"], json.loads(self.before[script["file"]])["lines"])
        for dialogue in ("../other", "not_referenced"):
            with self.assertRaisesRegex(ValueError, "不属于"):
                editor.edit(self.app, dict(request, dialogue=dialogue))
        self.assertEqual(editor.snapshot(self.pack), self.before)
        with self.assertRaisesRegex(ValueError, "源文件已变化"):
            editor.edit(self.app, dict(request, revision="old"))

    def test_opening_and_ending_dialogue_are_chapter_scoped(self):
        graph = editor.validate_snapshot(REPO, self.before)
        chapter = graph["registry"]["chapters"]["first_watch"]
        chapter["events"] = []
        with self.assertRaisesRegex(ValueError, "不属于"):
            editor.read_dialogue(graph, "first_watch", "watch_warning")
        for key in ("opening_dialogue", "ending_dialogue"):
            chapter[key] = "watch_warning"
            self.assertEqual(editor.read_dialogue(graph, "first_watch", "watch_warning")["lines"][0]["speaker"],
                             "narrator")
            del chapter[key]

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

    def merge(self, **changes):
        request = dict(self.request, action="merge_map", campaign=self.pack.name, board="roadside",
                       tileset="fort", base=self.base, patch=json.dumps(self.data))
        request.update(changes)
        return editor.edit(self.app, request)

    def change_disk(self, name, change):
        doc = json.loads(self.before[name])
        change(doc)
        (self.pack / name).write_bytes(editor.encode(doc))

    def test_merge_independent_edits_and_save(self):
        self.data["units"][0]["cell"] = [1, 2]
        self.data["rows"][0][0] = "fe8_fort_00_08"
        self.data["turns"]["watch_reinforcement"] = 4
        self.change_disk("maps/roadside.json", lambda m: m["rows"][0].__setitem__(1, "fe8_fort_00_08"))

        def external(chapter):
            chapter["units"][1]["cell"] = [3, 2]
            chapter["units"].reverse()
            chapter["objectives"] = dict(victory="survive", rounds=5, defeat="loss_all_players")

        self.change_disk("chapters/first_watch.json", external)
        disk = editor.snapshot(self.pack)
        result = self.merge()
        self.assertEqual(editor.snapshot(self.pack), disk)
        merged = result["merged"]
        self.assertEqual(merged["rows"][0][:2], ["fe8_fort_00_08"] * 2)
        self.assertEqual(merged["objective"]["rounds"], 5)
        self.assertEqual([u["cell"] for u in merged["units"]], [[4, 4], [3, 2], [1, 2]])
        self.assertEqual(merged["turns"]["watch_reinforcement"], 4)
        self.assertEqual(result["chapter"]["units"][-1]["cell"], [0, 2])
        save = dict(self.request, action="save_map", revision=result["revision"], patch=json.dumps(merged))
        editor.edit(self.app, save)
        with self.assertRaises(editor.StaleDraft):
            editor.edit(self.app, save)
        self.assertEqual(self.merge()["merged"], merged)

    def test_merge_conflicts_leave_disk_untouched(self):
        self.data["units"][0]["cell"] = [1, 2]
        self.data["turns"]["watch_reinforcement"] = 4
        self.change_disk("chapters/first_watch.json", lambda c: c["units"][0].update(cell=[2, 2]))
        self.change_disk("events/watch_reinforcement.json", lambda e: e["trigger"].update(turn=3))
        disk = editor.snapshot(self.pack)
        with self.assertRaisesRegex(ValueError, "单位 lin_1.*事件 watch_reinforcement"):
            self.merge()
        self.assertEqual(editor.snapshot(self.pack), disk)

    def test_merge_detects_occupied_cell_and_changed_identity(self):
        self.data["units"][0]["cell"] = [1, 2]
        self.change_disk("chapters/first_watch.json", lambda c: c["units"][1].update(cell=[1, 2]))
        disk = editor.snapshot(self.pack)
        with self.assertRaisesRegex(ValueError, "E_OCCUPIED"):
            self.merge()
        for key in ("campaign", "board", "tileset"):
            with self.assertRaisesRegex(ValueError, "ID 已更换"):
                self.merge(**{key: "different"})
        self.assertEqual(editor.snapshot(self.pack), disk)

    def test_merge_tile_conflict_and_resize(self):
        self.data["rows"][0][0] = "local"
        base = json.loads(self.base)
        base["rows"][0][0] = "old"
        with self.assertRaisesRegex(ValueError, r"地形 \[0,0\]"):
            self.merge(base=json.dumps(base))
        self.data["rows"].append(self.data["rows"][-1])
        with self.assertRaisesRegex(ValueError, "地图尺寸"):
            self.merge(base=json.dumps(base))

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
