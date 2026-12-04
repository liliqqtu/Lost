"""Compile Chapter 3 semantic blueprint + FE8_Abandoned_temple.tsx + learned shadows into level_3_draft.tmx."""
from __future__ import annotations

import argparse
import json
import re
import xml.etree.ElementTree as ET
from pathlib import Path
from PIL import Image, ImageDraw

from tmx_io import extract_stamps, load_tsx_info, render_tmx_preview, write_tmx

ROOT = Path(__file__).resolve().parents[2]
MOUNTAIN_DIR = Path(r"E:\Dream\资源\FE-Repo-main\FE-Repo-main\Maps\Partials & Unformatted\Mountain Partials {NICKT}")
BLANK_TIDS = {15 * 32 + 0, 12 * 32 + 1, 15 * 32 + 1, 12 * 32 + 2, 11 * 32 + 3}
DEFAULT_TSX = ROOT / "tools/tiled/FE8_Abandoned_temple.tsx"
DEFAULT_STAMPS = ROOT / "tools/tiled/ch3_stamps.tmx"
DEFAULT_BLUEPRINT = ROOT / "tools/tiled/ch3_blueprint.json"
DEFAULT_OUT_TMX = ROOT / "tools/tiled/level_3_draft.tmx"


def _gid(tx: int, ty: int, cols: int = 32) -> int:
    return ty * cols + tx + 1


def _is_wall(ch: str) -> bool:
    return ch in ("#", "B")


def _is_indoor(ch: str) -> bool:
    return ch in ("_", "m", "r", "p", "d", "g")


def _pick_wall(grid: list[str], x: int, y: int) -> int:
    h, w = len(grid), len(grid[0])

    def at(nx: int, ny: int) -> str:
        return grid[ny][nx] if 0 <= nx < w and 0 <= ny < h else "M"

    def wconn(nx: int, ny: int) -> bool:
        return at(nx, ny) in ("#", "B", "d", "g")

    ch = grid[y][x]
    if ch == "d":
        if y == 11:
            return _gid(5, 30) if x == 8 else _gid(7, 31)
        if y == 7:
            return _gid(7, 31)
        return _gid(14, 31)
    if ch == "g":
        return _gid(7, 31)
    if ch == "B":
        return _gid(21, 25)

    n = wconn(x, y - 1)
    s = wconn(x, y + 1)
    wl = wconn(x - 1, y)
    er = wconn(x + 1, y)

    if y == 11 and not _is_indoor(at(x, y + 1)) and wl and er:
        return _gid(7, 27) if x % 2 == 0 else _gid(6, 27)
    if y == 11 and (at(x - 1, y) == "d" or at(x + 1, y) == "d") and x in (7, 9):
        return _gid(10, 30)
    if y == 10 and x in (7, 9):
        return _gid(9, 29)
    if x == 3 and 2 <= y <= 11:
        return _gid(6, 25)
    if n and s and wl and er:
        return _gid(8, 24)
    if (wl or er) and not n and not s:
        return _gid(6, 24)
    if (n or s) and not wl and not er:
        return _gid(6, 25)
    if s and er and not n and not wl:
        return _gid(8, 24)
    if s and wl and not n and not er:
        return _gid(9, 24)
    if wl or er:
        return _gid(6, 24)
    return _gid(6, 25)


def _pick_floor(grid: list[str], x: int, y: int, ch: str, learned: dict) -> int:
    h, w = len(grid), len(grid[0])

    def wall_at(nx: int, ny: int) -> bool:
        return 0 <= nx < w and 0 <= ny < h and _is_wall(grid[ny][nx])

    tw = wall_at(x, y - 1)
    lw = wall_at(x - 1, y)
    sh = "nw" if (tw and lw) else "n" if tw else "w" if lw else "none"

    if ch == "r":
        opts = [(26, 15), (27, 15), (15, 30)]
        return _gid(*opts[(x * 3 + y * 7) % len(opts)])
    if ch == "m":
        # Ancient temple altar stone tiles (matching FE8 Abandoned temple palette).
        if 10 <= x <= 12 and 5 <= y <= 7:
            return _gid(9 + (x - 10), 7 + (y - 5))
        return _gid(17, 8) if (x + y) % 2 == 0 else _gid(18, 8)

    fam = learned["shadow_tables"].get("p3_floor_0", {})
    cands = fam.get(sh) or fam.get("none") or [[14, 31], [15, 31]]
    tx, ty = cands[(x + y) % len(cands)]
    return _gid(tx, ty)


def _pick_outdoor(grid: list[str], x: int, y: int, ch: str) -> int:
    if ch == "M":
        # Sample contiguous mountain slices from (13..18, 14..18) & foothills (12..13, 20..21).
        h, w = len(grid), len(grid[0])
        near_open = any(
            0 <= x + dx < w and 0 <= y + dy < h and grid[y + dy][x + dx] in (".", ",", "R", "T")
            for dx, dy in ((0, 1), (1, 0), (-1, 0), (0, -1))
        )
        if near_open:
            return _gid(12 + (x % 2), 20 + (y % 2))
        return _gid(15, 16)
    if ch == "T":
        trees = [(5, 6), (6, 6), (5, 7)]
        return _gid(*trees[(x * 3 + y * 5) % len(trees)])
    if ch == "R":
        return _gid(29, 30) if y % 2 == 0 else _gid(30, 30)
    if ch == ",":
        return _gid(29, 30) if (x + y) % 2 == 0 else _gid(30, 30)
    # Clean uniform grass tiles verified in level_1.tscn (no light-mint checkerboard).
    grass = [(2, 2), (2, 5), (3, 5), (4, 4)]
    return _gid(*grass[(x * 5 + y * 11) % len(grass)])


