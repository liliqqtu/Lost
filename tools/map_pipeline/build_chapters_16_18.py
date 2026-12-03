"""Build Chapters 16-18 TMX drafts, TileSets (.tres), and base .tscn scenes via tools/tiled pipeline."""
from __future__ import annotations

import argparse
from pathlib import Path

from build_chapters_13_15 import ensure_scene_skeleton
from compile_ch16_blueprint import compile_ch16
from compile_ch17_blueprint import compile_ch17
from compile_ch18_blueprint import compile_ch18
from export_tmx_to_godot import export_to_godot

ROOT = Path(__file__).resolve().parents[2]
TILED = ROOT / "tools/tiled"

SPECS = {
    16: ("FE8_Fields.tsx", (9, 6), (10, 25), (12, 6), compile_ch16),
    17: ("FE8_Village.tsx", (13, 16), (12, 19), (12, 19), compile_ch17),
    18: ("FE8_Village.tsx", (13, 16), (12, 19), (12, 15), compile_ch18),
}


def build_chapter(chapter: int) -> None:
    tsx_name, floor_tile, wall_tile, start_cell, compiler = SPECS[chapter]
    tsx_path = TILED / tsx_name
    blueprint_path = TILED / f"ch{chapter}_blueprint.json"
    tmx_path = TILED / f"level_{chapter}_draft.tmx"
    compiler(tsx_path, blueprint_path, tmx_path)
    tscn_path = ensure_scene_skeleton(chapter, start_cell)
    tres_path = ROOT / f"data/terrain/chapter_{chapter}_tileset.tres"
    export_to_godot(tmx_path, tres_path, tscn_path, story_floor=floor_tile, story_wall=wall_tile)
    if chapter == 17:
        text = tres_path.read_text(encoding="utf-8")
        if "metadata/story_water" not in text:
            tres_path.write_text(text + "metadata/story_water = Vector3i(0, 26, 16)\n", encoding="utf-8")


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--chapter", type=int, choices=SPECS)
    args = parser.parse_args()
    for ch in ([args.chapter] if args.chapter else SPECS):
        build_chapter(ch)


if __name__ == "__main__":
    main()
