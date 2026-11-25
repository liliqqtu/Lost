from PIL import Image
from pathlib import Path

ROOT = Path("assets/graphics/Tilesets")
t_img = Image.open(ROOT / "FE8 - Temple - 8800898a.png")
OUT = Path("tests/.runtime_saves/temple_parts")
OUT.mkdir(parents=True, exist_ok=True)

# In Temple:
# Let's inspect some 4x4 blocks
for cy in range(8):
    for cx in range(8):
        crop = t_img.crop((cx*4*16, cy*4*16, (cx+1)*4*16, (cy+1)*4*16))
        crop.resize((4*32, 4*32), Image.Resampling.NEAREST).save(OUT / f"temple_{cx}_{cy}.png")

print("Exported temple blocks")
