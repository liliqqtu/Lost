"""Read the campaign data used by the level audit and scene synchronizer."""

from __future__ import annotations

import base64
import math
import re
import struct
from dataclasses import dataclass, field
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent

DEFAULT_MOVE_TABLE = {
    "道路": 1, "平原": 1, "桥": 1, "宝箱": 1, "森林": 2, "山": 3,
    "河": -1, "湖": -1, "民居": 1, "道具店": 1, "武器店": 1, "斗技场": 1, "要塞": 1,
}

@dataclass
class WeaponSpec:
    item_id: str
    display_name: str
    is_weapon: bool = False
    weapon_type: int = 0
    might: int = 0
    hit: int = 0
    crit: int = 0
    weight: int = 0
    min_range: int = 1
    max_range: int = 1
    required_rank: int = 0
    effectiveness: str = ""
    is_brave: bool = False


@dataclass
class ClassSpec:
    path: str
    job_name: str = ""
    is_promoted: bool = False
    mount_type: int = 0
    class_power: int = 3
    traits: set[str] = field(default_factory=set)
    growths: dict[str, int] = field(default_factory=dict)


@dataclass
class UnitSpec:
    unit_id: str
    name: str
    team: int
    cell: tuple[int, int]
    lv: int
    hp: int
    str_stat: int
    mag: int
    skl: int
    spd: int
    def_h: int
    res: int
    luk: int
    con: int
    move: int
    weapons: list[WeaponSpec] = field(default_factory=list)
    traits: set[str] = field(default_factory=set)
    is_promoted: bool = False
    is_boss: bool = False
    class_power: int = 3
    wave: int = 0
    drop: bool = False
    type_key: str = ""
    ai_mode: str = "ADVANCE"
    move_table: dict[str, int] = field(default_factory=lambda: dict(DEFAULT_MOVE_TABLE))


def res_to_path(res_path: str) -> Path:
    return ROOT / res_path.removeprefix("res://")


def parse_tres_kv(path: Path) -> tuple[dict[str, str], dict[str, str]]:
    exts: dict[str, str] = {}
    props: dict[str, str] = {}
    in_res = False
    for line in path.read_text(encoding="utf-8").splitlines():
        m_ext = re.match(r'^\[ext_resource .*?path="([^"]+)" .*?id="([^"]+)"\]', line)
        if m_ext:
            exts[m_ext.group(2)] = m_ext.group(1)
            continue
        if line.strip() == "[resource]":
            in_res = True
            continue
        if in_res and "=" in line:
            k, v = line.split("=", 1)
            props[k.strip()] = v.strip()
    return exts, props


def unquote(val: str) -> str:
    val = val.strip()
    if val.startswith('&"') and val.endswith('"'):
        return val[2:-1]
    if val.startswith('"') and val.endswith('"'):
        return val[1:-1]
    return val


def load_items() -> dict[str, WeaponSpec]:
    items: dict[str, WeaponSpec] = {}
    for folder in [ROOT / "data/items", ROOT / "data/items/fe8"]:
        for p in sorted(folder.glob("*.tres")):
            _, props = parse_tres_kv(p)
            item_id = unquote(props.get("item_id", p.stem)) or p.stem
            is_weapon = "weapon_type" in props
            eff = ""
            m_eff = re.search(r'"pEffectiveness"\s*:\s*"([^"]+)"', props.get("original_data", ""))
            if m_eff:
                eff = m_eff.group(1)
            spec = WeaponSpec(
                item_id=item_id,
                display_name=unquote(props.get("display_name", item_id)),
                is_weapon=is_weapon,
                weapon_type=int(props.get("weapon_type", 0)) if is_weapon else -1,
                might=int(props.get("might", 0)),
                hit=int(props.get("hit", 0)),
                crit=int(props.get("crit", 0)),
                weight=int(props.get("weight", 0)),
                min_range=int(props.get("min_range", 1)),
                max_range=int(props.get("max_range", 1)),
                required_rank=int(props.get("required_rank", 0)),
                effectiveness=eff,
                is_brave=props.get("is_brave", "false") == "true",
            )
            items[p.as_posix()] = spec
            if folder.name == "fe8" or item_id not in items:
                items[item_id] = spec
            items[p.stem] = items.get(p.stem, spec)
    return items


