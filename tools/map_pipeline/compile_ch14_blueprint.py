"""Compile Chapter 14 《交铃之日》 semantic blueprint + FE8_Fields.tsx into level_14_draft.tmx."""
from __future__ import annotations

import argparse
import json
from pathlib import Path
from PIL import Image, ImageDraw

from compile_ch13_blueprint import FOREST_BY_NESW, ROAD_BY_NESW, _gid
from tmx_io import load_tsx_info, render_tmx_preview, write_tmx

ROOT = Path(__file__).resolve().parents[2]
DEFAULT_TSX = ROOT / "tools/tiled/FE8_Fields.tsx"
DEFAULT_BLUEPRINT = ROOT / "tools/tiled/ch14_blueprint.json"
DEFAULT_OUT_TMX = ROOT / "tools/tiled/level_14_draft.tmx"

RIVER_BY_NESW = {
    (0, 0, 0, 0): (21, 7),
    (0, 0, 0, 1): (24, 8),
    (0, 0, 1, 0): (26, 8),
    (0, 0, 1, 1): (21, 18),
    (0, 1, 0, 0): (26, 8),
    (0, 1, 0, 1): (26, 17),
    (0, 1, 1, 0): (23, 19),
    (0, 1, 1, 1): (20, 6),
    (1, 0, 0, 0): (20, 6),
    (1, 0, 0, 1): (21, 19),
    (1, 0, 1, 0): (24, 18),
    (1, 0, 1, 1): (29, 18),
    (1, 1, 0, 0): (20, 19),
    (1, 1, 0, 1): (27, 19),
    (1, 1, 1, 0): (28, 18),
    (1, 1, 1, 1): (21, 6),
}


def _pick_tile(grid: list[str], x: int, y: int) -> int:
    h, w = len(grid), len(grid[0])

    def at(nx: int, ny: int) -> str:
        return grid[ny][nx] if 0 <= nx < w and 0 <= ny < h else "."

    ch = grid[y][x]
    if ch == "B":
        return _gid(2, 1)
    if ch == "W":
        # North shore above water (26,18)/(27,18) at y=9; south shore below water (26,19)/(27,19) at y=10
        if y == 9:
            return _gid(26, 18) if x % 2 == 0 else _gid(27, 18)
        if y == 10:
            return _gid(26, 19) if x % 2 == 0 else _gid(27, 19)
        return _gid(24, 18)
    if ch == "=":
        # Clean seamless dirt/gravel avenue feeding East Bridge and North village approaches
        mask = (
            1 if at(x, y - 1) in (",", "=", "F", "B", "V") else 0,
            1 if at(x + 1, y) in (",", "=", "F", "B", "V") else 0,
            1 if at(x, y + 1) in (",", "=", "F", "B", "V") else 0,
            1 if at(x - 1, y) in (",", "=", "F", "B", "V") else 0,
        )
        return _gid(*ROAD_BY_NESW[mask])
    if ch == "F":
        return _gid(4, 27)
    if ch == "V":
        # Overlaid by 3x2 village stamps in compile_ch14
        return _gid(8, 27)
    if ch == "P":
        if at(x, y + 1) not in ("P",):
            return _gid(14, 21) if x % 2 == 0 else _gid(15, 21)
        return _gid(3 + (x % 3), 15 + (y % 2))
    if ch == "M":
        hills = [(12, 20), (13, 20), (12, 21), (14, 21)]
        return _gid(*hills[(x + y) % len(hills)])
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
            1 if at(x, y - 1) in (",", "=", "F", "B") else 0,
            1 if at(x + 1, y) in (",", "=", "F", "B") else 0,
            1 if at(x, y + 1) in (",", "=", "F", "B") else 0,
            1 if at(x - 1, y) in (",", "=", "F", "B") else 0,
        )
        return _gid(*ROAD_BY_NESW[mask])
    grass = [(6, 2), (7, 2), (6, 3), (7, 3), (10, 3), (11, 3)]
    return _gid(*grass[(x * 5 + y * 7) % len(grass)])


def compile_ch14(tsx_path: Path, blueprint_path: Path, out_tmx: Path) -> None:
    bp = json.loads(blueprint_path.read_text(encoding="utf-8"))
    grid = bp["area_grid"]
    w, h = bp["width"], bp["height"]
    if len(grid) != h or any(len(r) != w for r in grid):
        raise ValueError(f"Blueprint dimensions {w}x{h} do not match area_grid")
    tsx = load_tsx_info(tsx_path)

    out_gids = [_pick_tile(grid, x, y) for y in range(h) for x in range(w)]
    # Paint two clean 3x2 village facades along row 0..1 at cols 10..12 and 15..17
    # with village doors at (11, 1) and (16, 1) leading to paved unload flags below.
    village_block = [
        [(7, 25), (8, 25), (9, 25)],
        [(7, 27), (8, 27), (9, 27)],
    ]
    for vx in (10, 15):
        for dy, row in enumerate(village_block):
            for dx, (tx, ty) in enumerate(row):
                out_gids[dy * w + (vx + dx)] = _gid(tx, ty)

    objects = [
        {"name": "接管桥头", "x": 15, "y": 8, "w": 1, "h": 1},
        {"name": "接管西坡", "x": 4, "y": 6, "w": 1, "h": 1},
        {"name": "柯瑟", "x": 15, "y": 7, "w": 1, "h": 1},
        {"name": "卸粮西位", "x": 11, "y": 2, "w": 1, "h": 1},
        {"name": "卸粮东位", "x": 16, "y": 2, "w": 1, "h": 1},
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
            elif props.get("Name") in ("桥梁", "要塞", "村庄"):
                draw.rectangle([x0, y0, x0 + 31, y0 + 31], outline=(80, 220, 255, 220), width=1)
            if x % 2 == 0 and y % 2 == 0:
                draw.text((x0 + 1, y0 + 1), f"{x},{y}", fill=(255, 255, 255, 160))

    for ex, ey, lbl in [(15, 8, "BRIDGE"), (4, 6, "WSLOPE"), (15, 7, "KOSE"), (11, 2, "UNL1"), (16, 2, "UNL2"), (13, 14, "TE")]:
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
    compile_ch14(args.tsx, args.blueprint, args.out)


if __name__ == "__main__":
    main()
