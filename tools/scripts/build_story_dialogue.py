"""Bake the authored level scripts into Godot resources (no Markdown parsing in game)."""
import argparse
import json
import re
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]

BACKGROUNDS = [
    ("荒沙驿站外景", "desert_waystation_exterior_day"),
    ("荒沙驿站内景·火光", "waystation_lamplit"),
    ("荒沙驿站内景", "waystation_interior"),
    ("荒沙官道", "desert_road"),
    ("谷底官道|车队旁|车队离去", "canyon_road"),
    ("山崖侧径", "canyon_ledge"),
    ("花亭·石槽|花亭·门廊", "flower_courtyard"),
    ("礼拜堂·偏厅", "chapel_infirmary"),
    ("岗哨外", "flower_sentry"),
    ("礼拜堂·前廊", "chapel_arcade"),
    ("祭器间", "chapel_reliquary"),
    ("旧书与铜铃", "bell_book"),
    ("旧栈道", "mountain_boardwalk"),
    ("废神殿外景", "ruined_shrine"),
    ("外坡柱脚|旧神殿外坡", "shrine_courtyard"),
    ("北门与车列", "white_gate_exterior"),
    ("门楼", "white_gate_house"),
    ("开市街心", "white_gate_market"),
    ("车行后院", "cartwright_yard"),
    ("祭文拓片", "bell_rubbing"),
    ("南街伤员棚", "south_street_aid"),
    ("运盐坡路|东坡巡哨", "salt_path"),
    ("上空", "ferry_aerial"),
    ("芦苇滩", "ferry_reeds"),
    ("栈桥与停船", "ferry_pier"),
    ("夜渡河面", "ferry_night"),
    ("前院点名处", "fir_fort_muster"),
    ("运粮内院", "fir_fort_yard"),
    ("冷杉堡外景", "fir_fort_exterior"),
    ("军库内景|库房门前", "fir_fort_store"),
    ("第二枚召魔铃·特写", "second_bell"),
    ("冷杉林|冷杉堡外坡", "fir_fort_escape"),
]


def background(text: str) -> str:
    if "战场" in text or "战斗背景" in text:
        return ""
    return next((key for pattern, key in BACKGROUNDS if re.search(pattern, text)), "")


def bake(source: str) -> dict:
    sections = {}
    heading = ""
    key = ""
    bg = ""
    for line in source.splitlines():
        if line.startswith("## "):
            heading = key = line[3:].strip()
            bg = ""
        elif line.startswith("### "):
            key = f"{heading}/{line[4:].strip()}"
        elif re.match(r"^> BG[ 　]", line):
            bg = background(line)
        elif match := re.match(r"^\*\*([^*]+)\*\*\s*(.+)$", line):
            speaker, speech = match.groups()
            speaker = re.sub(r"（.*）$", "", speaker)
            clips = sections.setdefault(key, [])
            if not clips or clips[-1]["bg"] != bg:
                clips.append({"bg": bg, "lines": []})
            clips[-1]["lines"].append({"speaker": speaker, "text": speech.strip()})
    return sections


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--chapter", type=int, action="append", help="Bake this chapter. Can be repeated.")
    args = parser.parse_args()
    source = ROOT / "docs/story/level"
    target = ROOT / "data/story"
    target.mkdir(exist_ok=True)
    chapters = args.chapter if args.chapter is not None else sorted(
        int(path.stem.removeprefix("level_"))
        for path in source.glob("level_*.md")
        if path.stem.removeprefix("level_").isdigit()
    )
    for chapter in chapters:
        text = (source / f"level_{chapter}.md").read_text(encoding="utf-8-sig")
        sections = json.dumps(bake(text), ensure_ascii=False, indent=2)
        resource = (
            '[gd_resource type="Resource" format=3]\n\n'
            '[ext_resource type="Script" path="res://scripts/chapter_dialogue_data.gd" id="1"]\n\n'
            f'[resource]\nscript = ExtResource("1")\nsections = {sections}\n'
        )
        (target / f"level_{chapter}.tres").write_text(resource, encoding="utf-8")


if __name__ == "__main__":
    main()
