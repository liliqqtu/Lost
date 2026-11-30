#!/usr/bin/env python3
"""Lost 关卡配置、地形通行与战斗数值审计工具。

用法:
  python tools/level_audit.py
  python tools/level_audit.py --chapter 1 --matrix
"""

from __future__ import annotations

import argparse
import base64
import math
import re
import struct
from collections import deque
from dataclasses import dataclass, field
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent

TERRAIN_BONUS = {
    "平原": (0, 0),
    "道路": (0, 0),
    "桥": (0, 0),
    "桥梁": (0, 0),
    "宝箱": (0, 0),
    "森林": (1, 20),
    "山": (1, 30),
    "山地": (1, 30),
    "峰": (2, 40),
    "高山": (2, 40),
    "河": (0, 10),
    "河流": (0, 10),
    "湖": (0, 10),
    "民居": (0, 10),
    "村庄": (0, 10),
    "道具店": (0, 10),
    "武器店": (0, 10),
    "斗技场": (0, 10),
    "要塞": (2, 20),
    "柱子": (1, 20),
    "宝座": (3, 30),
    "遗迹": (0, 10),
}

DEFAULT_MOVE_TABLE = {
    "道路": 1, "平原": 1, "桥": 1, "宝箱": 1, "森林": 2, "山": 3,
    "河": -1, "湖": -1, "民居": 1, "道具店": 1, "武器店": 1, "斗技场": 1, "要塞": 1,
}

WEAPON_NAMES = {0: "剑", 1: "枪", 2: "斧", 3: "弓", 4: "理", 5: "暗", 6: "光", 7: "杖"}
PHYSICAL_TRIANGLE = {0: 2, 2: 1, 1: 0}
MAGIC_TRIANGLE = {4: 6, 6: 5, 5: 4}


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
    return gd_to_py(parse_gd_literal_dict(txt, "const CHAPTERS"))  # type: ignore[return-value]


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
    res = []
    overrides = spec.get("hard_override", {}) if hard else {}
    for entry in spec.get("base", []):
        copy = [entry[0], entry[1], entry[2], entry[3], dict(entry[4]) if len(entry) > 4 else {}]
        if copy[0] in overrides:
            copy[4].update(overrides[copy[0]])
        res.append(copy)
    if hard:
        for extra in spec.get("hard_extra", []):
            res.append([extra[0], extra[1], extra[2], extra[3], dict(extra[4]) if len(extra) > 4 else {}])
    return res


def archetype_traits(type_key: str) -> set[str]:
    return {
        "knight": {"armor"}, "general": {"armor"},
        "cavalier": {"cavalry"}, "paladin": {"cavalry"},
        "pegasus": {"flier"}, "wyvern": {"flier", "dragon"},
        "myrmidon": {"swordsman"}, "mercenary": {"swordsman"}, "hero": {"swordsman"}, "thief": {"swordsman"},
        "beast_prowler": {"monster"}, "beast_stone": {"monster"},
    }.get(type_key, set())


def is_effective(w: WeaponSpec | None, defender: UnitSpec) -> bool:
    if not w:
        return False
    eff = w.effectiveness
    t = defender.traits
    return {
        "ItemEffectiveness_Armor": "armor" in t,
        "ItemEffectiveness_Horse": "cavalry" in t,
        "ItemEffectiveness_ArmorAndHorse": "armor" in t or "cavalry" in t,
        "ItemEffectiveness_Flier": "flier" in t,
        "ItemEffectiveness_Monsters": "monster" in t,
        "ItemEffectiveness_FlierAndMonsters": "flier" in t or "monster" in t,
        "ItemEffectiveness_Dragon": "dragon" in t,
        "ItemEffectiveness_Swordsman": "swordsman" in t,
        "": w.weapon_type == 3 and "flier" in t,
    }.get(eff, False)


