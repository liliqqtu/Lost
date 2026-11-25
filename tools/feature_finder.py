from PIL import Image
from pathlib import Path

ROOT = Path("assets/graphics/Tilesets")
OUT = Path("tests/.runtime_saves/feature_finder")
OUT.mkdir(parents=True, exist_ok=True)

v_img = Image.open(ROOT / "FE8 - Village - 0e000f10.png").convert("RGBA")
t_img = Image.open(ROOT / "FE8 - Temple - 8800898a.png").convert("RGBA")

# Let's write out a text guide of where things are in Village:
# Let's save slices of 8x8 tiles from Village
for row in range(4):
    for col in range(4):
        crop = v_img.crop((col*8*16, row*8*16, (col+1)*8*16, (row+1)*8*16))
        crop.resize((8*32, 8*32), Image.Resampling.NEAREST).save(OUT / f"village_block_r{row}_c{col}.png")

print("Saved village blocks")
