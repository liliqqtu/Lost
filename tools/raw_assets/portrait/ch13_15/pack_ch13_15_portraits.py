"""Normalize and pack the four Chapter 13-15 portraits (modan, yarui, kose, eve) into 128x112 sheets."""
from __future__ import annotations

from pathlib import Path
import subprocess
import sys

from PIL import Image, ImageChops

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[3]
TARGET = ROOT / "assets/graphics/Character Portrait"
PACKER = ROOT / "tools/scripts/pack_dialogue_portrait.py"

sys.path.insert(0, str(ROOT / "tools/raw_assets/portrait/ch10_12"))
from pack_ch10_12_portraits import normalize_base, nearest_palette_pixel  # noqa: E402

# 2x2 contact sheet: TL modan, TR yarui, BL kose, BR eve
SPECS = {
    "modan": {"quad": 0, "mouth": (30, 37, 41, 44)},
    "yarui": {"quad": 1, "mouth": (30, 36, 40, 43)},
    "kose": {"quad": 2, "mouth": (28, 37, 39, 44)},
    "eve": {"quad": 3, "mouth": (29, 38, 39, 45)},
}


def pack_all() -> dict[str, tuple[int, int]]:
    sheets = [Image.open(HERE / f"{k}_source.png").convert("RGBA") for k in ("closed", "half", "open")]
    w, h = sheets[0].size
    origins: dict[str, tuple[int, int]] = {}
    verify_strip = Image.new("RGBA", (96 * 4, 80 * 3), (36, 49, 75, 255))

    for p_idx, (name, cfg) in enumerate(SPECS.items()):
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
        frames = [base]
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
            frames.append(face)
            cut = face.crop(patch)
            cut.save(out_dir / f"mouth_{frame}.png")
            mouth_imgs.append(cut.convert("RGB"))

        if ImageChops.difference(mouth_imgs[0], mouth_imgs[1]).getbbox() is None:
            raise ValueError(f"{name}: half and open frames identical")
        if ImageChops.difference(base.crop(patch).convert("RGB"), mouth_imgs[0]).getbbox() is None:
            raise ValueError(f"{name}: closed and half frames identical")

        for r_idx, fr in enumerate(frames):
            verify_strip.alpha_composite(fr, (p_idx * 96, r_idx * 80))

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
        origins[name] = origin

    verify_strip.resize((verify_strip.width * 3, verify_strip.height * 3), Image.Resampling.NEAREST).save(
        HERE / "packed_verify_strip.png"
    )
    print("Packed Ch13-15 origins:", origins)
    return origins


if __name__ == "__main__":
    pack_all()
