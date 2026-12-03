"""Compile Chapter 11 《谁签的字》 semantic blueprint + FE8_Castle.tsx into level_11_draft.tmx."""
from __future__ import annotations

import argparse
import json
from pathlib import Path
from PIL import Image, ImageDraw

from tmx_io import load_tsx_info, render_tmx_preview, write_tmx

ROOT = Path(__file__).resolve().parents[2]
DEFAULT_TSX = ROOT / "tools/tiled/FE8_Castle.tsx"
DEFAULT_BLUEPRINT = ROOT / "tools/tiled/ch11_blueprint.json"
DEFAULT_OUT_TMX = ROOT / "tools/tiled/level_11_draft.tmx"


def _gid(tx: int, ty: int, cols: int = 32) -> int:
    return ty * cols + tx + 1


def _pick_wall(grid: list[str], x: int, y: int) -> int:
    h, w = len(grid), len(grid[0])

    def at(nx: int, ny: int) -> str:
        return grid[ny][nx] if 0 <= nx < w and 0 <= ny < h else "."

    ch = grid[y][x]
    if ch == "B":
        return _gid(16, 15)
    if ch == "D":
        return _gid(0, 13)
    if ch == "s":
        return _gid(4, 14)

    below = at(x, y + 1)
    if below in ("_", "v", "s", "p", "C"):
        return _gid(0, 19) if x % 2 == 0 else _gid(1, 19)
    if below in (".", ",", "T"):
        return _gid(0, 23) if x % 2 == 0 else _gid(1, 23)
    if at(x + 1, y) in ("_", "v", "s", "p"):
        return _gid(11, 14)
    if at(x - 1, y) in ("_", "v", "s", "p"):
        return _gid(12, 14)
    return _gid(8, 13) if (x + y) % 2 == 0 else _gid(10, 13)


def _pick_floor(grid: list[str], x: int, y: int, vault: bool) -> int:
    h, w = len(grid), len(grid[0])

    def wall_above(nx: int, ny: int) -> bool:
        return 0 <= nx < w and 0 <= ny < h and grid[ny][nx] in ("#", "B", "D")

    w_n = wall_above(x, y - 1)
    w_w = wall_above(x - 1, y)
    if vault:
        if w_n and w_w:
            return _gid(19, 24)
        if w_n:
            return _gid(18, 24)
        if w_w:
            return _gid(16, 24)
        return _gid(17, 24)
    if w_n:
        return _gid(18, 22)
    if w_w:
        return _gid(16, 22)
    return _gid(17, 22)


def _pick_tile(grid: list[str], x: int, y: int) -> int:
    ch = grid[y][x]
    if ch in ("#", "B", "D", "s"):
        return _pick_wall(grid, x, y)
    if ch == "C":
        return _gid(28, 28)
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


def compile_ch11(tsx_path: Path, blueprint_path: Path, out_tmx: Path) -> None:
    bp = json.loads(blueprint_path.read_text(encoding="utf-8"))
    grid = bp["area_grid"]
    w, h = bp["width"], bp["height"]
    if len(grid) != h or any(len(r) != w for r in grid):
        raise ValueError(f"Blueprint dimensions {w}x{h} do not match area_grid")
    tsx = load_tsx_info(tsx_path)

    out_gids = [_pick_tile(grid, x, y) for y in range(h) for x in range(w)]
    objects = [
        {"name": "押解处", "x": 4, "y": 13, "w": 1, "h": 1},
        {"name": "卸车棚", "x": 20, "y": 13, "w": 1, "h": 1},
        {"name": "旧仓宝箱", "x": 2, "y": 8, "w": 1, "h": 1},
        {"name": "运粮门", "x": 5, "y": 5, "w": 1, "h": 1},
        {"name": "换班哨口", "x": 18, "y": 5, "w": 1, "h": 1},
        {"name": "旧班军士", "x": 19, "y": 7, "w": 1, "h": 1},
        {"name": "坡口", "x": 12, "y": 1, "w": 1, "h": 1},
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
            elif props.get("Name") in ("宝箱", "楼梯"):
                draw.rectangle([x0, y0, x0 + 31, y0 + 31], outline=(50, 255, 130, 255), width=2)
            if x % 2 == 0 and y % 2 == 0:
                draw.text((x0 + 1, y0 + 1), f"{x},{y}", fill=(255, 255, 255, 160))

    for ex, ey, lbl in [(4, 13, "QM"), (20, 13, "CRT"), (2, 8, "CHS"), (5, 5, "WGT"), (18, 5, "EGT"), (18, 7, "SGT"), (12, 1, "EXT"), (12, 17, "TE")]:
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
    compile_ch11(args.tsx, args.blueprint, args.out)


if __name__ == "__main__":
    main()
