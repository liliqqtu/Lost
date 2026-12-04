"""Derive initial editor units from the chapter roster and unit resources."""

from __future__ import annotations

import math
import re

if __package__ and "." in __package__:
    from .. import level_audit as la
else:
    import level_audit as la

ROOT = la.ROOT

TILE_SIZE = 16
PLAYER_SCENE_FMT = "res://scene/character/units/player_team/{uid}/{uid}.tscn"
UNIT_FALLBACK = "res://scene/character/unit.tscn"
ITEM_SCRIPT = "res://scripts/item.gd"
RANK_FIELDS = [
    "rank_sword", "rank_lance", "rank_axe", "rank_bow",
    "rank_anima", "rank_dark", "rank_light", "rank_staff",
]
WEXP_THRESHOLDS = [1, 31, 71, 121, 181, 251]
AI_MODES = {"ADVANCE": 0, "HOLD": 1, "ALERT": 2}


def gd_node_name(uid: str, opts: dict) -> str:
    if "node_name" in opts:
        return str(opts["node_name"])
    words = [w for w in re.split(r"[_\s]+", uid) if w]
    return "".join(w[:1].upper() + w[1:].lower() for w in words)


def load_boss_class_map() -> dict[int, str]:
    txt = (ROOT / "scene/level/chapter_roster.gd").read_text(encoding="utf-8")
    raw = la.parse_gd_literal_dict(txt, "const BOSS_CLASS_DATA")
    return {int(k): str(v) for k, v in la.gd_to_py(raw).items()}  # type: ignore[union-attr]


def load_item_details() -> dict[str, dict]:
    details: dict[str, dict] = {}
    for folder in [ROOT / "data/items", ROOT / "data/items/fe8"]:
        for p in sorted(folder.glob("*.tres")):
            _, props = la.parse_tres_kv(p)
            iid = la.unquote(props.get("item_id", p.stem)) or p.stem
            res_path = "res://" + p.relative_to(ROOT).as_posix()
            info = {
                "path": res_path,
                "is_weapon": "weapon_type" in props,
                "weapon_type": int(props.get("weapon_type", 0)),
                "required_rank": int(props.get("required_rank", 0)),
            }
            if folder.name == "fe8" or iid not in details:
                details[iid] = info
            details.setdefault(p.stem, info)
    return details


def parse_tscn_defaults(res_path: str) -> dict[str, str]:
    p = la.res_to_path(res_path)
    if not p.exists():
        return {}
    txt = p.read_text(encoding="utf-8")
    m = re.search(r'^\[node [^\]]+\]\r?\n(.*?)(?=\r?\n\[node |\Z)', txt, re.M | re.S)
    defaults: dict[str, str] = {}
    if not m:
        return defaults
    for line in m.group(1).splitlines():
        if "=" in line and not line.strip().startswith("["):
            k, v = line.split("=", 1)
            defaults[k.strip()] = v.strip()
    return defaults


def compute_hard_enemy_stats(spec: dict, lv: int) -> dict[str, int]:
    base = spec["base"]
    growth = spec["growth"]
    steps = max(0, lv - 1)
    stats = {
        k: int(base[k]) + math.floor(steps * float(growth[k]))
        for k in ("hp", "str", "mag", "skl", "spd", "def", "res", "luk")
    }
    stats["move"] = int(base["move"])
    stats["con"] = int(base["con"])
    return stats


def resolve_scene_path(uid: str, team: int, opts: dict, archetypes: dict) -> tuple[str, bool]:
    player_path = PLAYER_SCENE_FMT.format(uid=uid)
    if (ROOT / player_path.removeprefix("res://")).exists():
        return (player_path, True)
    scene_path = str(opts.get("scene_path", ""))
    if scene_path and la.res_to_path(scene_path).exists():
        return (scene_path, False)
    if team == 1:
        tkey = str(opts.get("type", "")) or "brigand"
        scene_name = str(archetypes.get(tkey, archetypes["brigand"]).get("scene", "brigand"))
        cand = f"res://scene/character/units/enemy/{scene_name}.tscn"
        if la.res_to_path(cand).exists():
            return (cand, False)
    return (UNIT_FALLBACK, False)


