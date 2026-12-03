"""Compile Chapter 10 《退回来的信》 semantic blueprint + FE8_Village.tsx into level_10_draft.tmx."""
from __future__ import annotations

import argparse
import json
from pathlib import Path
from PIL import Image, ImageDraw

from compile_ch4_blueprint import STAMPS, _gid
from tmx_io import load_tsx_info, render_tmx_preview, write_tmx

ROOT = Path(__file__).resolve().parents[2]
DEFAULT_TSX = ROOT / "tools/tiled/FE8_Village.tsx"
DEFAULT_BLUEPRINT = ROOT / "tools/tiled/ch10_blueprint.json"
DEFAULT_OUT_TMX = ROOT / "tools/tiled/level_10_draft.tmx"


def _pick_wall(grid: list[str], x: int, y: int) -> int:
    h, w = len(grid), len(grid[0])

    def at(nx: int, ny: int) -> str:
        return grid[ny][nx] if 0 <= nx < w and 0 <= ny < h else "#"

    ch = grid[y][x]
    if ch == "s":
        return _gid(4, 12)
    if ch == "W":
        return _gid(12, 23) if x % 2 == 0 else _gid(13, 23)

    s_open = at(x, y + 1) not in ("#", "W")
    if y <= 4 and s_open:
        return _gid(16, 30) if x % 2 == 0 else _gid(17, 30)
    if at(x, y - 1) == "W":
        return _gid(13, 26)
    if y == h - 1:
        return _gid(12, 23) if x % 2 == 0 else _gid(13, 23)
    return _gid(15, 20)


def _pick_tile(grid: list[str], x: int, y: int) -> int:
    ch = grid[y][x]
    if ch in ("#", "W", "s"):
        return _pick_wall(grid, x, y)
    if ch == "c":
        crates = [(0, 11), (1, 11), (3, 11)]
        return _gid(*crates[(x + y) % len(crates)])
    if ch == "T":
        trees = [(2, 18), (3, 18), (0, 13)]
        return _gid(*trees[(x * 3 + y * 5) % len(trees)])
    if ch == "_":
        floors = [(13, 16), (14, 16)]
        return _gid(*floors[(x + y) % len(floors)])
    if ch == ".":
        grass = [(0, 5), (1, 5), (0, 6), (1, 6)]
        return _gid(*grass[(x * 5 + y * 7) % len(grass)])
    roads = [(4, 15), (4, 16), (4, 14), (4, 18)]
    return _gid(*roads[(x * 3 + y * 7) % len(roads)])


def compile_ch10(tsx_path: Path, blueprint_path: Path, out_tmx: Path) -> None:
    bp = json.loads(blueprint_path.read_text(encoding="utf-8"))
    grid = bp["area_grid"]
    w, h = bp["width"], bp["height"]
    if len(grid) != h or any(len(r) != w for r in grid):
        raise ValueError(f"Blueprint dimensions {w}x{h} do not match area_grid")
    tsx = load_tsx_info(tsx_path)

    out_gids = [_pick_tile(grid, x, y) for y in range(h) for x in range(w)]
    for pl in bp.get("stamps", []):
        mat = STAMPS[pl["name"]]
        px, py = pl["x"], pl["y"]
        for dy, row in enumerate(mat):
            for dx, (tx, ty) in enumerate(row):
                if 0 <= px + dx < w and 0 <= py + dy < h:
                    out_gids[(py + dy) * w + (px + dx)] = _gid(tx, ty)

    objects = [
        {"name": "西巷接应", "x": 3, "y": 7, "w": 1, "h": 1},
        {"name": "车棚东口", "x": 16, "y": 7, "w": 1, "h": 1},
        {"name": "守备所验印", "x": 10, "y": 3, "w": 1, "h": 1},
        {"name": "道具店", "x": 8, "y": 11, "w": 1, "h": 1},
        {"name": "武器店", "x": 12, "y": 11, "w": 1, "h": 1},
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
            elif props.get("Name") in ("村庄", "武器店", "道具店"):
                draw.rectangle([x0, y0, x0 + 31, y0 + 31], outline=(50, 255, 130, 255), width=2)
            if x % 2 == 0 and y % 2 == 0:
                draw.text((x0 + 1, y0 + 1), f"{x},{y}", fill=(255, 255, 255, 160))

    for ex, ey, lbl in [(3, 7, "WEST"), (16, 7, "EAST"), (10, 3, "SEAL"), (8, 11, "VND"), (12, 11, "ARM"), (10, 15, "TE")]:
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
    compile_ch10(args.tsx, args.blueprint, args.out)


if __name__ == "__main__":
    main()
