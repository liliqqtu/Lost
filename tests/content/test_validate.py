"""P1 content-pack acceptance tests. Every mutation is confined to a temporary copy."""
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
CLI = ROOT / "tools/content/validate.py"

# Support unittest discovery launched from another working directory.
sys.path.insert(0, str(ROOT))
from tools.content.validate import ID_RE, validate_pack


MANIFEST = "manifest.json"
CHARACTER = "characters/lin.json"
CLASS = "classes/road_warden.json"
SKILL = "skills/resolve.json"
MAP = "maps/roadside.json"
CHAPTER = "chapters/first_watch.json"
EVENT = "events/watch_reinforcement.json"
DIALOGUE = "dialogues/watch_warning.json"


def snapshot(root: Path) -> dict:
    """Compare written bytes and filesystem entries, but not read-access times."""
    return {
        p.relative_to(root).as_posix(): (
            hashlib.sha256(p.read_bytes()).hexdigest(),
            p.stat().st_mtime_ns,
        ) if p.is_file() else "<dir>"
        for p in sorted(root.rglob("*"))
    }


class ValidateContentTests(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.temp = Path(tmp.name)
        self.pack = self.temp / "first_pack"
        shutil.copytree(SAMPLE, self.pack)

    def read(self, relative):
        return json.loads((self.pack / relative).read_text(encoding="utf-8"))

    def write(self, relative, record):
        path = self.pack / relative
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(json.dumps(record, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")

    def change(self, relative, path, value):
        record = self.read(relative)
        obj = record
        for component in path[:-1]:
            obj = obj[component]
        obj[path[-1]] = value
        self.write(relative, record)

    def issues(self):
        return validate_pack(self.pack, ROOT)

    def assert_issue(self, code, file, path=None):
        issues = self.issues()
        found = [
            issue for issue in issues
            if issue.code == code and issue.file == file and (path is None or issue.path == path)
        ]
        self.assertTrue(found, f"expected {code} {file}#{path}; got {issues!r}")
        return found[0]

    def run_cli(self):
        return subprocess.run(
            [sys.executable, str(CLI), str(self.pack)],
            cwd=self.temp, capture_output=True, text=True, encoding="utf-8", timeout=30,
            check=False,
        )

    def test_valid_pack_and_cli_are_read_only_and_deterministic(self):
        source_before = snapshot(SAMPLE)
        copy_before = snapshot(self.pack)
        self.assertEqual(self.issues(), [])
        self.assertEqual(self.issues(), [])
        first, second = self.run_cli(), self.run_cli()
        self.assertEqual(first.returncode, 0, first.stderr)
        self.assertIn("CONTENT VALIDATION PASSED", first.stdout)
        self.assertEqual((first.returncode, first.stdout, first.stderr),
                         (second.returncode, second.stdout, second.stderr))
        self.assertEqual(snapshot(self.pack), copy_before)
        self.assertEqual(snapshot(SAMPLE), source_before)

    def test_invalid_cli_has_nonzero_and_stable_actionable_diagnostics(self):
        self.change(CHARACTER, ["class"], "unknown_class")
        self.change(CHAPTER, ["map"], "unknown_map")
        before = snapshot(self.pack)
        a, b = self.run_cli(), self.run_cli()
        self.assertEqual(a.returncode, 1)
        self.assertIn("E_REF characters/lin.json#/class:", a.stderr)
        self.assertIn("E_REF chapters/first_watch.json#/map:", a.stderr)
        self.assertIn("VALIDATION FAILED", a.stderr)
        self.assertEqual((a.returncode, a.stdout, a.stderr),
                         (b.returncode, b.stdout, b.stderr))
        self.assertEqual(snapshot(self.pack), before)

    def test_unknown_character_class(self):
        self.change(CHARACTER, ["class"], "missing_class")
        self.assert_issue("E_REF", CHARACTER, "/class")

    def test_unknown_skill(self):
        self.change(CLASS, ["skills"], ["missing_skill"])
        self.assert_issue("E_REF", CLASS, "/skills/0")

    def test_unknown_instance_character(self):
        self.change(CHAPTER, ["units", 0, "character"], "missing_character")
        self.assert_issue("E_REF", CHAPTER, "/units/0/character")

    def test_unknown_map_reference(self):
        self.change(CHAPTER, ["map"], "missing_map")
        self.assert_issue("E_REF", CHAPTER, "/map")

    def test_unknown_item_alias(self):
        self.change(CHARACTER, ["inventory", 0], "missing_item")
        self.assert_issue("E_ALIAS", CHARACTER, "/inventory/0")

    def test_bag_limit(self):
        self.change(CHARACTER, ["inventory"], ["vulnerary"] * 6)
        self.assert_issue("E_SCHEMA", CHARACTER, "/inventory")

    def test_negative_stat(self):
        self.change(CHARACTER, ["stats", "str"], -1)
        self.assert_issue("E_SCHEMA", CHARACTER, "/stats/str")

    def test_initial_stat_exceeds_class_cap(self):
        self.change(CHARACTER, ["stats", "max_hp"], 41)
        self.assert_issue("E_CAP", CHARACTER, "/stats/max_hp")

    def test_invalid_growth(self):
        self.change(CLASS, ["growths", "str"], 101)
        self.assert_issue("E_SCHEMA", CLASS, "/growths/str")

    def test_invalid_weapon_rank(self):
        self.change(CHARACTER, ["weapon_ranks", "sword"], "SS")
        self.assert_issue("E_SCHEMA", CHARACTER, "/weapon_ranks/sword")

    def test_experience_exceeds_rank_cap(self):
        self.change(CHARACTER, ["weapon_ranks", "sword"], "E")
        self.change(CHARACTER, ["weapon_xp", "sword"], 50)
        self.assert_issue("E_WEXP", CHARACTER, "/weapon_xp/sword")

    def test_invalid_id(self):
        self.change(CHARACTER, ["id"], "Invalid ID")
        self.assert_issue("E_SCHEMA", CHARACTER, "/id")

    def test_trailing_newline_id_rejected(self):
        self.change(CHARACTER, ["id"], "lin\n")
        self.assert_issue("E_SCHEMA", CHARACTER, "/id")

    def test_p61_portable_ids_agree_in_every_schema_and_python(self):
        from jsonschema import Draft202012Validator

        invalid = ["con", "prn", "aux", "nul", *[f"com{i}" for i in range(1, 10)],
                   *[f"lpt{i}" for i in range(1, 10)], "Upper", "a\n", "a b", "a" * 65]
        valid = ["a", "a" * 64, "aux_", "conrad", "com0", "com10", "lpt10"]
        for value in invalid + valid:
            with self.subTest(python=value):
                self.assertEqual(bool(ID_RE.fullmatch(value)), value in valid)

        def id_patterns(node):
            if isinstance(node, dict):
                pattern = node.get("pattern", "")
                if "[a-z][a-z0-9_]" in pattern:
                    yield pattern
                for child in node.values():
                    yield from id_patterns(child)
            elif isinstance(node, list):
                for child in node:
                    yield from id_patterns(child)

        for schema_path in sorted((ROOT / "schemas").glob("*.schema.json")):
            schema = json.loads(schema_path.read_text(encoding="utf-8"))
            patterns = list(id_patterns(schema))
            self.assertTrue(patterns, schema_path.name)
            for pattern in patterns:
                validator = Draft202012Validator({"type": "string", "pattern": pattern})
                for value in invalid + valid:
                    with self.subTest(schema=schema_path.name, value=value):
                        self.assertEqual(validator.is_valid(value), value in valid)

    def test_p61_aux_visible_enemy_fails_before_campaign_build(self):
        manifest = self.read(MANIFEST)
        manifest["campaign"] = {"chapters": ["first_watch"]}
        self.write(MANIFEST, manifest)
        self.change(CHAPTER, ["units", 1, "id"], "aux")
        self.assert_issue("E_SCHEMA", CHAPTER, "/units/1/id")

    def test_p61_reserved_pack_alias_and_event_flag_rejected(self):
        cases = [
            (MANIFEST, ["id"], "con"),
            (MANIFEST, ["resources", "items"], {"nul": "data/items/weapon_iron_sword.tres"}),
            (EVENT, ["actions", 3, "flag"], "lpt9"),
            (EVENT, ["conditions"], [{"type": "flag_equals", "scope": "story", "flag": "com1", "value": False}]),
        ]
        for file, path, value in cases:
            original = self.read(file)
            try:
                with self.subTest(file=file, path=path):
                    self.change(file, path, value)
                    self.assert_issue("E_SCHEMA", file)
            finally:
                self.write(file, original)

    def test_p61_nonreserved_near_matches_remain_valid_authoring_ids(self):
        manifest = self.read(MANIFEST)
        manifest["id"] = "conrad"
        manifest["campaign"] = {"chapters": ["first_watch"]}
        self.write(MANIFEST, manifest)
        self.change(CHAPTER, ["units", 1, "id"], "aux_")
        self.change(EVENT, ["actions", 3, "flag"], "lpt10")
        self.assertEqual(self.issues(), [])

    def test_integral_float_coordinate_rejected(self):
        self.change(CHAPTER, ["units", 0, "cell", 0], 0.0)
        self.assert_issue("E_SCHEMA", CHAPTER, "/units/0/cell/0")

    def test_boolean_stat_rejected(self):
        self.change(CHARACTER, ["stats", "str"], True)
        self.assert_issue("E_SCHEMA", CHARACTER, "/stats/str")

    def test_filename_matches_record_id(self):
        self.change(CHARACTER, ["id"], "different")
        self.assert_issue("E_FILE_ID", CHARACTER, "/id")

    def test_duplicate_id_in_distinct_files(self):
        copy = "characters/duplicate/lin.json"
        self.write(copy, self.read(CHARACTER))
        manifest = self.read(MANIFEST)
        manifest["content"]["characters"].append(copy)
        self.write(MANIFEST, manifest)
        self.assert_issue("E_DUPLICATE_ID", copy, "/id")

    def test_duplicate_file_across_categories(self):
        self.change(MANIFEST, ["content", "classes"], [CLASS, CHARACTER])
        self.assert_issue("E_DUPLICATE_FILE", MANIFEST, "/content/classes/1")

    def test_unknown_field_rejected(self):
        self.change(CHARACTER, ["arbitrary_script"], "print(123)")
        issue = self.assert_issue("E_SCHEMA", CHARACTER, "")
        self.assertIn("arbitrary_script", issue.message)

    def test_nonfinite_json_rejected(self):
        record = self.read(CHARACTER)
        record["stats"]["str"] = float("nan")
        self.write(CHARACTER, record)  # Deliberately produces invalid JSON.
        issue = self.assert_issue("E_CONTENT_FILE", MANIFEST, "/content/characters/0")
        self.assertIn("non-finite", issue.message)

    def test_overflowing_json_number_rejected(self):
        path = self.pack / CHARACTER
        raw = path.read_text(encoding="utf-8")
        path.write_text(raw.replace('"str": 6', '"str": 1e999', 1), encoding="utf-8")
        issue = self.assert_issue("E_CONTENT_FILE", MANIFEST, "/content/characters/0")
        self.assertIn("non-finite", issue.message)

    def test_duplicate_json_members_rejected(self):
        p = self.pack / CHARACTER
        raw = p.read_text(encoding="utf-8")
        p.write_text(raw.replace('"id": "lin"', '"id": "lin", "id": "lin"', 1), encoding="utf-8")
        issue = self.assert_issue("E_CONTENT_FILE", MANIFEST, "/content/characters/0")
        self.assertIn("duplicate JSON member", issue.message)

    def test_content_dotdot_path_is_rejected_even_if_file_exists(self):
        shutil.copy2(self.pack / CHARACTER, self.temp / "lin.json")
        self.change(MANIFEST, ["content", "characters", 0], "../lin.json")
        self.assert_issue("E_CONTENT_FILE", MANIFEST, "/content/characters/0")

    def test_case_mismatched_content_path_rejected(self):
        self.change(MANIFEST, ["content", "characters", 0], "characters/Lin.json")
        self.assert_issue("E_CONTENT_FILE", MANIFEST, "/content/characters/0")

    def test_resource_path_traversal_rejected(self):
        self.change(MANIFEST, ["resources", "items", "vulnerary"], "data/items/../items/fe8/vulnerary.tres")
        self.assert_issue("E_RESOURCE_FILE", MANIFEST, "/resources/items/vulnerary")

    def test_symlink_rejected_even_if_target_exists_inside_pack(self):
        source = self.pack / CHARACTER
        real = source.with_name("real.json")
        source.rename(real)
        try:
            source.symlink_to(real)
        except (OSError, NotImplementedError) as exc:
            self.skipTest(f"symbolic links unavailable: {exc}")
        issue = self.assert_issue("E_CONTENT_FILE", MANIFEST, "/content/characters/0")
        self.assertIn("symbolic links", issue.message)

    def test_invalid_resource_alias_syntax(self):
        self.change(MANIFEST, ["resources", "tilesets", "Invalid alias"], "data/terrain/chapter_2_tileset.tres")
        self.assert_issue("E_SCHEMA", MANIFEST)

    def test_unknown_tileset_alias(self):
        self.change(MAP, ["tileset"], "missing_tileset")
        self.assert_issue("E_ALIAS", MAP, "/tileset")

    def test_ragged_map(self):
        record = self.read(MAP)
        record["rows"][1].pop()
        self.write(MAP, record)
        self.assert_issue("E_RECT", MAP, "/rows/1")

    def test_unknown_tile(self):
        self.change(MAP, ["rows", 1, 2], "not_in_atlas")
        self.assert_issue("E_TILE", MAP, "/rows/1/2")

    def test_unit_outside_map(self):
        self.change(CHAPTER, ["units", 0, "cell"], [5, 0])
        self.assert_issue("E_BOUNDS", CHAPTER, "/units/0/cell")

    def test_unit_on_blocked_terrain(self):
        # fe8_fort_03_13 has terrain Name=墙壁, not a walkable tile.
        self.change(MAP, ["rows", 2, 0], "fe8_fort_03_13")
        self.assert_issue("E_TERRAIN", CHAPTER, "/units/0/cell")

    def test_duplicate_placement_including_hidden_unit(self):
        self.change(CHAPTER, ["units", 2, "cell"], [4, 2])
        self.assert_issue("E_OCCUPIED", CHAPTER, "/units/2/cell")

    def test_duplicate_instance_id(self):
        self.change(CHAPTER, ["units", 1, "id"], "lin_1")
        self.assert_issue("E_INSTANCE", CHAPTER, "/units/1/id")

    def test_missing_visible_enemy(self):
        self.change(CHAPTER, ["units", 1, "hidden"], True)
        self.assert_issue("E_TEAMS", CHAPTER, "/units")

    def test_unknown_event_reference(self):
        self.change(CHAPTER, ["events", 0], "missing_event")
        self.assert_issue("E_REF", CHAPTER, "/events/0")

    def test_orphaned_event(self):
        self.change(CHAPTER, ["events"], [])
        self.assert_issue("E_OWNER", EVENT, "/id")

    def test_event_cannot_have_two_chapter_owners(self):
        record = self.read(CHAPTER)
        record["id"] = "second_watch"
        other = "chapters/second_watch.json"
        self.write(other, record)
        manifest = self.read(MANIFEST)
        manifest["content"]["chapters"].append(other)
        self.write(MANIFEST, manifest)
        self.assert_issue("E_OWNER", EVENT, "/id")

    def test_reinforcement_must_use_hidden_instance(self):
        self.change(CHAPTER, ["units", 2, "hidden"], False)
        self.assert_issue("E_REINFORCE", EVENT, "/actions/1/unit")

    def test_duplicate_reinforcement_of_same_instance(self):
        record = self.read(EVENT)
        record["actions"].append({"type": "reinforce", "unit": "guard_2"})
        self.write(EVENT, record)
        self.assert_issue("E_REINFORCE", EVENT, "/actions/4/unit")

    def test_event_unit_reference_cannot_use_character_template_id(self):
        self.change(EVENT, ["actions", 1, "unit"], "guard")
        self.assert_issue("E_UNIT", EVENT, "/actions/1/unit")

    def test_dialogue_speaker_must_be_chapter_instance_or_narrator(self):
        self.change(DIALOGUE, ["lines", 1, "speaker"], "lin")
        self.assert_issue("E_SPEAKER", DIALOGUE, "/lines/1/speaker")

    def test_unreferenced_dialogue_has_no_speaker_context(self):
        record = self.read(EVENT)
        record["actions"] = record["actions"][1:]
        self.write(EVENT, record)
        self.assert_issue("E_OWNER", DIALOGUE, "/id")

    def test_reserved_skill_id(self):
        new_path = "skills/brave.json"
        record = self.read(SKILL)
        record["id"] = "brave"
        self.write(new_path, record)
        self.change(MANIFEST, ["content", "skills"], [SKILL, new_path])
        self.assert_issue("E_RESERVED", new_path, "/id")

    def test_reserved_compatibility_skill_name(self):
        self.change(SKILL, ["name"], "公在")
        self.assert_issue("E_RESERVED", SKILL, "/name")

    def test_invalid_effective_range(self):
        self.change(SKILL, ["min_range_delta"], 2)
        self.assert_issue("E_RANGE", CHARACTER, "/inventory/0")


if __name__ == "__main__":
    unittest.main()