def _append_inventory_props(
    raw_items: list, item_details: dict[str, dict], props: list[tuple[str, str]], extra_res: list[str]
) -> None:
    inv_paths: list[str] = []
    primary_weapon: str | None = None
    rank_map: dict[int, int] = {}
    for iid in raw_items:
        idet = item_details.get(str(iid))
        if not idet:
            continue
        inv_paths.append(idet["path"])
        extra_res.append(idet["path"])
        if idet["is_weapon"]:
            wt = idet["weapon_type"]
            rk = max(0, idet["required_rank"])
            rank_map[wt] = max(rank_map.get(wt, -1), rk)
            if primary_weapon is None and wt != 7:
                primary_weapon = idet["path"]
    if inv_paths:
        extra_res.append(ITEM_SCRIPT)
        inv_expr = ", ".join(f"@RES:{p}" for p in inv_paths)
        props.append(("inventory", f"Array[@RES:{ITEM_SCRIPT}]([{inv_expr}])"))
    if primary_weapon is not None:
        props.append(("current_weapon", f"@RES:{primary_weapon}"))
    for wt, rk in sorted(rank_map.items()):
        props.append((RANK_FIELDS[wt], str(rk)))
    if rank_map:
        wxp_entries = ", ".join(f"{wt}: {WEXP_THRESHOLDS[rk]}" for wt, rk in sorted(rank_map.items()))
        props.append(("weapon_xp", "{\n" + wxp_entries + "\n}"))


