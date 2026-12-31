"""Lost creator UI boundaries and workflow checks; no installed engine required."""
from http.client import HTTPConnection
import json
from pathlib import Path
import subprocess
import tempfile
import threading
import unittest
from unittest.mock import patch

from tools.creator.app import LocalServer
from tools.creator.workshop import Workshop, exclusive, smoke


class CreatorTests(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.repo = Path(temp.name)
        self.app = Workshop(self.repo)
        self.app.root.mkdir(parents=True)
        (self.repo / "tests").mkdir()

    def pack(self, name="snow", key="snow", campaign=True):
        pack = self.app.root / name
        (pack / "chapters").mkdir(parents=True)
        files = ["chapters/a.json", "chapters/b.json"]
        for file in files:
            (pack / file).write_text(json.dumps(dict(id=Path(file).stem, name=file, objectives=dict(victory="rout"))))
        doc = dict(id=key, name="雪", content=dict(chapters=files, characters=[], skills=[]))
        if campaign:
            doc["campaign"] = dict(chapters=["b", "a"])
        (pack / "manifest.json").write_text(json.dumps(doc))
        return pack

    def test_order_and_templates(self):
        self.pack()
        self.pack("template", "single", False)
        packs = self.app.library()
        self.assertEqual(len(packs), 1)
        self.assertEqual(packs[0]["chapters"][0]["name"], "chapters/b.json")
        with self.assertRaises(ValueError):
            self.app.create("标题", "single")

    def test_damage_is_visible(self):
        folder = self.pack()
        (folder / "chapters/b.json").write_text("[]")
        self.assertIn("warning", self.app.library()[0])
        (folder / "manifest.json").write_text("{")
        self.assertIn("warning", self.app.library()[0])

    def test_no_user_paths_or_replacement(self):
        self.pack()
        for key in ("../snow", "/snow", "A", "aux", "snow", "a" * 65):
            with self.assertRaises(ValueError):
                self.app.create("雪", key)
        with self.assertRaises(ValueError):
            self.app.source("../snow")
        with self.assertRaises(ValueError):
            self.app.create(" ", "other")

    @patch("tools.creator.workshop.create_pack")
    def test_default_id(self, create):
        self.app.create("  雾海来信 ", "")
        self.assertRegex(create.call_args.args[2], "^campaign_[0-9a-f]{8}$")
        self.assertEqual(create.call_args.args[3], "雾海来信")

    @patch("tools.creator.workshop.campaign.prepare")
    def test_duplicate_identity_before_compilation(self, prepare):
        self.pack()
        self.pack("other")
        with self.assertRaisesRegex(ValueError, "重复"):
            self.app._launch("play", "snow")
        prepare.assert_not_called()

    def test_competing_instances(self):
        with exclusive(self.repo):
            with self.assertRaises(ValueError), exclusive(self.repo):
                self.fail("second instance acquired build lock")
        with exclusive(self.repo):
            pass

    @patch("tools.creator.workshop.subprocess.run")
    def test_requires_title_and_restore_and_no_errors(self, run):
        title = "CONTENT CAMPAIGN TITLE: snow\n"
        passed = "CREATOR SMOKE PASSED: snow\n"
        with exclusive(self.repo):
            for log in [title, passed, title + "SCRIPT ERROR: broken\n" + passed]:
                run.return_value = subprocess.CompletedProcess([], 0, log)
                with self.assertRaises(RuntimeError):
                    smoke(self.repo, "test", "snow")
            run.return_value = subprocess.CompletedProcess([], 0, title + passed)
            smoke(self.repo, "test", "snow")
            env = run.call_args.kwargs["env"]
            self.assertEqual(env["LOST_CREATOR_PACK"], "snow")
            self.assertTrue(env["LOST_CREATOR_SLOT"].startswith("p8_"))
            self.assertFalse(Path(env["APPDATA"]).exists())

    @patch("tools.creator.workshop.subprocess.run")
    def test_partial_import_retries_until_success(self, run):
        cache = self.repo / ".godot"
        (cache / "imported").mkdir(parents=True)
        (cache / "global_script_class_cache.cfg").touch()
        with exclusive(self.repo):
            run.return_value = subprocess.CompletedProcess([], 0, "")
            with self.assertRaisesRegex(RuntimeError, "导入未完成"):
                self.app._ensure_imported()
            (cache / "uid_cache.bin").touch()
            run.side_effect = subprocess.TimeoutExpired("godot", 1200)
            with self.assertRaisesRegex(RuntimeError, "超过 20 分钟"):
                self.app._ensure_imported()
            run.side_effect = None
            run.return_value = subprocess.CompletedProcess([], 0, "SCRIPT ERROR: broken")
            with self.assertRaisesRegex(RuntimeError, "broken"):
                self.app._ensure_imported()
            run.return_value = subprocess.CompletedProcess([], 0, "")
            self.app._ensure_imported()
            self.assertIn("继续导入", self.app.status()["detail"])
            self.app._ensure_imported()
            self.assertEqual(run.call_count, 4)
            self.assertIn("--import", run.call_args.args[0])

    @patch("tools.creator.workshop.subprocess.run")
    def test_fresh_import_rechecks_and_keeps_first_error(self, run):
        def initial_import(*args, **kwargs):
            cache = self.repo / ".godot"
            (cache / "imported").mkdir(parents=True, exist_ok=True)
            (cache / "global_script_class_cache.cfg").touch()
            (cache / "uid_cache.bin").touch()
            run.side_effect = None
            output = "\x1b[31mSCRIPT ERROR: missing preload\x1b[0m\n" + "progress\n" * 1500
            return subprocess.CompletedProcess([], 0, output)

        with exclusive(self.repo):
            run.side_effect = initial_import
            run.return_value = subprocess.CompletedProcess([], 0, "done")
            self.app._ensure_imported()
            self.assertEqual(run.call_count, 2)
            self.assertIn("missing preload", self.app.status()["log"])
            self.assertNotIn("\x1b", self.app.status()["log"])
            (self.repo / ".godot/uid_cache.bin").unlink()
            run.side_effect = initial_import
            run.return_value = subprocess.CompletedProcess([], 0, "ERROR: still broken\n" + "ok\n" * 4000)
            with self.assertRaisesRegex(RuntimeError, "still broken"):
                self.app._ensure_imported()
            self.assertEqual(run.call_count, 4)

    def test_local_api(self):
        with LocalServer(self.app) as server:
            thread = threading.Thread(target=server.serve_forever, daemon=True)
            thread.start()
            try:
                def call(**headers):
                    conn = HTTPConnection(server.address, timeout=5)
                    conn.request("POST", "/api", '{"action":"list"}',
                                 {"Content-Type": "application/json", **headers})
                    response = conn.getresponse()
                    response.read()
                    conn.close()
                    return response.status
                valid = {"Origin": "http://" + server.address, "X-Lost": server.token}
                self.assertEqual(call(), 403)
                self.assertEqual(call(**dict(valid, Host="bad.invalid")), 403)
                self.assertEqual(call(**dict(valid, Origin="http://bad.invalid")), 403)
                self.assertEqual(call(**valid), 200)
            finally:
                server.shutdown()
                thread.join()
