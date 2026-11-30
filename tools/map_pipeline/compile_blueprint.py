"""Compile semantic blueprint + FE8_Fort.tsx + ch2_stamps.tmx into level_2_draft.tmx."""
from __future__ import annotations

import argparse
import json
import re
from pathlib import Path
from PIL import Image, ImageDraw

from tmx_io import extract_stamps, load_tsx_info, render_tmx_preview, write_tmx

ROOT = Path(__file__).resolve().parents[2]
DEFAULT_TSX = ROOT / "tools/tiled/FE8_Fort.tsx"
DEFAULT_STAMPS = ROOT / "tools/tiled/ch2_stamps.tmx"
DEFAULT_BLUEPRINT = ROOT / "tools/tiled/ch2_blueprint.json"
DEFAULT_OUT_TMX = ROOT / "tools/tiled/level_2_draft.tmx"


def _gid(tx: int, ty: int, cols: int = 32) -> int:
    return ty * cols + tx + 1


def _is_wall_char(ch: str) -> bool:
    return ch == "#"


def _is_floor_char(ch: str) -> bool:
    return ch in ("_", "w", "r", "p")


def _pick_wall_tile(grid: list[str], x: int, y: int) -> int:
    h, w = len(grid), len(grid[0])

    def at(nx: int, ny: int) -> str:
        return grid[ny][nx] if 0 <= nx < w and 0 <= ny < h else "."

    def wall_conn(nx: int, ny: int) -> bool:
        c = at(nx, ny)
        return c in ("#", "d")

    ch = grid[y][x]
    if ch == "d":
        return _gid(21, 25)

    # Exterior south-facing facade row: wall directly above, and either outdoor or map bottom below.
    below = at(x, y + 1)
    above = at(x, y - 1)
    if _is_wall_char(above) and (y == h - 1 or below in (".", ",", "T")) and not _is_floor_char(above):
        if at(x - 1, y) == "#" and at(x + 1, y) == "#":
            return _gid(10, 17) if (x % 2 == 0) else _gid(10, 16)
        if at(x - 1, y) != "#":
            return _gid(10, 16)
        if at(x + 1, y) != "#":
            return _gid(10, 16)

    n = wall_conn(x, y - 1)
    s = wall_conn(x, y + 1)
    w_left = wall_conn(x - 1, y)
    e_right = wall_conn(x + 1, y)

    # Horizontal bottom wall cap right above the south exterior facade row.
    if s and not n and not _is_floor_char(at(x, y + 1)):
        if (y + 1 == h - 1 or at(x, y + 2) in (".", ",", "T")) and w_left and e_right:
            return _gid(10, 13)

    if n and s and w_left and e_right:
        return _gid(14, 14)
    if s and e_right and not n and not w_left:
        return _gid(12, 13)
    if s and w_left and not n and not e_right:
        return _gid(9, 16)
    if n and e_right and not s and not w_left:
        return _gid(8, 16)
    if n and w_left and not s and not e_right:
        return _gid(13, 13)
    if n and s and e_right and not w_left:
        return _gid(10, 14)
    if n and s and w_left and not e_right:
        return _gid(10, 14)
    if w_left and e_right and s and not n:
        return _gid(14, 13)
    if w_left and e_right and n and not s:
        return _gid(10, 13)
    if w_left or e_right:
        return _gid(10, 13)
    if n or s:
        return _gid(10, 14)
    return _gid(10, 13)


def _pick_floor_tile(grid: list[str], x: int, y: int, kind: str) -> int:
    h, w = len(grid), len(grid[0])

    def wall_or_facade(nx: int, ny: int) -> bool:
        if not (0 <= nx < w and 0 <= ny < h):
            return False
        return grid[ny][nx] == "#"

    top_wall = wall_or_facade(x, y - 1)
    left_wall = wall_or_facade(x - 1, y)

    if kind in ("w", "r"):
        if top_wall and left_wall:
            return _gid(18, 22)
        if top_wall:
            return _gid(19, 22)
        if left_wall:
            return _gid(16, 22) if (y % 2 == 0) else _gid(16, 23)
        return _gid(17, 22) if ((x + y) % 2 == 0) else _gid(17, 23)

    if top_wall and left_wall:
        return _gid(23, 25)
    if top_wall:
        return _gid(24, 25) if (x % 2 == 0) else _gid(25, 25)
    if left_wall:
        return _gid(20, 25)
    return _gid(21, 25) if ((x + y) % 2 == 0) else _gid(22, 25)


def _pick_road_tile(grid: list[str], x: int, y: int) -> int:
    h, w = len(grid), len(grid[0])

    def is_road(nx: int, ny: int) -> bool:
        return 0 <= nx < w and 0 <= ny < h and grid[ny][nx] == ","

    n = is_road(x, y - 1)
    s = is_road(x, y + 1)
    wl = is_road(x - 1, y)
    er = is_road(x + 1, y)
    if n and s and wl and er:
        return _gid(25, 21) if ((x + y) % 2 == 0) else _gid(26, 21)
    if not n and not wl and s and er:
        return _gid(22, 19)
    if not n and not er and s and wl:
        return _gid(27, 19)
    if not s and not wl and n and er:
        return _gid(21, 24)
    if not s and not er and n and wl:
        return _gid(26, 24)
    if not wl and er:
        return _gid(21, 21)
    if not er and wl:
        return _gid(27, 21)
    if not n and s:
        return _gid(24, 19)
    if not s and n:
        return _gid(24, 24)
    return _gid(25, 21)


