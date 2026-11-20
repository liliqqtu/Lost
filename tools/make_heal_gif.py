import os
from PIL import Image

src_path = r"E:\Dream\TBS_GoDot-master\assets\units\cleric\Heal Restore.png"
im = Image.open(src_path).convert("RGBA")

cols = 5
rows = 9

frames = []
for r in range(rows):
    for c in range(cols):
        if r == 8 and c == 4:
            break
        x0 = 2 + c * 241
        y0 = 2 + r * 161
        x1 = x0 + 240
        y1 = y0 + 160
        crop = im.crop((x0, y0, x1, y1))
        frames.append(crop)

print(f"Extracted {len(frames)} frames.")

# 生成动图 GIF
gif_path = r"E:\Dream\Lost\tools\heal_preview.gif"
frames[0].save(
    gif_path,
    save_all=True,
    append_images=frames[1:],
    duration=33, # 约 30 FPS
    loop=0,
    disposal=2
)
print("Saved GIF to", gif_path)
