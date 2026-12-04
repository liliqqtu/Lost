"""Compile Chapter 16 《霜门初响》 semantic blueprint + FE8_Fields.tsx into level_16_draft.tmx."""
from __future__ import annotations

import argparse
import json
from pathlib import Path
from PIL import Image, ImageDraw

from compile_ch13_blueprint import FOREST_BY_NESW, ROAD_BY_NESW, _gid
from tmx_io import load_tsx_info, render_tmx_preview, write_tmx

ROOT = Path(__file__).resolve().parents[2]
DEFAULT_TSX = ROOT / "tools/tiled/FE8_Fields.tsx"
DEFAULT_BLUEPRINT = ROOT / "tools/tiled/ch16_blueprint.json"
DEFAULT_OUT_TMX = ROOT / "tools/tiled/level_16_draft.tmx"


def _pick_tile(grid: list[str], x: int, y: int) -> int:
    h, w = len(grid), len(grid[0])

    def at(nx: int, ny: int) -> str:
        return grid[ny][nx] if 0 <= nx < w and 0 <= ny < h else "P"

    ch = grid[y][x]
    if ch == "B":
        return _gid(4, 0)
    if ch == "X":
        return _gid(10, 25)
    if ch == "H":
        return _gid(11, 26)
    if ch == "F":
        return _gid(4, 27)
    if ch == "K":
        return _gid(14, 31)
    if ch == "R":
        ruins = [(7, 28), (8, 28), (9, 28), (7, 29), (8, 29), (9, 29)]
        return _gid(*ruins[(x + y * 3) % len(ruins)])
    if ch == "W":
        return _gid(26, 17) if x % 2 == 0 else _gid(27, 17)
    if ch == "P":
        if at(x, y + 1) != "P":
            return _gid(14, 21) if x % 2 == 0 else _gid(15, 21)
        return _gid(3 + (x % 3), 15 + (y % 2))
    if ch == "M":
        hills = [(12, 20), (13, 20), (14, 20), (12, 21), (13, 21)]
        return _gid(*hills[(x + y * 2) % len(hills)])
    if ch == "T":
        mask = (
            1 if at(x, y - 1) == "T" else 0,
            1 if at(x + 1, y) == "T" else 0,
            1 if at(x, y + 1) == "T" else 0,
            1 if at(x - 1, y) == "T" else 0,
        )
        return _gid(*FOREST_BY_NESW[mask])
    if ch in (",", "="):
        road_chars = (",", "=", "X", "B", "F", "H", "R")
        mask = (
            1 if at(x, y - 1) in road_chars else 0,
            1 if at(x + 1, y) in road_chars else 0,
            1 if at(x, y + 1) in road_chars else 0,
            1 if at(x - 1, y) in road_chars else 0,
        )
        return _gid(*ROAD_BY_NESW[mask])
    grass = [(6, 2), (7, 2), (6, 3), (7, 3), (10, 3), (11, 3)]
    return _gid(*grass[(x * 5 + y * 7) % len(grass)])


def compile_ch16(tsx_path: Path, blueprint_path: Path, out_tmx: Path) -> None:
    bp = json.loads(blueprint_path.read_text(encoding="utf-8"))
    grid = bp["area_grid"]
    w, h = bp["width"], bp["height"]
    if len(grid) != h or any(len(r) != w for r in grid):
        raise ValueError(f"Blueprint dimensions {w}x{h} do not match area_grid")
    tsx = load_tsx_info(tsx_path)
    out_gids = [_pick_tile(grid, x, y) for y in range(h) for x in range(w)]
    objects = [
        {"name": "山道障壁", "x": 7, "y": 6, "w": 1, "h": 1},
        {"name": "旗手山坡", "x": 20, "y": 6, "w": 1, "h": 1},
        {"name": "掩护点", "x": 7, "y": 10, "w": 1, "h": 1},
        {"name": "山背窄桥", "x": 4, "y": 11, "w": 1, "h": 1},
        {"name": "南坡撤离口", "x": 2, "y": 17, "w": 2, "h": 1},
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
                draw.rectangle([x0, y0, x0 + 31, y0 + 31], fill=(220, 40, 40, 65))
            if x % 2 == 0 and y % 2 == 0:
                draw.text((x0 + 1, y0 + 1), f"{x},{y}", fill=(255, 255, 255, 150))
    for ex, ey, lbl in [(7, 6, "BARR"), (20, 6, "FLAG"), (7, 10, "COVR"), (4, 11, "BRDG"), (2, 17, "EXIT")]:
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
    compile_ch16(args.tsx, args.blueprint, args.out)


if __name__ == "__main__":
    main()
