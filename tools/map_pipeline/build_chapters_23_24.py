"""Build the witness gallery and the final seal chamber through Tiled."""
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

GALLERY_TILES = {
    "ground": ((2, 2), (6, 2), (2, 3)),
    "approach": ((17, 10),),
    "forest": ((2, 6), (3, 6), (0, 7)),
    "stone": ((10, 26),),
    "gallery": ((17, 22),),
    "grating": ((24, 27),),
    "stair": ((5, 14),),
    "pillar": ((15, 22),),
}

SANCTUM_TILES = {
    "rock": ((3, 5), (6, 6), (4, 4), (11, 4), (12, 4), (10, 7)),
    "stone": ((18, 23),),
    "worn": ((19, 23), (18, 24)),
    "court": ((20, 22), (18, 23)),
    "stair": ((5, 30),),
    "pillar": ((8, 25),),
    "rail": ((10, 23),),
    "rack": ((25, 17),),
    "mouth": ((27, 23),),
    "fissure": ((22, 8), (23, 8), (23, 9), (22, 9)),
    "wall": ((4, 24), (7, 25), (8, 24)),
}
SANCTUM_TERRAIN = {
    "rock": "高山", "stone": "地板", "worn": "地板", "court": "地板",
    "stair": "楼梯", "pillar": "柱子", "rail": "地板", "rack": "地板",
    "mouth": "地板", "fissure": "湖泊", "wall": "墙壁",
}


def witness_gallery() -> Board:
    board = Board(30, 24, "ground")
    board.box(1, 2, 28, 16, "stone")
    board.box(1, 2, 28, 2, "#")
    board.box(1, 3, 1, 16, "#")
    board.box(28, 3, 28, 16, "#")
    board.box(9, 3, 9, 13, "#")
    board.put("stair", (9, 8), (9, 10), (9, 13))
    board.box(20, 3, 20, 7, "#")
    board.box(20, 10, 20, 12, "#")
    board.put("stair", (20, 11))

    # A formal dais fans out into two corridors. Benches leave a clear aisle.
    board.box(11, 1, 19, 5, "carpet")
    board.box(11, 1, 19, 1, "#")
    board.put("pillar", (11, 2), (19, 2), (11, 5), (19, 5))
    board.box(12, 6, 18, 14, "gallery")
    board.box(14, 5, 16, 14, "carpet")
    board.box(13, 6, 17, 6, "stair")
    board.put("pillar", (11, 7), (19, 7), (11, 11), (19, 11), (12, 15), (18, 15))
    board.box(3, 4, 8, 8, "gallery")
    board.box(5, 4, 6, 13, "stone")
    board.put("pillar", (3, 5), (4, 5), (7, 5), (8, 5), (3, 7), (4, 7), (7, 7), (8, 7))
    board.put("stair", (7, 9), (5, 12), (6, 12), (7, 12))

    # The trapped guard has only this gate. Use ordinary masonry semantics,
    # since the chapter's outside crank is what raises it.
    board.room(22, 5, 27, 12, "gallery", ())
    board.put("grating", (24, 12))
    board.put("stair", (24, 13))

    board.box(1, 16, 28, 16, "#")
    board.box(5, 16, 7, 16, "stair")
    board.box(12, 16, 17, 16, "stair")
    board.box(23, 16, 25, 16, "stair")
    board.box(5, 17, 25, 21, "approach")
    board.box(11, 17, 18, 22, "stone")
    board.box(5, 19, 7, 21, "stone")
    board.box(23, 19, 25, 21, "stone")
    board.put("forest", (0, 19), (1, 20), (2, 21), (4, 22), (8, 23), (9, 22),
              (20, 22), (25, 23), (27, 21), (28, 20), (29, 18))
    return board


def final_sanctum() -> Board:
    board = Board(33, 26, "rock")
    # The west cloister curves around the split stair. The east causeway
    # climbs separately from the south niche to the northern bell platform.
    board.box(9, 20, 25, 24, "stone")
    board.box(13, 22, 20, 25, "court")
    board.box(7, 14, 11, 21, "worn")
    board.box(7, 9, 10, 14, "court")
    board.box(3, 8, 7, 12, "worn")
    board.box(4, 7, 6, 8, "wall")
    board.box(21, 14, 25, 21, "worn")
    board.box(21, 8, 26, 15, "court")
    board.box(22, 3, 27, 8, "worn")
    board.box(23, 2, 26, 3, "wall")
    board.box(19, 17, 23, 19, "court")
    board.box(26, 11, 27, 14, "wall")
    board.put("stair", (8, 17), (9, 17), (23, 14), (24, 14),
              (23, 8), (24, 8), (25, 8), (18, 20), (19, 20), (20, 20))
    board.put("pillar", (3, 9), (3, 11), (7, 8), (8, 13), (10, 18),
              (22, 4), (26, 4), (26, 8), (25, 12), (22, 17), (24, 19), (19, 19))

    board.box(10, 10, 23, 13, "stone")
    board.box(12, 4, 20, 13, "court")
    board.box(13, 1, 19, 4, "stone")
    board.box(13, 1, 19, 1, "wall")
    board.put("wall", (13, 2), (19, 2), (13, 3), (19, 3), (12, 5), (12, 6), (20, 5), (20, 6))
    board.put("mouth", (16, 4))
    board.box(14, 6, 18, 6, "stair")
    board.put("pillar", (13, 5), (19, 5), (13, 10), (19, 10))

    # Broken stairs split the audience floor without cutting the two side links.
    board.box(12, 15, 20, 16, "fissure")
    board.box(14, 14, 18, 14, "fissure")
    board.box(14, 17, 17, 18, "fissure")
    board.put("fissure", (12, 17), (11, 19), (18, 17), (18, 18))
    board.put("wall", (7, 21), (8, 21), (25, 20), (26, 20))
    board.put("rack", (16, 12), (20, 18), (24, 5), (5, 10))
    board.put("rail", (21, 18), (24, 6), (5, 11))
    return board


