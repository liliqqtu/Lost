"""Opt-in native save/clear drift regression in an isolated project checkout.

Creates a unique derived pack plus one untracked native JSON probe. The test
mutates only the probe; tracked gameplay resources and existing packs/saves are
never modified. Run after a normal Godot project import. Do not run alongside
another compiler/export/active campaign in the same checkout.
"""
from __future__ import annotations

import argparse
import json
import os
from pathlib import Path
import secrets
import shutil
import subprocess
import sys
import tempfile

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT))
from tools.content.build import compile_pack
from tools.content.preview import _isolated_env

PROBE = ROOT / "data/p61_native_identity_test_probe.json"
BEFORE = b'{"p61_identity_fixture":1}\n'
AFTER = b'{"p61_identity_fixture":2}\n'


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--godot", default="godot")
    parser.add_argument("--isolated-checkout", action="store_true", required=True,
                        help="confirm this is a scratch project checkout not used by a running campaign")
    args = parser.parse_args()
    exe = shutil.which(args.godot)
    if not exe:
        parser.error("Godot executable not found")
    pack_id = "native_identity_probe_" + secrets.token_hex(6)
    # Exclusive create; never edit/delete an existing file.
    with PROBE.open("xb") as file:
        file.write(BEFORE)
    try:
        with tempfile.TemporaryDirectory(prefix="lost-native-drift-") as temp:
            temp = Path(temp)
            pack = temp / "pack"
            shutil.copytree(ROOT / "examples/content/nameless_banner", pack)
            manifest = pack / "manifest.json"
            data = json.loads(manifest.read_text(encoding="utf-8"))
            data["id"] = pack_id
            manifest.write_text(json.dumps(data, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
            compile_pack(pack, ROOT, runtime=True)
            (temp / "userdata").mkdir()
            env = _isolated_env(temp / "userdata")
            env["LOST_NATIVE_IDENTITY_LIVE_PACK"] = pack_id
            result = subprocess.run([exe, "--headless", "--path", str(ROOT),
                                     "res://tests/content/test_native_identity_live.tscn"],
                                    cwd=ROOT, env=env, timeout=120)
            return result.returncode
    finally:
        # The test may leave its known changed sentinel on failure. Preserve
        # unfamiliar content for inspection rather than deleting it.
        if PROBE.is_symlink() or not PROBE.is_file() or PROBE.read_bytes() not in (BEFORE, AFTER):
            raise RuntimeError("native identity probe changed unexpectedly; inspect scratch checkout")
        PROBE.unlink()


if __name__ == "__main__":
    raise SystemExit(main())
