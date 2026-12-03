"""Compile Chapter 13 《迟到的军号》 semantic blueprint + FE8_Fields.tsx into level_13_draft.tmx."""
from __future__ import annotations

import argparse
import json
from pathlib import Path
from PIL import Image, ImageDraw

from tmx_io import load_tsx_info, render_tmx_preview, write_tmx

ROOT = Path(__file__).resolve().parents[2]
DEFAULT_TSX = ROOT / "tools/tiled/FE8_Fields.tsx"
DEFAULT_BLUEPRINT = ROOT / "tools/tiled/ch13_blueprint.json"
DEFAULT_OUT_TMX = ROOT / "tools/tiled/level_13_draft.tmx"


def _gid(tx: int, ty: int, cols: int = 32) -> int:
    return ty * cols + tx + 1


FOREST_BY_NESW = {
    (0, 0, 0, 0): (14, 24),
    (0, 0, 0, 1): (17, 24),
    (0, 0, 1, 0): (15, 24),
    (0, 0, 1, 1): (18, 27),
    (0, 1, 0, 0): (16, 24),
    (0, 1, 0, 1): (19, 22),
    (0, 1, 1, 0): (16, 27),
    (0, 1, 1, 1): (17, 27),
    (1, 0, 0, 0): (15, 25),
    (1, 0, 0, 1): (18, 29),
    (1, 0, 1, 0): (17, 22),
    (1, 0, 1, 1): (18, 22),
    (1, 1, 0, 0): (16, 29),
    (1, 1, 0, 1): (18, 29),
    (1, 1, 1, 0): (17, 22),
    (1, 1, 1, 1): (18, 22),
}

ROAD_BY_NESW = {
    (0, 0, 0, 0): (14, 7),
    (0, 0, 0, 1): (7, 7),
    (0, 0, 1, 0): (6, 6),
    (0, 0, 1, 1): (11, 6),
    (0, 1, 0, 0): (16, 6),
    (0, 1, 0, 1): (17, 10),
    (0, 1, 1, 0): (10, 6),
    (0, 1, 1, 1): (7, 10),
    (1, 0, 0, 0): (7, 7),
    (1, 0, 0, 1): (11, 7),
    (1, 0, 1, 0): (9, 8),
    (1, 0, 1, 1): (10, 10),
    (1, 1, 0, 0): (8, 8),
    (1, 1, 0, 1): (19, 9),
    (1, 1, 1, 0): (8, 8),
    (1, 1, 1, 1): (9, 6),
}


def _pick_tile(grid: list[str], x: int, y: int) -> int:
    h, w = len(grid), len(grid[0])

    def at(nx: int, ny: int) -> str:
        return grid[ny][nx] if 0 <= nx < w and 0 <= ny < h else "P"

    ch = grid[y][x]
    if ch == "F":
        return _gid(4, 29)
    if ch == "H":
        return _gid(4, 25)
    if ch == "K":
        return _gid(14, 31)
    if ch == "W":
        # Outpost upper facade around dry-stone cellar gate (cols 9..13, rows 0..1)
        if x == 10 and y == 0:
            return _gid(13, 30)
        if x == 12 and y == 0:
            return _gid(15, 30)
        if x == 10 and y == 1:
            return _gid(13, 31)
        if x == 12 and y == 1:
            return _gid(15, 31)
        return _gid(14, 30) if y == 0 else _gid(14, 31)
    if ch == "R":
        ruins = [(7, 28), (8, 28), (9, 28), (7, 29), (8, 29), (9, 29)]
        return _gid(*ruins[(x + y * 3) % len(ruins)])
    if ch == "P":
        # Continuous solid brown mountain ridge tiles (no green corner checkerboards) + mountain partials
        if at(x, y + 1) not in ("P",):
            return _gid(14, 21) if x % 2 == 0 else _gid(15, 21)
        return _gid(3 + (x % 3), 15 + (y % 2))
    if ch == "M":
        hills = [(12, 20), (13, 20), (14, 20), (12, 21), (13, 21), (14, 21)]
        return _gid(*hills[(x + y * 2) % len(hills)])
    if ch == "T":
        mask = (
            1 if at(x, y - 1) == "T" else 0,
            1 if at(x + 1, y) == "T" else 0,
            1 if at(x, y + 1) == "T" else 0,
            1 if at(x - 1, y) == "T" else 0,
        )
        return _gid(*FOREST_BY_NESW[mask])
    if ch == ",":
        mask = (
            1 if at(x, y - 1) in (",", "F", "K") else 0,
            1 if at(x + 1, y) in (",", "F", "K") else 0,
            1 if at(x, y + 1) in (",", "F", "K") else 0,
            1 if at(x - 1, y) in (",", "F", "K") else 0,
        )
        return _gid(*ROAD_BY_NESW[mask])
    grass = [(6, 2), (7, 2), (6, 3), (7, 3), (10, 3), (11, 3)]
    return _gid(*grass[(x * 5 + y * 7) % len(grass)])


