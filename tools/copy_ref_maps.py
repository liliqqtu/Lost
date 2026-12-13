# 把选中的参考地图图片另存为本地预览，并输出每张图的尺寸。

from pathlib import Path
from PIL import Image

MAPS_DIR = Path(r"E:\Dream\资源\FE-Repo-main\FE-Repo-main\Maps")
OUT = Path("tests/.runtime_saves/reference_previews")
OUT.mkdir(parents=True, exist_ok=True)

targets = [
    r"Crap a Snap Pack v3.1 {Aura Wolf} (76)\Tiled Maps\FE8\Pictures\Town 4 (18x15; 0E 00 72 10).png",
    r"Crap a Snap Pack v3.1 {Aura Wolf} (76)\Tiled Maps\FE8\Pictures\Town 6 (19x16; 0E 00 72 10).png",
    r"Crap a Snap Pack v3.1 {Aura Wolf} (76)\Tiled Maps\FE8\Pictures\Temple 1 (18x14; 5F 00 60 61).png",
    r"Crap a Snap Pack v3.1 {Aura Wolf} (76)\Tiled Maps\FE8\Pictures\Fort 1 (19x19; 3C 00 3D 3E).png",
]

for t in targets:
    p = MAPS_DIR / t
    if p.exists():
        im = Image.open(p)
        dest = OUT / p.name
        im.save(dest)
        print("Copied", dest.name, f"Size: {im.size} ({im.size[0]//16}x{im.size[1]//16} tiles)")
