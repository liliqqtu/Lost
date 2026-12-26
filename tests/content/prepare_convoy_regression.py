#!/usr/bin/env python3
"""Compile a test-only two-chapter pack from first_pack for P6.1 convoy QA."""
from __future__ import annotations

from copy import deepcopy
import json
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile

ROOT = Path(__file__).resolve().parents[2]
PACK = "p61_convoy_regression"


def read(path: Path):
    return json.loads(path.read_text(encoding="utf-8"))


def write(path: Path, data):
    path.write_text(json.dumps(data, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")


def main():
    with tempfile.TemporaryDirectory(prefix="lost-convoy-test-") as temp:
        source = Path(temp) / "pack"
        shutil.copytree(ROOT / "examples/content/first_pack", source)
        manifest = read(source / "manifest.json")
        manifest["id"] = PACK
        manifest["name"] = "运输队回归"
        manifest["campaign"] = {"chapters": ["first_watch", "second_watch"]}
        manifest["content"]["chapters"].append("chapters/second_watch.json")
        write(source / "manifest.json", manifest)

        lin = read(source / "characters/lin.json")
        lin["inventory"] = ["legacy_iron_sword"] + ["vulnerary"] * 4
        write(source / "characters/lin.json", lin)
        chapter = read(source / "chapters/first_watch.json")
        chapter["units"] = chapter["units"][:2]
        chapter["objectives"] = {"victory": "survive", "rounds": 1, "defeat": "loss_all_players"}
        write(source / "chapters/first_watch.json", chapter)

        next_chapter = deepcopy(chapter)
        next_chapter["id"] = "second_watch"
        next_chapter["name"] = "第二哨"
        next_chapter["events"] = []
        write(source / "chapters/second_watch.json", next_chapter)
        event = read(source / "events/watch_reinforcement.json")
        event["trigger"]["turn"] = 1
        event["actions"] = [
            {"type": "dialogue", "dialogue": "watch_warning"},
            {"type": "give_item", "item": "legacy_iron_sword", "unit": "lin_1"},
        ]
        write(source / "events/watch_reinforcement.json", event)
        return subprocess.run(
            [sys.executable, str(ROOT / "tools/content/build.py"), str(source), "--runtime"],
            cwd=ROOT, check=False,
        ).returncode


if __name__ == "__main__":
    raise SystemExit(main())
