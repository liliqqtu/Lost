"""Pack the two original grain-road busts and their aligned lip variants."""
from pathlib import Path
import shutil
import subprocess
import sys
from tempfile import TemporaryDirectory

from PIL import Image


HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[3]
TARGET = ROOT / "assets/graphics/Character Portrait"
PORTRAITS = {
    "haine": ((28, 35, 40, 43), (18, 31)),
    "exchange_officer": ((23, 34, 37, 44), (13, 30)),
}


def cutout(sheet: Image.Image, index: int) -> Image.Image:
    return sheet.crop((index * sheet.width // 2, 0, (index + 1) * sheet.width // 2, sheet.height))


def aligned_cutout(crop: Image.Image, box: tuple, dims: tuple[int, int]) -> Image.Image:
    face = Image.new("RGBA", (96, 80))
    face.paste(crop.crop(box).resize(dims, Image.Resampling.NEAREST), ((96 - dims[0]) // 2, 2))
    return face


def pack_inputs(sheets: list[Image.Image], index: int, name: str,
                mouth_box: tuple[int, int, int, int], origin: tuple[int, int]) -> None:
    folder = HERE / name
    folder.mkdir(exist_ok=True)
    crop = cutout(sheets[0], index)
    mask = crop.getchannel("A").point(lambda alpha: 255 if alpha >= 170 else 0)
    box = mask.getbbox()
    crop.putalpha(mask)
    dims = (round((box[2] - box[0]) * 78 / (box[3] - box[1])), 78)
    face = aligned_cutout(crop, box, dims)
    base = face.quantize(colors=28, method=Image.Quantize.FASTOCTREE).convert("RGBA")
    base.putalpha(face.getchannel("A"))
    base.save(folder / "base.png")
    palette = sorted({pixel[:3] for pixel in base.getdata() if pixel[3]})
    closed = base.crop(mouth_box)
    mouth_region = (*origin, origin[0] + 32, origin[1] + 16)
    for label, sheet in zip(("half", "open"), sheets[1:]):
        edited = aligned_cutout(cutout(sheet, index), box, dims).crop(mouth_box)
        patch = Image.new("RGBA", closed.size)
        pixels = []
        for original, sampled in zip(closed.getdata(), edited.getdata()):
            if original[3] == 0 or sampled[3] < 170:
                pixels.append(original)
                continue
            color = min(palette, key=lambda rgb: sum((left - right)**2 for left, right in zip(rgb, sampled)))
            pixels.append((*color, original[3]))
        patch.putdata(pixels)
        mouth_frame = base.copy()
        mouth_frame.paste(patch, mouth_box[:2])
        mouth_frame.crop(mouth_region).save(folder / f"mouth_{label}.png")

    with TemporaryDirectory(dir=HERE) as scratch:
        atlas = Path(scratch) / "portrait.png"
        preview = Path(scratch) / "talking.gif"
        subprocess.run([sys.executable, str(ROOT / "tools/scripts/pack_dialogue_portrait.py"),
                        str(folder / "base.png"), str(folder / "mouth_half.png"), str(folder / "mouth_open.png"),
                        str(atlas), "--mouth-origin", *map(str, origin), "--motion-preview", str(preview)], check=True)
        shutil.copyfile(atlas, TARGET / f"{name}.png")
        shutil.copyfile(preview, folder / "talking.gif")


def main() -> None:
    closed = Image.open(HERE / "closed_source.png").convert("RGBA")
    sheets = [closed]
    for label in ("half", "open"):
        sheet = Image.open(HERE / f"{label}_source.png").convert("RGBA")
        sheets.append(sheet.resize(closed.size, Image.Resampling.NEAREST))
    for index, (name, (mouth, origin)) in enumerate(PORTRAITS.items()):
        pack_inputs(sheets, index, name, mouth, origin)


if __name__ == "__main__":
    main()
