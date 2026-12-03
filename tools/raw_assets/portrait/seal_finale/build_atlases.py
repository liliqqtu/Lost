"""Normalize the final-chapter portraits and pack their three mouth frames."""
from pathlib import Path
import shutil
import subprocess
import sys
from tempfile import TemporaryDirectory

from PIL import Image, ImageChops


HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[3]
TARGET = ROOT / "assets/graphics/Character Portrait"
MOUTH_REGIONS = {
    "daning": (32, 34, 44, 42),
    "seller": (29, 35, 43, 44),
    "royal_guard_commander": (30, 35, 43, 43),
    "demon_king": (28, 33, 44, 43),
}
MOUTH_COLOR_SAMPLES = ((236, 283), (834, 282), (221, 908), (833, 891))


def restore_inner_mouth(open_sheet: Image.Image, closed_sheet: Image.Image, half_sheet: Image.Image) -> Image.Image:
    """Prepare the edited cavities that ImageGen encoded as transparency."""
    restored = open_sheet.copy()
    width, height = restored.size
    for index, sample in enumerate(MOUTH_COLOR_SAMPLES):
        column, row = index % 2, index // 2
        box = (column * width // 2, row * height // 2, (column + 1) * width // 2, (row + 1) * height // 2)
        original_alpha = closed_sheet.crop(box).getchannel("A").point(lambda alpha: 255 if alpha >= 170 else 0)
        missing_alpha = restored.crop(box).getchannel("A").point(lambda alpha: 255 if alpha < 170 else 0)
        mouth_color = (*half_sheet.getpixel(sample)[:3], 255)
        restored.paste(mouth_color, box, ImageChops.multiply(original_alpha, missing_alpha))
    return restored


def main() -> None:
    # The previous four-portrait sheet uses the same quadrant and palette workflow.
    sys.path.insert(0, str(HERE.parent / "late_campaign"))
    from pack_portraits import bake_inputs

    closed = Image.open(HERE / "closed_source.png").convert("RGBA")
    sheets = [closed]
    for label in ("half", "open"):
        edit = Image.open(HERE / f"{label}_source.png").convert("RGBA")
        sheets.append(edit.resize(closed.size, Image.Resampling.NEAREST))
    sheets[2] = restore_inner_mouth(sheets[2], sheets[0], sheets[1])
    for index, (name, mouth) in enumerate(MOUTH_REGIONS.items()):
        folder = HERE / name
        origin = bake_inputs(sheets, folder, index, mouth)
        with TemporaryDirectory(dir=HERE) as scratch:
            atlas = Path(scratch) / "portrait.png"
            preview = Path(scratch) / "talking.gif"
            subprocess.run([sys.executable, str(ROOT / "tools/scripts/pack_dialogue_portrait.py"),
                            str(folder / "base.png"), str(folder / "mouth_half.png"), str(folder / "mouth_open.png"),
                            str(atlas), "--mouth-origin", *map(str, origin), "--motion-preview", str(preview)], check=True)
            shutil.copyfile(atlas, TARGET / f"{name}.png")
            shutil.copyfile(preview, folder / "talking.gif")


if __name__ == "__main__":
    main()
