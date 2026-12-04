"""Compile Chapter 15 《弓架下的印》 semantic blueprint + FE8_Castle.tsx into level_15_draft.tmx."""
from __future__ import annotations

import argparse
import json
from pathlib import Path
from PIL import Image, ImageDraw

from compile_ch11_blueprint import _gid, _pick_floor
from tmx_io import load_tsx_info, render_tmx_preview, write_tmx

ROOT = Path(__file__).resolve().parents[2]
DEFAULT_TSX = ROOT / "tools/tiled/FE8_Castle.tsx"
DEFAULT_BLUEPRINT = ROOT / "tools/tiled/ch15_blueprint.json"
DEFAULT_OUT_TMX = ROOT / "tools/tiled/level_15_draft.tmx"


def _pick_wall(grid: list[str], x: int, y: int) -> int:
    h, w = len(grid), len(grid[0])

    def at(nx: int, ny: int) -> str:
        return grid[ny][nx] if 0 <= nx < w and 0 <= ny < h else "."

    ch = grid[y][x]
    if ch == "D":
        return _gid(0, 13)
    if ch == "G":
        return _gid(4, 14)

    below = at(x, y + 1)
    if below in ("_", "v", "A", "p", "C", "G"):
        return _gid(0, 19) if x % 2 == 0 else _gid(1, 19)
    if below in (".", ",", "T"):
        return _gid(0, 23) if x % 2 == 0 else _gid(1, 23)
    if at(x + 1, y) in ("_", "v", "A", "p"):
        return _gid(11, 14)
    if at(x - 1, y) in ("_", "v", "A", "p"):
        return _gid(12, 14)
    return _gid(8, 13) if (x + y) % 2 == 0 else _gid(10, 13)


def _pick_tile(grid: list[str], x: int, y: int) -> int:
    ch = grid[y][x]
    if ch == "N":
        return _gid(15, 22)
    if ch in ("#", "D", "G"):
        return _pick_wall(grid, x, y)
    if ch == "C":
        return _gid(28, 28)
    if ch == "A":
        return _gid(29, 25)
    if ch == "p":
        return _gid(15, 22)
    if ch == "v":
        return _pick_floor(grid, x, y, True)
    if ch == "_":
        return _pick_floor(grid, x, y, False)
    if ch == ",":
        return _gid(17, 10)
    if ch == "T":
        trees = [(2, 6), (3, 6), (0, 7)]
        return _gid(*trees[(x * 3 + y * 5) % len(trees)])
    grass = [(2, 2), (2, 3), (6, 2), (7, 2)]
    return _gid(*grass[(x * 5 + y * 7) % len(grass)])


def compile_ch15(tsx_path: Path, blueprint_path: Path, out_tmx: Path) -> None:
    bp = json.loads(blueprint_path.read_text(encoding="utf-8"))
    grid = bp["area_grid"]
    w, h = bp["width"], bp["height"]
    if len(grid) != h or any(len(r) != w for r in grid):
        raise ValueError(f"Blueprint dimensions {w}x{h} do not match area_grid")
    tsx = load_tsx_info(tsx_path)

    out_gids = [_pick_tile(grid, x, y) for y in range(h) for x in range(w)]
    objects = [
        {"name": "弓库防线", "x": 6, "y": 3, "w": 1, "h": 1},
        {"name": "北院墙缺口", "x": 17, "y": 0, "w": 2, "h": 1},
        {"name": "马厩偏门", "x": 3, "y": 13, "w": 1, "h": 1},
        {"name": "外街撤离点", "x": 1, "y": 17, "w": 1, "h": 1},
        {"name": "正院门接管", "x": 22, "y": 10, "w": 1, "h": 1},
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
            elif props.get("Name") in ("宝箱", "门", "楼梯", "宝座"):
                draw.rectangle([x0, y0, x0 + 31, y0 + 31], outline=(80, 220, 255, 220), width=1)
            if x % 2 == 0 and y % 2 == 0:
                draw.text((x0 + 1, y0 + 1), f"{x},{y}", fill=(255, 255, 255, 160))

    for ex, ey, lbl in [(6, 3, "VAULT"), (3, 13, "DOOR"), (1, 17, "ESC"), (22, 10, "EGATE"), (17, 1, "BREACH"), (14, 13, "EVE"), (16, 13, "TE")]:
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
    compile_ch15(args.tsx, args.blueprint, args.out)


if __name__ == "__main__":
    main()
