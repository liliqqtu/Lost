"""Convert enlarged ImageGen renders to aligned Lost portrait packer inputs."""
import argparse
import json
from pathlib import Path

import numpy as np
from PIL import Image

SIZE = (96, 80)
NEAREST = Image.Resampling.NEAREST


def palette(values):
    """Read RGB hex strings as signed integers for distance calculations."""
    colors = [list(bytes.fromhex(v.lstrip("#"))) for v in values]
    if not colors or any(len(rgb) != 3 for rgb in colors):
        raise ValueError("Use a non-empty array of RRGGBB colors.")
    return np.array(colors, dtype=np.int32)


def sample(work, key, config):
    """Sample the center of each logical pixel, with optional fine feature anchors."""
    with Image.open(work / f"{key}_raw.png") as src:
        src = src.convert("RGBA")
    if abs(src.width / src.height - 1.2) > .015:
        raise ValueError(f"{key}: check canvas {src.size}, expected 6:5")
    # Take the center 5x5 of a 9x9 neighborhood to reject compression noise.
    grid = np.asarray(src.resize((864, 720), NEAREST)).reshape(80, 9, 96, 9, 4)
    pixels = np.median(grid[:, 2:7, :, 2:7], axis=(1, 3)).astype(np.int32)
    detail = config.get("anchors", {}).get(key, {})
    if detail and list(src.size) != detail["size"]:
        raise ValueError(f"{key}: check original pixel coordinates after resizing")
    # Lines and points refer to measured positions in the original render.
    for y, left, right, sy in detail.get("rows", []):
        if not (0 <= y < 80 and 0 <= left < right <= 96 and 0 <= sy < src.height):
            raise ValueError(f"{key}: invalid row")
        for x in range(left, right):
            sx = min(src.width - 1, round((x + .5) * src.width / 96))
            pixels[y, x] = src.getpixel((sx, sy))
    for x, y, sx, sy in detail.get("points", []):
        if not (0 <= x < 96 and 0 <= y < 80 and 0 <= sx < src.width and 0 <= sy < src.height):
            raise ValueError(f"{key}: invalid point")
        pixels[y, x] = src.getpixel((sx, sy))
    targets = palette(config["colors"])
    swatches = palette(config.get("swatches", config["colors"]))
    if len(swatches) != len(targets):
        raise ValueError("Each input swatch needs one output color")
    distances = ((pixels[:, :, None, :3] - swatches) ** 2).sum(axis=-1)
    rgba = np.dstack((targets[distances.argmin(axis=2)], np.full((80, 96), 255)))
    rgba[pixels[:, :, 3] < 128] = 0
    face = Image.fromarray(rgba.astype(np.uint8))
    box = face.getbbox()
    if not box or face.getchannel("A").getextrema()[0] == 255:
        raise ValueError(f"{key}: check transparency")
    return face


def preview(work, name, faces):
    """Show reference and final portraits at native size and integer magnification."""
    board = Image.new("RGB", (96 * len(faces), 80), "#40506a")
    for i, face in enumerate(faces):
        board.paste(face, (96 * i, 0), face)
    board.save(work / f"{name}_native.png")
    board.resize((board.width * 4, board.height * 4), NEAREST).save(work / f"{name}.png")


def main():
    """Export a preview or three aligned poses without modifying original sources."""
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("work", type=Path)
    parser.add_argument("--base-only", action="store_true")
    args = parser.parse_args()
    work = args.work
    config = json.loads((work / "sample.json").read_text(encoding="utf-8-sig"))
    base = sample(work, "base", config)
    base.save(work / "base.png")
    references = []
    for path in config.get("compare", []):
        with Image.open(path) as src:
            if src.size not in (SIZE, (128, 112)):
                raise ValueError(f"{path}: expected 96x80 or 128x112")
            references.append(src.convert("RGBA").crop((0, 0, 96, 80)))
    preview(work, "comparison", references + [base])
    print("Bounds", base.getbbox(), "visible colors", len(base.getcolors()) - 1)
    if args.base_only:
        return
    x, y = config["origin"]
    box = (x, y, x + 32, y + 16)
    left, top, right, bottom = config["lips"]
    if not (0 <= x <= left < right <= x + 32 <= 96 and
            0 <= y <= top < bottom <= y + 16 <= 80):
        raise ValueError("Lips must fit within the 32x16 tile and the tile within 96x80")
    poses = [base]
    for key in ("half", "open"):
        # Only sample the aligned mouth area. Keep cheeks, hair and silhouette fixed.
        dx, dy = config.get("offsets", {}).get(key, (0, 0))
        if not (0 <= left + dx < right + dx <= 96 and 0 <= top + dy < bottom + dy <= 80):
            raise ValueError(f"{key}: invalid mouth offset")
        patch = sample(work, key, config).crop((left + dx, top + dy, right + dx, bottom + dy))
        if patch.getchannel("A").getextrema()[0] != 255:
            raise ValueError(f"{key}: check mouth alignment")
        pose = base.copy()
        pose.paste(patch, (left, top))
        if pose.getchannel("A").tobytes() != base.getchannel("A").tobytes():
            raise ValueError("Mouth touches transparent area")
        poses.append(pose)
    preview(work, "poses", poses)
    if len({pose.tobytes() for pose in poses}) != 3:
        raise ValueError("Indistinct mouth frames, check poses.png and resample the lip lines")
    for key, pose in zip(("half", "open"), poses[1:]):
        pose.crop(box).save(work / f"{key}.png")
    print("Mouth origin", x, y)


if __name__ == "__main__":
    main()
