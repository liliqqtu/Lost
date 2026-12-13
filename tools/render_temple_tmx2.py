# 使用神殿瓦片图集渲染贵族地图包和塔地图样例，便于对照瓦片搭配。

from PIL import Image
from pathlib import Path
import xml.etree.ElementTree as ET
import base64
import zlib
import struct

ROOT = Path("assets/graphics/Tilesets")
MAPS_DIR = Path(r"E:\Dream\资源\FE-Repo-main\FE-Repo-main\Maps")
OUT = Path("tests/.runtime_saves")

def render_tmx_temple(tmx_rel, out_name):
    p = MAPS_DIR / tmx_rel
    tree = ET.parse(p)
    root = tree.getroot()
    w = int(root.get("width"))
    h = int(root.get("height"))
    layer = root.find("layer")
    data = layer.find("data")
    raw = zlib.decompress(base64.b64decode(data.text.strip()))
    gids = struct.unpack(f"<{w*h}I", raw)
    
    tex_img = Image.open(ROOT / "FE8 - Temple - 8800898a.png").convert("RGBA")
    canvas = Image.new("RGBA", (w * 16, h * 16), (0, 0, 0, 255))
    
    for y in range(h):
        for x in range(w):
            gid = gids[y * w + x] & 0x1FFFFFFF
            if gid > 0:
                tid = gid - 1
                tx = (tid % 32) * 16
                ty = (tid // 32) * 16
                tile = tex_img.crop((tx, ty, tx + 16, ty + 16))
                canvas.paste(tile, (x * 16, y * 16), tile)
                
    canvas.save(OUT / out_name)
    canvas.resize((w * 32, h * 32), Image.Resampling.NEAREST).save(OUT / ("2x_" + out_name))
    print(f"Rendered {out_name} ({w}x{h})")

if __name__ == "__main__":
    render_tmx_temple(r"Map Pack Nobles {Aura Wolf} (11)\Nobles Evil Doers 10 (88 00 89 8A).tmx", "nobles_temple.png")
    render_tmx_temple(r"Crap a Snap Pack v3.1 {Aura Wolf} (76)\Tiled Maps\FE8\Tower 1 (15x29; 88 00 89 8A).tmx", "tower_1.png")