SPECS = {
    23: (witness_gallery, "FE8_Castle.tsx", (10, 26), (10, 13), (14, 20), {
        "见证人": (5, 7), "西席接应": (7, 9), "西廊撤出": (6, 21),
        "受困近卫": (24, 8), "东侧栅门": (24, 12), "栅门外制动": (24, 13), "东廊撤出": (24, 21),
        "王卫统领": (15, 8), "王座": (15, 2),
    }),
    24: (final_sanctum, "Lost_Black_Sanctuary.tsx", (18, 23), (4, 24), (16, 22), {
        "同鸣架": (16, 12), "取铃西": (15, 12), "取铃东": (17, 12), "取铃北": (16, 11), "取铃南": (16, 13),
        "南旧铃架": (20, 18), "南龛石轨": (21, 18),
        "北旧铃架": (24, 5), "北台石轨": (24, 6),
        "西旧铃架": (5, 10), "西廊石轨": (5, 11),
        "魔王": (16, 7), "王座退口": (16, 4),
    }),
}


def write_sanctum_tileset(path: Path) -> None:
    catalog = load_catalog(ROOT)
    root = ET.Element("tileset", {
        "version": "1.10", "tiledversion": "1.12.1", "name": path.stem,
        "tilewidth": "16", "tileheight": "16", "tilecount": "1024", "columns": "32",
    })
    ET.SubElement(root, "image", {
        "source": "../../assets/graphics/Tilesets/FE8 - Black Temple - 5f006061.png",
        "width": "512", "height": "512",
    })
    entries = sorted({(y * 32 + x, SANCTUM_TERRAIN[label], x, y)
                      for label, choices in SANCTUM_TILES.items() for x, y in choices})
    for tile_id, terrain, x, y in entries:
        terrain_id = catalog["name_to_id"][terrain]
        rules = catalog["terrain_rules"][terrain_id]
        tile = ET.SubElement(root, "tile", {"id": str(tile_id)})
        props = ET.SubElement(tile, "properties")
        for name, value in {
            "Name": terrain, "地形ID": terrain_id, "图块ID": f"black_sanctuary_{x:02}_{y:02}",
            "地面规则": rules["ground_rule"],
        }.items():
            ET.SubElement(props, "property", {"name": name, "value": value})
        fly = str(rules["flying_passable"]).lower()
        ET.SubElement(props, "property", {"name": "飞行可通行", "type": "bool", "value": fly})
    ET.indent(root, space=" ")
    ET.ElementTree(root).write(path, encoding="utf-8", xml_declaration=True)


def atlas_cell(board: Board, cell: tuple[int, int], chapter: int) -> tuple[int, int]:
    x, y = cell
    kind = board.cells[cell]
    if kind == "#":
        vertical = any(board.cells.get((x, row)) == "#" for row in (y - 1, y + 1))
        return (11, 14) if vertical else (10, 13)
    if kind == "carpet":
        if board.cells.get((x - 1, y)) != "carpet":
            return (17, 19)
        if board.cells.get((x + 1, y)) != "carpet":
            return (19, 19)
        return (18, 19)
    palette = SANCTUM_TILES if chapter == 24 else GALLERY_TILES
    choices = palette[kind]
    return choices[(x * 7 + y * 11) % len(choices)]


def build_chapter(chapter: int) -> None:
    layout, tileset, floor, wall, start, landmarks = SPECS[chapter]
    board = layout()
    tsx_path = TILED / tileset
    if chapter == 24:
        write_sanctum_tileset(tsx_path)
    tsx = load_tsx_info(tsx_path)
    gids = [y * tsx["columns"] + x + 1 for x, y in (atlas_cell(board, cell, chapter) for cell in board.cells)]
    if any(tsx["props"].get(gid - 1, {}).get("Name") in (None, "无效") for gid in gids):
        raise ValueError(f"Chapter {chapter} contains an unnamed or void tile")
    labels = [{"name": name, "x": x, "y": y, "w": 1, "h": 1} for name, (x, y) in landmarks.items()]
    tmx = TILED / f"level_{chapter}_draft.tmx"
    write_tmx(tmx, board.width, board.height, tsx_path, {"Main": gids}, labels)
    scene = ensure_scene_skeleton(chapter, start)
    tres = ROOT / f"data/terrain/chapter_{chapter}_tileset.tres"
    export_to_godot(tmx, tres, scene, story_floor=floor, story_wall=wall)
    PREVIEWS.mkdir(parents=True, exist_ok=True)
    render_tmx_preview(tmx, PREVIEWS / f"level_{chapter}.png", scale=2)


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--chapter", type=int, choices=SPECS)
    args = parser.parse_args()
    for chapter in [args.chapter] if args.chapter else SPECS:
        build_chapter(chapter)


if __name__ == "__main__":
    main()
