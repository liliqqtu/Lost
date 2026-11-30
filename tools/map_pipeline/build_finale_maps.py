"""Build chapters 7–9 from original layouts with the project's Tiled palettes."""
from __future__ import annotations

import argparse
from pathlib import Path

from export_tmx_to_godot import export_to_godot
from tmx_io import load_tsx_info, render_tmx_preview, write_tmx

ROOT = Path(__file__).resolve().parents[2]
TILED = ROOT / "tools/tiled"
PREVIEWS = ROOT / "tests/.runtime_saves/continuation_maps"

VILLAGE = {
    ".": [(0, 5), (1, 5), (0, 6), (1, 6)],
    ",": [(4, 15), (4, 16)],
    "T": [(2, 18), (3, 18), (0, 13)],
    "B": [(7, 11)],
    "=": [(6, 12), (7, 12)],
    "[": [(25, 6)],
    "]": [(26, 6)],
    "_": [(13, 16)],
    "S": [(5, 12)],
    "C": [(0, 11), (1, 11)],
    "W": [(26, 16), (27, 16)],
}
TEMPLE = {
    ".": [(2, 2), (2, 5), (3, 5), (4, 4)],
    ",": [(29, 30), (30, 30)],
    "m": [(12, 20), (13, 21)],
    "_": [(14, 31), (15, 31)],
    "U": [(26, 15), (15, 30)],
    "S": [(7, 31)],
    "P": [(11, 29)],
    "G": [(24, 25)],
    "A": [(17, 8), (18, 8)],
}


class Board:
    """A small semantic grid with optional atlas stamps for architectural details."""

    def __init__(self, width: int, height: int, base: str = "."):
        self.width = width
        self.height = height
        self.cells = {(x, y): base for y in range(height) for x in range(width)}
        self.stamps = {}

    def put(self, kind: str, *cells: tuple[int, int]) -> None:
        for cell in cells:
            if cell not in self.cells:
                raise ValueError(f"Out-of-bounds terrain cell: {cell}")
            self.cells[cell] = kind

    def box(self, x0: int, y0: int, x1: int, y1: int, kind: str) -> None:
        self.put(kind, *((x, y) for y in range(y0, y1 + 1) for x in range(x0, x1 + 1)))

    def room(self, x0: int, y0: int, x1: int, y1: int, floor: str,
             openings: tuple[tuple[int, int], ...]) -> None:
        self.box(x0, y0, x1, y1, "#")
        self.box(x0 + 1, y0 + 1, x1 - 1, y1 - 1, floor)
        self.put(floor, *openings)

    def stamp(self, x: int, y: int, atlas_x: int, atlas_y: int, width: int, height: int) -> None:
        for dy in range(height):
            for dx in range(width):
                self.stamps[x + dx, y + dy] = (atlas_x + dx, atlas_y + dy)


def salt_sluice() -> Board:
    board = Board(22, 17)
    board.box(0, 7, 21, 9, "W")
    board.box(0, 6, 2, 7, "W")
    board.box(19, 9, 21, 10, "W")
    board.box(5, 0, 7, 6, ",")
    board.box(5, 10, 7, 16, ",")
    board.box(6, 12, 16, 13, ",")
    board.box(5, 4, 13, 5, ",")
    board.box(14, 5, 16, 12, ",")
    board.box(5, 7, 5, 9, "[")
    board.box(6, 7, 6, 9, "_")
    board.box(7, 7, 7, 9, "]")
    board.box(14, 7, 16, 9, ",")

    # A lock keeper's house opens into its sheltered south-bank yard.
    board.stamp(0, 10, 3, 29, 3, 2)
    board.box(3, 10, 5, 11, ",")
    board.put("C", (1, 12), (2, 12), (4, 11), (13, 11))

    # The north archive can be entered directly from either crossing.
    board.room(14, 1, 20, 6, "_", ((14, 5), (15, 6), (16, 6), (20, 1), (20, 2)))
    board.put("S", (14, 5), (16, 6))
    board.put("C", (15, 2), (18, 2), (19, 4), (18, 5))
    board.stamp(19, 3, 6, 11, 1, 1)
    board.stamp(8, 1, 3, 29, 3, 2)
    board.put("T", (0, 0), (1, 0), (0, 1), (2, 2), (3, 3), (1, 4),
              (11, 0), (12, 1), (13, 2), (9, 6), (10, 6), (11, 6),
              (2, 13), (0, 14), (1, 15), (2, 16), (10, 15), (11, 15),
              (12, 16), (17, 13), (19, 14), (20, 14), (21, 16), (21, 3))
    return board


