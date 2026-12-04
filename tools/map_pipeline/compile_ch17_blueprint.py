"""Compile Chapter 17 《再过长堤》 semantic blueprint + FE8_Village.tsx into level_17_draft.tmx."""
from __future__ import annotations

import argparse
import json
from pathlib import Path
from PIL import Image, ImageDraw

from compile_ch5_blueprint import BOATHOUSE_3X2, FERRY_BOAT, _gid
from tmx_io import load_tsx_info, render_tmx_preview, write_tmx

ROOT = Path(__file__).resolve().parents[2]
DEFAULT_TSX = ROOT / "tools/tiled/FE8_Village.tsx"
DEFAULT_BLUEPRINT = ROOT / "tools/tiled/ch17_blueprint.json"
DEFAULT_OUT_TMX = ROOT / "tools/tiled/level_17_draft.tmx"


def _pick_tile(grid: list[str], x: int, y: int) -> int:
    h, w = len(grid), len(grid[0])

    def at(nx: int, ny: int) -> str:
        return grid[ny][nx] if 0 <= nx < w and 0 <= ny < h else "W"

    ch = grid[y][x]
    if ch == "B":
        return _gid(7, 11) if y % 2 == 1 else _gid(7, 12)
    if ch == "=":
        # Side water crossings become plank bridges; dike road uses uniform paving.
        if x in (5, 6, 7, 8, 17, 18, 19, 20) and y in (8, 9, 14, 15):
            return _gid(6, 12) if x % 2 == 0 else _gid(7, 12)
        return _gid(4, 14)
    if ch == "L":
        return _gid(16, 29)
    if ch == "S":
        if (x, y) in ((4, 9), (21, 8)):
            return _gid(4, 12)
        return _gid(5, 12)
    if ch == "#":
        return _gid(12, 21) if (at(x, y - 1) == "#" or at(x, y + 1) == "#") else _gid(12, 19)
    if ch == "C":
        return _gid(0, 11) if (x + y) % 2 == 0 else _gid(1, 11)
    if ch == "_":
        return _gid(13, 16)
    if ch == "T":
        trees = [(2, 18), (3, 18), (0, 13)]
        return _gid(*trees[(x * 3 + y * 5) % len(trees)])
    if ch == ",":
        return _gid(4, 15) if (x + y) % 2 == 0 else _gid(4, 16)
    if ch == "W":
        # Smooth shoreline ripples strictly along main banks/dike edges (avoiding isolated shoal/pier artifacts).
        bank = (".", "C", "T", "S")
        if y <= 16 and at(x - 1, y) in bank and (x != 6 or y != 6) and (x != 19 or y != 6):
            return _gid(22, 25 + y % 2)
        if y <= 16 and at(x + 1, y) in bank and (x != 6 or y != 6) and (x != 19 or y != 6):
            return _gid(24, 25 + y % 2)
        if at(x, y - 1) not in ("W", "B", "=", ","):
            return _gid(22 + x % 2, 13)
        return _gid(26, 16) if (x + y) % 2 == 0 else _gid(27, 16)
    grass = [(0, 5), (1, 5), (0, 6), (1, 6)]
    return _gid(*grass[(x * 7 + y * 11) % len(grass)])


def compile_ch17(tsx_path: Path, blueprint_path: Path, out_tmx: Path) -> None:
    bp = json.loads(blueprint_path.read_text(encoding="utf-8"))
    grid = bp["area_grid"]
    w, h = bp["width"], bp["height"]
    if len(grid) != h or any(len(r) != w for r in grid):
        raise ValueError(f"Blueprint dimensions {w}x{h} mismatch rows={[len(r) for r in grid]}")
    assert grid[9][4] == "S" and grid[8][21] == "S", "Sluice tiles must match (4,9)/(21,8)"
    assert grid[6][5] == "," and grid[6][20] == ",", "Shoal tiles must match (5,6)/(20,6)"
    assert all(grid[yy][xx] == "W" for yy in (13, 14) for xx in range(17, 22)), "East lower gap must be W"

    tsx = load_tsx_info(tsx_path)
    out_gids = [_pick_tile(grid, x, y) for y in range(h) for x in range(w)]

    for bx, by in ((0, 11), (23, 5)):
        for dy, row in enumerate(BOATHOUSE_3X2):
            for dx, (tx, ty) in enumerate(row):
                out_gids[(by + dy) * w + (bx + dx)] = _gid(tx, ty)
    for dy, row in enumerate(FERRY_BOAT):
        for dx, (tx, ty) in enumerate(row):
            gx, gy = 18 + dx, 15 + dy
            if 0 <= gx < w and 0 <= gy < h:
                out_gids[gy * w + gx] = _gid(tx, ty)

    objects = [
        {"name": "西闸", "x": 4, "y": 9, "w": 1, "h": 1},
        {"name": "东闸", "x": 21, "y": 8, "w": 1, "h": 1},
        {"name": "西浅滩", "x": 5, "y": 6, "w": 1, "h": 1},
        {"name": "东浅滩", "x": 20, "y": 6, "w": 1, "h": 1},
        {"name": "灰侯", "x": 12, "y": 5, "w": 1, "h": 1},
        {"name": "被冲断的东桥", "x": 19, "y": 13, "w": 2, "h": 2},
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
            rule = tsx["props"].get(tid, {}).get("地面规则", "正常")
            x0, y0 = x * 32, y * 32
            if rule == "禁止":
                draw.rectangle([x0, y0, x0 + 31, y0 + 31], fill=(220, 40, 40, 55))
            if x % 2 == 0 and y % 2 == 0:
                draw.text((x0 + 1, y0 + 1), f"{x},{y}", fill=(255, 255, 255, 150))
    for ex, ey, lbl in [(4, 9, "WSLU"), (21, 8, "ESLU"), (5, 6, "WFLD"), (20, 6, "EFLD"), (12, 5, "BOSS"), (19, 13, "WASH")]:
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
    compile_ch17(args.tsx, args.blueprint, args.out)


if __name__ == "__main__":
    main()
