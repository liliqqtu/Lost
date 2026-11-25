from PIL import Image
from pathlib import Path

OUT = Path("tests/.runtime_saves/chosen_tiles")
ROOT = Path("assets/graphics/Tilesets")
v_img = Image.open(ROOT / "FE8 - Village - 0e000f10.png").convert("RGBA")

# Let's crop (9, 29) to (11, 30) (3x2 block)
trough = v_img.crop((9*16, 29*16, 12*16, 31*16))
trough.resize((3*48, 2*48), Image.Resampling.NEAREST).save(OUT / "preview_trough.png")

# Let's crop (0, 27) to (2, 28) (3x2 red roof cottage)
cottage = v_img.crop((0*16, 27*16, 3*16, 29*16))
cottage.resize((3*48, 2*48), Image.Resampling.NEAREST).save(OUT / "preview_cottage.png")

# Let's check trees in Village
tree1 = v_img.crop((0*16, 8*16, 4*16, 12*16))
tree1.resize((4*48, 4*48), Image.Resampling.NEAREST).save(OUT / "preview_tree1.png")

tree2 = v_img.crop((9*16, 0*16, 13*16, 4*16))
tree2.resize((4*48, 4*48), Image.Resampling.NEAREST).save(OUT / "preview_tree2.png")

print("Saved previews.")
