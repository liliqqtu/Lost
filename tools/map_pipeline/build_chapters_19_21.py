"""Author the grain yard, snow quarry, and outer city in the Tiled pipeline."""
from __future__ import annotations

import argparse
import xml.etree.ElementTree as ET
from pathlib import Path

from build_chapters_13_15 import ensure_scene_skeleton
from build_finale_maps import Board
from export_tmx_to_godot import export_to_godot
from fe8_terrain_map import load_catalog
from tmx_io import load_tsx_info, render_tmx_preview, write_tmx

ROOT = Path(__file__).resolve().parents[2]
TILED = ROOT / "tools/tiled"
PREVIEWS = ROOT / "tests/.runtime_saves/late_maps"

VILLAGE = {
    ".": ((0, 5), (1, 5), (0, 6), (1, 6)),
    ",": ((4, 15), (4, 16)),
    "_": ((13, 16), (13, 17), (14, 17)),
    "S": ((5, 12),),
    "C": ((0, 11), (1, 11)),
    "T": ((2, 18), (3, 18), (0, 13)),
    "G": ((17, 20),),
}

CASTLE = {
    ".": ((2, 2), (2, 3), (6, 2), (7, 2)),
    ",": ((17, 10),),
    "_": ((17, 22),),
    "U": ((10, 26),),
    "A": ((17, 23), (18, 23)),
    "P": ((15, 22),),
    "S": ((4, 14), (5, 14), (6, 14)),
    "T": ((2, 6), (3, 6), (0, 7)),
    "G": ((24, 27),),
}

SNOW = {
    ".": ((6, 0), (6, 2), (6, 3), (7, 3)),
    ",": ((17, 10), (17, 8), (17, 9), (14, 8), (15, 8)),
    "_": ((18, 10),),
    "M": tuple((x, y) for y in range(13, 17) for x in range(12, 18)),
    "#": ((10, 23), (14, 24), (5, 22)),
    "T": ((15, 22), (16, 22), (15, 23)),
    "R": ((10, 12), (8, 7)),
    "G": ((12, 24),),
    "F": ((11, 24),),
    "H": tuple((x, y) for y in range(24, 26) for x in range(7, 10)),
}
SNOW_TERRAIN = {
    ".": "平原", ",": "道路", "_": "地板", "M": "高山",
    "#": "墙壁", "T": "森林", "R": "遗迹", "G": "墙壁", "F": "地板", "H": "墙壁",
}


def grain_yard() -> Board:
    board = Board(27, 22)
    board.box(1, 3, 9, 10, ",")
    board.box(2, 3, 5, 4, "_")
    board.box(3, 8, 6, 19, ",")
    board.box(3, 15, 22, 17, ",")
    board.box(18, 12, 23, 18, "_")
    board.box(18, 12, 18, 17, "#")
    board.put("_", (18, 15), (18, 16), (18, 17))
    board.box(19, 12, 21, 12, "#")
    board.box(23, 12, 23, 14, "#")
    board.put("_", (23, 14))
    board.stamp(24, 12, 3, 29, 3, 2)
    board.stamp(24, 16, 3, 29, 3, 2)
    board.put("C", (2, 5), (2, 8), (6, 6), (7, 6), (20, 14), (21, 16), (23, 16))
    board.put("S", (9, 5), (22, 12))

    board.room(10, 2, 24, 11, "_", ())
    board.box(12, 4, 21, 8, ",")
    board.box(13, 7, 20, 9, "_")
    board.box(11, 7, 11, 9, "C")
    board.box(23, 5, 23, 8, "C")
    board.put("C", (12, 3), (13, 3), (15, 3), (19, 3), (20, 3), (21, 3),
              (12, 10), (13, 10), (14, 10), (18, 10), (19, 10), (21, 10), (23, 10))
    board.put("G", (10, 5), (22, 11), (17, 2))
    board.box(15, 0, 19, 1, "#")
    board.box(17, 0, 17, 1, ",")
    board.put("T", (0, 0), (1, 0), (2, 0), (5, 1), (7, 0), (8, 1), (10, 0),
              (12, 0), (20, 0), (23, 0), (25, 1), (26, 1), (0, 4), (0, 8),
              (0, 11), (1, 13), (0, 16), (1, 16), (1, 19), (2, 20), (3, 21),
              (8, 19), (9, 20), (10, 20), (12, 21), (17, 20), (22, 20), (24, 21))
    return board


