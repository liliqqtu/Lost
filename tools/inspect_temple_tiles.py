# 按红色像素数量筛出神殿图集中的候选地毯瓦片，供人工定位。

from PIL import Image
from pathlib import Path

ROOT = Path("assets/graphics/Tilesets")
t_img = Image.open(ROOT / "FE8 - Temple - 8800898a.png").convert("RGB")

carpets = []
for ty in range(32):
    for tx in range(32):
        tile = t_img.crop((tx*16, ty*16, (tx+1)*16, (ty+1)*16))
        colors = tile.getdata()
        reds = sum(1 for r,g,b in colors if r > 100 and g < 60 and b < 60)
        if reds > 50:
            carpets.append((tx, ty))

print(f"Red carpet candidate tiles ({len(carpets)}):", carpets[:20])
