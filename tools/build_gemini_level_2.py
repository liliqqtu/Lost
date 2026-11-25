"""
Complete Level 2 Gemini Map & Scene Exporter
Author: Gemini
Scene: 风缘花亭·花亭礼拜堂
"""
import struct
import base64
import json
from pathlib import Path
from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "tests/.runtime_saves/level_2_gemini"
OUT.mkdir(parents=True, exist_ok=True)

V_TEX = ROOT / "assets/graphics/Tilesets/FE8 - Village - 0e000f10.png"
T_TEX = ROOT / "assets/graphics/Tilesets/FE8 - Temple - 8800898a.png"

WIDTH = 18
HEIGHT = 16

class Tile:
    def __init__(self, src, tx, ty, name, tid, rule="正常", fly=True):
        self.src = int(src)
        self.tx = int(tx)
        self.ty = int(ty)
        self.name = str(name)
        self.tid = str(tid)
        self.rule = str(rule)
        self.fly = bool(fly)

# Palette Definitions
G0 = Tile(0, 4, 14, "平原", "plains") # plain grass
G1 = Tile(0, 4, 15, "平原", "plains") # grass var 1
G2 = Tile(0, 4, 16, "平原", "plains") # grass var 2
G3 = Tile(0, 6, 16, "平原", "plains") # grass var 3
G4 = Tile(0, 9, 14, "平原", "plains") # grass edge
G5 = Tile(0, 9, 15, "平原", "plains") # grass shadow

R_STN = Tile(0, 1, 4, "道路", "road") # stone cobblestone
R_DIRT = Tile(0, 10, 18, "道路", "road") # dirt path h
R_DIRT_V = Tile(0, 9, 18, "道路", "road") # dirt path v
R_DIRT_C = Tile(0, 6, 14, "道路", "road") # dirt path center
R_DIRT_E = Tile(0, 6, 13, "道路", "road") # dirt path edge

FL_RED = Tile(0, 16, 8, "平原", "plains") # red flowers
FL_WHT = Tile(0, 15, 8, "平原", "plains") # white flowers
FL_YEL = Tile(0, 11, 5, "平原", "plains") # yellow flowers
BUSH = Tile(0, 17, 6, "森林", "forest")   # hedge / bush
TREE = Tile(0, 1, 8, "森林", "forest")     # dense tree canopy
TREE_TOP = Tile(0, 1, 7, "森林", "forest")
TREE_SIDE = Tile(0, 0, 8, "森林", "forest")

TR_TL = Tile(0, 9, 29, "建筑", "building", "禁止", False)
TR_TM = Tile(0, 10, 29, "建筑", "building", "禁止", False)
TR_TR = Tile(0, 11, 29, "建筑", "building", "禁止", False)
TR_BL = Tile(0, 9, 30, "建筑", "building", "禁止", False)
TR_BM = Tile(0, 10, 30, "建筑", "building", "禁止", False)
TR_BR = Tile(0, 11, 30, "建筑", "building", "禁止", False)

POST_TL = Tile(0, 3, 21, "建筑", "building", "禁止", False)
POST_TM = Tile(0, 4, 21, "建筑", "building", "禁止", False)
POST_TR = Tile(0, 5, 21, "建筑", "building", "禁止", False)
POST_BL = Tile(0, 3, 22, "建筑", "building", "禁止", False)
POST_BM = Tile(0, 4, 22, "建筑", "building", "禁止", False)
POST_BR = Tile(0, 5, 22, "建筑", "building", "禁止", False)

FENCE_H = Tile(0, 0, 7, "墙壁", "wall", "禁止", False)
FENCE_POST = Tile(0, 10, 17, "墙壁", "wall", "禁止", False)
BENCH = Tile(0, 10, 16, "平原", "plains")

W_WALL = Tile(0, 11, 21, "墙壁", "wall", "禁止", False)
W_TOP = Tile(0, 11, 22, "墙壁", "wall", "禁止", False)
W_SHAD = Tile(0, 10, 22, "墙壁", "wall", "禁止", False)
W_GATE_L = Tile(0, 16, 30, "墙壁", "wall", "禁止", False)
W_GATE_R = Tile(0, 17, 30, "墙壁", "wall", "禁止", False)

