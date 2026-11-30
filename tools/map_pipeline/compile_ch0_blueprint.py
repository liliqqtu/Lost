"""Compile Prologue (level_0) blueprint strictly from data/Tilesets/Abandoned_temple.tres."""
from __future__ import annotations

import argparse
import base64
import json
import re
import struct
from pathlib import Path
from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parents[2]
TRES_PATH = ROOT / "data/Tilesets/Abandoned_temple.tres"
TS_PNG = Path(r"E:\Dream\资源\FE-Repo-main\FE-Repo-main\Maps\Map Blitz 1 (FEU)\Tilesets\FE8\6c006d6e.png")
LEVEL1_TSCN = ROOT / "scene/level/level_1/level_1.tscn"
DEFAULT_BLUEPRINT = ROOT / "tools/tiled/ch0_blueprint.json"
DEFAULT_OUT_PREVIEW = ROOT / "tools/tiled/level_0_draft_preview.png"
DEFAULT_LEVEL0_TSCN = ROOT / "scene/level/level_0/level_0.tscn"


def _load_tres_tiles(tres_path: Path) -> dict[tuple[int, int], tuple[str, str]]:
    text = tres_path.read_text(encoding="utf-8")
    names = {
        (int(m.group(1)), int(m.group(2))): m.group(3)
        for m in re.finditer(r'^(\d+):(\d+)/0/custom_data_0 = "([^"]+)"', text, re.M)
    }
    rules = {
        (int(m.group(1)), int(m.group(2))): m.group(3)
        for m in re.finditer(r'^(\d+):(\d+)/0/custom_data_5 = "([^"]+)"', text, re.M)
    }
    return {k: (names[k], rules.get(k, "正常")) for k in names}


def _load_level1_grid() -> dict[tuple[int, int], tuple[int, int]]:
    tscn = LEVEL1_TSCN.read_text(encoding="utf-8")
    b64 = re.search(r'tile_map_data = PackedByteArray\("([^"]+)"\)', tscn).group(1)
    raw = base64.b64decode(b64)[2:]
    return {
        struct.unpack_from("<2h", raw, k): struct.unpack_from("<2h", raw, k + 6)
        for k in range(0, len(raw), 12)
    }


def _pick_road(grid: list[str], x: int, y: int) -> tuple[int, int]:
    h, w = len(grid), len(grid[0])

    def is_r(nx: int, ny: int) -> bool:
        return 0 <= nx < w and 0 <= ny < h and grid[ny][nx] in (",", "F", "=")

    l_r, r_r = is_r(x - 1, y), is_r(x + 1, y)
    u_r, d_r = is_r(x, y - 1), is_r(x, y + 1)
    if l_r and r_r and u_r and d_r:
        return (28, 30) if (x + y) % 2 == 0 else (28, 29)
    if not l_r and r_r:
        return (26, 30) if y % 2 == 0 else (27, 29)
    if l_r and not r_r:
        return (30, 30) if y % 2 == 0 else (30, 31)
    return (28, 29) if (x + y) % 2 == 0 else (28, 30)


def _pick_river(grid: list[str], x: int, y: int) -> tuple[int, int]:
    h, w = len(grid), len(grid[0])

    def is_w(nx: int, ny: int) -> bool:
        return 0 <= nx < w and 0 <= ny < h and grid[ny][nx] in ("~", "=")

    l_w, r_w, u_w, d_w = is_w(x - 1, y), is_w(x + 1, y), is_w(x, y - 1), is_w(x, y + 1)
    if l_w and u_w and not d_w:
        return (22, 18)
    if l_w and u_w and d_w:
        return (29, 18)
    if r_w and u_w and d_w:
        return (28, 18)
    if (r_w or x == w - 1) and d_w and not u_w:
        return (23, 19)
    return (24, 18)


def build_ch0_cells(blueprint_path: Path = DEFAULT_BLUEPRINT) -> tuple[dict[tuple[int, int], tuple[int, int]], dict]:
    bp = json.loads(blueprint_path.read_text(encoding="utf-8"))
    grid = bp["area_grid"]
    w, h = bp["width"], bp["height"]
    ox, oy = bp["origin_x"], bp["origin_y"]
    allowed = _load_tres_tiles(TRES_PATH)
    l1 = _load_level1_grid()

    cells: dict[tuple[int, int], tuple[int, int]] = {}
    for gy in range(h):
        for gx in range(w):
            wx, wy = ox + gx, oy + gy
            ch = grid[gy][gx]
            if ch == "M":
                below_m = gy + 1 < h and grid[gy + 1][gx] in ("M", "m")
                if not below_m:
                    tile = (16, 22) if gx < w // 2 else (8, 23)
                elif gx <= 4 and gy <= 7 and l1.get((gx, gy)) in allowed and allowed[l1[(gx, gy)]][0] == "高山":
                    tile = l1[(gx, gy)]
                elif gx >= 11 and gy <= 6 and l1.get((gx, gy)) in allowed and allowed[l1[(gx, gy)]][0] == "高山":
                    tile = l1[(gx, gy)]
                else:
                    tile = (15, 15)
            elif ch == "m":
                hills = [(12, 20), (13, 20), (12, 21), (13, 21)]
                tile = hills[(gx + gy) % len(hills)]
            elif ch == "F":
                tile = (0, 30)
            elif ch == "H":
                tile = (0, 26)
            elif ch == "=":
                tile = (2, 0)
            elif ch == "~":
                tile = _pick_river(grid, gx, gy)
            elif ch == "#":
                tile = (4, 24) if gy in (12, 15) else (6, 25)
            elif ch == "_":
                tile = (14, 29) if (gx + gy) % 2 == 0 else (15, 29)
            elif ch == "T":
                trees = [(5, 6), (6, 6), (5, 7)]
                tile = trees[(gx * 3 + gy * 5) % len(trees)]
            elif ch == ",":
                tile = _pick_road(grid, gx, gy)
            else:
                plains = [(2, 2), (2, 5), (3, 5), (4, 4)]
                tile = plains[(gx * 5 + gy * 7) % len(plains)]

            assert tile in allowed, f"Tile {tile} for '{ch}' at ({wx},{wy}) missing from Abandoned_temple.tres"
            cells[(wx, wy)] = tile
    return cells, bp


