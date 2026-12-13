#!/usr/bin/env python3
"""从阵容表同步预摆节点的属性，保留场景中编辑的格坐标。

用法:
  python tools/scripts/sync_level_units.py
  python tools/scripts/sync_level_units.py --check
  python tools/scripts/sync_level_units.py --chapter 1
"""

from __future__ import annotations

import argparse
import hashlib
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent.parent
sys.path.insert(0, str(ROOT / "tools"))

import level_audit as la  # noqa: E402

if __package__:
    from .sync_level_unit_specs import (
        AI_MODES, ITEM_SCRIPT, PLAYER_SCENE_FMT, RANK_FIELDS, TILE_SIZE, UNIT_FALLBACK,
        WEXP_THRESHOLDS, build_unit_specs, compute_hard_enemy_stats, gd_node_name,
        load_boss_class_map, load_item_details, parse_tscn_defaults, resolve_scene_path,
    )
else:
    from sync_level_unit_specs import (
        AI_MODES, ITEM_SCRIPT, PLAYER_SCENE_FMT, RANK_FIELDS, TILE_SIZE, UNIT_FALLBACK,
        WEXP_THRESHOLDS, build_unit_specs, compute_hard_enemy_stats, gd_node_name,
        load_boss_class_map, load_item_details, parse_tscn_defaults, resolve_scene_path,
    )


def deterministic_uid(chapter: int, path_key: str) -> int:
    digest = hashlib.sha256(f"lost:ch{chapter}:{path_key}".encode("utf-8")).digest()
    return (int.from_bytes(digest[:4], "big") & 0x7FFFFFFF) or 100001


def read_resource_header(res_path: str) -> tuple[str, str]:
    """返回资源的类型名与 uid（无 uid 则返回空串）。"""
    file_path = la.res_to_path(res_path)
    if not file_path.exists():
        return ("Resource", "")
    ext = file_path.suffix.lower()
    if ext == ".tscn":
        res_type = "PackedScene"
    elif ext == ".gd":
        res_type = "Script"
    else:
        res_type = "Resource"
    head = file_path.read_text(encoding="utf-8").splitlines()[:3]
    uid = ""
    for line in head:
        m = re.search(r'uid="([^"]+)"', line)
        if m:
            uid = m.group(1)
            break
    return (res_type, uid)


def split_tscn_sections(text: str) -> tuple[str, list[dict], list[str], list[dict]]:
    lines = text.splitlines()
    header = lines[0]
    ext_resources: list[dict] = []
    sub_blocks: list[str] = []
    node_blocks: list[dict] = []

    i = 1
    while i < len(lines):
        line = lines[i]
        if line.startswith("[ext_resource "):
            m_id = re.search(r'\bid="([^"]+)"', line)
            m_path = re.search(r'\bpath="([^"]+)"', line)
            ext_resources.append({
                "id": m_id.group(1) if m_id else "",
                "path": m_path.group(1) if m_path else "",
                "line": line,
            })
            i += 1
        elif line.startswith("[sub_resource "):
            buf = [line]
            i += 1
            while i < len(lines) and not lines[i].startswith("["):
                buf.append(lines[i])
                i += 1
            while buf and buf[-1] == "":
                buf.pop()
            sub_blocks.append("\n".join(buf))
        elif line.startswith("[node "):
            buf = [line]
            i += 1
            while i < len(lines) and not lines[i].startswith("["):
                buf.append(lines[i])
                i += 1
            while buf and buf[-1] == "":
                buf.pop()
            hdr = buf[0]
            m_name = re.search(r'\bname="([^"]+)"', hdr)
            m_par = re.search(r'\bparent="([^"]+)"', hdr)
            m_uid = re.search(r'\bunique_id=(\d+)', hdr)
            node_blocks.append({
                "name": m_name.group(1) if m_name else "",
                "parent": m_par.group(1) if m_par else "",
                "unique_id": int(m_uid.group(1)) if m_uid else None,
                "header": hdr,
                "body": "\n".join(buf[1:]),
                "raw": "\n".join(buf),
            })
        else:
            i += 1
    return header, ext_resources, sub_blocks, node_blocks


