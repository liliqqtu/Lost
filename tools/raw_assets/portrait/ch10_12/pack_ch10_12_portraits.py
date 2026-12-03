"""Normalize and pack the six Chapter 10-12 portraits into 128x112 dialogue sheets."""
from __future__ import annotations

from collections import deque
from pathlib import Path
import subprocess
import sys

import numpy as np
from PIL import Image, ImageChops

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[3]
TARGET = ROOT / "assets/graphics/Character Portrait"
PACKER = ROOT / "tools/scripts/pack_dialogue_portrait.py"

# Sheet A (2x2): miko (TL), shuoen (TR), quartermaster (BL), market_captain (BR)
SHEET_A_SPECS = {
    "miko": {"quad": 0, "mouth": (31, 35, 42, 42)},
    "shuoen": {"quad": 1, "mouth": (32, 31, 43, 38)},
    "quartermaster": {"quad": 2, "mouth": (30, 34, 41, 41)},
    "market_captain": {"quad": 3, "mouth": (32, 34, 42, 41)},
}

# Sheet B (1x2): fort_captain (L), bridge_captain (R)
SHEET_B_SPECS = {
    "fort_captain": {"quad": 0, "mouth": (30, 32, 41, 40), "slit_y": 36, "slit_x": (34, 37)},
    "bridge_captain": {"quad": 1, "mouth": (30, 31, 41, 39), "slit_y": 35, "slit_x": (34, 38)},
}


def key_background(img: Image.Image) -> Image.Image:
    """Remove border-connected and trapped neutral white pockets while keeping eye sclera."""
    arr = np.array(img.convert("RGBA"))
    h, w, _ = arr.shape
    rgb = arr[:, :, :3].astype(np.int16)
    max_c = rgb.max(axis=2)
    min_c = rgb.min(axis=2)
    is_white = (min_c >= 224) & ((max_c - min_c) <= 22)

    bg_mask = np.zeros((h, w), dtype=bool)
    vis = np.zeros((h, w), dtype=bool)
    for sy in range(h):
        for sx in range(w):
            if vis[sy, sx] or not is_white[sy, sx]:
                continue
            comp: list[tuple[int, int]] = []
            touches_border = False
            q: deque[tuple[int, int]] = deque([(sy, sx)])
            vis[sy, sx] = True
            while q:
                cy, cx = q.popleft()
                comp.append((cy, cx))
                if cy == 0 or cy == h - 1 or cx == 0 or cx == w - 1:
                    touches_border = True
                for dy, dx in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                    ny, nx = cy + dy, cx + dx
                    if 0 <= ny < h and 0 <= nx < w and not vis[ny, nx] and is_white[ny, nx]:
                        vis[ny, nx] = True
                        q.append((ny, nx))
            # Clear border bg OR large/upper trapped pockets (preserving small sclera < ~75 px in high-res)
            pure_white_hole = len(comp) >= 75 or (
                sy < h * 0.62 and len(comp) >= 18 and np.mean([rgb[y, x].min() for y, x in comp]) >= 238
            )
            if touches_border or pure_white_hole:
                for y, x in comp:
                    bg_mask[y, x] = True

    # Peel 1px bright neutral anti-aliased fringe touching bg_mask.
    fringe = np.zeros((h, w), dtype=bool)
    for y in range(h):
        for x in range(w):
            if bg_mask[y, x]:
                continue
            if min_c[y, x] >= 210 and (max_c[y, x] - min_c[y, x]) <= 22:
                for dy, dx in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                    ny, nx = y + dy, x + dx
                    if 0 <= ny < h and 0 <= nx < w and bg_mask[ny, nx]:
                        fringe[y, x] = True
                        break
    arr[bg_mask | fringe, 3] = 0
    return Image.fromarray(arr)