def snow_quarry() -> Board:
    board = Board(27, 22)
    board.box(1, 0, 25, 1, "M")
    board.box(0, 1, 1, 16, "M")
    board.box(24, 0, 26, 18, "M")
    board.box(2, 2, 8, 3, "M")
    board.box(18, 2, 23, 2, "M")
    board.box(9, 2, 17, 6, "_")
    board.box(9, 7, 18, 13, "_")
    board.box(10, 13, 13, 20, ",")
    board.box(14, 13, 20, 18, ",")
    board.box(4, 14, 9, 16, ",")
    board.box(3, 16, 6, 20, ",")
    board.box(17, 10, 23, 12, ",")
    board.box(19, 10, 21, 16, ",")
    board.put("R", (3, 14), (7, 14), (7, 16), (11, 13), (9, 10), (10, 10),
              (15, 10), (16, 11), (16, 13), (18, 14), (20, 14), (23, 12))
    board.put("#", (2, 4), (3, 5), (6, 4), (7, 5), (8, 5), (9, 6), (9, 7),
              (10, 8), (12, 10), (13, 10), (14, 10), (17, 4), (18, 4), (18, 5),
              (18, 6), (22, 13), (23, 13), (22, 14), (23, 14))
    board.room(3, 7, 7, 13, "_", ())
    board.room(20, 3, 24, 9, "_", ())
    board.stamp(4, 7, 7, 24, 3, 2)
    board.stamp(21, 3, 7, 24, 3, 2)
    board.put("G", (6, 13), (21, 9))
    board.put("F", (6, 14), (21, 10))
    board.put("T", (2, 6), (2, 9), (2, 10), (0, 14), (2, 14), (1, 17), (1, 18),
              (0, 21), (1, 21), (2, 20), (6, 18), (7, 19), (8, 20), (9, 21),
              (16, 21), (17, 20), (19, 19), (21, 18), (23, 17), (24, 19), (26, 21))
    return board


def outer_city() -> Board:
    board = Board(27, 22)
    board.box(1, 0, 25, 16, "_")
    board.box(2, 5, 10, 11, "U")
    board.box(3, 6, 9, 9, ".")
    board.box(6, 9, 9, 15, "U")
    board.box(17, 6, 24, 15, "_")
    board.box(18, 10, 22, 15, "U")
    board.box(5, 17, 22, 21, ",")
    board.box(8, 18, 20, 20, "U")

    board.room(10, 1, 16, 6, "A", ((13, 6),))
    board.room(2, 1, 7, 4, "_", ((5, 4),))
    board.room(20, 1, 24, 5, "A", ((22, 5),))
    board.box(1, 0, 25, 0, "#")
    board.box(0, 0, 0, 16, "#")
    board.box(26, 0, 26, 16, "#")
    board.box(12, 10, 12, 15, "#")
    board.box(15, 10, 15, 15, "#")
    board.put("_", (12, 10), (12, 12), (15, 12))
    board.box(1, 12, 5, 12, "#")
    board.put("_", (3, 12), (5, 12))
    board.box(23, 8, 25, 8, "#")
    board.put("_", (24, 8))
    board.put("P", (3, 5), (9, 5), (4, 8), (7, 10), (10, 8), (10, 13), (11, 14),
              (16, 14), (17, 8), (19, 8), (22, 9), (22, 12), (21, 14), (23, 14),
              (7, 18), (9, 20), (19, 20), (21, 18))
    board.box(0, 16, 26, 16, "#")
    board.put("S", (9, 16), (8, 9), (20, 15))
    board.put("G", (20, 16))
    board.put("T", (1, 18), (2, 19), (3, 20), (4, 21), (23, 20), (24, 21), (25, 18), (26, 18))
    return board


SPECS = {
    19: (grain_yard, "FE8_Village.tsx", VILLAGE, (13, 16), (12, 19), (4, 15), {
        "北口移桩": (9, 5), "北口横桩": (10, 5), "北口会合": (14, 6),
        "东口开侧门": (22, 12), "粮栈侧门": (22, 11), "东口会合": (21, 8),
        "粮车甲": (16, 8), "粮车乙": (18, 8), "海涅": (16, 10),
        "山口栅门": (17, 2), "山口交接": (17, 1),
    }),
    20: (snow_quarry, "Lost_Snow_Quarry.tsx", SNOW, (18, 10), (10, 23), (13, 19), {
        "卸石坡信号": (6, 14), "下层栅门": (6, 13), "下层救援队": (5, 10),
        "碎车道信号": (21, 10), "上层栅门": (21, 9), "上层救援队": (22, 6),
        "裂角将": (13, 3), "西南避风坡一": (3, 19), "西南避风坡二": (4, 19),
    }),
    21: (outer_city, "FE8_Castle.tsx", CASTLE, (17, 22), (8, 13), (13, 18), {
        "广场交接队": (6, 7), "广场接应": (8, 9), "南门": (9, 16), "广场交接处": (10, 19),
        "漏记伤员": (20, 10), "水巷开门": (20, 15), "运水小门": (20, 16),
        "水巷交接处": (18, 19), "监交官": (13, 7),
    }),
}


