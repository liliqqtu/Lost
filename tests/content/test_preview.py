"""Dynamic preview preparation and process isolation, without launching Godot."""
from __future__ import annotations

from contextlib import redirect_stderr, redirect_stdout
import io
import json
import os
from pathlib import Path
import shutil
import sys
import tempfile
from types import SimpleNamespace
import unittest
from unittest.mock import patch

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT))
from tools.content import preview
from tools.content.build import BuildError, OUTPUT_PREFIX
from tools.content.validate import InputError

SAMPLE = ROOT / "examples/content/second_pack"
PACK_ID = "letter_beyond_the_rain"
CHAPTER = "last_post"


class PreviewTests(unittest.TestCase):
    def setUp(self):
        temporary = tempfile.TemporaryDirectory(prefix="lost-preview-test-")
        self.addCleanup(temporary.cleanup)
        self.temp = Path(temporary.name)
        self.repo = self.temp / "repo"
        self.repo.mkdir()
        self.pack = self.temp / "pack"
        shutil.copytree(SAMPLE, self.pack)
        manifest = json.loads((self.pack / "manifest.json").read_text(encoding="utf-8"))
        for directory in ("tools/content", "schemas", "data/skills"):
            shutil.copytree(ROOT / directory, self.repo / directory,
                            ignore=shutil.ignore_patterns("__pycache__", "*.pyc"))
        paths = [path for group in manifest["resources"].values() for path in group.values()]
        paths.extend(scene.removeprefix("res://") for scene in (preview.P3_SCENE, preview.P4_SCENE))
        for relative in set(paths):
            destination = self.repo / relative
            destination.parent.mkdir(parents=True, exist_ok=True)
            shutil.copy2(ROOT / relative, destination)
        (self.repo / "tests").mkdir(exist_ok=True)
        self.output = self.repo / OUTPUT_PREFIX / PACK_ID
        self.executable = sys.executable  # Existing stand-in, never launched.
        self.preview_module_path = self.repo / "tools/content/preview.py"

    def main(self, *args):
        stdout, stderr = io.StringIO(), io.StringIO()
        with patch.object(preview, "__file__", str(self.preview_module_path)), \
                redirect_stdout(stdout), redirect_stderr(stderr):
            result = preview.main([str(self.pack), CHAPTER,
                                   "--godot", self.executable, *args])
        return result, stdout.getvalue(), stderr.getvalue()

    def test_second_pack_prepare_preview_builds_and_checks_known_chapter(self):
        self.assertEqual(preview.prepare_preview(self.pack, CHAPTER, self.repo), PACK_ID)
        descriptor = self.output / "chapters" / f"{CHAPTER}.json"
        self.assertEqual(json.loads(descriptor.read_text(encoding="utf-8"))["id"], CHAPTER)
        timestamp = descriptor.stat().st_mtime_ns
        data = descriptor.read_bytes()
        self.assertEqual(preview.prepare_preview(self.pack, CHAPTER, self.repo), PACK_ID)
        self.assertEqual(descriptor.read_bytes(), data)
        self.assertEqual(descriptor.stat().st_mtime_ns, timestamp)

    def test_invalid_unknown_or_traversing_chapter_rejected_before_build(self):
        for chapter in ("../last_post", "last_post\n", "Bad", "con",
                        "unknown_chapter", "--no-events"):
            with self.subTest(chapter=chapter):
                with self.assertRaises(InputError):
                    preview.prepare_preview(self.pack, chapter, self.repo)
                self.assertFalse((self.repo / OUTPUT_PREFIX).exists())

    def test_invalid_pack_id_rejected_before_build(self):
        manifest_path = self.pack / "manifest.json"
        manifest = json.loads(manifest_path.read_text(encoding="utf-8"))
        manifest["id"] = "../escape"
        manifest_path.write_text(json.dumps(manifest), encoding="utf-8")
        with self.assertRaises(BuildError):
            preview.prepare_preview(self.pack, CHAPTER, self.repo)
        self.assertFalse((self.repo / OUTPUT_PREFIX).exists())

    def test_command_uses_fixed_scene_and_validated_id_arguments(self):
        command = preview._godot_command(
            self.executable, self.repo, PACK_ID, CHAPTER,
            with_events=True, headless=True, quit_after=55)
        self.assertEqual(command, [
            str(Path(shutil.which(self.executable)).absolute()),
            "--path", str(self.repo), "--headless", "--quit-after", "55",
            preview.P4_SCENE, "--", f"--content-pack={PACK_ID}",
            f"--content-chapter={CHAPTER}"
        ])
        visible_only = preview._godot_command(
            self.executable, self.repo, PACK_ID, CHAPTER, with_events=False)
        self.assertEqual(visible_only[-4:], [
            preview.P3_SCENE, "--", f"--content-pack={PACK_ID}",
            f"--content-chapter={CHAPTER}"
        ])

    def test_missing_executable_or_fixed_scene_rejected(self):
        with self.assertRaises(InputError):
            preview._godot_command(str(self.temp / "nonexistent_godot"), self.repo,
                                   PACK_ID, CHAPTER, with_events=True)
        (self.repo / preview.P4_SCENE.removeprefix("res://")).unlink()
        with self.assertRaises(BuildError):
            preview._godot_command(self.executable, self.repo, PACK_ID,
                                   CHAPTER, with_events=True)

    def test_check_only_never_launches(self):
        with patch.object(preview.subprocess, "run") as run:
            code, stdout, stderr = self.main("--check-only")
        run.assert_not_called()
        self.assertEqual(code, 0, stderr)
        self.assertIn(f"CONTENT PREVIEW READY: {PACK_ID}/{CHAPTER}", stdout)
        self.assertTrue((self.output / "chapters" / f"{CHAPTER}.json").is_file())

    def test_p61_check_only_rejects_non_rout_objectives_before_ready_or_build(self):
        chapter_path = self.pack / "chapters" / f"{CHAPTER}.json"
        record = json.loads(chapter_path.read_text(encoding="utf-8"))
        modes = (
            {"victory": "survive", "defeat": "loss_all_players", "rounds": 3},
            {"victory": "seize", "defeat": "loss_all_players", "cell": [0, 2]},
        )
        for objective in modes:
            record["objectives"] = objective
            chapter_path.write_text(json.dumps(record, ensure_ascii=False), encoding="utf-8")
            for flags in ((), ("--no-events",)):
                with self.subTest(victory=objective["victory"], flags=flags):
                    with patch.object(preview.subprocess, "run") as run:
                        code, stdout, stderr = self.main("--check-only", *flags)
                    run.assert_not_called()
                    self.assertEqual(code, 1, stdout)
                    self.assertNotIn("CONTENT PREVIEW READY", stdout)
                    self.assertIn(objective["victory"], stderr)
                    self.assertIn("campaign.py", stderr)
                    self.assertFalse((self.repo / OUTPUT_PREFIX).exists())

    def test_p61_rout_check_only_remains_ready_in_both_preview_modes(self):
        for flags in ((), ("--no-events",)):
            with self.subTest(flags=flags):
                code, stdout, stderr = self.main("--check-only", *flags)
                self.assertEqual(code, 0, stderr)
                self.assertIn("CONTENT PREVIEW READY", stdout)

    def test_p61_objective_change_during_build_cannot_report_ready(self):
        chapter_path = self.pack / "chapters" / f"{CHAPTER}.json"
        record = json.loads(chapter_path.read_text(encoding="utf-8"))
        original_compile = preview.compile_pack

        def mutate_before_compile(*args, **kwargs):
            if not kwargs.get("check"):
                record["objectives"] = {"victory": "survive", "defeat": "loss_all_players", "rounds": 3}
                chapter_path.write_text(json.dumps(record, ensure_ascii=False), encoding="utf-8")
            return original_compile(*args, **kwargs)

        with patch.object(preview, "compile_pack", side_effect=mutate_before_compile):
            code, stdout, stderr = self.main("--check-only")
        self.assertEqual(code, 1, stdout)
        self.assertNotIn("CONTENT PREVIEW READY", stdout)
        self.assertIn("survive", stderr)

    def test_isolated_env_does_not_mutate_parent_environment(self):
        keys = ("XDG_DATA_HOME", "XDG_CONFIG_HOME", "XDG_CACHE_HOME",
                "APPDATA", "LOCALAPPDATA")
        current = {key: os.environ.get(key) for key in keys}
        root = self.temp / "isolated"
        root.mkdir()
        environment = preview._isolated_env(root)
        paths = [Path(environment[key]) for key in keys]
        self.assertEqual(len(set(paths)), len(keys))
        self.assertTrue(all(path.is_dir() and path.parent == root for path in paths))
        self.assertEqual(current, {key: os.environ.get(key) for key in keys})

    def test_main_dispatches_argument_list_and_cleans_temporary_user_data(self):
        environment_keys = ("XDG_DATA_HOME", "XDG_CONFIG_HOME", "XDG_CACHE_HOME",
                            "APPDATA", "LOCALAPPDATA")
        calls = []
        def fake_run(command, **kwargs):
            self.assertIsInstance(command, list)
            self.assertFalse(kwargs.get("shell", False))
            self.assertEqual(kwargs["cwd"], self.repo)
            self.assertEqual(command[-4:], [
                preview.P4_SCENE, "--", f"--content-pack={PACK_ID}",
                f"--content-chapter={CHAPTER}"
            ])
            self.assertIn("--headless", command)
            self.assertIn("45", command)
            paths = [Path(kwargs["env"][key]) for key in environment_keys]
            self.assertTrue(all(path.is_dir() for path in paths))
            self.assertEqual(len({path.parent for path in paths}), 1)
            calls.append(paths)
            self.assertTrue(kwargs["capture_output"])
            self.assertTrue(kwargs["text"])
            self.assertEqual(kwargs["timeout"], 120)
            return SimpleNamespace(returncode=0,
                                   stdout=f"CONTENT PREVIEW LOADED: {PACK_ID}/{CHAPTER} 7x6 visible=3\n",
                                   stderr="")
        with patch.object(preview.subprocess, "run", side_effect=fake_run) as run:
            code, stdout, stderr = self.main("--headless", "--quit-after", "45")
            self.assertEqual(run.call_count, 1)
        self.assertEqual(code, 0, stderr)
        self.assertIn("CONTENT PREVIEW READY", stdout)
        self.assertFalse(any(path.exists() for path in calls[0]))

    def test_headless_success_requires_native_marker_and_no_real_errors(self):
        marker = f"CONTENT PREVIEW LOADED: {PACK_ID}/{CHAPTER} 7x6 visible=3"
        cases = [
            (0, marker, "", True),
            (0, marker, "ERROR: 1 resource still in use at exit.", True),
            (0, marker, "SCRIPT ERROR: invalid call", False),
            (0, marker, "ERROR: failed to load", False),
            (1, marker, "", False),
            (0, "", "", False),
            (0, "CONTENT PREVIEW LOADED: other_pack/other 7x6 visible=3", "", False),
        ]
        for code, stdout, stderr, expected in cases:
            with self.subTest(code=code, stdout=stdout, stderr=stderr):
                result = SimpleNamespace(returncode=code, stdout=stdout, stderr=stderr)
                self.assertEqual(preview._headless_ok(result, PACK_ID, CHAPTER), expected)

    def test_zero_exit_without_native_marker_is_not_a_preview_success(self):
        with patch.object(preview.subprocess, "run",
                          return_value=SimpleNamespace(returncode=0, stdout="", stderr="")):
            code, stdout, stderr = self.main("--headless", "--quit-after", "1")
        self.assertEqual(code, 1)
        self.assertIn("did not reach verified native assembly", stderr)

    def test_headless_preview_requires_positive_frame_bound(self):
        with patch.object(preview, "__file__", str(self.preview_module_path)), \
                patch.object(preview.subprocess, "run") as run, \
                redirect_stderr(io.StringIO()):
            for args in (["--headless"], ["--headless", "--quit-after", "0"],
                         ["--quit-after", "20"]):
                with self.subTest(args=args), self.assertRaises(SystemExit) as raised:
                    preview.main([str(self.pack), CHAPTER, "--godot", self.executable,
                                  *args])
                self.assertEqual(raised.exception.code, 2)
            run.assert_not_called()
        self.assertFalse((self.repo / OUTPUT_PREFIX).exists())


if __name__ == "__main__":
    unittest.main()