ROOF_L = Tile(0, 12, 25, "建筑", "building", "禁止", False)
ROOF_M = Tile(0, 13, 27, "建筑", "building", "禁止", False)
ROOF_R = Tile(0, 13, 25, "建筑", "building", "禁止", False)
ROOF_EAVE_L = Tile(0, 16, 28, "建筑", "building", "禁止", False)
ROOF_EAVE_M = Tile(0, 15, 28, "建筑", "building", "禁止", False)
ROOF_EAVE_M2 = Tile(0, 14, 28, "建筑", "building", "禁止", False)
ROOF_EAVE_R = Tile(0, 13, 28, "建筑", "building", "禁止", False)

IW_WALL = Tile(0, 11, 11, "墙壁", "wall", "禁止", False)
IW_SHAD = Tile(0, 10, 22, "墙壁", "wall", "禁止", False)
IW_DOOR = Tile(0, 23, 30, "门", "door")
IW_DOOR_FRAME_L = Tile(0, 16, 30, "墙壁", "wall", "禁止", False)
IW_DOOR_FRAME_R = Tile(0, 17, 30, "墙壁", "wall", "禁止", False)

FL_WOOD1 = Tile(0, 26, 14, "地板", "floor")
FL_WOOD2 = Tile(0, 26, 15, "地板", "floor")
FL_WOOD3 = Tile(0, 26, 16, "地板", "floor")
FL_STN1 = Tile(0, 27, 14, "地板", "floor")
FL_STN2 = Tile(0, 27, 15, "地板", "floor")
FL_STN3 = Tile(0, 27, 16, "地板", "floor")

T_PILLAR = Tile(1, 14, 4, "柱子", "pillar")
T_MARBLE = Tile(1, 6, 0, "地板", "floor")
T_CARPET = Tile(1, 11, 1, "地板", "floor")
T_ALTAR = Tile(1, 19, 10, "地板", "floor")
T_CHEST = Tile(1, 10, 3, "逃脱口", "escape")

def build_map():
    grid = [[G0 for _ in range(WIDTH)] for _ in range(HEIGHT)]

    grid[0] = [
        TREE, TREE_TOP, TREE, W_TOP, W_TOP, W_TOP, W_TOP, R_DIRT_C, R_DIRT_C, R_DIRT_C, W_TOP, W_TOP, W_TOP, W_TOP, TREE_TOP, TREE, TREE, TREE
    ]
    grid[1] = [
        TREE, BUSH, W_WALL, W_WALL, R_DIRT_V, R_DIRT_V, W_GATE_L, R_DIRT_C, R_DIRT_C, R_DIRT_C, W_GATE_R, W_WALL, R_DIRT_V, R_DIRT_V, W_WALL, BUSH, TREE, TREE
    ]
    grid[2] = [
        TREE_SIDE, POST_TL, POST_TM, POST_TR, R_DIRT_V, R_DIRT_V, G1, R_DIRT_C, R_STN, R_DIRT_C, G2, FL_WHT, R_DIRT_V, R_DIRT_V, FL_RED, BUSH, TREE, TREE
    ]
    grid[3] = [
        TREE_SIDE, POST_BL, POST_BM, POST_BR, G0, G3, R_DIRT_E, R_DIRT_C, R_STN, R_DIRT_C, FL_YEL, G1, R_DIRT_V, R_DIRT_V, G2, FL_WHT, BUSH, TREE
    ]
    grid[4] = [
        BUSH, G1, TR_TL, TR_TR, R_DIRT_V, BENCH, G0, R_DIRT_C, R_STN, R_DIRT_C, G1, FL_RED, G3, R_DIRT_V, FL_YEL, G0, BUSH, TREE
    ]
    grid[5] = [
        G1, G0, TR_BL, TR_BR, R_DIRT_V, G2, G4, R_DIRT_C, R_STN, R_DIRT_C, G5, G0, R_DIRT_E, R_DIRT_V, G1, G2, G0, BUSH
    ]
    grid[6] = [
        G2, G3, ROOF_EAVE_L, ROOF_EAVE_M, R_STN, ROOF_EAVE_M2, ROOF_EAVE_M, R_STN, R_STN, R_STN, ROOF_EAVE_M, ROOF_EAVE_M2, ROOF_EAVE_M, ROOF_EAVE_M, ROOF_EAVE_R, R_STN, G1, G0
    ]
    grid[7] = [
        G0, G1, IW_WALL, FL_STN1, FL_STN2, T_PILLAR, FL_STN3, FL_STN2, T_CARPET, FL_STN1, FL_STN2, T_PILLAR, FL_STN3, FL_STN2, FL_STN1, IW_WALL, G2, G3
    ]
    grid[8] = [
        G1, G2, IW_WALL, FL_STN2, FL_STN3, T_PILLAR, FL_STN1, FL_STN2, T_CARPET, FL_STN3, BENCH, T_PILLAR, FL_STN2, FL_STN1, FL_STN3, IW_WALL, G0, G1
    ]
    grid[9] = [
        G0, G3, IW_WALL, FL_STN1, FL_STN2, FL_STN3, FL_STN1, FL_STN2, T_CARPET, FL_STN3, FL_STN1, FL_STN2, FL_STN3, FL_STN1, FL_STN2, IW_WALL, G3, G2
    ]
    grid[10] = [
        G2, G0, IW_WALL, IW_WALL, IW_WALL, IW_WALL, FL_STN2, FL_STN1, T_CARPET, FL_STN2, IW_WALL, IW_WALL, IW_WALL, IW_WALL, IW_WALL, IW_WALL, G1, G0
    ]
    grid[11] = [
        G1, G2, IW_WALL, FL_WOOD1, FL_WOOD2, FL_WOOD3, IW_WALL, IW_DOOR_FRAME_L, R_STN, FL_STN2, IW_DOOR_FRAME_R, IW_WALL, T_MARBLE, T_MARBLE, IW_DOOR, IW_WALL, G0, G1
    ]
    grid[12] = [
        G0, G1, IW_WALL, BENCH, FL_WOOD2, FL_WOOD3, FL_WOOD1, FL_WOOD2, FL_WOOD3, FL_WOOD1, IW_WALL, IW_WALL, T_ALTAR, T_CHEST, T_MARBLE, W_WALL, G2, G3
    ]
    grid[13] = [
        G2, G3, IW_WALL, FL_WOOD3, FL_WOOD1, FL_WOOD2, FL_WOOD3, FL_WOOD1, FL_WOOD2, FL_WOOD3, FL_WOOD1, IW_WALL, T_MARBLE, T_MARBLE, T_MARBLE, W_WALL, R_DIRT_V, R_DIRT_C
    ]
    grid[14] = [
        G1, G0, IW_WALL, IW_WALL, IW_WALL, IW_WALL, IW_WALL, IW_WALL, R_STN, IW_WALL, IW_WALL, IW_WALL, IW_WALL, IW_WALL, IW_WALL, IW_WALL, R_DIRT_V, R_DIRT_C
    ]
    grid[15] = [
        TREE, TREE, BUSH, G1, G0, G2, G3, R_STN, R_STN, R_STN, G1, G0, BUSH, TREE, TREE, R_DIRT_C, R_DIRT_C, R_DIRT_C
    ]

    return grid

