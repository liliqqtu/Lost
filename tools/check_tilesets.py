# 列出工程瓦片图集的像素尺寸和按 16 像素计算的格数。

from PIL import Image
from pathlib import Path

ROOT = Path("assets/graphics/Tilesets")

def check_tilesets():
    for f in sorted(ROOT.glob("*.png")):
        im = Image.open(f)
        w, h = im.size
        print(f"{f.name:36s} size: {w}x{h} ({w//16}x{h//16} tiles)")

if __name__ == "__main__":
    check_tilesets()
