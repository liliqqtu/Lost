"""
Extract tile patterns from Town 4 and Town 6:
- 3x2 house patterns
- Large wall / door patterns
- Road / Grass transitions
"""
import base64
import zlib
import struct
import xml.etree.ElementTree as ET
from pathlib import Path

MAPS_DIR = Path(r"E:\Dream\资源\FE-Repo-main\FE-Repo-main\Maps")

def get_grid(tmx_name):
    tree = ET.parse(MAPS_DIR / tmx_name)
    root = tree.getroot()
    w, h = int(root.get("width")), int(root.get("height"))
    data = root.find("layer").find("data")
    raw = zlib.decompress(base64.b64decode(data.text.strip()))
    gids = struct.unpack(f"<{w*h}I", raw)
    grid = {}
    for y in range(h):
        for x in range(w):
            gid = gids[y * w + x] & 0x1FFFFFFF
            if gid > 0:
                tid = gid - 1
                grid[(x, y)] = (tid % 32, tid // 32)
    return w, h, grid

w4, h4, g4 = get_grid(r"Crap a Snap Pack v3.1 {Aura Wolf} (76)\Tiled Maps\FE8\Town 4 (18x15; 0E 00 72 10).tmx")
w6, h6, g6 = get_grid(r"Crap a Snap Pack v3.1 {Aura Wolf} (76)\Tiled Maps\FE8\Town 6 (19x16; 0E 00 72 10).tmx")

print("Town 4 house at (1, 1)..(4, 3):")
for y in range(1, 4):
    print(f"y={y}:", [g4.get((x, y)) for x in range(1, 5)])

print("\nTown 6 chapel wall/entrance at x=7..13, y=5..10:")
for y in range(5, 11):
    print(f"y={y:2d}:", [g6.get((x, y)) for x in range(7, 14)])
