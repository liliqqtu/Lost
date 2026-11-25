"""
Analyze and document tileset regions in FE8 Tilesets.
Extract crops of interest to help design level_2_gemini with rich visual details.
"""
from PIL import Image
from pathlib import Path

ROOT = Path("assets/graphics/Tilesets")
OUT = Path("tests/.runtime_saves/tileset_crops")
OUT.mkdir(parents=True, exist_ok=True)

def crop_tiles(tex_name, prefix, tiles):
    im = Image.open(ROOT / tex_name).convert("RGBA")
    for name, (tx, ty, tw, th) in tiles.items():
        crop = im.crop((tx * 16, ty * 16, (tx + tw) * 16, (ty + th) * 16))
        # scale up 2x for easy viewing
        crop.resize((tw * 32, th * 32), Image.Resampling.NEAREST).save(OUT / f"{prefix}_{name}.png")

def inspect_temple():
    # FE8 - Temple - 8800898a.png
    # Let's crop some prominent architectural features
    crop_tiles("FE8 - Temple - 8800898a.png", "temple", {
        "wall_section": (6, 0, 8, 8),
        "pillars": (12, 0, 8, 8),
        "altar_carpet": (14, 8, 8, 8),
        "floors": (0, 0, 8, 8),
        "doors_windows": (8, 8, 8, 8),
    })

def inspect_village():
    # FE8 - Village - 0e000f10.png
    crop_tiles("FE8 - Village - 0e000f10.png", "village", {
        "houses_roofs": (0, 0, 16, 16),
        "fences_wells": (0, 16, 16, 16),
        "paths_trees": (16, 0, 16, 16),
        "details": (16, 16, 16, 16),
    })

def inspect_fort():
    # FE8 - Fort - 3c003d3e.png
    crop_tiles("FE8 - Fort - 3c003d3e.png", "fort", {
        "walls_top": (0, 0, 16, 16),
        "interior": (16, 16, 16, 16),
    })

if __name__ == "__main__":
    inspect_temple()
    inspect_village()
    inspect_fort()
    print("Exported tileset crops to", OUT)
