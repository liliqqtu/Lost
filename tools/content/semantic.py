"""Cross-record checks for content v1. No Godot resource loading or execution."""
from __future__ import annotations

import json
import re
from collections import defaultdict
from pathlib import Path

try:
    from .registry import Issue
except ImportError:
    from registry import Issue

# Native Skill IDs also carry hard-coded behavior in the engine.
RESERVED_SKILLS = {"brave", "dance", "play"}
RANK_CAP = dict(zip(("unusable", "E", "D", "C", "B", "A", "S"), (0, 1, 31, 71, 121, 181, 251)))
GROUND_PASSABLE = {"道路", "平原", "桥", "桥梁", "宝箱", "森林", "山", "山地", "民居", "村庄",
                   "道具店", "武器店", "斗技场", "要塞", "地板", "逃脱口", "楼梯", "宝座", "柱子", "遗迹"}
FLIER_EXTRA = {"河流", "河", "湖", "高山", "峰"}


def _properties(text: str) -> dict[str, str]:
    """Only literal properties in the top-level resource section."""
    if "\n[resource]\n" not in text:
        return {}
    return dict(re.findall(r"^([a-zA-Z_][a-zA-Z0-9_]*) = (.*)$",
                           text.split("\n[resource]\n", 1)[1], re.M))


def _tiles(text: str) -> dict[str, str]:
    """Read literal TileSet atlas metadata; fail closed on unsupported format."""
    if not text.startswith('[gd_resource type="TileSet"'):
        raise ValueError("expected a text TileSet resource")
    if text.count('[sub_resource type="TileSetAtlasSource"') != 1:
        raise ValueError("v1 expects exactly one atlas source")
    layer = dict((name, int(n)) for n, name in re.findall(
        r'^custom_data_layer_(\d+)/name = "([^"]+)"$', text, re.M))
    if not {"Name", "图块ID"} <= layer.keys():
        raise ValueError("missing Name or 图块ID custom data layer")
    cells: dict[str, dict[int, str]] = defaultdict(dict)
    for coord, n, value in re.findall(
            r'^(\d+:\d+/\d+)/custom_data_(\d+) = ("(?:[^"\\]|\\.)*")$', text, re.M):
        cells[coord][int(n)] = json.loads(value)
    result = {}
    for fields in cells.values():
        key = fields.get(layer["图块ID"])
        if not key:
            continue
        if key in result:
            raise ValueError(f"ambiguous tile ID {key!r}")
        if not fields.get(layer["Name"]):
            raise ValueError(f"tile {key!r} has no terrain Name")
        result[key] = fields[layer["Name"]]
    if not result:
        raise ValueError("no named tile IDs")
    return result


