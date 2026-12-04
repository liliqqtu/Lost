"""Build starter semantic stamp sheet ch2_stamps.tmx for visual editing in Tiled."""
from __future__ import annotations

from pathlib import Path
from tmx_io import load_tsx_info, render_tmx_preview, write_tmx

ROOT = Path(__file__).resolve().parents[2]
TSX_PATH = ROOT / "tools/tiled/FE8_Fort.tsx"
STAMPS_TMX = ROOT / "tools/tiled/ch2_stamps.tmx"
STAMPS_PNG = ROOT / "tools/tiled/ch2_stamps_preview.png"


def _gid(tx: int, ty: int, cols: int = 32) -> int:
    return ty * cols + tx + 1


def _put_matrix(grid: list[int], map_w: int, x0: int, y0: int, cells: list[list[tuple[int, int]]]) -> dict:
    for dy, row in enumerate(cells):
        for dx, (tx, ty) in enumerate(row):
            if tx >= 0 and ty >= 0:
                grid[(y0 + dy) * map_w + (x0 + dx)] = _gid(tx, ty)
    return {"x": x0, "y": y0, "w": len(cells[0]), "h": len(cells)}


def build_stamps() -> None:
    """Create starter FE8_Fort architectural stamps with named Labels boxes."""
    w, h = 28, 17
    grid = [0] * (w * h)
    objects: list[dict] = []

    stamps: dict[str, tuple[int, int, list[list[tuple[int, int]]]]] = {
        "room_cobble_5x5": (
            1,
            1,
            [
                [(12, 13), (10, 13), (10, 13), (10, 13), (9, 16)],
                [(10, 14), (23, 25), (24, 25), (25, 25), (10, 14)],
                [(10, 14), (20, 25), (21, 25), (22, 25), (10, 14)],
                [(10, 14), (20, 25), (22, 25), (21, 25), (10, 14)],
                [(8, 16), (10, 13), (10, 13), (10, 13), (13, 13)],
            ],
        ),
        "room_tan_5x5": (
            8,
            1,
            [
                [(12, 13), (10, 13), (10, 13), (10, 13), (9, 16)],
                [(10, 14), (18, 22), (19, 22), (19, 22), (10, 14)],
                [(10, 14), (16, 22), (17, 22), (17, 23), (10, 14)],
                [(10, 14), (16, 23), (17, 23), (17, 22), (10, 14)],
                [(8, 16), (10, 13), (10, 13), (10, 13), (13, 13)],
            ],
        ),
        "chapel_gate_4x2": (
            15,
            1,
            [
                [(4, 15), (21, 25), (22, 25), (4, 15)],
                [(4, 16), (4, 14), (5, 14), (4, 16)],
            ],
        ),
        "chapel_side_door_3x2": (
            21,
            1,
            [
                [(4, 15), (21, 25), (4, 15)],
                [(4, 16), (3, 14), (4, 16)],
            ],
        ),
        "ext_facade_3x2": (
            15,
            4,
            [
                [(10, 13), (10, 13), (10, 13)],
                [(10, 17), (10, 16), (11, 17)],
            ],
        ),
        "pillar_cobble_1x2": (20, 4, [[(14, 22)], [(14, 23)]]),
        "pillar_tan_1x2": (24, 4, [[(14, 22)], [(14, 24)]]),
        "bookshelf_wall_1x1": (15, 7, [[(3, 13)]]),
        "window_arch_1x1": (20, 7, [[(6, 18)]]),
        "chest_closed_1x1": (15, 10, [[(1, 3)]]),
        "chest_open_1x1": (20, 10, [[(1, 2)]]),
        "iron_door_1x2": (25, 7, [[(0, 15)], [(0, 16)]]),
        "tree_clump_2x2": (
            1,
            8,
            [
                [(0, 8), (1, 8)],
                [(0, 9), (1, 9)],
            ],
        ),
        "cracked_wall_h_1x1": (5, 8, [[(12, 16)]]),
        "cracked_wall_v_1x2": (9, 8, [[(12, 17)], [(13, 17)]]),
        "courtyard_road_3x3": (
            1,
            12,
            [
                [(22, 19), (24, 19), (27, 19)],
                [(21, 21), (25, 21), (27, 21)],
                [(21, 24), (24, 24), (26, 24)],
            ],
        ),
    }

    for name, (x0, y0, cells) in stamps.items():
        rect = _put_matrix(grid, w, x0, y0, cells)
        rect["name"] = name
        objects.append(rect)

    write_tmx(STAMPS_TMX, w, h, TSX_PATH, {"Tiles": grid}, objects)
    load_tsx_info(TSX_PATH)
    render_tmx_preview(STAMPS_TMX, STAMPS_PNG, scale=2, overlay_labels=True)
    print(f"Wrote {STAMPS_TMX} ({len(objects)} stamps) and {STAMPS_PNG}")


if __name__ == "__main__":
    build_stamps()