def render_synced_tscn(
    chapter: int,
    chapters: dict,
    archetypes: dict,
    boss_classes: dict[int, str],
    item_details: dict[str, dict],
) -> tuple[str, list[dict], list[dict]]:
    tscn_path = ROOT / f"scene/level/level_{chapter}/level_{chapter}.tscn"
    raw_text = tscn_path.read_text(encoding="utf-8")
    newline = "\r\n" if "\r\n" in raw_text else "\n"
    header, orig_exts, sub_blocks, node_blocks = split_tscn_sections(raw_text)
    use_unique_id = "format=4" in header

    existing_uids: dict[tuple[str, str], int] = {}
    for nb in node_blocks:
        if nb["unique_id"] is not None:
            existing_uids[(nb["parent"], nb["name"])] = nb["unique_id"]

    allies, enemies, te_cell = build_unit_specs(chapter, chapters, archetypes, boss_classes, item_details)

    # 保留非 Units 的全部场景节点（更新 Cursor 位置）
    kept_nodes_before_units: list[str] = []
    kept_nodes_after_units: list[str] = []
    seen_units = False
    for nb in node_blocks:
        name, parent = nb["name"], nb["parent"]
        if name == "Units" and parent == ".":
            seen_units = True
            continue
        if parent == "Units" or parent.startswith("Units/"):
            continue
        block_txt = nb["raw"]
        if name == "Cursor" and parent == "." and te_cell is not None:
            pos_line = f"position = Vector2({te_cell[0] * TILE_SIZE}, {te_cell[1] * TILE_SIZE})"
            if re.search(r'^position\s*=', nb["body"], re.M):
                body = re.sub(r'^position\s*=.*$', pos_line, nb["body"], count=1, flags=re.M)
            else:
                body = (nb["body"] + "\n" + pos_line).strip()
            block_txt = nb["header"] + ("\n" + body if body else "")
        if not seen_units:
            kept_nodes_before_units.append(block_txt)
        else:
            kept_nodes_after_units.append(block_txt)

    # 汇总保留节点+新单位节点引用的 ExtResource ID / Path
    preserved_text = "\n".join(sub_blocks + kept_nodes_before_units + kept_nodes_after_units)
    used_old_ids = set(re.findall(r'ExtResource\("([^"]+)"\)', preserved_text))
    kept_exts: list[dict] = [e for e in orig_exts if e["id"] in used_old_ids]
    path_to_id: dict[str, str] = {e["path"]: e["id"] for e in kept_exts}
    used_ext_ids: set[str] = {e["id"] for e in kept_exts}

    def ensure_ext(res_path: str) -> str:
        if res_path in path_to_id:
            return path_to_id[res_path]
        orig_match = next((e for e in orig_exts if e["path"] == res_path), None)
        if orig_match and orig_match["id"] not in used_ext_ids:
            kept_exts.append(orig_match)
            path_to_id[res_path] = orig_match["id"]
            used_ext_ids.add(orig_match["id"])
            return orig_match["id"]
        stem = re.sub(r"[^a-zA-Z0-9_]", "_", Path(res_path).stem) or "res"
        eid = f"sync_{stem}"
        idx = 2
        while eid in used_ext_ids:
            eid = f"sync_{stem}_{idx}"
            idx += 1
        rtype, uid = read_resource_header(res_path)
        uid_part = f' uid="{uid}"' if uid else ""
        line = f'[ext_resource type="{rtype}"{uid_part} path="{res_path}" id="{eid}"]'
        kept_exts.append({"id": eid, "path": res_path, "line": line})
        path_to_id[res_path] = eid
        used_ext_ids.add(eid)
        return eid

    def uid_attr(parent: str, name: str) -> str:
        if not use_unique_id:
            return ""
        val = existing_uids.get((parent, name), deterministic_uid(chapter, f"{parent}/{name}"))
        return f" unique_id={val}"

    def format_unit_node(spec: dict) -> str:
        sid = ensure_ext(spec["scene_path"])
        for rp in spec["extra_res"]:
            ensure_ext(rp)
        uattr = uid_attr(spec["parent"], spec["node_name"])
        lines = [f'[node name="{spec["node_name"]}" parent="{spec["parent"]}"{uattr} instance=ExtResource("{sid}")]']
        for k, v in spec["props"]:
            resolved = re.sub(r"@RES:([^\s\]\),]+)", lambda m: f'ExtResource("{ensure_ext(m.group(1))}")', v)
            lines.append(f"{k} = {resolved}")
        return "\n".join(lines)

    units_blocks: list[str] = [
        f'[node name="Units" type="Node2D" parent="."{uid_attr(".", "Units")}]',
        f'[node name="Enemy" type="Node2D" parent="Units"{uid_attr("Units", "Enemy")}]',
    ]
    for spec in enemies:
        units_blocks.append(format_unit_node(spec))
    for spec in allies:
        units_blocks.append(format_unit_node(spec))

    ext_section = "\n".join(e["line"] for e in kept_exts)
    parts = [header]
    if ext_section:
        parts.append(ext_section)
    for sb in sub_blocks:
        parts.append(sb)
    for nb in kept_nodes_before_units + units_blocks + kept_nodes_after_units:
        parts.append(nb)

    rendered = "\n\n".join(parts) + "\n"
    if newline == "\r\n":
        rendered = rendered.replace("\n", "\r\n")
    return rendered, allies, enemies


