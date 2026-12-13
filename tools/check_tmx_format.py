# 读取几张参考 TMX 的首个瓦片层，打印数据编码和压缩属性。

import xml.etree.ElementTree as ET
from pathlib import Path
MAPS_DIR = Path(r"E:\Dream\资源\FE-Repo-main\FE-Repo-main\Maps")
for rel in [r"Map Blitz 1 (FEU)\Ukulele_FE8_8800898A_Blitz.tmx", r"Map Pack Nobles {Aura Wolf} (11)\Nobles Evil Doers 10 (88 00 89 8A).tmx", r"Crap a Snap Pack v3.1 {Aura Wolf} (76)\Tiled Maps\FE8\Tower 1 (15x29; 88 00 89 8A).tmx"]:
    p = MAPS_DIR / rel
    if p.exists():
        tree = ET.parse(p)
        layer = tree.find("layer")
        data = layer.find("data")
        print(rel, data.attrib)
