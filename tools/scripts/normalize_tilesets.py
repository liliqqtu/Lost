"""Normalize existing chapter TileSet metadata; never rewrite painted map cells.

Only already-created atlas entries are processed. Uncreated image regions and UI
highlight TileSets are deliberately outside this tool's scope.
"""
import argparse
import json
import re
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
FIELDS = [("Name", 4), ("地形ID", 4), ("图块ID", 4), ("状态", 4),
          ("对应图块ID", 4), ("地面规则", 4), ("飞行可通行", 1)]
NAMES = {
    "平原": "plains", "道路": "road", "地板": "floor", "森林": "forest",
    "山地": "mountain", "高山": "peak", "柱子": "pillar", "墙壁": "wall",
    "可破坏墙壁": "breakable_wall", "河流": "river", "湖泊": "lake",
    "桥梁": "bridge", "要塞": "fort", "民居": "house", "村庄": "village",
    "武器店": "armory", "道具店": "vendor", "斗技场": "arena", "宝箱": "chest",
    "楼梯": "stairs", "逃脱口": "escape", "门": "door", "宝座": "throne",
    "建筑": "building", "遗迹": "ruins", "无效": "void",
}
ALIASES = {"河": "河流", "湖": "湖泊", "山": "山地", "峰": "高山", "桥": "桥梁", "宝箱开": "宝箱"}
SCENES = [ROOT / f"scene/level/level_{i}/level_{i}.tscn" for i in (0, 1)]
PLAINS = {(6, 0), (6, 1), (2, 2), (6, 2), (11, 2), (14, 2), (7, 3),
          (13, 3), (15, 3), (4, 4), (7, 4), (2, 5), (3, 5), (6, 5), (11, 5)}
BUILDINGS = {(x, y) for x in range(6, 10) for y in (25, 26)} | {(6, 27), (6, 28), (7, 27), (9, 27)}


def ground_rule(name):
    if name in ("建筑", "墙壁", "可破坏墙壁", "门", "无效"):
        return "禁止"
    if name in ("山地", "高山", "河流", "湖泊"):
        return "按兵种"
    return "正常"


def flying_allowed(name):
    return name not in ("墙壁", "可破坏墙壁", "门", "无效")