def write_snow_tileset(path: Path) -> None:
    catalog = load_catalog(ROOT)
    root = ET.Element("tileset", {
        "version": "1.10", "tiledversion": "1.12.1", "name": "Lost_Snow_Quarry",
        "tilewidth": "16", "tileheight": "16", "tilecount": "1024", "columns": "32",
    })
    ET.SubElement(root, "image", {
        "source": "../../assets/graphics/Tilesets/FE6 - Snow - 66006768.png",
        "width": "512", "height": "512",
    })
    entries = sorted((y * 32 + x, label, x, y) for label, choices in SNOW.items() for x, y in choices)
    for tile_id, label, x, y in entries:
        terrain = SNOW_TERRAIN[label]
        terrain_id = catalog["name_to_id"][terrain]
        rules = catalog["terrain_rules"][terrain_id]
        tile = ET.SubElement(root, "tile", {"id": str(tile_id)})
        props = ET.SubElement(tile, "properties")
        for name, value in {
            "Name": terrain, "地形ID": terrain_id, "图块ID": f"snow_quarry_{x:02}_{y:02}",
            "地面规则": rules["ground_rule"],
        }.items():
            ET.SubElement(props, "property", {"name": name, "value": value})
        flying = str(rules["flying_passable"]).lower()
        ET.SubElement(props, "property", {"name": "飞行可通行", "type": "bool", "value": flying})
    ET.indent(root, space=" ")
    ET.ElementTree(root).write(path, encoding="utf-8", xml_declaration=True)


def atlas_cell(board: Board, cell: tuple[int, int], palette: dict) -> tuple[int, int]:
    if cell in board.stamps:
        return board.stamps[cell]
    x, y = cell
    kind = board.cells[cell]
    if kind == "#" and palette is not SNOW:
        vertical = any(board.cells.get((x, other_y)) in ("#", "G") for other_y in (y - 1, y + 1))
        if palette is CASTLE:
            return (11, 14) if vertical else (10, 13)
        return (12, 21) if vertical else (12, 19)
    if palette is SNOW and kind == "M":
        return (12 + x % 6, 13 + y % 4)
    if palette is SNOW and kind == ",":
        edges = (((0, -1), (17, 8)), ((0, 1), (17, 9)), ((-1, 0), (14, 8)), ((1, 0), (15, 8)))
        for (dx, dy), tile in edges:
            if board.cells.get((x + dx, y + dy)) not in (",", "_", "F"):
                return tile
        return (17, 10)
    choices = palette[kind]
    return choices[(x * 7 + y * 11) % len(choices)]


def build_chapter(chapter: int) -> None:
    make_board, atlas, palette, floor, wall, start_cell, landmarks = SPECS[chapter]
    board = make_board()
    tsx_path = TILED / atlas
    if chapter == 20:
        write_snow_tileset(tsx_path)
    tsx = load_tsx_info(tsx_path)
    painted = [atlas_cell(board, cell, palette) for cell in board.cells]
    gids = [y * tsx["columns"] + x + 1 for x, y in painted]
    if any(tsx["props"].get(gid - 1, {}).get("Name") in (None, "无效") for gid in gids):
        raise ValueError(f"Chapter {chapter} contains an unnamed or void tile")
    objects = [{"name": name, "x": x, "y": y, "w": 1, "h": 1} for name, (x, y) in landmarks.items()]
    tmx_path = TILED / f"level_{chapter}_draft.tmx"
    write_tmx(tmx_path, board.width, board.height, tsx_path, {"Main": gids}, objects)
    tscn_path = ensure_scene_skeleton(chapter, start_cell)
    tres_path = ROOT / f"data/terrain/chapter_{chapter}_tileset.tres"
    export_to_godot(tmx_path, tres_path, tscn_path, story_floor=floor, story_wall=wall)
    PREVIEWS.mkdir(parents=True, exist_ok=True)
    render_tmx_preview(tmx_path, PREVIEWS / f"level_{chapter}.png", scale=2)


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--chapter", type=int, choices=SPECS)
    args = parser.parse_args()
    for chapter in [args.chapter] if args.chapter else SPECS:
        build_chapter(chapter)


if __name__ == "__main__":
    main()
