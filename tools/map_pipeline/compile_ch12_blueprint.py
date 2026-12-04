"""Compile Chapter 12 《白桥两端》 semantic blueprint + FE8_Village.tsx into level_12_draft.tmx."""
from __future__ import annotations

import argparse
import json
from pathlib import Path
from PIL import Image, ImageDraw

from compile_ch4_blueprint import STAMPS, _gid
from tmx_io import load_tsx_info, render_tmx_preview, write_tmx

ROOT = Path(__file__).resolve().parents[2]
DEFAULT_TSX = ROOT / "tools/tiled/FE8_Village.tsx"
DEFAULT_BLUEPRINT = ROOT / "tools/tiled/ch12_blueprint.json"
DEFAULT_OUT_TMX = ROOT / "tools/tiled/level_12_draft.tmx"


def _pick_water(grid: list[str], x: int, y: int) -> int:
    h, w = len(grid), len(grid[0])

    def is_water(nx: int, ny: int) -> bool:
        if nx < 0 or nx >= w:
            return True
        return 0 <= ny < h and grid[ny][nx] in ("W", "B", "H", "P", "s")

    w_land = not is_water(x - 1, y)
    e_land = not is_water(x + 1, y)
    n_land = not is_water(x, y - 1)
    if n_land:
        return _gid(22 + x % 2, 13)
    if w_land and not e_land:
        return _gid(22, 25 if y % 2 == 0 else 26)
    if e_land and not w_land:
        return _gid(24, 25 if y % 2 == 0 else 26)
    return _gid(26, 16) if (x + y) % 2 == 0 else _gid(27, 16)


def _pick_tile(grid: list[str], x: int, y: int) -> int:
    ch = grid[y][x]
    if ch == "W":
        return _pick_water(grid, x, y)
    if ch == "B":
        is_left = x == 0 or grid[y][x - 1] != "B"
        return _gid(6, 12) if is_left else _gid(7, 12)
    if ch == "H":
        return _gid(7, 11)
    if ch == "P":
        return _gid(29, 9)
    if ch == "s":
        return _gid(5, 12)
    if ch == "g":
        return _gid(4, 14) if (x + y) % 2 == 0 else _gid(4, 18)
    if ch == "T":
        trees = [(2, 18), (3, 18), (0, 13)]
        return _gid(*trees[(x * 3 + y * 5) % len(trees)])
    if ch == ",":
        roads = [(4, 15), (4, 16), (4, 14)]
        return _gid(*roads[(x * 3 + y * 5) % len(roads)])
    grass = [(0, 5), (1, 5), (0, 6), (1, 6)]
    return _gid(*grass[(x * 5 + y * 7) % len(grass)])


def compile_ch12(tsx_path: Path, blueprint_path: Path, out_tmx: Path) -> None:
    bp = json.loads(blueprint_path.read_text(encoding="utf-8"))
    grid = bp["area_grid"]
    w, h = bp["width"], bp["height"]
    if len(grid) != h or any(len(r) != w for r in grid):
        raise ValueError(f"Blueprint dimensions {w}x{h} do not match area_grid")
    tsx = load_tsx_info(tsx_path)

    out_gids = [_pick_tile(grid, x, y) for y in range(h) for x in range(w)]
    # Paint clean 2x2 sandbar islets on the river shoal (rows 11..12, cols 9..10).
    sand_islet = [[(26, 23), (27, 23)], [(26, 24), (27, 24)]]
    for dy, row in enumerate(sand_islet):
        for dx, (tx, ty) in enumerate(row):
            out_gids[(11 + dy) * w + (9 + dx)] = _gid(tx, ty)

    for pl in bp.get("stamps", []):
        mat = STAMPS[pl["name"]]
        px, py = pl["x"], pl["y"]
        for dy, row in enumerate(mat):
            for dx, (tx, ty) in enumerate(row):
                if 0 <= px + dx < w and 0 <= py + dy < h:
                    out_gids[(py + dy) * w + (px + dx)] = _gid(tx, ty)

    objects = [
        {"name": "南巡站取账", "x": 7, "y": 18, "w": 1, "h": 1},
        {"name": "桥头哨位", "x": 16, "y": 14, "w": 1, "h": 1},
        {"name": "石滩哨位", "x": 8, "y": 13, "w": 1, "h": 1},
        {"name": "朔恩", "x": 5, "y": 6, "w": 1, "h": 1},
        {"name": "北岸安全区", "x": 5, "y": 2, "w": 1, "h": 1},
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
            elif props.get("Name") in ("桥梁", "楼梯"):
                draw.rectangle([x0, y0, x0 + 31, y0 + 31], outline=(80, 220, 255, 220), width=1)
            if x % 2 == 0 and y % 2 == 0:
                draw.text((x0 + 1, y0 + 1), f"{x},{y}", fill=(255, 255, 255, 160))

    for ex, ey, lbl in [(7, 18, "LED"), (16, 14, "FLG_B"), (8, 13, "FLG_S"), (5, 6, "SHU"), (5, 2, "SAFE"), (12, 17, "TE")]:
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
    compile_ch12(args.tsx, args.blueprint, args.out)


if __name__ == "__main__":
    main()
