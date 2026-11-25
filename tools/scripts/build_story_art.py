"""Prepare chapter CGs and align ImageGen mouth edits to the closed portrait."""
import argparse
import subprocess
import sys
from pathlib import Path

from PIL import Image, ImageChops, ImageOps

ROOT = Path(__file__).resolve().parents[2]
BACKGROUNDS = {
    "bg1": ["waystation_interior", "desert_road", "canyon_road", "canyon_ledge", "flower_courtyard",
            "chapel_infirmary", "flower_sentry", "chapel_arcade", "chapel_reliquary"],
    "bg2": ["bell_book", "mountain_boardwalk", "ruined_shrine", "shrine_courtyard",
            "white_gate_exterior", "white_gate_house", "white_gate_market", "cartwright_yard", "bell_rubbing"],
    "bg3": ["south_street_aid", "salt_path", "ferry_aerial", "ferry_reeds", "ferry_pier",
            "ferry_night", "fir_fort_exterior", "fir_fort_store", "fir_fort_escape"],
    "bg4": ["waystation_lamplit", "second_bell", "fir_fort_muster", "fir_fort_yard"],
}
PORTRAITS = {
    "portraits": [("elaine", 61, 38), ("chloe", 55, 38), ("oren", 59, 37),
                  ("rohan", 58, 38), ("adaella", 58, 38), ("cade", 60, 37),
                  ("priest", 60, 37), ("ferryman", 59, 34), ("gate_officer", 60, 35)],
    "npc": [("chapel_captain", 61, 36), ("gate_chief", 53, 35), ("ferry_chief", 61, 43), ("fort_raider", 54, 42)],
}


def panel(image: Image.Image, index: int, count: int) -> Image.Image:
    x, y = index % count, index // count
    return image.crop((round(image.width * x / count), round(image.height * y / count),
                       round(image.width * (x + 1) / count), round(image.height * (y + 1) / count)))


def bg_assets(source: Path):
    target = ROOT / "assets/graphics/cutscene/dialogue_bg"
    for sheet, ids in BACKGROUNDS.items():
        image = Image.open(source / f"{sheet}.png").convert("RGB")
        count = 2 if sheet == "bg4" else 3
        for index, name in enumerate(ids):
            raw = ROOT / f"tools/raw_assets/dialogue_bg/{name}"
            raw.mkdir(parents=True, exist_ok=True)
            plate = panel(image, index, count)
            plate.save(raw / "source.png")
            (raw / "generation.txt").write_text(
                f"ImageGen original tactical RPG background, {name}. 3:2 environment-only panel, "
                "240×160 logical pixels, calm frame sides and bottom, no characters or interface.\n"
                f"Sheet {sheet}, panel {index + 1}.\n", encoding="utf-8")
            ImageOps.fit(plate, (240, 160), method=Image.Resampling.NEAREST).save(target / f"{name}.png")


def portrait_assets(source: Path):
    target = ROOT / "assets/graphics/Character Portrait"
    for sheet, actors in PORTRAITS.items():
        images = [Image.open(source / f"{sheet}{suffix}.png").convert("RGBA")
                  for suffix in ("", "_half", "_open")]
        count = 2 if sheet == "npc" else 3
        for index, (name, mouth_x, mouth_y) in enumerate(actors):
            raw = ROOT / f"tools/raw_assets/portrait/{name}"
            raw.mkdir(parents=True, exist_ok=True)
            crops = [panel(image, index, count) for image in images]
            for path, crop in zip(("source", "source_half", "source_open"), crops):
                crop.putalpha(crop.getchannel("A").point(lambda alpha: 255 if alpha >= 128 else 0))
                crop.save(raw / f"{path}.png")
            bounds = crops[0].getchannel("A").getbbox()
            bust = crops[0].crop(bounds)
            bust.thumbnail((94, 78), Image.Resampling.NEAREST)
            origin = ((96 - bust.width) // 2, 80 - bust.height)
            base = Image.new("RGBA", (96, 80))
            base.paste(bust, origin)
            base.save(raw / "base.png")
            x, y = min(64, max(0, mouth_x - 16)), max(0, mouth_y - 8)
            patch_bounds = (x, y, x + 32, y + 16)
            closed = base.crop(patch_bounds)
            wanted = (mouth_x - 5, mouth_y - 3, mouth_x + 6, mouth_y + 5)
            for path, crop in zip(("half", "open"), crops[1:]):
                normalized = Image.new("RGBA", (96, 80))
                normalized.paste(crop.crop(bounds).resize(bust.size, Image.Resampling.NEAREST), origin)
                changed = base.copy()
                # Keep the closed frame's silhouette and sample only the lips/interior from the edit.
                for yy in range(wanted[1], wanted[3]):
                    for xx in range(wanted[0], wanted[2]):
                        pixel = normalized.getpixel((xx, yy))
                        if pixel[3] and base.getpixel((xx, yy))[3]:
                            changed.putpixel((xx, yy), pixel)
                mouth = changed.crop(patch_bounds)
                if ImageChops.difference(closed.convert("RGB"), mouth.convert("RGB")).getbbox() is None:
                    raise ValueError(f"{name}: no aligned lip differences in {path} frame")
                mouth.save(raw / f"{path}.png")
            output = target / f"{name}.png"
            preview = raw / "talking.gif"
            args = [sys.executable, str(ROOT / "tools/scripts/pack_dialogue_portrait.py"), str(raw / "base.png"),
                    str(raw / "half.png"), str(raw / "open.png"), str(output),
                    "--mouth-origin", str(x), str(y), "--motion-preview", str(preview)]
            (raw / "generation.txt").write_text(
                f"ImageGen original bust {name}, {sheet} panel {index + 1}. Closed, half and open mouth edits "
                f"share the closed pose's transform. Only the mouth area is copied. Mouth tile origin ({x}, {y}).\n"
                "Run tools/scripts/build_story_art.py with the generated sheets to rebuild.\n", encoding="utf-8")
            if not output.exists():
                subprocess.run(args, check=True)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("sheet_directory", type=Path)
    args = parser.parse_args()
    bg_assets(args.sheet_directory)
    portrait_assets(args.sheet_directory)
