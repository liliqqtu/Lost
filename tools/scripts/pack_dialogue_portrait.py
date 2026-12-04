"""Pack a 96×80 dialogue bust and aligned 32×16 mouth tiles (requires Pillow)."""

import argparse
from pathlib import Path

from PIL import Image, ImageChops


BUST_SIZE = (96, 80)
TILE_SIZE = (32, 16)
SHEET_SIZE = (128, 112)
MOUTH_SLOTS = {"open": (0, 80), "half": (32, 80), "closed": (64, 80)}


def load_tile(path: Path, size: tuple[int, int]) -> Image.Image:
    with Image.open(path) as source:
        tile = source.convert("RGBA")
    if tile.size != size:
        raise ValueError(f"{path}: expected {size}, got {tile.size}")
    alpha = tile.getchannel("A")
    alpha_colors = alpha.getcolors(2)
    if alpha_colors is None or any(value not in (0, 255) for _, value in alpha_colors):
        raise ValueError(f"{path}: alpha must use only 0 and 255")
    if alpha.getbbox() is None:
        raise ValueError(f"{path}: no visible pixels")
    return tile


def write_motion_preview(
    path: Path, bust: Image.Image, mouths: dict[str, Image.Image], origin: tuple[int, int]
) -> None:
    frames = []
    for state in ("closed", "half", "open", "half"):
        pose = bust.copy()
        pose.paste(mouths[state], origin)
        backdrop = Image.new("RGBA", BUST_SIZE, "#24314b")
        backdrop.alpha_composite(pose)
        frames.append(backdrop.convert("RGB").resize((384, 320), Image.Resampling.NEAREST))
    frames[0].save(
        path, save_all=True, append_images=frames[1:], duration=[220, 120, 160, 120], loop=0
    )


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("base", type=Path)
    parser.add_argument("half", type=Path)
    parser.add_argument("open", type=Path)
    parser.add_argument("output", type=Path)
    parser.add_argument("--mouth-origin", type=int, nargs=2, required=True, metavar=("X", "Y"))
    parser.add_argument("--flip-horizontal", action="store_true", help="Flip right-facing source bust and mouth tiles to project-standard left-facing")
    parser.add_argument("--motion-preview", type=Path)
    args = parser.parse_args()

    outputs = [args.output] + ([args.motion_preview] if args.motion_preview else [])
    if len({path.resolve() for path in outputs}) != len(outputs) or any(
        path.exists() for path in outputs
    ):
        parser.error("choose separate output paths that do not already exist")
    if args.output.suffix.lower() != ".png":
        parser.error("output must be a PNG")
    if args.motion_preview and args.motion_preview.suffix.lower() != ".gif":
        parser.error("motion preview must be a GIF")

    x, y = args.mouth_origin
    right, bottom = x + TILE_SIZE[0], y + TILE_SIZE[1]
    if min(x, y) < 0 or right > BUST_SIZE[0] or bottom > BUST_SIZE[1]:
        parser.error("mouth tile must fit inside the 96x80 bust")
    try:
        bust = load_tile(args.base, BUST_SIZE)
        mouths = {
            "open": load_tile(args.open, TILE_SIZE),
            "half": load_tile(args.half, TILE_SIZE),
            "closed": bust.crop((x, y, right, bottom)),
        }
        closed_alpha = mouths["closed"].getchannel("A")
        visible = set()
        for state, tile in mouths.items():
            if ImageChops.difference(tile.getchannel("A"), closed_alpha).getbbox():
                raise ValueError(f"{state}: mouth pose changed the portrait silhouette")
            rgb = Image.new("RGB", TILE_SIZE)
            rgb.paste(tile.convert("RGB"), mask=closed_alpha)
            visible.add(rgb.tobytes())
        if len(visible) != len(mouths):
            raise ValueError("closed, half and open mouth poses must be distinct")
        if args.flip_horizontal:
            bust = bust.transpose(Image.Transpose.FLIP_LEFT_RIGHT)
            mouths = {k: v.transpose(Image.Transpose.FLIP_LEFT_RIGHT) for k, v in mouths.items()}
            x = BUST_SIZE[0] - TILE_SIZE[0] - x
    except (OSError, ValueError) as error:
        parser.error(str(error))

    for path in outputs:
        path.parent.mkdir(parents=True, exist_ok=True)
    sheet = Image.new("RGBA", SHEET_SIZE)
    sheet.paste(bust, (0, 0))
    for state, slot in MOUTH_SLOTS.items():
        sheet.paste(mouths[state], slot)
    sheet.save(args.output)
    if args.motion_preview:
        write_motion_preview(args.motion_preview, bust, mouths, (x, y))
    print(f"Saved 128x112 dialogue portrait: {args.output} (mouth origin: {x}, {y})")


if __name__ == "__main__":
    main()
