"""
Inspect and catalog useful visual components from FE8 Tilesets:
- Temple (8800898a)
- Village (0e000f10)
- Plains (2e002f30)
- Castle (1800481a)
"""
from PIL import Image
from pathlib import Path

ROOT = Path("assets/graphics/Tilesets")

def analyze_tile_colors(img, tx, ty):
    tile = img.crop((tx*16, ty*16, (tx+1)*16, (ty+1)*16))
    colors = tile.getcolors(maxcolors=256)
    # return average luminance or color signature
    return len(colors) if colors else 0

def scan_tileset(name):
    im = Image.open(ROOT / name).convert("RGBA")
    print(f"=== {name} ===")
    for ty in range(32):
        row = []
        for tx in range(32):
            tile = im.crop((tx*16, ty*16, (tx+1)*16, (ty+1)*16))
            bbox = tile.getbbox()
            if not bbox:
                row.append("  ")
            else:
                row.append("[]")
        # print non-empty rows
        s = "".join(row)
        if s.strip():
            print(f"Row {ty:2d}: {s}")

if __name__ == "__main__":
    scan_tileset("FE8 - Temple - 8800898a.png")