def long_embankment() -> Board:
    board = Board(24, 18)
    for y in range(board.height):
        west_edge = 5 if y < 5 else 4 if y < 15 else 5
        west_bank = 9 if y < 8 else 8
        east_bank = 14 if y < 6 else 15
        east_edge = 18 if y < 5 else 19 if y < 13 else 18
        board.box(west_edge, y, west_bank, y, "W")
        board.box(east_bank, y, east_edge, y, "W")
    board.box(10, 2, 13, 17, ",")
    board.box(9, 14, 14, 17, ",")
    board.box(2, 5, 3, 15, ",")
    board.box(20, 3, 21, 13, ",")
    board.box(4, 10, 8, 10, "B")
    board.box(4, 11, 8, 11, "B")
    board.box(15, 8, 19, 8, "=")
    board.box(15, 12, 19, 12, "B")
    board.put("S", (3, 10), (20, 8))
    board.stamp(20, 8, 4, 12, 1, 1)

    # Low embankment crown and separate guard platforms where each canal enters.
    board.box(10, 1, 13, 1, "#")
    board.box(10, 2, 13, 3, "_")
    board.put("S", (10, 4), (13, 4))
    board.stamp(0, 11, 3, 29, 3, 2)
    board.stamp(21, 8, 3, 29, 3, 2)
    board.put("C", (10, 6), (13, 6), (10, 10), (13, 8), (12, 12),
              (3, 8), (3, 12), (22, 6), (22, 10))
    board.put("T", (0, 0), (1, 0), (2, 1), (0, 2), (1, 3), (0, 4),
              (3, 4), (0, 6), (0, 8), (0, 12), (1, 13), (0, 15), (2, 16),
              (3, 17), (20, 0), (21, 0), (23, 0), (22, 1), (23, 3), (23, 6),
              (22, 11), (23, 13), (20, 16), (21, 17), (23, 17))
    return board


def echo_sanctuary() -> Board:
    board = Board(23, 18, "M")
    board.box(0, 16, 22, 17, "m")
    board.box(4, 14, 18, 17, ".")
    board.box(8, 14, 13, 17, ",")

    board.room(1, 7, 21, 15, "_", ((8, 15), (9, 15), (10, 15), (11, 15), (12, 15), (13, 15)))
    board.box(3, 9, 6, 12, "A")
    board.box(7, 10, 7, 11, "_")
    board.box(15, 9, 19, 12, "U")
    board.put("P", (3, 10), (5, 12), (8, 9), (8, 12), (14, 9), (14, 12), (19, 10))

    # Two raised galleries flank the straight central stair leading toward the seal.
    board.room(1, 5, 8, 8, "U", ((3, 5), (4, 8), (7, 8), (8, 6)))
    board.room(14, 2, 21, 9, "U", ((20, 9), (15, 9), (14, 6), (17, 9)))
    board.box(8, 5, 14, 7, "U")
    board.box(10, 5, 12, 10, "U")
    board.put("P", (10, 6), (12, 6), (16, 4), (20, 4), (16, 7), (20, 7))
    board.put("S", (4, 8), (7, 8), (10, 10), (11, 9), (12, 10), (15, 9), (17, 9), (20, 9))
    board.stamp(17, 3, 9, 7, 3, 3)
    board.stamp(3, 10, 9, 7, 3, 3)

    # Sanctum walls are impassable even to fliers. The objective opens only the central gate.
    board.room(8, 0, 14, 4, "A", ())
    board.put("G", (11, 4))
    board.put("P", (9, 2), (13, 2))
    return board


