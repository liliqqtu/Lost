from PIL import Image
from pathlib import Path

ROOT = Path("assets/graphics/Tilesets")
OUT = Path("tests/.runtime_saves/level_2_gemini")

# Let's search tilesets for bed-like tiles
# In FE8 Castle:
c_img = Image.open(ROOT / "FE8 - Castle - 1800481a.png").convert("RGBA")
# Crop some blocks from castle
for ty in range(0, 32, 4):
    for tx in range(0, 32, 4):
        crop = c_img.crop((tx*16, ty*16, (tx+4)*16, (ty+4)*16))
        # check if it looks like beds / carpets
        crop.save(OUT / f"castle_{tx}_{ty}.png")

print("Exported castle slices")
