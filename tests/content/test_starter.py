"""Starter and campaign launcher contract; generator never modifies samples."""
import json
import os
import shutil
import sys
import tempfile
import unittest
from pathlib import Path
from types import SimpleNamespace
from unittest.mock import patch

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT))
from tools.content.new import create_pack
from tools.content.campaign import command, prepare, smoke_ok
from tools.content.validate import validate_pack
from tools.content.stage import project_config, export_presets, stage, SOURCE_DIRS, SOURCE_FILES
from tools.content.native_identity import native_dependencies


class StarterTests(unittest.TestCase):
    def test_empty_template_and_no_overwrite(self):
        with tempfile.TemporaryDirectory() as d:
            parent = Path(d)
            pack = create_pack(ROOT, parent, "blank_example", "空白例子", empty=True)
            manifest = (pack / "manifest.json").read_bytes()
            self.assertEqual(validate_pack(pack, ROOT), [])
            with self.assertRaises(FileExistsError):
                create_pack(ROOT, parent, "blank_example", "change", empty=True)
            self.assertEqual((pack / "manifest.json").read_bytes(), manifest)
            for bad in ("../escape", "CON", "a/b"):
                with self.assertRaises(ValueError):
                    create_pack(ROOT, parent, bad, "bad", empty=True)

    def test_new_campaign_is_valid_and_does_not_mutate_sample(self):
        sample = ROOT / "examples/content/first_pack/manifest.json"
        original = sample.read_bytes()
        with tempfile.TemporaryDirectory() as d:
            pack = create_pack(ROOT, Path(d), "fresh_campaign", "独立作品")
            man = json.loads((pack / "manifest.json").read_text(encoding="utf-8"))
            self.assertEqual(man["id"], "fresh_campaign")
            self.assertEqual(man["campaign"]["chapters"], ["first_watch"])
            self.assertEqual(validate_pack(pack, ROOT), [])
        self.assertEqual(sample.read_bytes(), original)

    def test_command_and_marker(self):
        with tempfile.TemporaryDirectory() as d:
            repo = Path(d)
            scene = repo / "scene/content/content_campaign.tscn"
            scene.parent.mkdir(parents=True)
            scene.touch()
            with patch("tools.content.campaign.shutil.which", return_value="/fake/godot"):
                command_line = command("godot", repo, "fresh_campaign", smoke_frames=180)
                self.assertEqual(command_line[-3:], ["--", "--content-pack=fresh_campaign", "--content-smoke-frames=180"])
                self.assertNotIn("--quit-after", command_line)
                self.assertEqual(command("godot", repo, "fresh_campaign")[-2:], ["--", "--content-pack=fresh_campaign"])
                self.assertIn("--headless", command_line)
                with self.assertRaises(ValueError):
                    command("godot", repo, "../escape")
            good = SimpleNamespace(returncode=0,stdout="CONTENT CAMPAIGN TITLE: fresh_campaign\n",stderr="")
            self.assertTrue(smoke_ok(good, "fresh_campaign"))
            self.assertFalse(smoke_ok(good, "different"))
            self.assertFalse(smoke_ok(SimpleNamespace(returncode=0,stdout=good.stdout,
                                                     stderr="SCRIPT ERROR: broken"),"fresh_campaign"))
            self.assertFalse(smoke_ok(SimpleNamespace(returncode=1,stdout=good.stdout,stderr=""),"fresh_campaign"))

    def test_stage_scoped_to_separate_project_and_preserves_source(self):
        with tempfile.TemporaryDirectory() as d:
            base = Path(d)
            repo = base / "repo"
            repo.mkdir()
            for directory in SOURCE_DIRS:
                (repo / directory).mkdir(parents=True, exist_ok=True)
            for file in SOURCE_FILES:
                (repo / file).write_text("fixture", encoding="utf-8")
            (repo / "scene/content").mkdir()
            (repo / "scene/content/content_campaign.tscn").touch()
            generated = repo / "content_runtime/fresh_campaign"
            generated.mkdir(parents=True)
            (generated / "campaign.json").write_text('{"id":"fresh_campaign"}')
            (generated / "content_build_manifest.json").write_text(
                json.dumps({"format": 2, "native_sha256": native_dependencies(repo)}), encoding="utf-8")
            original = '[application]\nconfig/name="Legacy"\nrun/main_scene="res://legacy.tscn"\n'
            (repo / "project.godot").write_text(original)
            target = base / "staged"
            with patch("tools.content.stage.prepare", return_value="fresh_campaign"):
                stage(repo, repo / "unused", target)
                self.assertEqual((repo / "project.godot").read_text(), original)
                staged = (target / "project.godot").read_text()
                self.assertIn('run/main_scene="res://scene/content/content_campaign.tscn"', staged)
                self.assertIn('default_pack="fresh_campaign"', staged)
                self.assertIn('export/convert_text_resources_to_binary=false', staged)
                self.assertTrue((target / "content_runtime/fresh_campaign/campaign.json").is_file())
                self.assertFalse((target / "tests").exists())
                self.assertIn("content_runtime/*/*/*.json", (target / "export_presets.cfg").read_text())
                self.assertIn("script_export_mode=0", (target / "export_presets.cfg").read_text())
                # Even a successful prepare cannot authorize a stage with mismatched
                # resource bytes (e.g. if the trusted checkout changes during copy).
                (repo / SOURCE_FILES[0]).write_text("changed after prepare", encoding="utf-8")
                with self.assertRaisesRegex(RuntimeError, "staged native gameplay dependencies"):
                    stage(repo, repo / "unused", base / "stale_stage")
                self.assertFalse((base / "stale_stage").exists())
                with self.assertRaises(FileExistsError):
                    stage(repo, repo / "unused", target)
                with self.assertRaises(ValueError):
                    stage(repo, repo / "unused", repo / "bad_stage")

    def test_prepare_rejects_uncampaign_pack(self):
        with tempfile.TemporaryDirectory() as d:
            p = create_pack(ROOT, Path(d), "blank_example", "空白", empty=True)
            with self.assertRaises(ValueError):
                prepare(p, ROOT)


if __name__ == "__main__":
    unittest.main()