def compile_ch3(tsx_path: Path, stamps_tmx: Path, blueprint_path: Path, out_tmx: Path) -> None:
    bp = json.loads(blueprint_path.read_text(encoding="utf-8"))
    grid = bp["area_grid"]
    w, h = bp["width"], bp["height"]
    tsx = load_tsx_info(tsx_path)
    stamps = extract_stamps(stamps_tmx)
    learned = json.loads((ROOT / "tools/tiled/FE8_Abandoned_temple_learned.json").read_text(encoding="utf-8"))

    out_gids = [0] * (w * h)
    for y in range(h):
        for x in range(w):
            ch = grid[y][x]
            if ch in ("#", "d", "g", "B"):
                gid = _pick_wall(grid, x, y)
            elif ch == "p":
                gid = _gid(11, 29)
            elif _is_indoor(ch):
                gid = _pick_floor(grid, x, y, ch, learned)
            else:
                gid = _pick_outdoor(grid, x, y, ch)
            out_gids[y * w + x] = gid

    for placement in bp.get("mountain_partials", []):
        _apply_mountain_partial(out_gids, grid, w, h, placement, tsx)

    for placement in bp.get("stamps", []):
        mat = stamps[placement["name"]]
        px, py = placement["x"], placement["y"]
        for dy, row in enumerate(mat):
            for dx, gid in enumerate(row):
                if gid > 0 and 0 <= px + dx < w and 0 <= py + dy < h:
                    out_gids[(py + dy) * w + (px + dx)] = gid

    write_tmx(out_tmx, w, h, tsx_path, {"Main": out_gids})
    preview = out_tmx.with_name(out_tmx.stem + "_preview.png")
    render_tmx_preview(out_tmx, preview, scale=2, tsx_override=tsx_path)
    _render_debug(out_tmx, preview, tsx, out_gids, w, h)
    print(f"Compiled {out_tmx} -> {preview}")


def _apply_mountain_partial(
    out_gids: list[int], grid: list[str], w: int, h: int, placement: dict, tsx: dict
) -> None:
    tmx_path = MOUNTAIN_DIR / placement["name"]
    if not tmx_path.exists():
        return
    root = ET.parse(tmx_path).getroot()
    pw, ph = int(root.attrib["width"]), int(root.attrib["height"])
    tiles = [int(t.attrib.get("gid", 0)) for t in root.findall(".//data/tile")]
    px, py = placement["x"], placement["y"]
    for dy in range(ph):
        for dx in range(pw):
            gid = tiles[dy * pw + dx]
            if gid <= 0 or (gid - 1) in BLANK_TIDS:
                continue
            tname = tsx["props"].get(gid - 1, {}).get("Name", "")
            if tname not in ("山地", "高山", "悬崖"):
                continue
            gx, gy = px + dx, py + dy
            if 0 <= gx < w and 0 <= gy < h and grid[gy][gx] in ("M", "."):
                out_gids[gy * w + gx] = gid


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
                draw.rectangle([x0, y0, x0 + 31, y0 + 31], fill=(220, 40, 40, 70))
            if x % 2 == 0 and y % 2 == 0:
                draw.text((x0 + 1, y0 + 1), f"{x},{y}", fill=(255, 255, 255, 160))

    layouts_text = (ROOT / "scene/level/chapter_layouts.gd").read_text(encoding="utf-8")
    sec = re.search(r"\n\s*3:\s*\[(.*?)(?=\n\s*\],)", layouts_text, re.S)
    if sec:
        colors = {0: (60, 150, 255, 230), 1: (255, 65, 65, 230), 2: (70, 220, 90, 230)}
        for uid, sx, sy, team in re.findall(r'\["([^"]+)",\s*(\d+),\s*(\d+),\s*([012])', sec.group(1)):
            cx, cy = int(sx) * 32 + 16, int(sy) * 32 + 16
            draw.ellipse([cx - 8, cy - 8, cx + 8, cy + 8], fill=colors[int(team)], outline=(255, 255, 255, 255))
            draw.text((cx - 12, cy + 8), uid[:6], fill=(255, 255, 180, 255))

    for ex, ey, lbl in [(5, 7, "annex"), (4, 9, "ladder"), (4, 10, "LEDGE"), (13, 3, "gate"), (13, 2, "GATE"), (2, 13, "EXIT")]:
        x0, y0 = ex * 32 + 2, ey * 32 + 2
        draw.rectangle([x0, y0, x0 + 27, y0 + 27], outline=(255, 230, 60, 255), width=2)
        draw.text((x0 + 2, y0 + 2), lbl, fill=(255, 240, 120, 255))

    Image.alpha_composite(base, overlay).save(out_tmx.with_name(out_tmx.stem + "_debug.png"))


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--tsx", type=Path, default=DEFAULT_TSX)
    parser.add_argument("--stamps", type=Path, default=DEFAULT_STAMPS)
    parser.add_argument("--blueprint", type=Path, default=DEFAULT_BLUEPRINT)
    parser.add_argument("--out", type=Path, default=DEFAULT_OUT_TMX)
    args = parser.parse_args()
    compile_ch3(args.tsx, args.stamps, args.blueprint, args.out)


if __name__ == "__main__":
    main()
