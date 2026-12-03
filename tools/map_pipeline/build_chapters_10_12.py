"""Build Chapters 10-12 TMX drafts, TileSets (.tres), and base .tscn scenes via tools/tiled pipeline."""
from __future__ import annotations

import argparse
from pathlib import Path

from compile_ch10_blueprint import compile_ch10
from compile_ch11_blueprint import compile_ch11
from compile_ch12_blueprint import compile_ch12
from export_tmx_to_godot import export_to_godot

ROOT = Path(__file__).resolve().parents[2]
TILED = ROOT / "tools/tiled"

SPECS = {
    10: ("FE8_Village.tsx", (13, 16), (15, 20), (10, 15), compile_ch10),
    11: ("FE8_Castle.tsx", (17, 22), (8, 13), (12, 17), compile_ch11),
    12: ("FE8_Village.tsx", (13, 16), (15, 20), (12, 17), compile_ch12),
}


def ensure_scene_skeleton(chapter: int, start_cell: tuple[int, int]) -> Path:
    path = ROOT / f"scene/level/level_{chapter}/level_{chapter}.tscn"
    if path.exists():
        return path
    x, y = start_cell[0] * 16, start_cell[1] * 16
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(f"""[gd_scene format=3]

[ext_resource type="Script" path="res://scene/level/story_chapter.gd" id="1"]
[ext_resource type="TileSet" path="res://data/terrain/chapter_{chapter}_tileset.tres" id="2"]
[ext_resource type="PackedScene" path="res://scene/ui/camera.tscn" id="cam"]
[ext_resource type="PackedScene" path="res://scene/ui/cursor.tscn" id="cursor"]
[ext_resource type="Texture2D" path="res://assets/graphics/UI/maphighlight.png" id="highlight"]

[sub_resource type="TileSetAtlasSource" id="HighlightAtlas"]
texture = ExtResource("highlight")
0:0/0 = 0
1:0/0 = 0
0:1/0 = 0

[sub_resource type="TileSet" id="HighlightTileset"]
sources/0 = SubResource("HighlightAtlas")

[node name="Level{chapter}" type="Node2D"]
script = ExtResource("1")
chapter = {chapter}

[node name="Camera" parent="." instance=ExtResource("cam")]

[node name="TileMapLayer" type="TileMapLayer" parent="."]
tile_map_data = PackedByteArray("")
tile_set = ExtResource("2")

[node name="HighLightMapLayer" type="TileMapLayer" parent="."]
tile_set = SubResource("HighlightTileset")

[node name="Units" type="Node2D" parent="."]

[node name="Enemy" type="Node2D" parent="Units"]

[node name="Cursor" parent="." instance=ExtResource("cursor")]
position = Vector2({x}, {y})

[node name="CanvasLayer" type="CanvasLayer" parent="."]

[node name="Phase Switch" type="TextureRect" parent="CanvasLayer"]
visible = false
mouse_filter = 2
""", encoding="utf-8")
    return path


def build_chapter(chapter: int) -> None:
    tsx_name, floor_tile, wall_tile, start_cell, compiler = SPECS[chapter]
    tsx_path = TILED / tsx_name
    blueprint_path = TILED / f"ch{chapter}_blueprint.json"
    tmx_path = TILED / f"level_{chapter}_draft.tmx"
    compiler(tsx_path, blueprint_path, tmx_path)
    tscn_path = ensure_scene_skeleton(chapter, start_cell)
    tres_path = ROOT / f"data/terrain/chapter_{chapter}_tileset.tres"
    export_to_godot(tmx_path, tres_path, tscn_path, story_floor=floor_tile, story_wall=wall_tile)


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--chapter", type=int, choices=SPECS)
    args = parser.parse_args()
    for ch in ([args.chapter] if args.chapter else SPECS):
        build_chapter(ch)


if __name__ == "__main__":
    main()
