"""Prepare the original chapter unit art and lightweight movement animations."""
import argparse
from pathlib import Path

from PIL import Image, ImageOps

from map_idle_sheets import idle_from_story_sheet

ROOT = Path(__file__).resolve().parents[2]
MAP_DIR = "assets/graphics/map spirt/story"
ACTORS = ["elaine", "chloe", "oren", "rohan", "adaella", "cade"]


def silhouette(source: Image.Image, size: tuple[int, int]) -> Image.Image:
    source = source.convert("RGBA")
    source.putalpha(source.getchannel("A").point(lambda a: 255 if a >= 128 else 0))
    cropped = source.crop(source.getchannel("A").getbbox())
    cropped.thumbnail(size, Image.Resampling.NEAREST)
    return cropped


def write_frames(path: Path, image_path: str, width: int, height: int, animations, *,
                 battle: bool = False, idle_path: str | None = None):
    source = (
        '[gd_resource type="SpriteFrames" format=3]\n\n'
        f'[ext_resource type="Texture2D" path="res://{image_path}" id="1"]\n'
    )
    if idle_path is not None:
        source += f'[ext_resource type="Texture2D" path="res://{idle_path}" id="2_idle"]\n'
    source += "\n"
    count = max(max(indices) for _, indices, _, _ in animations) + 1
    for index in range(count):
        source += (
            f'[sub_resource type="AtlasTexture" id="Frame_{index}"]\n'
            f'atlas = ExtResource("1")\nregion = Rect2({index * width}, 0, {width}, {height})\n'
            'filter_clip = true\n\n'
        )
    if idle_path is not None:
        idle_indices = next(indices for name, indices, _, _ in animations if name == "idle")
        for index in sorted(set(idle_indices)):
            source += (
                f'[sub_resource type="AtlasTexture" id="IdleFrame_{index}"]\n'
                f'atlas = ExtResource("2_idle")\nregion = Rect2(0, {index * 32}, 16, 32)\n'
                'filter_clip = true\n\n'
            )
    encoded = []
    for name, indices, loop, speed in animations:
        prefix = "IdleFrame" if name == "idle" and idle_path is not None else "Frame"
        frames = ", ".join(f'{{"duration": 1.0, "texture": SubResource("{prefix}_{index}")}}' for index in indices)
        encoded.append(f'{{"frames": [{frames}], "loop": {str(loop).lower()}, "name": &"{name}", "speed": {speed}.0}}')
    source += "[resource]\nanimations = [\n" + ",\n".join(encoded) + "\n]\n"
    if battle:
        source += "metadata/battle_animation_version = 1\n"
    path.write_text(source, encoding="utf-8")


def motion_sheet(pose: Image.Image, size: tuple[int, int], offsets) -> Image.Image:
    width, height = size
    result = Image.new("RGBA", (width * len(offsets), height))
    for index, (dx, dy) in enumerate(offsets):
        result.paste(pose, (index * width + (width - pose.width) // 2 + dx, height - pose.height + dy))
    return result


def bake_map_unit(name: str, source: Image.Image):
    pose = silhouette(source, (26, 23) if name in ("adaella", "beast") else (22, 23))
    if name in ("elaine", "rohan", "adaella", "beast"):
        pose = ImageOps.mirror(pose)
    rel = f"{MAP_DIR}/{name}.png"
    idle_rel = f"{MAP_DIR}/{name}-stand.png"
    motion = motion_sheet(pose, (32, 32), [(0, -2), (0, -3), (1, -2)])
    motion.save(ROOT / rel)
    idle_from_story_sheet(motion).save(ROOT / idle_rel)
    animations = [("idle", [0], True, 3), ("idle_selected", [0, 1], True, 4)]
    for direction in ("up", "down", "left"):
        animations.append((f"move_{direction}", [0, 1, 2, 1], True, 8))
    write_frames(ROOT / f"data/map_sprite_frames/story_{name}.tres", rel, 32, 32, animations, idle_path=idle_rel)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("sheet_directory", type=Path)
    args = parser.parse_args()
    source_dir = args.sheet_directory
    (ROOT / MAP_DIR).mkdir(parents=True, exist_ok=True)
    sheets = ROOT / "tools/raw_assets/story_unit_sprites"
    sheets.mkdir(parents=True, exist_ok=True)
    actors = Image.open(source_dir / "mapactors.png")
    beast = Image.open(source_dir / "beast.png")
    actors.save(sheets / "mapactors.png")
    beast.save(sheets / "beast.png")
    (sheets / "generation.txt").write_text(
        "Original 16-bit tactical character miniatures. Top: dancer, recruit, veteran. "
        "Bottom: locksmith, winged horse rider, armored keeper. Separate original gray-white "
        "long-armed mountain creature. Transparent backgrounds and no existing character design copies.\n",
        encoding="utf-8")
    for index, name in enumerate(ACTORS):
        column, row = index % 3, index // 3
        edges = (0, 512, 1024, 1536) if row == 0 else (0, 433, 1024, 1536)
        bake_map_unit(name, actors.crop((edges[column], row * 512, edges[column + 1], (row + 1) * 512)))
    bake_map_unit("beast", beast)
    pose = ImageOps.mirror(silhouette(beast, (47, 40)))
    rel = f"{MAP_DIR}/beast_battle.png"
    motion_sheet(pose, (80, 56), [(0, -2), (5, -3), (-12, -2), (-5, -2)]).save(ROOT / rel)
    write_frames(ROOT / "data/battle_animation_tres/StoryBeast_frames.tres", rel, 80, 56,
                 [("axe_idle", [0], True, 3), ("axe", [0, 1, 2, 3, 0], False, 12)], battle=True)


if __name__ == "__main__":
    main()
