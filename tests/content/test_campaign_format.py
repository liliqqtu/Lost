"""P6 campaign authoring checks; all mutations and generated output are temporary."""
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
sys.path.insert(0, str(ROOT))
from tools.content.validate import validate_pack

FIRST = "chapters/first_watch.json"
SECOND = "chapters/last_watch.json"
TALK = "events/watch_recruit.json"
DIALOGUE = "dialogues/watch_warning.json"
TEST_PREFIX = "tests/.runtime_saves/content_build"
RUNTIME_PREFIX = "content_runtime"
MARKER = ".lost-content-build.json"
RUNTIME_MARKER = "content_build_manifest.json"


class CampaignFormatTests(unittest.TestCase):
    def setUp(self):
        temporary = tempfile.TemporaryDirectory(prefix="lost-campaign-format-")
        self.addCleanup(temporary.cleanup)
        self.temp = Path(temporary.name)
        self.pack = self.temp / "pack"
        shutil.copytree(SAMPLE, self.pack)
        first = self.read(FIRST)
        first["events"].append("watch_recruit")
        first["opening_dialogue"] = "watch_warning"
        self.write(FIRST, first)
        self.write(TALK, {
            "id": "watch_recruit", "once": True,
            "trigger": {"type": "talk", "actor": "lin_1", "target": "guard_1"},
            "conditions": [],
            "actions": [{"type": "dialogue", "dialogue": "watch_warning"},
                        {"type": "recruit", "unit": "guard_1"},
                        {"type": "set_flag", "scope": "story", "flag": "joined_guard", "value": True}],
        })
        self.write(SECOND, {
            "id": "last_watch", "name": "最后一哨", "map": "roadside", "units": [
                {"id": "lin_1", "character": "lin", "team": "player", "cell": [0, 2]},
                {"id": "guard_1", "character": "guard", "team": "player", "cell": [0, 0],
                 "requires_recruited": True},
                {"id": "guard_3", "character": "guard", "team": "enemy", "cell": [4, 2]},
            ], "events": [], "ending_dialogue": "watch_warning",
            "objectives": {"victory": "survive", "rounds": 2, "defeat": "loss_all_players"},
        })
        manifest = self.read("manifest.json")
        manifest["id"] = "campaign_format_test"
        # File registry order is not the timeline.
        manifest["content"]["chapters"] = [SECOND, FIRST]
        manifest["content"]["events"].append(TALK)
        manifest["campaign"] = {"chapters": ["first_watch", "last_watch"]}
        self.write("manifest.json", manifest)

    def read(self, name):
        return json.loads((self.pack / name).read_text(encoding="utf-8"))

    def write(self, name, record):
        path = self.pack / name
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(json.dumps(record, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")

    def change(self, name, path, value):
        record = self.read(name)
        node = record
        for key in path[:-1]:
            node = node[key]
        node[path[-1]] = value
        self.write(name, record)

    def issues(self):
        return validate_pack(self.pack, ROOT)

    def assert_issue(self, code, file, path=None):
        issues = self.issues()
        self.assertTrue(any(x.code == code and x.file == file and (path is None or x.path == path)
                            for x in issues), f"expected {code} {file}#{path}; got {issues}")

    def test_valid_campaign_and_old_standalone_pack(self):
        self.assertEqual(self.issues(), [])
        self.assertEqual(validate_pack(SAMPLE, ROOT), [])

    def test_order_missing_unknown_and_duplicate_ids(self):
        self.change("manifest.json", ["campaign", "chapters"], ["first_watch"])
        self.assert_issue("E_CAMPAIGN_ORDER", "manifest.json")
        self.change("manifest.json", ["campaign", "chapters"], ["first_watch", "missing"])
        self.assert_issue("E_CAMPAIGN_REF", "manifest.json", "/campaign/chapters/1")
        self.change("manifest.json", ["campaign", "chapters"], ["first_watch", "first_watch"])
        self.assert_issue("E_SCHEMA", "manifest.json")
        self.change("manifest.json", ["campaign", "chapters"], ["last_watch", "first_watch"])
        self.assert_issue("E_RECRUIT_GATE", SECOND, "/units/1/requires_recruited")

    def test_opening_ending_dialogue_reference_and_speaker_context(self):
        self.change(FIRST, ["opening_dialogue"], "unknown")
        self.assert_issue("E_REF", FIRST, "/opening_dialogue")
        self.change(FIRST, ["opening_dialogue"], "watch_warning")
        self.change(DIALOGUE, ["lines", 1, "speaker"], "guard_2")
        self.assert_issue("E_SPEAKER", DIALOGUE, "/lines/1/speaker")

    def test_dialogue_can_be_owned_only_by_opening_or_ending(self):
        self.write("dialogues/campaign_intro.json", {"id": "campaign_intro",
                   "lines": [{"speaker": "lin_1", "text": "继续前进。"}]})
        manifest = self.read("manifest.json")
        manifest["content"]["dialogues"].append("dialogues/campaign_intro.json")
        self.write("manifest.json", manifest)
        self.change(FIRST, ["opening_dialogue"], "campaign_intro")
        self.assertEqual(self.issues(), [])

    def test_required_recruit_cannot_be_first_chapter_or_nonplayer(self):
        self.change(FIRST, ["units", 0, "requires_recruited"], True)
        self.assert_issue("E_RECRUIT_GATE", FIRST, "/units/0/requires_recruited")
        self.change(FIRST, ["units", 0, "requires_recruited"], False)
        self.change(FIRST, ["units", 1, "requires_recruited"], True)
        self.assert_issue("E_RECRUIT_GATE", FIRST, "/units/1/requires_recruited")

    def test_required_recruit_needs_actual_prior_recruit_action(self):
        event = self.read(TALK)
        event["trigger"] = {"type": "turn_start", "turn": 2}
        event["actions"] = [{"type": "set_flag", "scope": "story", "flag": "not_recruited", "value": True}]
        self.write(TALK, event)
        self.assert_issue("E_RECRUIT_GATE", SECOND, "/units/1/requires_recruited")

    def test_earlier_recruit_cannot_be_unconditional_later(self):
        self.change(SECOND, ["units", 1, "requires_recruited"], False)
        self.assert_issue("E_RECRUIT_GATE", SECOND, "/units/1/requires_recruited")

    def test_conditional_player_alone_is_not_startable(self):
        chapter = self.read(SECOND)
        chapter["units"] = chapter["units"][1:]
        self.write(SECOND, chapter)
        self.assert_issue("E_TEAMS", SECOND, "/units")

    def test_stable_party_id_must_keep_template(self):
        self.change(SECOND, ["units", 0, "character"], "guard")
        self.assert_issue("E_PARTY_TEMPLATE", SECOND, "/units/0/character")
        self.change(SECOND, ["units", 0, "character"], "lin")
        self.change(SECOND, ["units", 1, "character"], "lin")
        self.assert_issue("E_PARTY_TEMPLATE", SECOND, "/units/1/character")
        self.assert_issue("E_RECRUIT_GATE", SECOND, "/units/1/requires_recruited")

    def test_party_id_cannot_become_nonplayer_later(self):
        self.change(SECOND, ["units", 1, "team"], "ally")
        self.change(SECOND, ["units", 1, "requires_recruited"], False)
        self.assert_issue("E_PARTY_TEAM", SECOND, "/units/1/team")

    def test_talk_checks_actor_target_and_order(self):
        self.change(TALK, ["trigger", "actor"], "guard_1")
        self.assert_issue("E_TALK_TEAM", TALK, "/trigger/actor")
        self.change(TALK, ["trigger", "actor"], "lin_1")
        self.change(TALK, ["trigger", "target"], "unknown_target")
        self.assert_issue("E_UNIT", TALK, "/trigger/target")
        self.change(TALK, ["trigger", "target"], "guard_1")
        event = self.read(TALK)
        event["actions"] = [event["actions"][1], event["actions"][0], event["actions"][2]]
        self.write(TALK, event)
        self.assert_issue("E_TALK_ORDER", TALK, "/actions/0")
        self.assert_issue("E_TALK_ORDER", TALK, "/actions/1")

    def test_talk_only_recruits_its_target(self):
        self.change(TALK, ["actions", 1, "unit"], "guard_2")
        self.assert_issue("E_TALK_RECRUIT", TALK, "/actions")
        self.assert_issue("E_RECRUIT_TARGET", TALK, "/actions/1/unit")

    def test_turn_start_recruit_and_visible_target(self):
        self.change(TALK, ["trigger"], {"type": "turn_start", "turn": 2})
        self.assertEqual(self.issues(), [])
        self.change(FIRST, ["units", 1, "hidden"], True)
        self.assert_issue("E_RECRUIT_TARGET", TALK, "/actions/1/unit")

    def test_survive_and_seize_schema_and_map_checks(self):
        self.change(SECOND, ["objectives"], {"victory": "survive", "defeat": "loss_all_players"})
        self.assert_issue("E_SCHEMA", SECOND)
        self.change(SECOND, ["objectives"], {"victory": "rout", "defeat": "loss_all_players", "rounds": 2})
        self.assert_issue("E_SCHEMA", SECOND)
        self.change(SECOND, ["objectives"], {"victory": "survive", "defeat": "loss_all_players", "rounds": 100})
        self.assert_issue("E_SCHEMA", SECOND, "/objectives/rounds")
        self.change(SECOND, ["objectives"], {"victory": "seize", "defeat": "loss_all_players", "cell": [99, 99]})
        self.assert_issue("E_BOUNDS", SECOND, "/objectives/cell")
        self.change(SECOND, ["objectives", "cell"], [2, 4])
        self.assertEqual(self.issues(), [])
        self.change("maps/roadside.json", ["rows", 4, 2], "fe8_fort_03_13")
        self.assert_issue("E_TERRAIN", SECOND, "/objectives/cell")

    def _repo_copy(self):
        repo = self.temp / "repository"
        repo.mkdir()
        for directory in ("tools/content", "schemas", "data/skills"):
            shutil.copytree(ROOT / directory, repo / directory,
                            ignore=shutil.ignore_patterns("__pycache__", "*.pyc"))
        manifest = self.read("manifest.json")
        for relative in {path for group in manifest["resources"].values() for path in group.values()}:
            target = repo / relative
            target.parent.mkdir(parents=True, exist_ok=True)
            shutil.copy2(ROOT / relative, target)
        (repo / "tests").mkdir()
        return repo

    def _build(self, repo, *args, pack=None):
        return subprocess.run([sys.executable, "-B", str(repo/"tools/content/build.py"),
                               str(pack or self.pack), *args], cwd=self.temp,
                              encoding="utf-8", capture_output=True, timeout=30)

    def test_runtime_mode_build_check_and_ownership(self):
        repo = self._repo_copy()
        check = self._build(repo, "--runtime", "--check")
        self.assertNotEqual(check.returncode, 0)
        self.assertFalse((repo/RUNTIME_PREFIX).exists())
        self.assertNotEqual(self._build(repo, "--runtime", pack=SAMPLE).returncode, 0)
        self.assertFalse((repo/RUNTIME_PREFIX).exists())
        result = self._build(repo, "--runtime")
        self.assertEqual(result.returncode, 0, result.stderr)
        result = self._build(repo, "--runtime", "--check")
        self.assertEqual(result.returncode, 0, result.stderr)
        output = repo / RUNTIME_PREFIX / "campaign_format_test"
        descriptor = json.loads((output/"campaign.json").read_text(encoding="utf-8"))
        self.assertEqual(descriptor, {"id": "campaign_format_test", "name": self.read("manifest.json")["name"],
                                      "chapters": ["first_watch", "last_watch"]})
        mark = json.loads((output/RUNTIME_MARKER).read_text(encoding="utf-8"))
        self.assertFalse((output/MARKER).exists())
        self.assertNotIn(RUNTIME_MARKER, mark["sha256"])
        self.assertEqual(mark["sha256"]["campaign.json"], hashlib.sha256((output/"campaign.json").read_bytes()).hexdigest())
        chapter = json.loads((output/SECOND).read_text(encoding="utf-8"))
        guard = chapter["units"][1]
        self.assertEqual(guard["character"], "guard")
        self.assertTrue(guard["requires_recruited"])
        self.assertEqual(guard["scene_path"], "res://content_runtime/campaign_format_test/characters/guard.tscn")
        self.assertEqual(chapter["ending_dialogue"], "watch_warning")
        self.assertEqual(chapter["objectives"], {"victory": "survive", "rounds": 2, "defeat": "loss_all_players"})
        talk = json.loads((output/TALK).read_text(encoding="utf-8"))
        self.assertEqual(talk["trigger"], self.read(TALK)["trigger"])
        self.assertEqual(talk["actions"][1], {"type": "recruit", "unit": "guard_1"})
        scene = (output/"characters/lin.tscn").read_text(encoding="utf-8")
        self.assertIn("res://content_runtime/campaign_format_test/classes/road_warden.tres", scene)
        self.assertIn("res://content_runtime/campaign_format_test/skills/resolve.tres", scene)
        result = self._build(repo)
        self.assertEqual(result.returncode, 0, result.stderr)
        test_output = repo/TEST_PREFIX/"campaign_format_test"
        self.assertTrue((test_output/MARKER).is_file())
        self.assertFalse((test_output/RUNTIME_MARKER).exists())
        test_chapter = json.loads((test_output/SECOND).read_text(encoding="utf-8"))
        self.assertEqual(test_chapter["units"][1]["scene_path"], "res://tests/.runtime_saves/content_build/campaign_format_test/characters/guard.tscn")
        (output/"manual.txt").write_text("untouched", encoding="utf-8")
        result = self._build(repo, "--runtime")
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("unknown output path", result.stderr)
        self.assertEqual((output/"manual.txt").read_text(encoding="utf-8"), "untouched")

    def test_runtime_symlink_output_refused(self):
        repo = self._repo_copy()
        elsewhere = self.temp/"external"
        elsewhere.mkdir()
        try:
            (repo/RUNTIME_PREFIX).symlink_to(elsewhere, target_is_directory=True)
        except (OSError, NotImplementedError):
            self.skipTest("directory symlink unavailable")
        result = self._build(repo, "--runtime")
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("unsafe symbolic link", result.stderr)
        self.assertEqual(list(elsewhere.iterdir()), [])


if __name__ == "__main__":
    unittest.main()
