"""Public-source allowlist, reproducibility and isolated authoring checks."""
import io
import tempfile
from pathlib import Path
import unittest
from unittest.mock import patch
import zipfile

from tools.release import audit, kit


class ReleaseTests(unittest.TestCase):
    def test_deterministic_review_bundle(self):
        data, fingerprint, _ = kit.build()
        self.assertEqual(data, kit.build()[0])
        self.assertEqual(fingerprint, kit.digest(kit.checksums(kit.sources())))
        with zipfile.ZipFile(io.BytesIO(data)) as archive:
            paths = [name.removeprefix(kit.PREFIX) for name in archive.namelist()]
            self.assertEqual(len(paths), len(set(paths)))
            self.assertIn("AUTHORING_ONLY", paths)
            self.assertIn("LICENSE-MIT.template", paths)
            self.assertNotIn("LICENSE", paths)
            self.assertEqual([p for p in paths if p.endswith(".svg")], ["tools/creator/web/ridge.svg"])
            for p in paths:
                self.assertNotRegex(p, r"^(?:assets|game|content_runtime|tests|tools/raw_assets|\.git)/")
                self.assertNotRegex(p, r"(?i)\.(?:exe|dll|apk|pck|zip|png|ogg|wav|ttf|otf|import|uid|gba)$")
                body = archive.read(kit.PREFIX + p).decode("utf-8")
                if p.endswith(".tres"):
                    self.assertNotIn("res://assets/", body)

    def test_tampered_or_extra_bytes_rejected_before_extract(self):
        with self.assertRaisesRegex(ValueError, "ZIP"):
            kit.verify(kit.build()[0] + b"unexpected")

    def test_unapproved_or_changed_inputs_cannot_release(self):
        files = kit.sources()
        approval = dict(code_license="MIT", copyright_holder="Test fixture", year=2026,
                        reviewed_payload_sha256=kit.digest(kit.checksums(files)), noncode_notice="Fixture only")
        for key in ("copyright_holder", "reviewed_payload_sha256", "noncode_notice"):
            with self.subTest(key=key), self.assertRaises(ValueError):
                kit.finalized(files.copy(), {**approval, key: None})
        with self.assertRaises(ValueError):
            kit.finalized({**files, "README.md": b"different"}, approval)
        for value in ("待确认", "TBD", "null", "<COPYRIGHT HOLDER>", "Author <YEAR>"):
            with self.assertRaises(ValueError):
                kit.finalized(files.copy(), {**approval, "copyright_holder": value})
        for key, value in (("year", True), ("noncode_notice", "   "), ("noncode_notice", "null")):
            with self.assertRaises(ValueError):
                kit.finalized(files.copy(), {**approval, key: value})
        for template in (b"Missing copyright line", files["LICENSE-MIT.template"] + b"<YEAR>"):
            changed = {**files, "LICENSE-MIT.template": template}
            updated = {**approval, "reviewed_payload_sha256": kit.digest(kit.checksums(changed))}
            with self.assertRaisesRegex(ValueError, "MIT 模板"):
                kit.finalized(changed, updated)
        approval["reviewed_final_sha256"] = kit.finalized(files, approval)
        self.assertIn(b"Copyright (c) 2026 Test fixture", files["LICENSE"])
        self.assertNotIn("LICENSE-MIT.template", files)
        with patch.object(kit, "approval_record", return_value=approval):
            data = kit.build(public=True)[0]
            with zipfile.ZipFile(io.BytesIO(data)) as archive:
                for name in ("NOTICE.txt", "LICENSE"):
                    self.assertEqual(archive.read(kit.PREFIX + name), files[name])
                self.assertEqual(archive.read(kit.PREFIX + "SHA256SUMS"), kit.checksums(files))
        for key, value in (("year", 2027), ("noncode_notice", "Changed"), ("copyright_holder", "Changed"),
                           ("reviewed_final_sha256", None)):
            with self.subTest(key=key), patch.object(kit, "approval_record", return_value={**approval, key: value}):
                with self.assertRaisesRegex(ValueError, "最终许可"):
                    kit.build(public=True)

    def test_extra_user_files_never_auto_included(self):
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            for name in (*kit.FILES, *(kit.FIRST + x + ".json" for x in kit.EXAMPLE),
                         *(kit.KIT+x for x in ("catalog.json", "README.md", "NOTICE.txt", "LICENSE-MIT.template"))):
                target = root / name
                target.parent.mkdir(parents=True, exist_ok=True)
                target.write_bytes((kit.ROOT / name).read_bytes())
            (root / kit.FIRST / "private.json").write_text("private")
            (root / "tools/creator/web/key.pem").write_text("private")
            normal = kit.build()
            with patch.object(kit, "ROOT", root):
                self.assertEqual(normal, kit.build())

    def test_ledger_distinguishes_paths_and_does_not_grant_rights(self):
        entries = [dict(path=name, tracked=True, group=audit.group(name), sha256="abc")
                   for name in (" =A1", "assets/graphics/Item Icons/fe8/1.png")]
        header, first, second = audit.ledger_rows(entries)
        self.assertEqual(len(header), len(first))
        self.assertEqual(first[0], "' =A1")
        self.assertEqual(first[5], 2)
        self.assertEqual(first[-1], "待核")
        self.assertEqual(second[-1], "排除")

    def test_audit_groups(self):
        for path, expected in [
            ("assets/graphics/Item Icons/fe8/Item/sample.png", "rom_icons"),
            ("assets/audio/bgm/sample.ogg", "audio/bgm"),
            ("assets/battle_animations/test/CREDITS.txt", "animation_credits"),
            ("assets/fonts/fusion/OFL.txt", "fusion_notices"),
            ("tools/raw_assets/source.c", "raw_sources"),
            ("tools/raw_assets/private.gba", "never_ship"),
            ("game/dev.keystore", "never_ship"),
            ("examples/content/local/media/sample.wav", "other_media"),
            ("examples/media/dusk-cover.zip", "archives"),
        ]:
            self.assertEqual(audit.group(path), expected)
