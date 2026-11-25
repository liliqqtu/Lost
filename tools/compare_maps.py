from PIL import Image, ImageDraw, ImageFont
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "tests/.runtime_saves/level_2_gemini"

old_path = ROOT / "tests/.runtime_saves/map_redesign/level_2_4x.png"
new_path = OUT / "level_2_gemini_4x.png"

im_old = Image.open(old_path)
im_new = Image.open(new_path)

# Ensure same height
h = max(im_old.height, im_new.height)
w_old = im_old.width
w_new = im_new.width

comparison = Image.new("RGBA", (w_old + w_new + 40, h + 80), (30, 35, 45, 255))
draw = ImageDraw.Draw(comparison)

comparison.paste(im_old, (15, 60))
comparison.paste(im_new, (w_old + 25, 60))

draw.text((20, 20), "BEFORE: Old GPT level_2 (Flat blocky boxes)", fill=(255, 120, 120))
draw.text((w_old + 30, 20), "AFTER: Gemini level_2 (Authentic FE8 Pixel Art & Chapel)", fill=(120, 255, 150))

comparison.save(OUT / "comparison_old_vs_gemini.png")
print("Saved comparison_old_vs_gemini.png")
