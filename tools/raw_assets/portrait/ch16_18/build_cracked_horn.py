"""Build Cracked-Horn Marquis (裂角将) 128x112 GBA dialogue portrait sheet from F2E Demon Druid base."""
from pathlib import Path
import subprocess
import sys

import numpy as np
from PIL import Image

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[3]
SRC = (
    Path(r"E:\Dream\资源\FE-Repo-main\FE-Repo-main\Portrait Repository")
    / "Spriting Community OC's (Grouped by Artist)"
    / "Unsorted"
    / "{Dejais} Demon Druid [F2E].png"
)

sys.path.insert(0, str(ROOT / "tools/raw_assets/portrait/ch10_12"))
from pack_ch10_12_portraits import nearest_palette_pixel  # noqa: E402


def main() -> None:
    src = Image.open(SRC).convert("RGBA")
    bg = src.getpixel((0, 0))[:3]
    bust = src.crop((0, 0, 96, 80)).copy()
    arr = np.array(bust)
    rgb = arr[:, :, :3].astype(np.int16)
    is_bg = (rgb[:, :, 0] == bg[0]) & (rgb[:, :, 1] == bg[1]) & (rgb[:, :, 2] == bg[2])
    arr[is_bg, 3] = 0

    h, w, _ = arr.shape
    for y in range(h):
        for x in range(w):
            if arr[y, x, 3] == 0:
                continue
            r, g, b = int(arr[y, x, 0]), int(arr[y, x, 1]), int(arr[y, x, 2])
            if r > 90 and b > 90 and g < r - 18 and g < b - 18:
                lum = min(228, max(58, int(0.45 * r + 0.35 * g + 0.45 * b)))
                arr[y, x, 0] = int(lum * 0.84)
                arr[y, x, 1] = int(lum * 0.90)
                arr[y, x, 2] = min(245, int(lum * 1.02))
            elif r > 180 and g > 130 and (r - b) > 25:
                lum = int((r * 0.35 + g * 0.45 + b * 0.2) * 0.72)
                arr[y, x, 0] = max(44, min(190, int(lum * 0.94)))
                arr[y, x, 1] = max(48, min(195, int(lum * 0.98)))
                arr[y, x, 2] = max(56, min(208, int(lum * 1.05)))
            elif r > 170 and g > 130 and b < 110:
                arr[y, x, 0] = min(210, int(r * 0.72))
                arr[y, x, 1] = min(210, int(g * 0.82))
                arr[y, x, 2] = min(220, int(max(b, g * 0.78)))

    # Remove upper tip of near horn cleanly including stray edge pixels.
    for y in range(1, 13):
        for x in range(10, 24):
            arr[y, x] = (0, 0, 0, 0)
    for sx, sy, col in [
        (14, 13, (28, 22, 34, 255)), (15, 12, (28, 22, 34, 255)), (16, 13, (28, 22, 34, 255)),
        (17, 12, (28, 22, 34, 255)), (18, 13, (28, 22, 34, 255)),
        (15, 13, (195, 198, 206, 255)), (16, 14, (148, 152, 164, 255)), (17, 13, (195, 198, 206, 255)),
    ]:
        arr[sy, sx] = col

    # Amber pupil glow aligned inside both eye sockets.
    for ex, ey, col in [
        (28, 28, (255, 196, 56, 255)), (27, 28, (232, 148, 36, 255)),
        (40, 29, (255, 196, 56, 255)), (39, 29, (232, 148, 36, 255)),
    ]:
        if arr[ey, ex, 3] > 0:
            arr[ey, ex] = col

    # Shoulder arrow crack under left collar.
    for sx, sy, col in [
        (16, 62, (24, 20, 30, 255)), (17, 63, (236, 156, 64, 255)), (18, 64, (255, 208, 108, 255)),
        (19, 65, (236, 156, 64, 255)), (20, 66, (24, 20, 30, 255)),
    ]:
        if arr[sy, sx, 3] > 0:
            arr[sy, sx] = col

    out_dir = HERE / "cracked_horn"
    out_dir.mkdir(parents=True, exist_ok=True)
    base = Image.fromarray(arr)
    base.save(out_dir / "base.png")

    palette = sorted({px[:3] for px in base.getdata() if px[3] > 0})
    dark_i = nearest_palette_pixel(palette, (30, 18, 24))
    mid_s = nearest_palette_pixel(palette, (108, 86, 92))
    tooth_t = nearest_palette_pixel(palette, (206, 210, 220))
    ox, oy = 14, 30
    patch = (ox, oy, ox + 32, oy + 16)
    sy, sx0, sx1 = 38, 26, 31

    half = base.copy()
    hpx = half.load()
    for x in range(sx0, sx1):
        if hpx[x, sy][3] > 0:
            hpx[x, sy] = (*dark_i, 255)
        if hpx[x, sy + 1][3] > 0:
            hpx[x, sy + 1] = (*mid_s, 255)
    half.crop(patch).save(out_dir / "mouth_half.png")

    opn = base.copy()
    opx = opn.load()
    for x in range(sx0, sx1):
        if opx[x, sy][3] > 0:
            opx[x, sy] = (*(tooth_t if x == sx0 + 1 else dark_i), 255)
        if opx[x, sy + 1][3] > 0:
            opx[x, sy + 1] = (*dark_i, 255)
        if opx[x, sy + 2][3] > 0:
            opx[x, sy + 2] = (*mid_s, 255)
    opn.crop(patch).save(out_dir / "mouth_open.png")

    target = ROOT / "assets/graphics/Character Portrait/cracked_horn.png"
    if target.exists():
        target.unlink()
    subprocess.run([
        sys.executable, str(ROOT / "tools/scripts/pack_dialogue_portrait.py"),
        str(out_dir / "base.png"), str(out_dir / "mouth_half.png"), str(out_dir / "mouth_open.png"),
        str(target), "--mouth-origin", str(ox), str(oy),
    ], check=True)
    base.resize((288, 240), Image.Resampling.NEAREST).save(out_dir / "preview_3x.png")
    print("Packed cracked_horn.png cleanly")


if __name__ == "__main__":
    main()