def export_tileset_tres(grid, out_path):
    catalog = json.loads((ROOT / "data/terrain/tileset_catalog.json").read_text(encoding="utf-8"))
    
    # Collect unique tiles by source
    sources_tiles = {0: {}, 1: {}}
    for y in range(HEIGHT):
        for x in range(WIDTH):
            t = grid[y][x]
            key = (t.tx, t.ty)
            if key not in sources_tiles[t.src]:
                sources_tiles[t.src][key] = t

    lines = ['[gd_resource type="TileSet" format=3 uid="uid://geminilevel2tileset"]\n\n']
    lines.append('[ext_resource type="Texture2D" path="res://assets/graphics/Tilesets/FE8 - Village - 0e000f10.png" id="tex0"]\n')
    lines.append('[ext_resource type="Texture2D" path="res://assets/graphics/Tilesets/FE8 - Temple - 8800898a.png" id="tex1"]\n\n')

    for src in [0, 1]:
        lines.append(f'[sub_resource type="TileSetAtlasSource" id="Atlas{src}"]\n')
        lines.append(f'texture = ExtResource("tex{src}")\n')
        for (tx, ty), t in sorted(sources_tiles[src].items()):
            lines.append(f'{tx}:{ty}/0 = 0\n')
            rule_str = "禁止" if t.name in ("墙壁", "建筑") else t.rule
            fly_str = "true" if t.fly else "false"
            lines.append(f'{tx}:{ty}/0/custom_data_0 = "{t.name}"\n')
            lines.append(f'{tx}:{ty}/0/custom_data_1 = "{t.tid}"\n')
            lines.append(f'{tx}:{ty}/0/custom_data_2 = "gemini_{src}_{tx}_{ty}_0"\n')
            lines.append(f'{tx}:{ty}/0/custom_data_5 = "{rule_str}"\n')
            lines.append(f'{tx}:{ty}/0/custom_data_6 = {fly_str}\n')
        lines.append('\n')

    lines.append('[resource]\n')
    for i, field in enumerate(catalog["fields"]):
        lines.append(f'custom_data_layer_{i}/name = "{field["name"]}"\n')
        lines.append(f'custom_data_layer_{i}/type = {field["godot_variant_type"]}\n')

    lines.append('sources/0 = SubResource("Atlas0")\n')
    lines.append('sources/1 = SubResource("Atlas1")\n')
    lines.append('metadata/story_floor = Vector3i(0, 26, 15)\n')
    lines.append('metadata/story_wall = Vector3i(0, 11, 21)\n')

    out_path.write_text("".join(lines), encoding="utf-8")
    print(f"Exported TileSet resource to {out_path}")

