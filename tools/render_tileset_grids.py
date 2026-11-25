from PIL import Image, ImageDraw, ImageFont
from pathlib import Path

ROOT = Path("assets/graphics/Tilesets")
OUT = Path("tests/.runtime_saves/tileset_grids")
OUT.mkdir(parents=True, exist_ok=True)

def render_grid_tileset(name):
    src = ROOT / name
    if not src.exists():
        return
    im = Image.open(src).convert("RGBA")
    # scale 2x so we have room for 32x32 pixel cells
    w, h = im.size
    scale = 2
    cell_size = 16 * scale
    canvas = Image.new("RGBA", (w * scale, h * scale), (0, 0, 0, 255))
    canvas.paste(im.resize((w * scale, h * scale), Image.Resampling.NEAREST), (0, 0))
    
    draw = ImageDraw.Draw(canvas)
    for tx in range(32):
        for ty in range(32):
            x0 = tx * cell_size
            y0 = ty * cell_size
            # draw subtle grid line
            draw.rectangle([x0, y0, x0 + cell_size - 1, y0 + cell_size - 1], outline=(0, 0, 0, 100))
            # draw coordinate text
            draw.text((x0 + 1, y0 + 1), f"{tx},{ty}", fill=(255, 255, 255, 200))
    
    canvas.save(OUT / f"{name}_grid.png")
    print(f"Saved {name}_grid.png")

if __name__ == "__main__":
    for name in ["FE8 - Temple - 8800898a.png", "FE8 - Village - 0e000f10.png", "FE8 - Fort - 3c003d3e.png", "FE8 - Plains - 2e002f30.png"]:
        render_grid_tileset(name)