CHAPTERS = {
    7: (salt_sluice, "FE8_Village.tsx", (13, 16), (12, 19), (5, 14), {
        "账册": (19, 3), "维铎": (16, 4), "莉汀": (3, 10),
    }),
    8: (long_embankment, "FE8_Village.tsx", (13, 16), (12, 19), (11, 15), {
        "西闸": (3, 10), "东闸": (20, 8), "灰侯": (11, 3),
    }),
    9: (echo_sanctuary, "FE8_Abandoned_temple.tsx", (14, 31), (21, 25), (11, 15), {
        "下层封铃": (4, 11), "上层封铃": (18, 4), "赫珀": (11, 3), "封门": (11, 4),
    }),
}


def atlas_cell(board: Board, cell: tuple[int, int], temple: bool) -> tuple[int, int]:
    if cell in board.stamps:
        return board.stamps[cell]
    x, y = cell
    kind = board.cells[cell]
    north = board.cells.get((x, y - 1))
    south = board.cells.get((x, y + 1))
    west = board.cells.get((x - 1, y))
    east = board.cells.get((x + 1, y))
    if kind == "M":
        # Keep cliffs contiguous instead of repeating a single diagonal peak.
        return (12 + x % 7, 13 + y % 5)
    if kind == "#":
        if temple:
            if south == "#" and west != "#" and east == "#":
                return (8, 24)
            if south == "#" and east != "#" and west == "#":
                return (9, 24)
            return (6, 25) if (north == "#" or south == "#") else (6, 24)
        return (12, 21) if (north == "#" or south == "#") else (12, 19)
    if kind == "W" and not temple:
        if west not in (None, "W", "B", "=", "]"):
            return (22, 25 + y % 2)
        if east not in (None, "W", "B", "=", "["):
            return (24, 25 + y % 2)
        if north not in (None, "W", "B", "="):
            return (22 + x % 2, 13)
    choices = (TEMPLE if temple else VILLAGE)[kind]
    return choices[(x * 7 + y * 11) % len(choices)]


def create_scene(path: Path, chapter: int, start_cell: tuple[int, int]) -> None:
    if path.exists():
        return
    x, y = (coord * 16 for coord in start_cell)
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


def build(chapter: int) -> None:
    make_board, atlas, floor, wall, start_cell, landmarks = CHAPTERS[chapter]
    board = make_board()
    tsx_path = TILED / atlas
    tsx = load_tsx_info(tsx_path)
    cells = [atlas_cell(board, cell, chapter == 9) for cell in board.cells]
    gids = [ty * tsx["columns"] + tx + 1 for tx, ty in cells]
    objects = [{"name": name, "x": x, "y": y, "w": 1, "h": 1} for name, (x, y) in landmarks.items()]
    tmx_path = TILED / f"level_{chapter}_draft.tmx"
    write_tmx(tmx_path, board.width, board.height, tsx_path, {"Main": gids}, objects)
    scene = ROOT / f"scene/level/level_{chapter}/level_{chapter}.tscn"
    create_scene(scene, chapter, start_cell)
    export_to_godot(tmx_path, ROOT / f"data/terrain/chapter_{chapter}_tileset.tres", scene, floor, wall)
    PREVIEWS.mkdir(parents=True, exist_ok=True)
    render_tmx_preview(tmx_path, PREVIEWS / f"level_{chapter}.png", scale=2)


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--chapter", type=int, choices=CHAPTERS)
    args = parser.parse_args()
    for chapter in [args.chapter] if args.chapter else CHAPTERS:
        build(chapter)


if __name__ == "__main__":
    main()