def load_classes() -> dict[str, ClassSpec]:
    classes: dict[str, ClassSpec] = {}
    for p in sorted((ROOT / "data/class_data").glob("*.tres")):
        _, props = parse_tres_kv(p)
        job_name = unquote(props.get("job_name", ""))
        mount = int(props.get("mount_type", 0))
        traits: set[str] = set()
        raw_traits = props.get("class_traits", "")
        for t in re.findall(r'&"([^"]+)"', raw_traits):
            traits.add(t)
        lpath = p.name.lower()
        if job_name in {"重甲兵", "重甲骑士", "将军", "重骑士", "断风寨主"} or (
            ("knight" in lpath and not any(x in lpath for x in ("mage_knight", "pegasus", "falcon", "wyvern")))
            or any(x in lpath for x in ("general", "cade", "boss_brett"))
        ):
            traits.add("armor")
        if job_name in {"天马骑士", "圣天马骑士", "龙骑士", "龙骑统帅"} or any(
            x in lpath for x in ("pegasus", "falcon", "wyvern", "adaella")
        ):
            traits.add("flier")
        elif mount != 0 or job_name in {"轻骑士", "圣骑士", "自由骑士", "重骑士", "公爵骑士", "游牧民", "游牧骑兵", "魔法骑士", "女武神", "神官骑士"}:
            traits.add("cavalry")
        if job_name in {"龙骑士", "龙骑统帅", "龙人", "魔龙"} or "wyvern" in lpath:
            traits.add("dragon")
        if job_name == "魔物" or "story_beast" in lpath:
            traits.add("monster")
        if job_name in {"剑士", "剑圣", "佣兵", "勇者", "盗贼", "刺客", "侠盗"}:
            traits.add("swordsman")
        growths = {
            "hp": int(props.get("growths_hp", 80)),
            "str": int(props.get("growths_str", 40)),
            "mag": int(props.get("growths_mag", 40)),
            "skl": int(props.get("growths_skl", 40)),
            "spd": int(props.get("growths_spd", 20)),
            "def": int(props.get("growths_def_h", 40)),
            "res": int(props.get("growths_res", 40)),
            "luk": int(props.get("growths_luk", 40)),
        }
        classes["res://data/class_data/" + p.name] = ClassSpec(
            path="res://data/class_data/" + p.name,
            job_name=job_name,
            is_promoted=(props.get("is_promoted", "false") == "true"),
            mount_type=mount,
            class_power=int(props.get("class_power", 3)),
            traits=traits,
            growths=growths,
        )
    return classes


def load_player_templates(items: dict[str, WeaponSpec], classes: dict[str, ClassSpec]) -> dict[str, tuple[UnitSpec, ClassSpec | None]]:
    players: dict[str, tuple[UnitSpec, ClassSpec | None]] = {}
    for p in sorted((ROOT / "scene/character/units/player_team").glob("*/*.tscn")):
        txt = p.read_text(encoding="utf-8")
        exts: dict[str, str] = {}
        for m in re.finditer(r'^\[ext_resource .*?path="([^"]+)" .*?id="([^"]+)"\]', txt, re.M):
            exts[m.group(2)] = m.group(1)
        node_block = txt.split("[node ", 1)[1].split("\n[node ", 1)[0]
        kv: dict[str, str] = {}
        for line in node_block.splitlines():
            if "=" in line:
                k, v = line.split("=", 1)
                kv[k.strip()] = v.strip()
        uid = unquote(kv.get("unit_id", p.stem)) or p.stem
        cls_ref = exts.get(re.search(r'ExtResource\("([^"]+)"\)', kv.get("class_data", "")).group(1), "") if "class_data" in kv else ""
        cls = classes.get(cls_ref)
        wpns: list[WeaponSpec] = []
        for eid in re.findall(r'ExtResource\("([^"]+)"\)', kv.get("inventory", "")):
            rpath = exts.get(eid, "")
            if rpath:
                spec = items.get(res_to_path(rpath).as_posix())
                if spec and spec.is_weapon and spec.weapon_type != 7:
                    wpns.append(spec)
        mt = dict(DEFAULT_MOVE_TABLE)
        gd_path = p.with_suffix(".gd")
        if gd_path.exists():
            gd_txt = gd_path.read_text(encoding="utf-8")
            for k, v in re.findall(r'"([^"]+)":\s*(-?\d+)', gd_txt):
                mt[k] = int(v)
        if cls and "flier" in cls.traits:
            mt.update({"河流": 1, "河": 1, "湖": 1, "高山": 1, "山地": 1, "森林": 1})
        unit = UnitSpec(
            unit_id=uid,
            name=unquote(kv.get("unit_name", uid)),
            team=0,
            cell=(0, 0),
            lv=int(kv.get("lv", 1)),
            hp=int(kv.get("max_hp", 20)),
            str_stat=int(kv.get("str", 5)),
            mag=int(kv.get("mag", 0)),
            skl=int(kv.get("skl", 5)),
            spd=int(kv.get("spd", 5)),
            def_h=int(kv.get("def_h", 5)),
            res=int(kv.get("res", 2)),
            luk=int(kv.get("luk", 0)),
            con=int(kv.get("con", 5)),
            move=int(kv.get("move", 5)),
            weapons=wpns,
            traits=set(cls.traits) if cls else set(),
            is_promoted=cls.is_promoted if cls else False,
            class_power=cls.class_power if cls else 3,
            move_table=mt,
        )
        players[uid] = (unit, cls)
    return players


