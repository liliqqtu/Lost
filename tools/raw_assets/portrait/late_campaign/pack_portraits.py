"""Normalize and pack the four original chapter 7–9 portraits from their source sheets."""
from pathlib import Path
import subprocess
import sys

from PIL import Image, ImageChops


HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[3]
TARGET = ROOT / "assets/graphics/Character Portrait"
MOUTH_REGIONS = {
    "liting": (30, 40, 39, 46),
    "vidor": (27, 40, 37, 46),
    "gray_marquis": (33, 40, 43, 46),
    "herpo": (32, 41, 42, 47),
}


def bake_inputs(sheets: list[Image.Image], output: Path, index: int, mouth: tuple[int, ...]) -> tuple[int, int]:
    width, height = sheets[0].size
    column, row = index % 2, index // 2
    quadrant = (column * width // 2, row * height // 2, (column + 1) * width // 2, (row + 1) * height // 2)
    closed = sheets[0].crop(quadrant)
    mask = closed.getchannel("A").point(lambda alpha: 255 if alpha >= 170 else 0)
    box = mask.getbbox()
    closed = closed.crop(box)
    closed.putalpha(mask.crop(box))
    size = (round(closed.width * 78 / closed.height), 78)
    destination = ((96 - size[0]) // 2, 2)
    closed = closed.resize(size, Image.Resampling.NEAREST)
    reduced = closed.quantize(colors=25, method=Image.Quantize.FASTOCTREE).convert("RGBA")
    reduced.putalpha(closed.getchannel("A"))
    base = Image.new("RGBA", (96, 80))
    base.paste(reduced, destination)

    output.mkdir(exist_ok=True)
    base.save(output / "base.png")
    palette = sorted({pixel[:3] for pixel in base.getdata() if pixel[3]})
    origin = (mouth[0] - 11, mouth[1] - 6)
    patch_region = (*origin, origin[0] + 32, origin[1] + 16)
    mouth_base = base.crop(mouth)
    mouths = []
    for frame, source in zip(("half", "open"), sheets[1:]):
        source = source.crop(quadrant).crop(box).resize(size, Image.Resampling.NEAREST)
        aligned = Image.new("RGBA", (96, 80))
        aligned.paste(source, destination)
        pixels = []
        for current, edit in zip(mouth_base.getdata(), aligned.crop(mouth).getdata()):
            if current[3] == 0 or edit[3] < 170:
                pixels.append(current)
                continue
            color = min(palette, key=lambda rgb: sum((a - b) ** 2 for a, b in zip(rgb, edit[:3])))
            pixels.append((*color, current[3]))
        replacement = Image.new("RGBA", mouth_base.size)
        replacement.putdata(pixels)
        face = base.copy()
        face.paste(replacement, mouth[:2])
        cut = face.crop(patch_region)
        cut.save(output / f"mouth_{frame}.png")
        mouths.append(cut.convert("RGB"))
    if ImageChops.difference(*mouths).getbbox() is None:
        raise ValueError(f"{output.name}: open and half-open frames are identical")
    return origin


def main() -> None:
    sheets = [Image.open(HERE / f"{name}_source.png").convert("RGBA") for name in ("closed", "half", "open")]
    if len({sheet.size for sheet in sheets}) != 1:
        raise ValueError("The mouth variant sheets must match the closed sheet dimensions")
    for index, (name, mouth) in enumerate(MOUTH_REGIONS.items()):
        inputs = HERE / name
        origin = bake_inputs(sheets, inputs, index, mouth)
        subprocess.run([sys.executable, str(ROOT / "tools/scripts/pack_dialogue_portrait.py"),
                        str(inputs / "base.png"), str(inputs / "mouth_half.png"), str(inputs / "mouth_open.png"),
                        str(TARGET / f"{name}.png"), "--mouth-origin", *map(str, origin),
                        "--motion-preview", str(inputs / "talking.gif")], check=True)


if __name__ == "__main__":
    main()