def parse_tscn_units(tscn_path: Path) -> tuple[dict[str, dict], dict[str, dict]]:
    """解析磁盘上 .tscn 中 Units 与 Units/Enemy 的子节点，用于校验一致性。"""
    text = tscn_path.read_text(encoding="utf-8")
    _, orig_exts, _, node_blocks = split_tscn_sections(text)
    id_to_path = {e["id"]: e["path"] for e in orig_exts}
    allies: dict[str, dict] = {}
    enemies: dict[str, dict] = {}
    for nb in node_blocks:
        parent, name = nb["parent"], nb["name"]
        if parent not in ("Units", "Units/Enemy") or (parent == "Units" and name == "Enemy"):
            continue
        kv: dict[str, str] = {}
        cur_k: str | None = None
        cur_buf: list[str] = []
        for line in nb["body"].splitlines():
            if cur_k is not None:
                cur_buf.append(line)
                if line.strip().endswith(("}", "]")):
                    kv[cur_k] = "\n".join(cur_buf)
                    cur_k = None
                continue
            if "=" in line:
                k, v = line.split("=", 1)
                k, v = k.strip(), v.strip()
                if (v.endswith("{") or v.endswith("[")) and not v.endswith(("}", "]")):
                    cur_k = k
                    cur_buf = [v]
                else:
                    kv[k] = v
        pos_m = re.match(r"Vector2\((-?\d+(?:\.\d+)?),\s*(-?\d+(?:\.\d+)?)\)", kv.get("position", ""))
        cell = (round(float(pos_m.group(1)) / TILE_SIZE), round(float(pos_m.group(2)) / TILE_SIZE)) if pos_m else (0, 0)
        cls_m = re.search(r'ExtResource\("([^"]+)"\)', kv.get("class_data", ""))
        cls_path = id_to_path.get(cls_m.group(1), "") if cls_m else ""
        instance = re.search(r'\binstance=ExtResource\("([^"]+)"\)', nb["header"])
        scene_path = id_to_path.get(instance.group(1), "") if instance else ""
        info = {"cell": cell, "kv": kv, "class_path": cls_path, "scene_path": scene_path}
        if parent == "Units/Enemy":
            enemies[name] = info
        else:
            allies[name] = info
    return allies, enemies