def normalize_base(closed_quad: Image.Image) -> tuple[Image.Image, tuple[int, int, int, int], tuple[int, int], tuple[int, int]]:
    keyed = key_background(closed_quad)
    mask = keyed.getchannel("A").point(lambda a: 255 if a >= 170 else 0)
    box = mask.getbbox()
    if box is None:
        raise ValueError("Empty portrait alpha bbox")
    cropped = keyed.crop(box)
    cropped.putalpha(mask.crop(box))
    size = (round(cropped.width * 78 / cropped.height), 78)
    dest = ((96 - size[0]) // 2, 2)
    resized = cropped.resize(size, Image.Resampling.NEAREST)
    reduced = resized.quantize(colors=25, method=Image.Quantize.FASTOCTREE).convert("RGBA")
    reduced.putalpha(resized.getchannel("A"))
    base = Image.new("RGBA", (96, 80), (0, 0, 0, 0))
    base.paste(reduced, dest)
    return base, box, size, dest


def nearest_palette_pixel(palette: list[tuple[int, int, int]], target: tuple[int, int, int]) -> tuple[int, int, int]:
    return min(palette, key=lambda c: (c[0] - target[0]) ** 2 + (c[1] - target[1]) ** 2 + (c[2] - target[2]) ** 2)


def pack_from_sheet_a() -> dict[str, tuple[int, int]]:
    sheets = [Image.open(HERE / f"{k}_a.png").convert("RGBA") for k in ("closed", "half", "open")]
    w, h = sheets[0].size
    origins: dict[str, tuple[int, int]] = {}
    for name, cfg in SHEET_A_SPECS.items():
        idx = cfg["quad"]
        col, row = idx % 2, idx // 2
        qbox = (col * w // 2, row * h // 2, (col + 1) * w // 2, (row + 1) * h // 2)
        base, box, size, dest = normalize_base(sheets[0].crop(qbox))
        out_dir = HERE / name
        out_dir.mkdir(exist_ok=True)
        base.save(out_dir / "base.png")

        mouth = cfg["mouth"]
        origin = (mouth[0] - 11, mouth[1] - 6)
        patch = (origin[0], origin[1], origin[0] + 32, origin[1] + 16)
        palette = sorted({px[:3] for px in base.getdata() if px[3] > 0})
        mouth_base = base.crop(mouth)

        mouth_imgs = []
        for frame, sheet in zip(("half", "open"), sheets[1:]):
            var_crop = sheet.crop(qbox).crop(box).resize(size, Image.Resampling.NEAREST)
            aligned = Image.new("RGBA", (96, 80), (0, 0, 0, 0))
            aligned.paste(var_crop, dest)
            pixels = []
            for cur, edt in zip(mouth_base.getdata(), aligned.crop(mouth).getdata()):
                if cur[3] == 0:
                    pixels.append(cur)
                else:
                    col_rgb = nearest_palette_pixel(palette, edt[:3])
                    pixels.append((*col_rgb, 255))
            rep = Image.new("RGBA", mouth_base.size)
            rep.putdata(pixels)
            face = base.copy()
            face.paste(rep, mouth[:2])
            cut = face.crop(patch)
            cut.save(out_dir / f"mouth_{frame}.png")
            mouth_imgs.append(cut.convert("RGB"))

        if ImageChops.difference(mouth_imgs[0], mouth_imgs[1]).getbbox() is None:
            raise ValueError(f"{name}: half and open frames identical")
        origins[name] = origin
        _invoke_packer(name, out_dir, origin)
    return origins


def pack_from_sheet_b() -> dict[str, tuple[int, int]]:
    closed_b = Image.open(HERE / "closed_b.png").convert("RGBA")
    w, h = closed_b.size
    origins: dict[str, tuple[int, int]] = {}
    for name, cfg in SHEET_B_SPECS.items():
        col = cfg["quad"]
        qbox = (col * w // 2, 0, (col + 1) * w // 2, h)
        base, _, _, _ = normalize_base(closed_b.crop(qbox))
        out_dir = HERE / name
        out_dir.mkdir(exist_ok=True)
        base.save(out_dir / "base.png")

        palette = sorted({px[:3] for px in base.getdata() if px[3] > 0})
        dark_interior = nearest_palette_pixel(palette, (42, 22, 24))
        mid_shadow = nearest_palette_pixel(palette, (140, 82, 58))
        tooth_tone = nearest_palette_pixel(palette, (226, 186, 150))

        mouth = cfg["mouth"]
        origin = (mouth[0] - 11, mouth[1] - 6)
        patch = (origin[0], origin[1], origin[0] + 32, origin[1] + 16)
        sy = cfg["slit_y"]
        sx0, sx1 = cfg["slit_x"]

        half = base.copy()
        hpx = half.load()
        for x in range(sx0, sx1):
            if hpx[x, sy][3] > 0:
                hpx[x, sy] = (*dark_interior, 255)
            if hpx[x, sy + 1][3] > 0:
                hpx[x, sy + 1] = (*mid_shadow, 255)
        half.crop(patch).save(out_dir / "mouth_half.png")

        opn = base.copy()
        opx = opn.load()
        for x in range(sx0, sx1):
            if opx[x, sy][3] > 0:
                opx[x, sy] = (*(tooth_tone if x == sx0 + 1 else dark_interior), 255)
            if opx[x, sy + 1][3] > 0:
                opx[x, sy + 1] = (*dark_interior, 255)
            if opx[x, sy + 2][3] > 0:
                opx[x, sy + 2] = (*mid_shadow, 255)
        opn.crop(patch).save(out_dir / "mouth_open.png")

        origins[name] = origin
        _invoke_packer(name, out_dir, origin)
    return origins


def _invoke_packer(name: str, out_dir: Path, origin: tuple[int, int]) -> None:
    out_png = TARGET / f"{name}.png"
    out_gif = out_dir / "talking.gif"
    for p in (out_png, out_gif):
        if p.exists():
            p.unlink()
    subprocess.run(
        [
            sys.executable, str(PACKER),
            str(out_dir / "base.png"),
            str(out_dir / "mouth_half.png"),
            str(out_dir / "mouth_open.png"),
            str(out_png),
            "--mouth-origin", str(origin[0]), str(origin[1]),
            "--motion-preview", str(out_gif),
        ],
        check=True,
    )


def main() -> None:
    origins = {}
    origins.update(pack_from_sheet_a())
    origins.update(pack_from_sheet_b())
    print("Packed origins:", origins)


if __name__ == "__main__":
    main()