def export_scene_tscn(grid, tileset_res_path, scene_path):
    # Pack tile_map_data
    payload = bytearray(b"\x00\x00")
    for y in range(HEIGHT):
        for x in range(WIDTH):
            t = grid[y][x]
            payload += struct.pack("<6h", x, y, t.src, t.tx, t.ty, 0)
    data_b64 = base64.b64encode(payload).decode("ascii")

    # Relative path from project root to tileset
    res_tileset = "res://" + str(tileset_res_path.relative_to(ROOT)).replace("\\", "/")

    # We make scene derive from res://scene/level/level_2_gemini/level_2_gemini.gd
    scene_text = f"""[gd_scene format=4 uid="uid://geminilevel2scene"]

[ext_resource type="Script" path="res://scene/level/level_2_gemini/level_2_gemini.gd" id="1_script"]
[ext_resource type="TileSet" path="{res_tileset}" id="2_tileset"]
[ext_resource type="Texture2D" uid="uid://c5n5wawfxq0xr" path="res://assets/graphics/UI/maphighlight.png" id="3_highlight"]
[ext_resource type="PackedScene" uid="uid://bfrx3eeqe2vcs" path="res://scene/ui/camera.tscn" id="4_cam"]
[ext_resource type="PackedScene" uid="uid://d2kohdrb8xqeu" path="res://scene/ui/cursor.tscn" id="5_cursor"]

[sub_resource type="TileSetAtlasSource" id="TileSetAtlasSource_uafsf"]
texture = ExtResource("3_highlight")
0:0/0 = 0
1:0/0 = 0
0:1/0 = 0

[sub_resource type="TileSet" id="TileSet_uafsf"]
sources/0 = SubResource("TileSetAtlasSource_uafsf")

[node name="Level2Gemini" type="Node2D" unique_id=1419324478]
script = ExtResource("1_script")

[node name="Camera" parent="." unique_id=1528821250 instance=ExtResource("4_cam")]

[node name="TileMapLayer" type="TileMapLayer" parent="." unique_id=545868166]
tile_map_data = PackedByteArray("{data_b64}")
tile_set = ExtResource("2_tileset")

[node name="HighLightMapLayer" type="TileMapLayer" parent="." unique_id=237262519]
tile_set = SubResource("TileSet_uafsf")

[node name="Units" type="Node2D" parent="." unique_id=1775199380]

[node name="Cursor" parent="." unique_id=326352118 instance=ExtResource("5_cursor")]

[node name="CanvasLayer" type="CanvasLayer" parent="." unique_id=1935131459]

[node name="Phase Switch" type="TextureRect" parent="CanvasLayer" unique_id=937541117]
visible = false
mouse_filter = 2
"""
    scene_path.write_text(scene_text, encoding="utf-8")
    print(f"Exported Scene file to {scene_path}")

def export_gd_script(gd_path):
    gd_text = """extends "res://scene/level/story_chapter.gd"

## Level 2 Gemini: 第二章《风缘花亭》
## 拥有细腻生动的 GBA 风格风缘花亭与花亭礼拜堂地图，无缝兼容战役机制与事件

func _init() -> void:
	chapter = 2

func _ready() -> void:
	super._ready()
"""
    gd_path.write_text(gd_text, encoding="utf-8")
    print(f"Exported GDScript file to {gd_path}")

if __name__ == "__main__":
    grid = build_map()
    
    # Export TileSet resource
    tres_path = ROOT / "data/terrain/chapter_2_gemini_tileset.tres"
    export_tileset_tres(grid, tres_path)

    # Export Scene and Script
    scene_dir = ROOT / "scene/level/level_2_gemini"
    scene_dir.mkdir(parents=True, exist_ok=True)
    
    gd_path = scene_dir / "level_2_gemini.gd"
    export_gd_script(gd_path)

    scene_path = scene_dir / "level_2_gemini.tscn"
    export_scene_tscn(grid, tres_path, scene_path)
    
    print("Level 2 Gemini fully generated!")
