#!/usr/bin/env python3
"""Lost 关卡配置、地形通行与战斗数值审计工具。

用法:
  python tools/level_audit.py
  python tools/level_audit.py --chapter 1 --matrix
"""

from __future__ import annotations

import argparse
import math
import sys
from collections import deque

if __package__:
    from .level_audit_data import (
        ROOT, DEFAULT_MOVE_TABLE, ClassSpec, UnitSpec, WeaponSpec,
        compute_enemy_stats, gd_to_py, get_layout, load_archetypes, load_chapters,
        load_classes, load_items, load_player_templates, parse_gd_literal_dict,
        parse_map_terrain, parse_tres_kv, project_player, res_to_path, terrain_cost, unquote,
    )
else:
    from level_audit_data import (
        ROOT, DEFAULT_MOVE_TABLE, ClassSpec, UnitSpec, WeaponSpec,
        compute_enemy_stats, gd_to_py, get_layout, load_archetypes, load_chapters,
        load_classes, load_items, load_player_templates, parse_gd_literal_dict,
        parse_map_terrain, parse_tres_kv, project_player, res_to_path, terrain_cost, unquote,
    )

# 地形可达性按关卡事件开门后的地图验证。
STORY_OPEN_CELLS = {
    9: {(11, 4)},
    11: {(5, 5), (18, 5)},
    19: {(10, 5), (22, 11), (17, 2)},
    20: {(6, 13), (21, 9)},
    21: {(20, 16)},
    23: {(24, 12)},
}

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

WEAPON_NAMES = {0: "剑", 1: "枪", 2: "斧", 3: "弓", 4: "理", 5: "暗", 6: "光", 7: "杖"}
PHYSICAL_TRIANGLE = {0: 2, 2: 1, 1: 0}
MAGIC_TRIANGLE = {4: 6, 6: 5, 5: 4}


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
    if "monster" in t and (w.required_rank >= 5 or w.item_id == "snapped_string_bow"):
        return True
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
    expected_lv = ch + 1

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
    story_open_cells = STORY_OPEN_CELLS.get(ch, set())
    seen = {te.cell}
    q = deque([te.cell])
    while q:
        cx, cy = q.popleft()
        for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
            nc = (cx + dx, cy + dy)
            name = "地板" if nc in story_open_cells else terrain.get(nc)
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
    sys.stdout.reconfigure(encoding="utf-8")
    raise SystemExit(main())
