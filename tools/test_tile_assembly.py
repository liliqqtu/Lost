from PIL import Image
from pathlib import Path

ROOT = Path("assets/graphics/Tilesets")
v_img = Image.open(ROOT / "FE8 - Village - 0e000f10.png").convert("RGBA")
t_img = Image.open(ROOT / "FE8 - Temple - 8800898a.png").convert("RGBA")
OUT = Path("tests/.runtime_saves/level_2_gemini")
OUT.mkdir(parents=True, exist_ok=True)

def paste_tile(canvas, img, tx, ty, x, y):
    tile = img.crop((tx*16, ty*16, (tx+1)*16, (ty+1)*16))
    canvas.paste(tile, (x*16, y*16), tile)

test_canvas = Image.new("RGBA", (6*16, 6*16), (0, 0, 0, 255))
for y in range(6):
    for x in range(6):
        paste_tile(test_canvas, v_img, 4, 14, x, y) # grass base

# Add flower and path
paste_tile(test_canvas, v_img, 1, 4, 2, 2)
paste_tile(test_canvas, v_img, 16, 8, 1, 1) # red flower
paste_tile(test_canvas, v_img, 15, 8, 4, 1) # white flower

test_canvas.resize((6*32, 6*32), Image.Resampling.NEAREST).save(OUT / "test_slice.png")
print("Saved test slice.")
