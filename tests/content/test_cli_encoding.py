"""The CLI byte protocol must remain UTF-8 even under legacy Windows stdio."""
from __future__ import annotations

import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[2]
SAMPLE = ROOT / "examples/content/first_pack"


class ContentCliEncodingTests(unittest.TestCase):
    def run_cli(self, command, *args, module=False):
        # Simulate a Chinese Windows non-interactive stream on every platform,
        # including CI where the locale and Python UTF-8 mode are normally UTF-8.
        # Disable UTF-8 mode and force the inherited legacy stdio encoding, not
        # merely the parent-side decoder. The CLI owns the pipe byte protocol.
        env = dict(os.environ, PYTHONUTF8="0", PYTHONIOENCODING="cp936")
        entry = ["-m", f"tools.content.{command}"] if module else [
            str(ROOT / "tools/content" / f"{command}.py")]
        result = subprocess.run([sys.executable, "-B", *entry, *map(str, args)],
                                cwd=ROOT, env=env, capture_output=True,
                                timeout=30, check=False)
        return result.returncode, result.stdout.decode("utf-8"), result.stderr.decode("utf-8")

    def test_inspector_json_with_chinese_path_and_text_under_cp936(self):
        with tempfile.TemporaryDirectory(prefix="内容编码-") as temp:
            pack = Path(temp) / "原创关卡"
            shutil.copytree(SAMPLE, pack)
            for module in (False, True):
                with self.subTest(module=module):
                    code, out, err = self.run_cli("inspect_content", pack, "character", "lin",
                                                  module=module)
                    self.assertEqual(code, 0, err)
                    self.assertIn('"name": "林"', out)
                    self.assertEqual(json.loads(out)["record"]["name"], "林")
                    self.assertEqual(err, "")

    def test_validation_and_launcher_diagnostics_under_cp936(self):
        with tempfile.TemporaryDirectory(prefix="内容编码-") as temp:
            pack = Path(temp) / "错误关卡"
            shutil.copytree(SAMPLE, pack)
            manifest = pack / "manifest.json"
            record = json.loads(manifest.read_text(encoding="utf-8"))
            # This path is a valid-shaped reference, but the resource doesn't
            # exist. Diagnostics must retain the literal Chinese path.
            record["resources"]["items"]["legacy_iron_sword"] = "data/items/找不到的铁剑.tres"
            manifest.write_text(json.dumps(record, ensure_ascii=False), encoding="utf-8")
            cases = (
                ("validate", (pack,)),
                ("build", (pack, "--check")),
                ("inspect_content", (pack, "character", "lin")),
                ("preview", (pack, "first_watch", "--godot", "not-a-real-exe", "--check-only")),
                ("campaign", (pack, "--check-only")),
            )
            for entry, args in cases:
                with self.subTest(entry=entry):
                    code, out, err = self.run_cli(entry, *args)
                    self.assertNotEqual(code, 0)
                    self.assertEqual(out, "")
                    self.assertIn("找不到的铁剑", err)
                    self.assertIn("E_RESOURCE_FILE", err)
                    self.assertNotIn("Traceback", err)

    def test_new_success_and_path_errors_under_cp936(self):
        with tempfile.TemporaryDirectory(prefix="内容编码-") as temp:
            parent = Path(temp)
            code, out, err = self.run_cli("new", "encoding_probe", "--name", "我的战棋",
                                           "--parent", parent, "--empty")
            self.assertEqual(code, 0, err)
            self.assertIn("内容编码-", out)
            self.assertIn("CONTENT NEW PASSED", out)
            manifest = parent / "encoding_probe" / "manifest.json"
            self.assertEqual(json.loads(manifest.read_text(encoding="utf-8"))["name"], "我的战棋")
            code, out, err = self.run_cli("new", "encoding_probe", "--parent", parent, "--empty")
            self.assertNotEqual(code, 0)
            self.assertEqual(out, "")
            self.assertIn("内容编码-", err)
            self.assertIn("pack already exists", err)
            self.assertTrue(manifest.is_file())

    def test_stage_path_diagnostic_under_cp936(self):
        # An existing destination is rejected before copying any project assets.
        with tempfile.TemporaryDirectory(prefix="内容编码-") as temp:
            parent = Path(temp)
            code, out, err = self.run_cli("stage", SAMPLE, parent,
                                          "--acknowledge-local-assets")
            self.assertNotEqual(code, 0)
            self.assertEqual(out, "")
            self.assertIn("内容编码-", err)
            self.assertIn("stage already exists", err)
            self.assertTrue(parent.is_dir())


if __name__ == "__main__":
    unittest.main()