def encode_tile_map_data(cells: dict[tuple[int, int], tuple[int, int]]) -> str:
    payload = bytearray(b"\x00\x00")
    for (x, y) in sorted(cells, key=lambda c: (c[1], c[0])):
        tx, ty = cells[(x, y)]
        payload += struct.pack("<6h", x, y, 0, tx, ty, 0)
    return base64.b64encode(payload).decode("ascii")


def render_preview(cells: dict[tuple[int, int], tuple[int, int]], bp: dict, out_png: Path) -> None:
    w, h = bp["width"], bp["height"]
    ox, oy = bp["origin_x"], bp["origin_y"]
    ts = Image.open(TS_PNG).convert("RGBA")
    allowed = _load_tres_tiles(TRES_PATH)
    im = Image.new("RGBA", (w * 16, h * 16))
    for (wx, wy), (tx, ty) in cells.items():
        im.paste(ts.crop((tx * 16, ty * 16, tx * 16 + 16, ty * 16 + 16)), ((wx - ox) * 16, (wy - oy) * 16))
    scaled = im.resize((w * 32, h * 32), Image.NEAREST)
    scaled.save(out_png)

    overlay = Image.new("RGBA", scaled.size, (0, 0, 0, 0))
    draw = ImageDraw.Draw(overlay)
    for (wx, wy), tile in cells.items():
        gx, gy = (wx - ox) * 32, (wy - oy) * 32
        if allowed[tile][1] == "禁止":
            draw.rectangle([gx, gy, gx + 31, gy + 31], fill=(220, 40, 40, 60))
        if wx % 2 == 0 and wy % 2 == 0:
            draw.text((gx + 1, gy + 1), f"{wx},{wy}", fill=(255, 255, 255, 160))
    markers = [(0, 0, "TE", (60, 150, 255)), (2, 0, "ISAR", (60, 150, 255)), (-1, 0, "GO", (120, 230, 255)),
               (0, 4, "ZAKA", (255, 70, 70)), (2, 4, "B3", (255, 70, 70)), (3, 3, "B2", (255, 70, 70)), (-2, 3, "HC", (255, 160, 60))]
    for wx, wy, lbl, col in markers:
        cx, cy = (wx - ox) * 32 + 16, (wy - oy) * 32 + 16
        draw.ellipse([cx - 8, cy - 8, cx + 8, cy + 8], fill=(*col, 220), outline=(255, 255, 255, 255))
        draw.text((cx - 10, cy + 8), lbl, fill=(255, 255, 180, 255))
    Image.alpha_composite(scaled, overlay).save(out_png.with_name(out_png.stem.replace("_preview", "_debug") + ".png"))


def apply_to_tscn(cells: dict[tuple[int, int], tuple[int, int]], tscn_path: Path = DEFAULT_LEVEL0_TSCN) -> None:
    encoded = encode_tile_map_data(cells)
    text = tscn_path.read_text(encoding="utf-8")
    if 'tile_map_data = PackedByteArray(' in text:
        new_text = re.sub(r'tile_map_data = PackedByteArray\("[^"\n]*"\)', f'tile_map_data = PackedByteArray("{encoded}")', text, count=1)
    else:
        new_text = text.replace(
            '[node name="TileMapLayer" type="TileMapLayer" parent="." unique_id=1570302870]\n',
            f'[node name="TileMapLayer" type="TileMapLayer" parent="." unique_id=1570302870]\ntile_map_data = PackedByteArray("{encoded}")\n',
            1,
        )
    assert new_text != text, "Failed to update TileMapLayer in level_0.tscn"
    tscn_path.write_text(new_text, encoding="utf-8")


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--apply", action="store_true", help="Write tile_map_data directly into level_0.tscn")
    args = parser.parse_args()
    cells, bp = build_ch0_cells()
    render_preview(cells, bp, DEFAULT_OUT_PREVIEW)
    print(f"Compiled Ch0 ({bp['width']}x{bp['height']}, {len(cells)} cells) -> {DEFAULT_OUT_PREVIEW}")
    if args.apply:
        apply_to_tscn(cells)
        print(f"Updated {DEFAULT_LEVEL0_TSCN}")


if __name__ == "__main__":
    main()