def _pick_forest_tile(grid: list[str], x: int, y: int) -> int:
    # Use 2x2 connected canopy tile coordinates so adjacent trees blend smoothly.
    return _gid(x % 2, 8 + (y % 2))


def _pick_grass_tile(x: int, y: int) -> int:
    choices = [(6, 0), (6, 0), (6, 2), (7, 2)]
    tx, ty = choices[(x * 5 + y * 11) % len(choices)]
    return _gid(tx, ty)


def compile_map(tsx_path: Path, stamps_tmx: Path, blueprint_path: Path, out_tmx: Path) -> None:
    """Compile blueprint + stamps + tsx into a Tiled TMX and render previews."""
    bp = json.loads(blueprint_path.read_text(encoding="utf-8"))
    grid = bp["area_grid"]
    w, h = bp["width"], bp["height"]
    if len(grid) != h or any(len(r) != w for r in grid):
        raise ValueError(f"Blueprint dimensions {w}x{h} do not match area_grid")

    tsx = load_tsx_info(tsx_path)
    stamps = extract_stamps(stamps_tmx)
    out_gids = [0] * (w * h)

    for y in range(h):
        for x in range(w):
            ch = grid[y][x]
            if ch == ".":
                gid = _pick_grass_tile(x, y)
            elif ch == ",":
                gid = _pick_road_tile(grid, x, y)
            elif ch == "T":
                gid = _pick_forest_tile(grid, x, y)
            elif ch in ("#", "d"):
                gid = _pick_wall_tile(grid, x, y)
            elif _is_floor_char(ch):
                gid = _pick_floor_tile(grid, x, y, ch)
            else:
                gid = _pick_grass_tile(x, y)
            out_gids[y * w + x] = gid

    for placement in bp.get("stamps", []):
        sname = placement["name"]
        if sname not in stamps:
            raise KeyError(f"Stamp {sname!r} not found in {stamps_tmx}")
        mat = stamps[sname]
        px, py = placement["x"], placement["y"]
        for dy, row in enumerate(mat):
            for dx, gid in enumerate(row):
                if gid > 0 and 0 <= px + dx < w and 0 <= py + dy < h:
                    out_gids[(py + dy) * w + (px + dx)] = gid

    write_tmx(out_tmx, w, h, tsx_path, {"Main": out_gids})
    preview_png = out_tmx.with_name(out_tmx.stem + "_preview.png")
    render_tmx_preview(out_tmx, preview_png, scale=2, tsx_override=tsx_path)
    _render_debug_overlay(out_tmx, preview_png, tsx, out_gids, w, h)
    print(f"Compiled {out_tmx} -> {preview_png}")


def _render_debug_overlay(
    out_tmx: Path,
    preview_png: Path,
    tsx: dict,
    out_gids: list[int],
    w: int,
    h: int,
) -> None:
    """Draw passability tint + Chapter 2 spawns/anchors onto a debug PNG for fast inspection."""
    base = Image.open(preview_png).convert("RGBA")
    overlay = Image.new("RGBA", base.size, (0, 0, 0, 0))
    draw = ImageDraw.Draw(overlay)
    scale = 2
    for y in range(h):
        for x in range(w):
            tid = out_gids[y * w + x] - 1
            props = tsx["props"].get(tid, {})
            rule = props.get("地面规则", "正常")
            x0, y0 = x * 16 * scale, y * 16 * scale
            if rule == "禁止":
                draw.rectangle([x0, y0, x0 + 31, y0 + 31], fill=(220, 40, 40, 75))
            if x % 2 == 0 and y % 2 == 0:
                draw.text((x0 + 1, y0 + 1), f"{x},{y}", fill=(255, 255, 255, 160))

    # Overlay Chapter 2 unit spawns from chapter_layouts.gd for spatial validation.
    layouts_text = (ROOT / "scene/level/chapter_layouts.gd").read_text(encoding="utf-8")
    sec = re.search(r"\n\s*2:\s*\[(.*?)(?=\n\s*\],)", layouts_text, re.S)
    if sec:
        team_colors = {0: (60, 150, 255, 230), 1: (255, 65, 65, 230), 2: (70, 220, 90, 230)}
        for uid, sx, sy, team in re.findall(r'\["([^"]+)",\s*(\d+),\s*(\d+),\s*([012])', sec.group(1)):
            cx, cy = int(sx) * 32 + 16, int(sy) * 32 + 16
            col = team_colors[int(team)]
            draw.ellipse([cx - 8, cy - 8, cx + 8, cy + 8], fill=col, outline=(255, 255, 255, 255))
            draw.text((cx - 12, cy + 8), uid[:5], fill=(255, 255, 180, 255))

    combined = Image.alpha_composite(base, overlay)
    combined.save(out_tmx.with_name(out_tmx.stem + "_debug.png"))


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--tsx", type=Path, default=DEFAULT_TSX)
    parser.add_argument("--stamps", type=Path, default=DEFAULT_STAMPS)
    parser.add_argument("--blueprint", type=Path, default=DEFAULT_BLUEPRINT)
    parser.add_argument("--out", type=Path, default=DEFAULT_OUT_TMX)
    args = parser.parse_args()
    compile_map(args.tsx, args.stamps, args.blueprint, args.out)


if __name__ == "__main__":
    main()