def normalize_text(text, chapter):
    blocks = re.split(r"(?=^\[)", text, flags=re.M)
    atlas_ids = set()
    changes = []
    for index, block in enumerate(blocks):
        if not block.startswith('[sub_resource type="TileSetAtlasSource"'):
            continue
        if 'texture = ExtResource("3_' not in block:
            continue
        atlas_ids.add(re.search(r'id="([^"]+)"', block)[1])
        header = block[:block.index("\n", block.index("texture =")) + 1]
        cells = re.findall(r"^(\d+):(\d+)/(\d+) = \d+", block, re.M)
        old_names = dict(re.findall(r'^(\d+:\d+/\d+)/custom_data_0 = "([^"]*)"', block, re.M))
        if any(int(layer) >= len(FIELDS) for layer in re.findall(r"/custom_data_(\d+) =", block)):
            raise ValueError("Unexpected custom data layers; review before normalizing")
        prefix = "fe6_plains" if chapter == 0 else "fe8_mountainous"
        # All current entries use the same single-cell atlas shape. Fail loudly
        # if future changes need a richer serializer rather than dropping them.
        known = re.sub(r"^\d+:\d+/\d+(?:/custom_data_\d+)? = .*\n?", "", block[len(header):], flags=re.M)
        if known.strip():
            raise ValueError("Unsupported atlas properties; preserve manually: " + known[:180])
        result = [header.rstrip()]
        for x, y, alternative in cells:
            cell = (int(x), int(y))
            key = f"{x}:{y}/{alternative}"
            old = old_names.get(key, "")
            name = ALIASES.get(old.strip(), old.strip())
            if chapter == 0:
                if cell in BUILDINGS:
                    name = "建筑"
                elif cell in ((4, 30), (5, 30)):
                    name = "遗迹"
                elif cell == (17, 21) or cell in PLAINS:
                    name = "平原"
                elif cell == (8, 27):
                    name = "村庄"
            if cell == (0, 0):
                name = "无效"
            if name not in NAMES:
                raise ValueError(f"Unknown terrain chapter {chapter} {key}: {old!r}")
            state = "关闭" if name == "门" else ""
            identifier = f"{prefix}_{int(x):02d}_{int(y):02d}_{alternative}"
            counterpart = ""
            if name == "宝箱":
                if cell not in ((1, 0), (1, 1)):
                    raise ValueError(f"Chest appearance requires manual review: {key}")
                state = "开启" if cell == (1, 0) else "关闭"
                identifier = f"{prefix}_chest_" + ("open" if state == "开启" else "closed")
                counterpart = f"{prefix}_chest_" + ("closed" if state == "开启" else "open")
            values = [name, NAMES[name], identifier, state, counterpart,
                      ground_rule(name), flying_allowed(name)]
            result.append(f"{key} = 0")
            for layer, value in enumerate(values):
                result.append(f"{key}/custom_data_{layer} = " + json.dumps(value, ensure_ascii=False))
            if old != name:
                changes.append({"cell": list(cell), "before": old, "after": name})
        blocks[index] = "\n".join(result) + "\n\n"
    for index, block in enumerate(blocks):
        if not block.startswith('[sub_resource type="TileSet"'):
            continue
        if not any(f'SubResource("{id}")' in block for id in atlas_ids):
            continue
        block = re.sub(r"^custom_data_layer_\d+/(?:name|type) = .*\n", "", block, flags=re.M)
        header, rest = block.split("\n", 1)
        declarations = "".join(f'custom_data_layer_{i}/name = "{name}"\ncustom_data_layer_{i}/type = {kind}\n'
                               for i, (name, kind) in enumerate(FIELDS))
        blocks[index] = header + "\n" + declarations + rest
    return "".join(blocks), changes


def catalog():
    return {
        "version": 1,
        "scope": "TileSet metadata only; runtime movement/interaction readers are not connected yet",
        "fields": [{"name": name, "godot_variant_type": kind} for name, kind in FIELDS],
        "name_to_id": NAMES,
        "legacy_names": ALIASES,
        "terrain_rules": {identifier: {"name": name, "ground_rule": ground_rule(name),
                                       "flying_passable": flying_allowed(name)}
                          for name, identifier in NAMES.items()},
        "states": {"": "default", "关闭": "closed", "开启": "open"},
    }


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check", action="store_true")
    args = parser.parse_args()
    pending = []
    report = []
    for chapter, path in enumerate(SCENES):
        original = path.read_text(encoding="utf-8")
        result, changes = normalize_text(original, chapter)
        if result != original:
            pending.append((path, result))
        report.append({"scene": path.relative_to(ROOT).as_posix(), "name_corrections": changes})
    path = ROOT / "data/terrain/tileset_catalog.json"
    content = json.dumps(catalog(), ensure_ascii=False, indent=2) + "\n"
    if not path.exists() or path.read_text(encoding="utf-8") != content:
        pending.append((path, content))
    if not args.check:
        for path, text in pending:
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_text(text, encoding="utf-8", newline="\n")
        audit = ROOT / "tests/.runtime_saves/tileset_review/name_corrections.json"
        audit.parent.mkdir(parents=True, exist_ok=True)
        audit.write_text(json.dumps(report, ensure_ascii=False, indent=2), encoding="utf-8")
    print(f"TileSets: {len(SCENES)} checked; {len(pending)} files need updates")
    print("Name corrections:", [len(r["name_corrections"]) for r in report])
    return 1 if args.check and pending else 0


if __name__ == "__main__":
    raise SystemExit(main())