def check_chapter(
    chapter: int,
    chapters: dict,
    archetypes: dict,
    boss_classes: dict[int, str],
    item_details: dict[str, dict],
) -> list[str]:
    errors: list[str] = []
    tscn_path = ROOT / f"scene/level/level_{chapter}/level_{chapter}.tscn"
    expected_allies, expected_enemies, _ = build_unit_specs(chapter, chapters, archetypes, boss_classes, item_details)
    actual_allies, actual_enemies = parse_tscn_units(tscn_path)

    exp_enemy_names = [e["node_name"] for e in expected_enemies]
    exp_ally_names = [a["node_name"] for a in expected_allies]
    if set(actual_enemies.keys()) != set(exp_enemy_names):
        errors.append(
            f"Ch{chapter} Units/Enemy mismatch: expected={exp_enemy_names}, actual={sorted(actual_enemies.keys())}"
        )
    if set(actual_allies.keys()) != set(exp_ally_names):
        errors.append(
            f"Ch{chapter} Units allies mismatch: expected={exp_ally_names}, actual={sorted(actual_allies.keys())}"
        )

    for e in expected_enemies:
        name = e["node_name"]
        act = actual_enemies.get(name)
        if not act:
            continue
        if act["cell"] != e["cell"]:
            errors.append(f"Ch{chapter} Enemy/{name} cell mismatch: expected={e['cell']} actual={act['cell']}")
        defaults = parse_tscn_defaults(act["scene_path"]) if act["scene_path"] else {}
        hp = act["kv"].get("hp", defaults.get("hp", "20"))
        if hp != str(e["hp"]):
            errors.append(f"Ch{chapter} Enemy/{name} hp mismatch: expected={e['hp']} actual={hp}")
        if e["is_boss"] and act["kv"].get("is_boss") != "true":
            errors.append(f"Ch{chapter} Enemy/{name} missing is_boss = true")
        if e["is_boss"] and chapter in boss_classes and act["class_path"] != boss_classes[chapter]:
            errors.append(
                f"Ch{chapter} Enemy/{name} class_data mismatch: expected={boss_classes[chapter]} actual={act['class_path']}"
            )

    for a in expected_allies:
        name = a["node_name"]
        act = actual_allies.get(name)
        if act and act["cell"] != a["cell"]:
            errors.append(f"Ch{chapter} Units/{name} cell mismatch: expected={a['cell']} actual={act['cell']}")

    return errors


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--chapter", type=int, default=-1)
    ap.add_argument("--check", action="store_true")
    args = ap.parse_args()

    chapters = la.load_chapters()
    archetypes = la.load_archetypes()
    boss_classes = load_boss_class_map()
    item_details = load_item_details()

    targets = [args.chapter] if args.chapter >= 0 else sorted(chapters)
    try:
        for ch in targets:
            la.get_layout(chapters, ch, hard=True)
    except (KeyError, ValueError) as err:
        print("SYNC CHECK ERROR:", err)
        return 1

    if args.check:
        all_errors: list[str] = []
        for ch in targets:
            all_errors.extend(check_chapter(ch, chapters, archetypes, boss_classes, item_details))
        if all_errors:
            for err in all_errors:
                print("SYNC CHECK ERROR:", err)
            return 1
        print(f"SYNC CHECK OK: chapters {targets} have valid scene positions and preview units.")
        return 0

    for ch in targets:
        rendered, allies, enemies = render_synced_tscn(ch, chapters, archetypes, boss_classes, item_details)
        tscn_path = ROOT / f"scene/level/level_{ch}/level_{ch}.tscn"
        tscn_path.write_text(rendered, encoding="utf-8")
        print(f"Synced Ch{ch}: Units={len(allies)}, Units/Enemy={len(enemies)} -> {tscn_path.relative_to(ROOT)}")

    verify_errors: list[str] = []
    for ch in targets:
        verify_errors.extend(check_chapter(ch, chapters, archetypes, boss_classes, item_details))
    if verify_errors:
        for err in verify_errors:
            print("POST-SYNC ERROR:", err)
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
