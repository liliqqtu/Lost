"""Build the Echo Sanctuary outer terraces in Tiled and export the Godot scene."""
from __future__ import annotations

from pathlib import Path

from build_chapters_13_15 import ensure_scene_skeleton
from build_finale_maps import Board
from export_tmx_to_godot import export_to_godot
from tmx_io import load_tsx_info, render_tmx_preview, write_tmx

ROOT = Path(__file__).resolve().parents[2]
TILED = ROOT / "tools/tiled"
PREVIEW_DIR = ROOT / "tests/.runtime_saves/late_maps"
TSX = TILED / "FE8_Abandoned_temple.tsx"
LANDMARKS = {
    "西平台接应": (7, 12),
    "台守": (6, 10),
    "西侧旧石轨撤出口": (6, 20),
    "东平台接应": (21, 11),
    "运架队": (22, 8),
    "东侧外阶撤出口": (22, 20),
    "敲响外台石轨": (14, 17),
    "无面将": (14, 7),
    "裂阶停点": (14, 10),
    "外台引诱点": (14, 13),
    "冲开的旧内门": (14, 5),
    "北厅石门": (14, 3),
}
TILES = {
    ".": ((2, 2), (4, 4), (2, 5)),
    "p": ((5, 6), (6, 6)),
    "o": ((18, 30),),
    "s": ((7, 31),),
    "f": ((15, 31), (15, 30)),
    "e": ((26, 15), (27, 15)),
    "pavement": ((17, 8),),
    "pillar": ((11, 29),),
    "water": ((20, 7), (21, 7)),
    "closed": ((24, 25),),
    "rail": ((11, 30),),
}


def outer_terraces() -> Board:
    board = Board(29, 24, "mountain")
    # The side terraces carry people down two different edges of the quarry.
    board.box(3, 7, 8, 12, "f")
    board.box(4, 8, 6, 10, "pavement")
    board.box(5, 11, 8, 17, "e")
    board.box(5, 16, 7, 20, "f")
    board.box(4, 19, 8, 21, "e")
    board.box(20, 6, 25, 11, "f")
    board.box(21, 7, 24, 9, "pavement")
    board.box(20, 11, 23, 17, "e")
    board.box(21, 16, 23, 20, "f")
    board.box(20, 19, 24, 21, "e")
    board.put("pillar", (4, 8), (7, 8), (4, 11), (8, 8), (5, 13), (5, 17),
              (21, 7), (24, 7), (24, 10), (23, 13), (23, 17))
    board.put("s", (6, 12), (7, 12), (6, 16), (7, 16), (21, 11), (22, 11),
              (21, 16), (22, 16))

    # The broken approach overlooks two runnels. Crossings give access to either
    # side of the Faceless General while the escort can stay outside the middle.
    board.box(9, 11, 10, 14, "water")
    board.box(9, 16, 10, 18, "water")
    board.box(18, 10, 19, 14, "water")
    board.box(18, 16, 19, 18, "water")
    board.box(11, 7, 17, 13, "f")
    board.box(11, 12, 17, 17, "e")
    board.box(12, 7, 16, 12, "pavement")
    board.box(13, 10, 15, 10, "s")
    board.box(13, 14, 15, 14, "s")
    board.box(8, 10, 11, 10, "o")
    board.box(17, 9, 20, 9, "o")
    board.box(8, 15, 11, 15, "o")
    board.box(17, 15, 20, 15, "o")
    board.put("#", (10, 9), (11, 9), (10, 11), (17, 10), (17, 11),
              (11, 16), (12, 16), (16, 16), (17, 16))

    # The inner hall is a skyline landmark. Its intact outer door is opened
    # during the chapter transition. The lower stone gate has already failed.
    board.room(10, 0, 18, 3, "pavement", ())
    board.put("closed", (14, 3))
    board.box(12, 4, 16, 7, "f")
    board.box(12, 5, 16, 5, "#")
    board.put("s", (13, 5), (14, 5), (15, 5))
    board.put("pillar", (12, 4), (16, 4), (12, 6), (16, 6))

    # Southern staging area has room for a full army and fallback relic bearers.
    board.box(4, 21, 24, 23, ".")
    board.box(9, 18, 19, 22, "f")
    board.box(11, 18, 17, 20, "o")
    board.box(8, 20, 20, 21, "e")
    board.put("rail", (14, 17))
    board.put("p", (4, 21), (6, 22), (8, 22), (9, 23), (18, 23), (21, 22),
              (23, 22), (24, 23))
    return board


def atlas_cell(board: Board, cell: tuple[int, int]) -> tuple[int, int]:
    x, y = cell
    kind = board.cells[cell]
    if kind == "mountain":
        return (12 + x % 6, 13 + y % 5)
    if kind == "#":
        vertical = any(board.cells.get((x, other_y)) == "#" for other_y in (y - 1, y + 1))
        return (6, 25) if vertical else (6, 24)
    choices = TILES[kind]
    return choices[(x * 7 + y * 11) % len(choices)]


def build() -> None:
    board = outer_terraces()
    tsx = load_tsx_info(TSX)
    atlas = [atlas_cell(board, cell) for cell in board.cells]
    gids = [ty * tsx["columns"] + tx + 1 for tx, ty in atlas]
    if any(tsx["props"].get(gid - 1, {}).get("Name") in (None, "无效") for gid in gids):
        raise ValueError("Chapter 22 contains an unnamed or void tile")
    objects = [{"name": name, "x": x, "y": y, "w": 1, "h": 1} for name, (x, y) in LANDMARKS.items()]
    tmx = TILED / "level_22_draft.tmx"
    write_tmx(tmx, board.width, board.height, TSX, {"Main": gids}, objects)
    scene = ensure_scene_skeleton(22, (14, 20))
    tileset = ROOT / "data/terrain/chapter_22_tileset.tres"
    export_to_godot(tmx, tileset, scene, story_floor=(15, 31), story_wall=(21, 25))
    PREVIEW_DIR.mkdir(parents=True, exist_ok=True)
    render_tmx_preview(tmx, PREVIEW_DIR / "level_22.png", scale=2)


if __name__ == "__main__":
    build()