def build_unit_specs(
    chapter: int,
    chapters: dict,
    archetypes: dict,
    boss_classes: dict[int, str],
    item_details: dict[str, dict],
) -> tuple[list[dict], list[dict], tuple[int, int] | None]:
    """返回 (玩家/友军节点规格, 敌军节点规格, 忒初始格子)。"""
    allies: list[dict] = []
    enemies: list[dict] = []
    te_cell: tuple[int, int] | None = None

    for entry in la.get_layout(chapters, chapter, hard=True):
        uid = str(entry[0])
        x, y, team = int(entry[1]), int(entry[2]), int(entry[3])
        opts = dict(entry[4]) if len(entry) > 4 else {}
        wave = int(opts.get("wave", 0))

        if team == 1:
            if wave > 0:
                continue
        else:
            if opts.get("optional", False):
                continue
            if wave > 0 and not (chapter == 0 and uid == "isar"):
                continue

        if uid == "te" and te_cell is None:
            te_cell = (x, y)

        node_name = gd_node_name(uid, opts)
        scene_path, is_player = resolve_scene_path(uid, team, opts, archetypes)
        defaults = parse_tscn_defaults(scene_path)
        props: list[tuple[str, str]] = [("position", f"Vector2({x * TILE_SIZE}, {y * TILE_SIZE})")]
        extra_res: list[str] = []

        if chapter == 0 and uid == "isar":
            props.append(("visible", "false"))

        if is_player:
            default_team = int(defaults.get("team", "0"))
            if team != default_team:
                props.append(("team", str(team)))
            if opts.get("wounded", False):
                mhp = int(defaults.get("max_hp", "20"))
                props.append(("hp", str(max(1, mhp // 2))))
            if "move" in opts:
                props.append(("move", str(int(opts["move"]))))
            spec = {
                "node_name": node_name,
                "parent": "Units",
                "scene_path": scene_path,
                "props": props,
                "extra_res": extra_res,
                "cell": (x, y),
                "team": team,
            }
            allies.append(spec)
            continue

        if team == 1:
            tkey = str(opts.get("type", "")) or "brigand"
            arch = archetypes.get(tkey, archetypes["brigand"])
            lv = int(opts.get("lv", 1))
            stats = compute_hard_enemy_stats(arch, lv)
            unit_name = str(opts.get("name", arch["name"]))
            props.append(("unit_name", f'"{unit_name}"'))
            props.append(("unit_id", f'&"{uid}"'))
            if "info" in opts:
                props.append(("info", f'"{opts["info"]}"'))
            if int(defaults.get("team", "0")) != 1:
                props.append(("team", "1"))
            is_boss = bool(opts.get("boss", False))
            if is_boss:
                props.append(("is_boss", "true"))
                boss_cd = boss_classes.get(chapter, "")
                if boss_cd:
                    props.append(("class_data", f"@RES:{boss_cd}"))
                    extra_res.append(boss_cd)
            props.append(("lv", str(lv)))
            hp_val = int(opts.get("hp", stats["hp"]))
            props.append(("max_hp", str(hp_val)))
            props.append(("hp", str(hp_val)))
            for opt_k, prop_k in (
                ("str", "str"), ("mag", "mag"), ("skl", "skl"), ("spd", "spd"),
                ("def", "def_h"), ("res", "res"), ("luk", "luk"),
            ):
                val = int(opts.get(opt_k, stats[opt_k]))
                props.append((prop_k, str(val)))
            move_val = int(opts.get("move", stats["move"]))
            con_val = int(opts.get("con", stats["con"]))
            props.append(("move", str(move_val)))
            props.append(("con", str(con_val)))

            raw_items = opts.get("items", [opts.get("weapon", arch["weapon"])])
            _append_inventory_props(raw_items, item_details, props, extra_res)

            if opts.get("drop", False):
                props.append(("drop_last_item", "true"))
            ai_raw = opts.get("ai_mode", "ADVANCE")
            ai_val = AI_MODES.get(str(ai_raw), int(ai_raw) if str(ai_raw).isdigit() else 0)
            if ai_val != 0:
                props.append(("ai_mode", str(ai_val)))
            if "ai_alert_range" in opts:
                props.append(("ai_alert_range", str(int(opts["ai_alert_range"]))))

            enemies.append({
                "node_name": node_name,
                "parent": "Units/Enemy",
                "scene_path": scene_path,
                "props": props,
                "extra_res": extra_res,
                "cell": (x, y),
                "team": 1,
                "unit_name": unit_name,
                "is_boss": is_boss,
                "hp": hp_val,
                "lv": lv,
            })
        else:
            # Generic green allies: convoys / wounded / masons
            unit_name = str(opts.get("name", "伤员"))
            props.append(("unit_name", f'"{unit_name}"'))
            props.append(("unit_id", f'&"{uid}"'))
            if "info" in opts:
                props.append(("info", f'"{opts["info"]}"'))
            props.append(("team", str(team)))
            lv = int(opts.get("lv", 4))
            mhp = int(opts.get("hp", 15))
            hp_val = max(1, mhp // 2) if opts.get("wounded", False) else mhp
            props.append(("lv", str(lv)))
            props.append(("max_hp", str(mhp)))
            props.append(("hp", str(hp_val)))
            if "str" in opts:
                props.append(("str", str(int(opts["str"]))))
            if "skl" in opts:
                props.append(("skl", str(int(opts["skl"]))))
            if "spd" in opts:
                props.append(("spd", str(int(opts["spd"]))))
            props.append(("def_h", str(int(opts.get("def", 3)))))
            if "res" in opts:
                props.append(("res", str(int(opts["res"]))))
            if "luk" in opts:
                props.append(("luk", str(int(opts["luk"]))))
            if "con" in opts:
                props.append(("con", str(int(opts["con"]))))
            if "move" in opts:
                props.append(("move", str(int(opts["move"]))))
            if "class_data" in opts:
                cd_path = str(opts["class_data"])
                props.append(("class_data", f"@RES:{cd_path}"))
                extra_res.append(cd_path)
            if "items" in opts:
                _append_inventory_props(list(opts["items"]), item_details, props, extra_res)
            ai_raw = opts.get("ai_mode", "ADVANCE")
            ai_val = AI_MODES.get(str(ai_raw), int(ai_raw) if str(ai_raw).isdigit() else 0)
            if ai_val != 0:
                props.append(("ai_mode", str(ai_val)))
            allies.append({
                "node_name": node_name,
                "parent": "Units",
                "scene_path": scene_path,
                "props": props,
                "extra_res": extra_res,
                "cell": (x, y),
                "team": team,
            })

    return allies, enemies, te_cell
