"""Build curated Chapter 3 Abandoned Temple stamps alongside mined learned_* blocks."""
from __future__ import annotations

from pathlib import Path
from tmx_io import extract_stamps, load_tsx_info, render_tmx_preview, write_tmx

ROOT = Path(__file__).resolve().parents[2]
TSX_PATH = ROOT / "tools/tiled/FE8_Abandoned_temple.tsx"
STAMPS_TMX = ROOT / "tools/tiled/ch3_stamps.tmx"
STAMPS_PNG = ROOT / "tools/tiled/ch3_stamps_preview.png"


def _gid(tx: int, ty: int, cols: int = 32) -> int:
    return ty * cols + tx + 1


def build_ch3_stamps() -> None:
    """Create curated Chapter 3 ruined-shrine stamps and keep mined learned_* stamps."""
    learned = {}
    if STAMPS_TMX.exists():
        learned = {k: v for k, v in extract_stamps(STAMPS_TMX).items() if k.startswith("learned_")}

    curated: dict[str, list[list[tuple[int, int]]]] = {
        "shrine_room_5x5": [
            [(8, 24), (6, 24), (6, 24), (6, 24), (9, 24)],
            [(6, 25), (14, 30), (15, 28), (15, 28), (6, 25)],
            [(6, 25), (14, 29), (14, 31), (15, 31), (6, 25)],
            [(6, 25), (15, 29), (15, 31), (14, 31), (6, 25)],
            [(8, 24), (6, 24), (6, 24), (6, 24), (9, 24)],
        ],
        "grand_stairs_5x4": [
            [(9, 28), (15, 29), (14, 31), (15, 31), (9, 28)],
            [(9, 29), (4, 30), (5, 30), (6, 30), (9, 29)],
            [(10, 30), (28, 30), (29, 29), (30, 31), (10, 30)],
            [(9, 31), (28, 30), (29, 29), (30, 31), (9, 31)],
        ],
        "annex_door_3x2": [
            [(8, 24), (7, 31), (9, 24)],
            [(6, 27), (14, 31), (7, 27)],
        ],
        "wall_facade_3x2": [
            [(6, 24), (6, 24), (6, 24)],
            [(6, 27), (7, 27), (6, 27)],
        ],
        "mini_pillar_1x1": [[(11, 29)]],
        "bookshelf_1x1": [[(11, 28)]],
        "broken_ledge_1x1": [[(21, 25)]],
        "moss_rubble_3x3": [
            [(20, 14), (21, 14), (22, 14)],
            [(20, 15), (21, 15), (24, 15)],
            [(22, 15), (24, 16), (25, 16)],
        ],
        "mountain_peak_3x3": [
            [(15, 22), (16, 22), (17, 22)],
            [(15, 23), (16, 23), (17, 23)],
            [(10, 23), (10, 23), (10, 23)],
        ],
        "pine_clump_2x2": [
            [(5, 6), (6, 6)],
            [(5, 7), (6, 6)],
        ],
        "temple_road_3x3": [
            [(28, 29), (29, 26), (30, 29)],
            [(27, 29), (28, 30), (30, 29)],
            [(27, 30), (27, 31), (30, 31)],
        ],
    }

    w = 32
    curated_gids: dict[str, list[list[int]]] = {
        name: [[_gid(tx, ty) for tx, ty in row] for row in mat] for name, mat in curated.items()
    }
    all_blocks = list(curated_gids.items()) + list(learned.items())

    # Lay out blocks cleanly without overlapping labels.
    placements = []
    cx, cy, row_h = 1, 1, 0
    for name, mat in all_blocks:
        mh, mw = len(mat), len(mat[0])
        if cx + mw + 2 >= w:
            cx = 1
            cy += row_h + 2
            row_h = 0
        placements.append((name, cx, cy, mat))
        cx += mw + 3
        row_h = max(row_h, mh)

    h = cy + row_h + 2
    grid = [0] * (w * h)
    objects = []
    for name, px, py, mat in placements:
        mh, mw = len(mat), len(mat[0])
        for dy, row in enumerate(mat):
            for dx, gid in enumerate(row):
                grid[(py + dy) * w + (px + dx)] = gid
        objects.append({"name": name, "x": px, "y": py, "w": mw, "h": mh})

    write_tmx(STAMPS_TMX, w, h, TSX_PATH, {"Tiles": grid}, objects)
    load_tsx_info(TSX_PATH)
    render_tmx_preview(STAMPS_TMX, STAMPS_PNG, scale=2, overlay_labels=True)
    print(f"Wrote {STAMPS_TMX} ({len(objects)} stamps) -> {STAMPS_PNG}")


if __name__ == "__main__":
    build_ch3_stamps()