def compile_ch13(tsx_path: Path, blueprint_path: Path, out_tmx: Path) -> None:
    bp = json.loads(blueprint_path.read_text(encoding="utf-8"))
    grid = bp["area_grid"]
    w, h = bp["width"], bp["height"]
    if len(grid) != h or any(len(r) != w for r in grid):
        raise ValueError(f"Blueprint dimensions {w}x{h} do not match area_grid")
    tsx = load_tsx_info(tsx_path)

    out_gids = [_pick_tile(grid, x, y) for y in range(h) for x in range(w)]
    # Paint crisp 3x2 outpost at (10..12, 0..1) so gate (11, 1) sits over cellar approach (11, 2)
    outpost = [
        [(13, 29), (14, 29), (15, 29)],
        [(13, 31), (14, 31), (15, 31)],
    ]
    for dy, row in enumerate(outpost):
        for dx, (tx, ty) in enumerate(row):
            out_gids[dy * w + (10 + dx)] = _gid(tx, ty)

    objects = [
        {"name": "西火盆", "x": 4, "y": 9, "w": 1, "h": 1},
        {"name": "东火盆", "x": 17, "y": 9, "w": 1, "h": 1},
        {"name": "旱石哨地窖口", "x": 11, "y": 1, "w": 1, "h": 1},
    ]
    write_tmx(out_tmx, w, h, tsx_path, {"Main": out_gids}, objects)
    preview = out_tmx.with_name(out_tmx.stem + "_preview.png")
    render_tmx_preview(out_tmx, preview, scale=2, tsx_override=tsx_path)
    _render_debug(out_tmx, preview, tsx, out_gids, w, h)
    print(f"Compiled {out_tmx} -> {preview}")


def _render_debug(out_tmx: Path, preview: Path, tsx: dict, out_gids: list[int], w: int, h: int) -> None:
    base = Image.open(preview).convert("RGBA")
    overlay = Image.new("RGBA", base.size, (0, 0, 0, 0))
    draw = ImageDraw.Draw(overlay)
    for y in range(h):
        for x in range(w):
            tid = out_gids[y * w + x] - 1
            props = tsx["props"].get(tid, {})
            rule = props.get("地面规则", "正常")
            x0, y0 = x * 32, y * 32
            if rule == "禁止":
                draw.rectangle([x0, y0, x0 + 31, y0 + 31], fill=(220, 40, 40, 60))
            elif props.get("Name") in ("高山",):
                draw.rectangle([x0, y0, x0 + 31, y0 + 31], fill=(120, 80, 30, 50))
            if x % 2 == 0 and y % 2 == 0:
                draw.text((x0 + 1, y0 + 1), f"{x},{y}", fill=(255, 255, 255, 160))

    for ex, ey, lbl in [(4, 9, "W_BRZ"), (17, 9, "E_BRZ"), (11, 2, "MODAN"), (10, 17, "TE")]:
        x0, y0 = ex * 32 + 2, ey * 32 + 2
        draw.rectangle([x0, y0, x0 + 27, y0 + 27], outline=(255, 230, 60, 255), width=2)
        draw.text((x0 + 2, y0 + 2), lbl, fill=(255, 240, 120, 255))

    Image.alpha_composite(base, overlay).save(out_tmx.with_name(out_tmx.stem + "_debug.png"))


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--tsx", type=Path, default=DEFAULT_TSX)
    parser.add_argument("--blueprint", type=Path, default=DEFAULT_BLUEPRINT)
    parser.add_argument("--out", type=Path, default=DEFAULT_OUT_TMX)
    args = parser.parse_args()
    compile_ch13(args.tsx, args.blueprint, args.out)


if __name__ == "__main__":
    main()