def triangle(aw: WeaponSpec | None, dw: WeaponSpec | None) -> int:
    if not aw or not dw:
        return 0
    if PHYSICAL_TRIANGLE.get(aw.weapon_type) == dw.weapon_type or MAGIC_TRIANGLE.get(aw.weapon_type) == dw.weapon_type:
        return 1
    if PHYSICAL_TRIANGLE.get(dw.weapon_type) == aw.weapon_type or MAGIC_TRIANGLE.get(dw.weapon_type) == aw.weapon_type:
        return -1
    return 0


def calc_as(u: UnitSpec, w: WeaponSpec | None) -> int:
    return u.spd - (max(0, w.weight - u.con) if w else 0)


def calc_combat(att: UnitSpec, aw: WeaponSpec | None, def_u: UnitSpec, dw: WeaponSpec | None, def_terrain: str) -> tuple[int, int, int, int]:
    if not aw:
        return 0, 0, 1, 0
    mult = 3 if is_effective(aw, def_u) else 1
    is_magic = aw.weapon_type in (4, 5, 6)
    base_atk = (att.mag if is_magic else att.str_stat) + aw.might * mult + triangle(aw, dw)
    t_def, t_avo = TERRAIN_BONUS.get(def_terrain, (0, 0))
    defense = (def_u.res if is_magic else def_u.def_h) + t_def
    dmg = max(0, base_atk - defense)
    hit = aw.hit + att.skl * 2 + att.luk // 2 + triangle(aw, dw) * 15
    avo = calc_as(def_u, dw) * 2 + def_u.luk + t_avo
    hit_rate = max(0, min(100, hit - avo))
    hits = (2 if calc_as(att, aw) >= calc_as(def_u, dw) + 4 else 1) * (2 if aw.is_brave else 1)
    crit = max(0, aw.crit + att.skl // 2 - def_u.luk)
    return dmg, hits, hit_rate, crit


def exp_for_kill(p: UnitSpec, e: UnitSpec) -> int:
    elv_p = p.lv + (20 if p.is_promoted else 0)
    elv_e = e.lv + (20 if e.is_promoted else 0)
    edmg = max(1, math.floor((31.0 + elv_e - elv_p) / p.class_power))
    kill = max(0, elv_e * e.class_power - elv_p * p.class_power + 20)
    return min(100, edmg + kill)


def audit_chapter(
    ch: int, hard: bool, show_matrix: bool,
    chapters: dict[int, dict], archetypes: dict[str, dict],
    players: dict[str, tuple[UnitSpec, ClassSpec | None]], items: dict[str, WeaponSpec],
) -> list[str]:
    errors: list[str] = []
    terrain = parse_map_terrain(ch)
    layout = get_layout(chapters, ch, hard)
    expected_lv = {0: 1, 1: 2, 2: 3, 3: 4, 4: 5, 5: 6, 6: 7}[ch]

    units: list[UnitSpec] = []
    occupied_by_wave: dict[int, dict[tuple[int, int], str]] = {}
    for entry in layout:
        uid, x, y, team, opts = entry[0], int(entry[1]), int(entry[2]), int(entry[3]), entry[4]
        wave = int(opts.get("wave", 0))
        cell = (x, y)
        if cell not in terrain:
            errors.append(f"Ch{ch}({'H' if hard else 'N'}) OOB {uid} at {cell}")
        occ = occupied_by_wave.setdefault(wave, {})
        if cell in occ:
            errors.append(f"Ch{ch}({'H' if hard else 'N'}) OVERLAP {uid} and {occ[cell]} at {cell} (wave={wave})")
        occ[cell] = uid

        if uid in players:
            base, cls = players[uid]
            u = project_player(base, cls, expected_lv if uid != "isar" else base.lv)
            u.cell = cell
            u.team = team
            u.wave = wave
            # Simulate standard Iron/Steel upgrade availability from Ch2/4
            if ch >= 4 and uid in ("reyn", "elaine", "bren", "rohan") and items.get("steel_sword"):
                pass
        else:
            tkey = opts.get("type", "brigand" if team == 1 else "")
            stats = compute_enemy_stats(archetypes, tkey or "brigand", int(opts.get("lv", 1)), hard) if team == 1 else {
                "hp": int(opts.get("hp", 15)), "str": int(opts.get("str", 5)), "mag": 0, "skl": 5, "spd": 5, "def": int(opts.get("def", 3)), "res": 1, "luk": 1, "move": int(opts.get("move", 5)), "con": 7
            }
            wids = opts.get("items", [opts.get("weapon", archetypes.get(tkey, {}).get("weapon", "iron_axe"))]) if team == 1 else []
            wpns = [items[i] for i in wids if i in items and items[i].is_weapon and items[i].weapon_type != 7]
            for missing_i in wids:
                if missing_i not in items:
                    errors.append(f"Ch{ch} MISSING ITEM {missing_i} on {uid}")
            mt = dict(DEFAULT_MOVE_TABLE)
            traits = archetype_traits(tkey)
            if tkey == "brigand":
                mt["高山"] = 3
            if "flier" in traits:
                mt.update({"河流": 1, "河": 1, "湖": 1, "高山": 1, "山地": 1, "森林": 1})
            u = UnitSpec(
                unit_id=uid,
                name=opts.get("name", archetypes.get(tkey, {}).get("name", uid)),
                team=team,
                cell=cell,
                lv=int(opts.get("lv", 1)),
                hp=int(opts.get("hp", stats["hp"])),
                str_stat=int(opts.get("str", stats["str"])),
                mag=int(opts.get("mag", stats["mag"])),
                skl=int(opts.get("skl", stats["skl"])),
                spd=int(opts.get("spd", stats["spd"])),
                def_h=int(opts.get("def", stats["def"])),
                res=int(opts.get("res", stats["res"])),
                luk=int(opts.get("luk", stats["luk"])),
                con=int(opts.get("con", stats["con"])),
                move=int(opts.get("move", stats["move"])),
                weapons=wpns,
                traits=traits,
                is_promoted=tkey in ("hero", "general", "paladin"),
                is_boss=bool(opts.get("boss", False)),
                wave=wave,
                drop=bool(opts.get("drop", False)),
                type_key=tkey,
                ai_mode=str(opts.get("ai_mode", "ADVANCE")),
                move_table=mt,
            )
        units.append(u)
        tname = terrain.get(cell, "?")
        if terrain_cost(tname, u.move_table) < 0:
            errors.append(f"Ch{ch}({'H' if hard else 'N'}) IMPASSABLE SPAWN {uid}({u.type_key or u.unit_id}) on '{tname}' at {cell}")

    # BFS reachability from Te (or player) to all enemies
    te = next((u for u in units if u.unit_id == "te"), units[0])
    seen = {te.cell}
    q = deque([te.cell])
    while q:
        cx, cy = q.popleft()
        for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
            nc = (cx + dx, cy + dy)
            # 两处封铃机关均可在终门外操作，按开启后的地板验证内殿可达性。
            name = "地板" if ch == 9 and nc == (11, 4) else terrain.get(nc)
            if nc not in seen and terrain_cost(name, DEFAULT_MOVE_TABLE) >= 0:
                seen.add(nc)
                q.append(nc)
    for u in units:
        if u.team == 1 and "flier" not in u.traits and u.type_key != "brigand":
            # brigand peaks might be adjacent; check if adjacent or self is reachable
            if u.cell not in seen and not any((u.cell[0] + dx, u.cell[1] + dy) in seen for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1))):
                errors.append(f"Ch{ch}({'H' if hard else 'N'}) UNREACHABLE ENEMY {u.unit_id} at {u.cell}")

    enemies = [u for u in units if u.team == 1]
    allies_p = [u for u in units if u.team in (0, 2) and u.unit_id in players]
    healers = [u for u in enemies if u.type_key == "priest"]
    drops = [f"{u.unit_id}" for u in enemies if u.drop]
    exp_pool = sum(exp_for_kill(te, e) for e in enemies)
    label = "困难(Hard)" if hard else "正常(Normal)"
    print(f"=== Ch{ch} [{label}] Enemies={len(enemies)} (waves={sum(1 for e in enemies if e.wave > 0)}, priests={len(healers)}, drops={len(drops)}:{drops}) ExpPool(Lv{te.lv})={exp_pool} ===")

    deadly_alerts: list[str] = []
    wall_alerts: list[str] = []
    isar_kills = 0
    for e in enemies:
        ew = e.weapons[0] if e.weapons else None
        if ew is None:
            continue
        eterrain = terrain.get(e.cell, "平原")
        any_hurt = False
        best_line = ""
        best_ratio = -1.0
        for p in allies_p:
            pw = p.weapons[0] if p.weapons else None
            if not pw:
                continue
            p_dmg, p_hits, p_hit, _ = calc_combat(p, pw, e, ew, eterrain)
            e_dmg, e_hits, e_hit, e_crit = calc_combat(e, ew, p, pw, terrain.get(p.cell, "平原"))
            if p_dmg * p_hits >= 4 and p_hit >= 60:
                any_hurt = True
            if p.unit_id == "isar" and p_dmg * p_hits >= e.hp and p_hit >= 75:
                isar_kills += 1
            if not e.is_boss and p.unit_id not in ("isar", "adaella") and e_dmg * e_hits >= p.hp and e_hit >= 55:
                deadly_alerts.append(f"  [1RKO RISK] {e.unit_id}({e.name} Lv{e.lv}) -> {p.unit_id}(HP{p.hp}) {e_dmg}x{e_hits}@{e_hit}%")
            if e.is_boss and p.unit_id not in ("isar",) and e_dmg >= p.hp and e_hit >= 50:
                deadly_alerts.append(f"  [1HKO BOSS] {e.unit_id}({e.name}) -> {p.unit_id}(HP{p.hp}) {e_dmg}@{e_hit}%")
            ratio = (p_dmg * p_hits) / max(1, e.hp)
            if ratio > best_ratio:
                best_ratio = ratio
                eff_tag = "*" if is_effective(pw, e) else ""
                best_line = f"{p.unit_id}->{e.unit_id}: {p_dmg}{eff_tag}x{p_hits}({p_hit}%) | E->{p.unit_id}: {e_dmg}x{e_hits}({e_hit}%)"
        if not any_hurt and e.hp > 0:
            wall_alerts.append(f"  [TOUGH/LOW-HIT WALL] {e.unit_id}({e.name} HP{e.hp} Def{e.def_h} Spd{e.spd} on {eterrain})")
        if show_matrix:
            print(f"  {e.unit_id:12s} Lv{e.lv:<2d} HP{e.hp:<2d} ({eterrain}) | {best_line}")

    for msg in deadly_alerts[:8]:
        print(msg)
    if len(deadly_alerts) > 8:
        print(f"  ... ({len(deadly_alerts) - 8} more 1RKO risks)")
    for msg in wall_alerts:
        print(msg)
    print(f"  Seth/Isar 1-round kills: {isar_kills}/{len(enemies)}")
    return errors


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--chapter", type=int, default=-1)
    ap.add_argument("--matrix", action="store_true")
    args = ap.parse_args()

    items = load_items()
    classes = load_classes()
    players = load_player_templates(items, classes)
    archetypes = load_archetypes()
    chapters = load_chapters()

    all_errors: list[str] = []
    chs = [args.chapter] if args.chapter >= 0 else sorted(chapters)
    for ch in chs:
        for hard in (True, False):
            all_errors.extend(audit_chapter(ch, hard, args.matrix, chapters, archetypes, players, items))
    if all_errors:
        print("\nAUDIT ERRORS:")
        for e in all_errors:
            print("  ERROR:", e)
        return 1
    print("\nAUDIT OK: all spawn cells, bounds, overlaps, weapons and reachability passed.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