def validate_semantics(registry: dict[str, dict[str, dict]],
                       resources: dict[str, dict[str, str]], repo_root: Path, *, manifest: dict | None = None) -> list[Issue]:
    issues: list[Issue] = []

    def issue(kind, ident, path, code, message):
        file = registry.files[kind][ident]
        issues.append(Issue(file, path, code, message))

    def ref(kind, ident, path, target, value):
        if value not in registry[target]:
            issue(kind, ident, path, "E_REF", f"unknown {target} ID {value!r}")
            return False
        return True

    def alias(kind, ident, path, group, value):
        if value not in resources.get(group, {}):
            issue(kind, ident, path, "E_ALIAS", f"unknown {group} resource alias {value!r}")
            return False
        return True

    item_specs = {}
    for name, path in resources.get("items", {}).items():
        source = (repo_root / path).read_text(encoding="utf-8")
        header = source.splitlines()[0] if source else ""
        if not re.match(r'^\[gd_resource type="Resource" script_class="(?:Item|Weapon|Consumable|Key)"(?: |\])', header):
            issues.append(Issue("manifest.json", f"/resources/items/{name}", "E_RESOURCE_TYPE",
                                "expected an existing text Item/Weapon/Consumable/Key resource"))
            continue
        item_specs[name] = (header, _properties(source))

    reserved = set(RESERVED_SKILLS)
    for p in sorted((repo_root / "data/skills").glob("*.tres")):
        m = re.search(r'^skill_id = &?"([^"]+)"$', p.read_text(encoding="utf-8"), re.M)
        if m:
            reserved.add(m[1])
    for ident, rec in registry["skills"].items():
        if ident in reserved:
            issue("skills", ident, "/id", "E_RESERVED", "existing/hard-coded engine skill ID is reserved")
        if rec["name"] in {"公在", "共在"}:
            issue("skills", ident, "/name", "E_RESERVED", "engine compatibility display name is reserved")
        if "icon" in rec:
            alias("skills", ident, "/icon", "icons", rec["icon"])

    for ident, rec in registry["classes"].items():
        for i, skill in enumerate(rec["skills"]):
            ref("classes", ident, f"/skills/{i}", "skills", skill)

    for ident, rec in registry["characters"].items():
        cls_ok = ref("characters", ident, "/class", "classes", rec["class"])
        cls = registry["classes"].get(rec["class"], {})
        if cls_ok:
            for key, val in rec["stats"].items():
                cap_key = "hp" if key == "max_hp" else key
                if val > cls["caps"][cap_key]:
                    issue("characters", ident, f"/stats/{key}", "E_CAP",
                          f"initial value {val} exceeds class cap {cls['caps'][cap_key]}")
        for i, skill in enumerate(rec["skills"]):
            ref("characters", ident, f"/skills/{i}", "skills", skill)
        for key, xp in rec.get("weapon_xp", {}).items():
            cap = rec.get("weapon_ranks", {}).get(key, "unusable")
            if xp > RANK_CAP[cap]:
                # WEXP can be between the cap threshold and next rank when supplied
                # by legacy scenes, but new authored content follows engine's capped gain.
                issue("characters", ident, f"/weapon_xp/{key}", "E_WEXP",
                      f"starting weapon XP {xp} exceeds rank-cap threshold {RANK_CAP[cap]}")
        skill_ids = set(rec["skills"]) | set(cls.get("skills", []))
        skills = [registry["skills"][s] for s in sorted(skill_ids) if s in registry["skills"]]
        for i, item in enumerate(rec["inventory"]):
            if not alias("characters", ident, f"/inventory/{i}", "items", item):
                continue
            spec = item_specs.get(item)
            if not spec or 'script_class="Weapon"' not in spec[0]:
                continue
            props = spec[1]
            # Base weapon and authored skill range checks only; embedded legacy weapon
            # skills are not interpreted by the offline checker.
            try:
                lo, hi = int(props.get("min_range", 1)), int(props.get("max_range", 1))
            except ValueError:
                issue("characters", ident, f"/inventory/{i}", "E_RANGE", "nonliteral weapon range")
                continue
            for hp_pct in sorted({0, 100, *(s.get("hp_threshold_percent", 0) for s in skills),
                                  *(s.get("hp_threshold_percent", 0) + 1 for s in skills)}):
                if hp_pct > 100:
                    continue
                active = [s for s in skills if s.get("hp_threshold_percent", 0) == 0
                          or hp_pct <= s["hp_threshold_percent"]]
                a = max(1, lo + sum(s.get("min_range_delta", 0) for s in active))
                b = max(1, hi + sum(s.get("max_range_delta", 0) for s in active))
                if a > b or b > 32:
                    issue("characters", ident, f"/inventory/{i}", "E_RANGE",
                          f"base weapon plus authored active skills gives invalid range {a}..{b}")
                    break

    tile_catalogs = {}
    for name, path in resources.get("tilesets", {}).items():
        try:
            tile_catalogs[name] = _tiles((repo_root / path).read_text(encoding="utf-8"))
        except (OSError, ValueError) as exc:
            issues.append(Issue("manifest.json", f"/resources/tilesets/{name}", "E_TILESET", str(exc)))
    for ident, rec in registry["maps"].items():
        alias("maps", ident, "/tileset", "tilesets", rec["tileset"])
        tiles = tile_catalogs.get(rec["tileset"])
        width = len(rec["rows"][0])
        for y, row in enumerate(rec["rows"]):
            if len(row) != width:
                issue("maps", ident, f"/rows/{y}", "E_RECT", f"row length {len(row)} != {width}")
            if tiles is not None:
                for x, tile in enumerate(row):
                    if tile not in tiles:
                        issue("maps", ident, f"/rows/{y}/{x}", "E_TILE", f"unknown tile ID {tile!r}")

    campaign = (manifest or {}).get("campaign")
    owners = defaultdict(list)
    referenced_dialogues = set()

    def dialogue_ref(kind, identifier, path, dialogue_id, chapter_id, units):
        if ref(kind, identifier, path, "dialogues", dialogue_id):
            referenced_dialogues.add(dialogue_id)
            if units is not None:
                for j, line in enumerate(registry["dialogues"][dialogue_id]["lines"]):
                    if line["speaker"] != "narrator" and line["speaker"] not in units:
                        issue("dialogues", dialogue_id, f"/lines/{j}/speaker", "E_SPEAKER",
                              f"unknown speaker in chapter {chapter_id!r}")

    for ident, chapter in registry["chapters"].items():
        map_ok = ref("chapters", ident, "/map", "maps", chapter["map"])
        m = registry["maps"].get(chapter["map"], {})
        tiles = tile_catalogs.get(m.get("tileset"), {})
        unit_ids = {}
        used_cells = set()
        visible_teams = set()
        for i, unit in enumerate(chapter["units"]):
            path = f"/units/{i}"
            uid = unit["id"]
            if uid in unit_ids or uid == "narrator":
                issue("chapters", ident, path+"/id", "E_INSTANCE", f"duplicate or reserved unit ID {uid!r}")
            unit_ids[uid] = unit
            valid_character = ref("chapters", ident, path+"/character", "characters", unit["character"])
            x, y = unit["cell"]
            conditional = unit.get("requires_recruited", False)
            if conditional and (campaign is None or unit["team"] != "player" or unit.get("hidden", False)):
                issue("chapters", ident, path+"/requires_recruited", "E_RECRUIT_GATE",
                      "conditional deployment requires a visible player instance in a campaign")
            if not unit.get("hidden", False) and not conditional:
                visible_teams.add(unit["team"])
            # v1 rejects even hidden overlaps; later wave policies can relax this.
            if (x, y) in used_cells:
                issue("chapters", ident, path+"/cell", "E_OCCUPIED", f"duplicate placement at ({x},{y})")
            used_cells.add((x, y))
            if map_ok:
                rows = m["rows"]
                if y >= len(rows) or x >= len(rows[y]):
                    issue("chapters", ident, path+"/cell", "E_BOUNDS", f"cell ({x},{y}) outside map")
                elif valid_character and rows[y][x] in tiles:
                    char = registry["characters"][unit["character"]]
                    cls = registry["classes"].get(char["class"], {})
                    allowed = GROUND_PASSABLE | (FLIER_EXTRA if "flier" in cls.get("class_traits", []) else set())
                    terrain = tiles[rows[y][x]]
                    if terrain not in allowed:
                        issue("chapters", ident, path+"/cell", "E_TERRAIN", f"spawn terrain {terrain!r} not permitted")
        if not {"player", "enemy"} <= visible_teams:
            issue("chapters", ident, "/units", "E_TEAMS", "chapter needs an unconditional visible player and a visible enemy unit")
        for field in ("opening_dialogue", "ending_dialogue"):
            if field in chapter:
                dialogue_ref("chapters", ident, "/"+field, chapter[field], ident, unit_ids)
        if chapter["objectives"]["victory"] == "seize" and map_ok:
            x, y = chapter["objectives"]["cell"]
            rows = m["rows"]
            if y >= len(rows) or x >= len(rows[y]):
                issue("chapters", ident, "/objectives/cell", "E_BOUNDS", f"seize cell ({x},{y}) outside map")
            elif rows[y][x] in tiles and tiles[rows[y][x]] not in GROUND_PASSABLE:
                issue("chapters", ident, "/objectives/cell", "E_TERRAIN", "seize cell must be ground-passable")
        for i, event in enumerate(chapter["events"]):
            if ref("chapters", ident, f"/events/{i}", "events", event):
                owners[event].append((ident, unit_ids))

    for ident, event in registry["events"].items():
        owner = owners[ident]
        if len(owner) != 1:
            issue("events", ident, "/id", "E_OWNER", "event must belong to exactly one chapter")
        # Ref checks independent of owner; chapter-local checks only with a unique owner.
        units = owner[0][1] if len(owner) == 1 else None
        trigger = event["trigger"]
        if trigger["type"] == "talk":
            if units is not None:
                for key in ("actor", "target"):
                    uid = trigger[key]
                    if uid not in units:
                        issue("events", ident, "/trigger/"+key, "E_UNIT", f"unknown chapter instance {uid!r}")
                    elif units[uid].get("hidden", False) or ((units[uid]["team"] == "player") != (key == "actor")):
                        issue("events", ident, "/trigger/"+key, "E_TALK_TEAM",
                              "talk requires a visible player actor and visible nonplayer target")
            actions = event["actions"]
            if actions[0]["type"] != "dialogue":
                issue("events", ident, "/actions/0", "E_TALK_ORDER", "talk must begin with at least one dialogue action")
            state_action = False
            recruited = []
            for i, action in enumerate(actions):
                if action["type"] == "dialogue":
                    if state_action:
                        issue("events", ident, f"/actions/{i}", "E_TALK_ORDER", "talk dialogue must precede all state actions")
                else:
                    state_action = True
                if action["type"] == "recruit":
                    recruited.append(action["unit"])
            if recruited != [trigger["target"]]:
                issue("events", ident, "/actions", "E_TALK_RECRUIT", "talk must recruit exactly its target once")
        for group in ("conditions", "actions"):
            for i, op in enumerate(event[group]):
                path = f"/{group}/{i}"
                if "unit" in op and units is not None:
                    uid = op["unit"]
                    if uid not in units:
                        issue("events", ident, path+"/unit", "E_UNIT", f"unknown chapter instance {uid!r}")
                    elif op["type"] == "reinforce" and not units[uid].get("hidden", False):
                        issue("events", ident, path+"/unit", "E_REINFORCE", "reinforcement must be hidden")
                    elif op["type"] == "recruit" and (units[uid]["team"] == "player" or units[uid].get("hidden", False)):
                        issue("events", ident, path+"/unit", "E_RECRUIT_TARGET", "recruit requires an initially visible nonplayer instance")
                if op["type"] == "give_item":
                    alias("events", ident, path+"/item", "items", op["item"])
                if op["type"] == "dialogue":
                    dialogue_ref("events", ident, path+"/dialogue", op["dialogue"],
                                 owner[0][0] if len(owner) == 1 else "", units)
    for d in sorted(registry["dialogues"].keys() - referenced_dialogues):
        issue("dialogues", d, "/id", "E_OWNER", "dialogue must be referenced by a chapter opening/ending or event")
    recruit_targets = defaultdict(set)
    for chapter_id, chapter in registry["chapters"].items():
        spawned = set()
        talked = set()
        for eid in chapter["events"]:
            event = registry["events"].get(eid, {})
            trigger = event.get("trigger", {})
            if trigger.get("type") == "talk":
                pair = (trigger["actor"], trigger["target"])
                if pair in talked:
                    issue("events", eid, "/trigger", "E_TALK_DUPLICATE", "only one authored talk event per actor and target")
                talked.add(pair)
            for i, op in enumerate(event.get("actions", [])):
                if op["type"] == "reinforce":
                    if op["unit"] in spawned:
                        issue("events", eid, f"/actions/{i}/unit", "E_REINFORCE",
                              "v1 permits one reinforcement action per hidden instance")
                    spawned.add(op["unit"])
                if op["type"] == "recruit":
                    uid = op["unit"]
                    if uid in recruit_targets[chapter_id]:
                        issue("events", eid, f"/actions/{i}/unit", "E_RECRUIT_DUPLICATE",
                              "only one recruitment action per chapter instance")
                    recruit_targets[chapter_id].add(uid)

    if campaign is not None:
        ordered = campaign["chapters"]
        for i, chapter_id in enumerate(ordered):
            if chapter_id not in registry["chapters"]:
                issues.append(Issue("manifest.json", f"/campaign/chapters/{i}", "E_CAMPAIGN_REF",
                                    f"unknown campaign chapter ID {chapter_id!r}"))
        missing = set(registry["chapters"]) - set(ordered)
        for chapter_id in sorted(missing):
            issues.append(Issue("manifest.json", "/campaign/chapters", "E_CAMPAIGN_ORDER",
                                f"campaign does not include declared chapter {chapter_id!r}"))
        if not missing and all(cid in registry["chapters"] for cid in ordered):
            # Persistent identity is the placement ID, NOT the reusable
            # template ID. Generic enemies may reuse a template; a persistent
            # party/recruit identity may never change template or turn hostile.
            party_ids = {unit["id"] for cid in ordered
                         for unit in registry["chapters"][cid]["units"]
                         if unit["team"] == "player" or unit["id"] in recruit_targets[cid]}
            templates = {}
            prior_nonplayers = set()
            prior_players = set()
            prior_recruits = {}
            for chapter_id in ordered:
                chapter = registry["chapters"][chapter_id]
                for i, unit in enumerate(chapter["units"]):
                    uid = unit["id"]
                    path = f"/units/{i}"
                    if uid not in party_ids:
                        continue
                    template = unit["character"]
                    before = templates.setdefault(uid, template)
                    if before != template:
                        issue("chapters", chapter_id, path+"/character", "E_PARTY_TEMPLATE",
                              f"persistent instance {uid!r} changed template from {before!r} to {template!r}")
                    conditional = unit.get("requires_recruited", False)
                    if unit["team"] != "player":
                        if uid in prior_players or uid in prior_recruits:
                            issue("chapters", chapter_id, path+"/team", "E_PARTY_TEAM",
                                  "a prior player/recruit instance cannot become nonplayer in a later chapter")
                    elif conditional:
                        if prior_recruits.get(uid) != template:
                            issue("chapters", chapter_id, path+"/requires_recruited", "E_RECRUIT_GATE",
                                  "conditional deployment needs earlier recruitment of the same stable instance/template")
                    elif uid in prior_nonplayers or uid in prior_recruits:
                        issue("chapters", chapter_id, path+"/requires_recruited", "E_RECRUIT_GATE",
                              "an earlier nonplayer/recruit instance must be conditional on recruitment")
                for unit in chapter["units"]:
                    uid = unit["id"]
                    if uid not in party_ids:
                        continue
                    if unit["team"] == "player":
                        prior_players.add(uid)
                    else:
                        prior_nonplayers.add(uid)
                        if uid in recruit_targets[chapter_id] and not unit.get("hidden", False):
                            prior_recruits[uid] = unit["character"]
    return sorted(set(issues))