def parse_gd_literal_dict(txt: str, anchor: str) -> str:
    idx = txt.index(anchor)
    brace = txt.index("{", idx)
    depth = 0
    for i in range(brace, len(txt)):
        if txt[i] == "{":
            depth += 1
        elif txt[i] == "}":
            depth -= 1
            if depth == 0:
                return txt[brace : i + 1]
    raise ValueError(f"Unbalanced dict for {anchor}")


def gd_to_py(expr: str) -> object:
    cleaned = re.sub(r'Unit\.AIMode\.(\w+)', r'"\1"', expr)
    cleaned = re.sub(r'#.*', '', cleaned)
    cleaned = re.sub(r'\btrue\b', 'True', cleaned)
    cleaned = re.sub(r'\bfalse\b', 'False', cleaned)
    cleaned = re.sub(r'\bnull\b', 'None', cleaned)
    cleaned = re.sub(r'([{\[,]\s*)(\d+)\s*:', r'\1\2:', cleaned)
    return eval(cleaned, {"__builtins__": {}}, {})


def load_archetypes() -> dict[str, dict]:
    txt = (ROOT / "scene/level/enemy_archetypes.gd").read_text(encoding="utf-8")
    return gd_to_py(parse_gd_literal_dict(txt, "const ARCHETYPES"))  # type: ignore[return-value]


def load_chapters() -> dict[int, dict]:
    txt = (ROOT / "scene/level/chapter_layouts.gd").read_text(encoding="utf-8")
    raw = re.sub(r'^\s*\d+:\s*LATE\.CHAPTERS\[\d+\],?\s*$', '', parse_gd_literal_dict(txt, "const CHAPTERS"), flags=re.M)
    chapters: dict[int, dict] = gd_to_py(raw)  # type: ignore[assignment]
    late_path = ROOT / "scene/level/chapter_layouts_late.gd"
    if late_path.exists():
        late_txt = late_path.read_text(encoding="utf-8")
        chapters.update(gd_to_py(parse_gd_literal_dict(late_txt, "const CHAPTERS")))  # type: ignore[arg-type]
    return chapters


def read_scene_spawn_cells(chapter: int) -> dict[str, tuple[int, int]]:
    """Read the grid-aligned positions of the units placed in the editor."""
    path = ROOT / f"scene/level/level_{chapter}/level_{chapter}.tscn"
    text = path.read_text(encoding="utf-8")
    resource_paths = {rid: path for path, rid in re.findall(
        r'^\[ext_resource .*?path="([^"]+)" .*?id="([^"]+)"\]', text, re.M)}
    cells: dict[str, tuple[int, int]] = {}
    for block in re.split(r"(?m)(?=^\[node )", text)[1:]:
        header, _, body = block.partition("\n")
        if not re.search(r'\bparent="Units(?:/Enemy)?"', header) or 'name="Enemy"' in header:
            continue
        unit_id = re.search(r'^unit_id\s*=\s*&?"([^"]+)"', body, re.M)
        if unit_id is None:
            instance = re.search(r'\binstance=ExtResource\("([^"]+)"\)', header)
            if instance is not None:
                template = res_to_path(resource_paths[instance.group(1)]).read_text(encoding="utf-8")
                unit_id = re.search(r'^unit_id\s*=\s*&?"([^"]+)"', template, re.M)
        if unit_id is None:
            raise ValueError(f"Ch{chapter}: scene unit needs a unit_id: {header}")
        uid = unit_id.group(1)
        position = re.search(r'^position\s*=\s*Vector2\(([-\d.]+),\s*([-\d.]+)\)', body, re.M)
        x, y = map(float, position.groups()) if position else (0.0, 0.0)
        if uid in cells or x % 16 or y % 16:
            raise ValueError(f"Ch{chapter}: duplicate ID or off-grid position for {uid}: ({x}, {y})")
        cells[uid] = (int(x / 16), int(y / 16))
    return cells


