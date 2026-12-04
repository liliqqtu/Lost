"""Compile Chapter 5 《灰苇渡》 semantic blueprint + FE8_Village.tsx into level_5_draft.tmx."""
from __future__ import annotations

import argparse
import json
from pathlib import Path
from PIL import Image, ImageDraw

from tmx_io import load_tsx_info, render_tmx_preview, write_tmx

ROOT = Path(__file__).resolve().parents[2]
DEFAULT_TSX = ROOT / "tools/tiled/FE8_Village.tsx"
DEFAULT_BLUEPRINT = ROOT / "tools/tiled/ch5_blueprint.json"
DEFAULT_OUT_TMX = ROOT / "tools/tiled/level_5_draft.tmx"


def _gid(tx: int, ty: int, cols: int = 32) -> int:
    return ty * cols + tx + 1


BOATHOUSE_3X2 = [
    [(3, 29), (4, 29), (5, 29)],
    [(3, 30), (4, 30), (5, 30)],
]

# Full 6x7 docked ferry boat (bow + deck + crates + ornate carved stern from FE8 Village).
FERRY_BOAT = [
    [(26, 14), (27, 7),  (28, 7),  (29, 7),  (30, 7),  (26, 14)],
    [(26, 8),  (27, 8),  (28, 8),  (29, 8),  (30, 8),  (31, 8)],
    [(26, 9),  (1, 11),  (29, 9),  (2, 12),  (30, 9),  (31, 9)],
    [(26, 10), (1, 12),  (29, 9),  (29, 9),  (3, 12),  (31, 10)],
    [(20, 10), (21, 10), (22, 10), (23, 10), (24, 10), (25, 10)],
    [(20, 11), (21, 11), (22, 11), (23, 11), (24, 11), (25, 11)],
    [(20, 12), (21, 12), (22, 12), (23, 12), (24, 12), (25, 12)],
]


def _pick_tile(grid: list[str], x: int, y: int) -> int:
    h, w = len(grid), len(grid[0])

    def at(nx: int, ny: int) -> str:
        return grid[ny][nx] if 0 <= nx < w and 0 <= ny < h else "."

    ch = grid[y][x]
    if ch == "W":
        # Smooth shoreline ripples against left (22,25..26) and right (24,25..26) riverbanks.
        if at(x - 1, y) not in ("W", "P"):
            return _gid(22, 25) if y % 2 == 0 else _gid(22, 26)
        if at(x + 1, y) not in ("W", "P"):
            return _gid(24, 25) if y % 2 == 0 else _gid(24, 26)
        return _gid(26, 16) if (x + y) % 2 == 0 else _gid(27, 16)
    if ch == "P":
        return _gid(29, 9)
    if ch == "B":
        return _gid(7, 11) if x % 2 == 0 else _gid(7, 12)
    if ch == "_":
        return _gid(4, 15)
    if ch == "c":
        return _gid(0, 11) if (x + y) % 2 == 0 else _gid(1, 11)
    if ch == "T":
        trees = [(2, 18), (3, 18), (0, 13)]
        return _gid(*trees[(x * 3 + y * 5) % len(trees)])
    if ch == ",":
        roads = [(4, 15), (4, 16), (4, 14), (4, 18)]
        return _gid(*roads[(x * 3 + y * 5) % len(roads)])
    grass = [(0, 5), (1, 5), (0, 6), (1, 6)]
    return _gid(*grass[(x * 5 + y * 7) % len(grass)])


def compile_ch5(tsx_path: Path, blueprint_path: Path, out_tmx: Path) -> None:
    bp = json.loads(blueprint_path.read_text(encoding="utf-8"))
    grid = bp["area_grid"]
    w, h = bp["width"], bp["height"]
    tsx = load_tsx_info(tsx_path)

    out_gids = [0] * (w * h)
    for y in range(h):
        for x in range(w):
            out_gids[y * w + x] = _pick_tile(grid, x, y)

    # Boathouse overlooking (6,5) oar investigation point (door closed so only 调查 shows).
    for dy, row in enumerate(BOATHOUSE_3X2):
        for dx, (tx, ty) in enumerate(row):
            out_gids[(3 + dy) * w + (4 + dx)] = _gid(tx, ty)

    # Moored ferry boat at (13..18, 9..15), keeping (10..11, 12) open river & (10..11, 11) pier.
    boat_x, boat_y = 13, 9
    for dy, row in enumerate(FERRY_BOAT):
        for dx, (tx, ty) in enumerate(row):
            gx, gy = boat_x + dx, boat_y + dy
            if 0 <= gx < w and 0 <= gy < h:
                out_gids[gy * w + gx] = _gid(tx, ty)

    # Connect wooden pier (9,11)-(11,11) & gangplank (12,11) onto deck; preserve open river (10..12,12).
    out_gids[11 * w + 9] = _gid(29, 9)
    out_gids[11 * w + 10] = _gid(29, 9)
    out_gids[11 * w + 11] = _gid(29, 9)
    out_gids[11 * w + 12] = _gid(7, 11)
    out_gids[11 * w + 13] = _gid(29, 9)
    out_gids[12 * w + 10] = _gid(22, 25)
    out_gids[12 * w + 11] = _gid(26, 16)
    out_gids[12 * w + 12] = _gid(27, 16)

    write_tmx(out_tmx, w, h, tsx_path, {"Main": out_gids})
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
            rule = tsx["props"].get(tid, {}).get("地面规则", "正常")
            x0, y0 = x * 32, y * 32
            if rule == "禁止":
                draw.rectangle([x0, y0, x0 + 31, y0 + 31], fill=(220, 40, 40, 60))
            if x % 2 == 0 and y % 2 == 0:
                draw.text((x0 + 1, y0 + 1), f"{x},{y}", fill=(255, 255, 255, 160))

    for ex, ey, lbl in [(6, 5, "OAR"), (7, 3, "TRCH"), (10, 11, "BURN"), (11, 11, "PIER"), (10, 12, "RIV")]:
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
    compile_ch5(args.tsx, args.blueprint, args.out)


if __name__ == "__main__":
    main()
