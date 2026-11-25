import base64
import zlib
import struct
import xml.etree.ElementTree as ET
from pathlib import Path

MAPS_DIR = Path(r"E:\Dream\资源\FE-Repo-main\FE-Repo-main\Maps")

def decode_tmx(tmx_path):
    tree = ET.parse(tmx_path)
    root = tree.getroot()
    w = int(root.get("width"))
    h = int(root.get("height"))
    layer = root.find("layer")
    data = layer.find("data")
    raw = zlib.decompress(base64.b64decode(data.text.strip()))
    # raw is w*h uint32
    gids = struct.unpack(f"<{w*h}I", raw)
    print(f"=== {tmx_path.name} ({w}x{h}) ===")
    tileset = root.find("tileset")
    img = tileset.find("image")
    print(f"Tileset image: {img.get('source')}")
    # print grid of tx, ty (assuming 32 columns, 1-indexed gid)
    for y in range(h):
        row = []
        for x in range(w):
            gid = gids[y * w + x] & 0x1FFFFFFF # mask out flip bits
            if gid == 0:
                row.append("  -- ")
            else:
                tid = gid - 1
                tx = tid % 32
                ty = tid // 32
                row.append(f"{tx:2d},{ty:2d}")
        print(f"{y:2d}: " + " ".join(row))

if __name__ == "__main__":
    decode_tmx(MAPS_DIR / r"Crap a Snap Pack v3.1 {Aura Wolf} (76)\Tiled Maps\FE8\Town 6 (19x16; 0E 00 72 10).tmx")
    decode_tmx(MAPS_DIR / r"Crap a Snap Pack v3.1 {Aura Wolf} (76)\Tiled Maps\FE8\Town 4 (18x15; 0E 00 72 10).tmx")
