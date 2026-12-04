"""Compile Chapter 18 《渡口不认印》 semantic blueprint + FE8_Village.tsx into level_18_draft.tmx."""
from __future__ import annotations

import argparse
import json
from pathlib import Path
from PIL import Image, ImageDraw

from compile_ch5_blueprint import BOATHOUSE_3X2, _gid
from tmx_io import load_tsx_info, render_tmx_preview, write_tmx

ROOT = Path(__file__).resolve().parents[2]
DEFAULT_TSX = ROOT / "tools/tiled/FE8_Village.tsx"
DEFAULT_BLUEPRINT = ROOT / "tools/tiled/ch18_blueprint.json"
DEFAULT_OUT_TMX = ROOT / "tools/tiled/level_18_draft.tmx"


def _pick_tile(grid: list[str], x: int, y: int) -> int:
    h, w = len(grid), len(grid[0])

    def at(nx: int, ny: int) -> str:
        return grid[ny][nx] if 0 <= nx < w and 0 <= ny < h else "W"

    ch = grid[y][x]
    if ch == "B":
        return _gid(6, 12) if x % 2 == 0 else _gid(7, 12)
    if ch == "=":
        return _gid(4, 14)
    if ch == "_":
        return _gid(29, 9) if (x, y) in ((10, 11), (10, 6), (20, 11)) else _gid(13, 16)
    if ch == "R":
        return _gid(4, 15) if (x, y) == (5, 8) else _gid(0 if (x + y) % 2 == 0 else 1, 5)
    if ch == "#":
        return _gid(12, 21) if (at(x, y - 1) == "#" or at(x, y + 1) == "#") else _gid(12, 19)
    if ch == "C":
        return _gid(0, 11) if (x + y) % 2 == 0 else _gid(1, 11)
    if ch == "T":
        trees = [(2, 18), (3, 18), (0, 13)]
        return _gid(*trees[(x * 3 + y * 5) % len(trees)])
    if ch == ",":
        return _gid(4, 15) if (x + y) % 2 == 0 else _gid(4, 16)
    if ch == "W":
        if at(x, y - 1) not in ("W", "B") and y > 0:
            return _gid(22 + x % 2, 13)
        return _gid(26, 16) if (x + y) % 2 == 0 else _gid(27, 16)
    grass = [(0, 5), (1, 5), (0, 6), (1, 6)]
    return _gid(*grass[(x * 7 + y * 11) % len(grass)])


def compile_ch18(tsx_path: Path, blueprint_path: Path, out_tmx: Path) -> None:
    bp = json.loads(blueprint_path.read_text(encoding="utf-8"))
    grid = bp["area_grid"]
    w, h = bp["width"], bp["height"]
    if len(grid) != h or any(len(r) != w for r in grid):
        raise ValueError(f"Blueprint dimensions {w}x{h} mismatch rows={[len(r) for r in grid]}")
    assert all(grid[yy][xx] == "R" for yy in (8, 9) for xx in (4, 5, 6)), "Broken shoal must match (4..6,8..9)"
    assert all(grid[yy][xx] == "W" for yy in (7, 10) for xx in (4, 5, 6)), "Shoal must be isolated by water"

    tsx = load_tsx_info(tsx_path)
    out_gids = [_pick_tile(grid, x, y) for y in range(h) for x in range(w)]

    for bx, by in ((1, 15), (3, 1), (10, 1)):
        for dy, row in enumerate(BOATHOUSE_3X2):
            for dx, (tx, ty) in enumerate(row):
                out_gids[(by + dy) * w + (bx + dx)] = _gid(tx, ty)
    out_gids[11 * w + 9] = _gid(0, 11)
    out_gids[6 * w + 9] = _gid(0, 11)

    objects = [
        {"name": "南岸系泊点", "x": 10, "y": 11, "w": 1, "h": 1},
        {"name": "北岸系泊点", "x": 10, "y": 6, "w": 1, "h": 1},
        {"name": "下游牵绳位", "x": 20, "y": 11, "w": 1, "h": 1},
        {"name": "孤立断台", "x": 5, "y": 8, "w": 1, "h": 1},
        {"name": "东侧军用栈桥", "x": 16, "y": 7, "w": 2, "h": 4},
        {"name": "瑟兰守桥官", "x": 16, "y": 4, "w": 1, "h": 1},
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
    for ex, ey, lbl in [(10, 11, "SMOR"), (10, 6, "NMOR"), (20, 11, "ROPE"), (5, 8, "ISLE"), (16, 4, "BOSS"), (4, 14, "SHUL")]:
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
    compile_ch18(args.tsx, args.blueprint, args.out)


if __name__ == "__main__":
    main()