def parse_map_terrain(ch: int) -> dict[tuple[int, int], str]:
    tscn = ROOT / f"scene/level/level_{ch}/level_{ch}.tscn"
    txt = tscn.read_text(encoding="utf-8")
    exts: dict[str, str] = {}
    for m in re.finditer(r'^\[ext_resource .*?path="([^"]+)" .*?id="([^"]+)"\]', txt, re.M):
        exts[m.group(2)] = m.group(1)

    tm_block = txt.split('[node name="TileMapLayer"', 1)[1].split("\n[node ", 1)[0]
    m_data = re.search(r'tile_map_data = PackedByteArray\("([^"]+)"\)', tm_block)
    m_ts = re.search(r'tile_set = (ExtResource|SubResource)\("([^"]+)"\)', tm_block)
    ts_txt = txt
    if m_ts and m_ts.group(1) == "ExtResource":
        ts_txt = res_to_path(exts[m_ts.group(2)]).read_text(encoding="utf-8")

    atlas_names: dict[tuple[int, int, int], str] = {}
    for line in ts_txt.splitlines():
        m = re.match(r'^(\d+:\d+)/(\d+)/custom_data_0\s*=\s*"([^"]*)"', line)
        if m:
            ax, ay = map(int, m.group(1).split(":"))
            atlas_names[(ax, ay, int(m.group(2)))] = m.group(3)

    raw = base64.b64decode(m_data.group(1))
    cells: dict[tuple[int, int], str] = {}
    for off in range(2, len(raw) - 11, 12):
        x, y, _src, ax, ay, alt = struct.unpack_from("<hhHHHH", raw, off)
        cells[(x, y)] = atlas_names.get((ax, ay, alt), "?")
    return cells


def terrain_cost(terrain: str | None, move_table: dict[str, int]) -> int:
    if not terrain:
        return -1
    if terrain in move_table:
        return move_table[terrain]
    mapping = {
        "桥梁": move_table.get("桥", 1),
        "山地": move_table.get("山", -1),
        "高山": move_table.get("峰", -1),
        "峰": move_table.get("高山", -1),
        "河流": move_table.get("河", -1),
        "村庄": move_table.get("民居", 1),
        "地板": 1, "逃脱口": 1, "楼梯": 1, "宝座": 1,
        "柱子": 2, "遗迹": 2,
    }
    return mapping.get(terrain, -1)


def compute_enemy_stats(archetypes: dict[str, dict], type_key: str, lv: int, hard: bool) -> dict[str, int]:
    spec = archetypes.get(type_key, archetypes["brigand"])
    base, growth = spec["base"], spec["growth"]
    steps = max(0, lv - 1)
    stats = {k: int(base[k]) + math.floor(steps * float(growth[k])) for k in ("hp", "str", "mag", "skl", "spd", "def", "res", "luk")}
    stats["move"] = int(base["move"])
    stats["con"] = int(base["con"])
    if not hard:
        stats["hp"] = max(14, stats["hp"] - 2)
        if stats["str"] > 0:
            stats["str"] = max(3, stats["str"] - 1)
        if stats["mag"] > 0:
            stats["mag"] = max(3, stats["mag"] - 1)
        stats["spd"] = max(2, stats["spd"] - 1)
        stats["def"] = max(1, stats["def"] - 1)
    return stats


def project_player(base: UnitSpec, cls: ClassSpec | None, target_lv: int) -> UnitSpec:
    if base.is_promoted or cls is None or target_lv <= base.lv:
        return UnitSpec(**{**base.__dict__, "weapons": list(base.weapons), "traits": set(base.traits), "move_table": dict(base.move_table)})
    delta = target_lv - base.lv
    g = cls.growths
    return UnitSpec(
        unit_id=base.unit_id,
        name=base.name,
        team=0,
        cell=base.cell,
        lv=target_lv,
        hp=base.hp + round(delta * g["hp"] / 100.0),
        str_stat=base.str_stat + round(delta * g["str"] / 100.0),
        mag=base.mag + round(delta * g["mag"] / 100.0),
        skl=base.skl + round(delta * g["skl"] / 100.0),
        spd=base.spd + round(delta * g["spd"] / 100.0),
        def_h=base.def_h + round(delta * g["def"] / 100.0),
        res=base.res + round(delta * g["res"] / 100.0),
        luk=base.luk + round(delta * g["luk"] / 100.0),
        con=base.con,
        move=base.move,
        weapons=list(base.weapons),
        traits=set(base.traits),
        is_promoted=base.is_promoted,
        class_power=base.class_power,
        move_table=dict(base.move_table),
    )


def get_layout(chapters: dict[int, dict], ch: int, hard: bool) -> list[list]:
    spec = chapters[ch]
    base = spec.get("base", [])
    entries = list(base)
    if hard:
        entries.extend(spec.get("hard_extra", []))
    overrides = spec.get("hard_override", {}) if hard else {}
    scene_cells = read_scene_spawn_cells(ch) if any(len(entry) < 4 for entry in entries) else {}
    result = []
    for index, entry in enumerate(entries):
        uid = entry[0]
        if len(entry) < 4:
            if uid not in scene_cells:
                raise ValueError(f"Ch{ch}: place {uid} in the scene and set its unit_id")
            x, y = scene_cells[uid]
            team, *options = entry[1:]
        else:
            x, y, team, *options = entry[1:]
        opts = dict(options[0]) if options else {}
        if index < len(base):
            opts.update(overrides.get(uid, {}))
        result.append([uid, x, y, team, opts])
    return result
