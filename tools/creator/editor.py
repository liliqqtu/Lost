"""Read and edit one campaign chapter through a constrained, validated patch."""
from __future__ import annotations

import base64
import hashlib
import json
import os
from pathlib import Path
import re
import tempfile

from tools.content.build import _atlas_catalog
from tools.content import media
from tools.content.registry import KINDS
from tools.content.semantic import _tiles, GROUND_PASSABLE, FLIER_EXTRA
from tools.content.validate import (ID_RE, MAX_CONTENT_FILES, MAX_JSON_BYTES, MAX_TOTAL_JSON_BYTES,
                                    _read_json, _safe_file, validate_pack)
from tools.creator.workshop import exclusive

CONFLICT = "源文件已被其他窗口或 AI 修改。未覆盖新内容，请重新加载后再编辑。"


class StaleDraft(ValueError):
    """Only a pre-write revision mismatch offers a draft merge."""


def snapshot(pack):
    """Only manifest-listed JSON, never a recursive copy of a user directory."""
    path = _safe_file(pack, "manifest.json", suffix=".json")
    manifest = _read_json(path)
    content = manifest["content"]
    files = {"manifest.json": path.read_bytes()}
    if json.loads(files["manifest.json"]) != manifest:
        raise ValueError(CONFLICT)
    size = len(files["manifest.json"])
    for kind in KINDS:
        for relative in content[kind]:
            if len(files) > MAX_CONTENT_FILES or relative in files:
                raise ValueError("清单重复或文件数量超限")
            source = _safe_file(pack, relative, suffix=".json", prefix=(kind,))
            with source.open("rb") as stream:
                body = stream.read(MAX_JSON_BYTES + 1)
            size += len(body)
            if len(body) > MAX_JSON_BYTES or size > MAX_TOTAL_JSON_BYTES:
                raise ValueError("战役文件过大")
            files[relative] = body
    return files


def revision(files):
    digest = hashlib.sha256()
    for path, data in sorted(files.items()):
        digest.update(path.encode() + b"\0" + hashlib.sha256(data).digest())
    return digest.hexdigest()


def validate_snapshot(repo, files):
    with tempfile.TemporaryDirectory(prefix="lost-map-") as tmp:
        for name, body in files.items():
            dest = Path(tmp) / name
            dest.parent.mkdir(parents=True, exist_ok=True)
            dest.write_bytes(body)
        graph = {}
        issues = validate_pack(Path(tmp), repo, capture=graph)
        if issues:
            raise ValueError("\n".join(f"{i.code} {i.file}#{i.path or '/'}: {i.message}" for i in issues[:12]))
        return graph


def palette(repo, relative):
    coords = _atlas_catalog(repo, relative)
    text = (repo / relative).read_text(encoding="utf-8")
    terrain = _tiles(text)
    entries = {key: dict(name=terrain[key], x=x, y=y,
                         ground=terrain[key] in GROUND_PASSABLE, air=terrain[key] in FLIER_EXTRA)
               for key, (_, x, y, _) in coords.items()}
    # Render the project's own atlas in memory. Unknown layouts fall back to
    # terrain swatches, never to another atlas or an arbitrary client path.
    texture = re.search(r'^texture = ExtResource\("([^"]+)"\)$', text, re.M)
    png = ""
    if texture and not re.search(r'^(margins|separation|texture_region_size) = ', text, re.M):
        pattern = (r'^\[ext_resource type="Texture2D" [^\n]*?path="res://([^"]+\.png)" id="'
                   + re.escape(texture[1]) + r'"\]$')
        match = re.search(pattern, text, re.M)
        if match and match[1].startswith("assets/graphics/Tilesets/"):
            path = _safe_file(repo, match[1], suffix=".png", prefix=("assets", "graphics", "Tilesets"))
            if path.stat().st_size <= 8 * 1024 * 1024:
                png = base64.b64encode(path.read_bytes()).decode("ascii")
    return entries, png


def view(repo, files, graph, chapter_id):
    reg = graph["registry"]
    order = graph["manifest"]["campaign"]["chapters"]
    if chapter_id not in order:
        raise ValueError("当前战役没有此章节")
    chapter = reg["chapters"][chapter_id]
    board = reg["maps"][chapter["map"]]
    shared = [c["name"] for c in reg["chapters"].values() if c["map"] == board["id"] and c["id"] != chapter_id]
    tiles, png = palette(repo, graph["resources"]["tilesets"][board["tileset"]])
    characters = {}
    for key, char in reg["characters"].items():
        role = reg["classes"][char["class"]]
        characters[key] = dict(name=char["name"], role=role["name"],
                               flies="flier" in role.get("class_traits", []))
    return dict(revision=revision(files), campaign=graph["manifest"]["id"],
                chapter=chapter, board=board, shared=shared,
                events=[reg["events"][key] for key in chapter["events"]],
                characters=characters, tiles=tiles, png=png)


def encode(record):
    if "rows" in record:
        # Keep one row per line to make terrain edits legible in a Git diff.
        fields = {k: v for k, v in record.items() if k != "rows"}
        rows = ",\n".join("    " + json.dumps(row, ensure_ascii=False) for row in record["rows"])
        return (json.dumps(fields, ensure_ascii=False, indent=2)[:-2] +
                ',\n  "rows": [\n' + rows + "\n  ]\n}\n").encode()
    return (json.dumps(record, ensure_ascii=False, indent=2) + "\n").encode()


def apply_patch(graph, files, chapter_id, patch):
    """Resolve every writable path from the captured registry, never from HTTP."""
    reg = graph["registry"]
    if chapter_id not in graph["manifest"]["campaign"]["chapters"]:
        raise ValueError("章节与战役不匹配")
    chapter = reg["chapters"][chapter_id]
    board = reg["maps"][chapter["map"]]
    result = files.copy()

    def update(kind, record, **changes):
        if any(json.dumps(record[k]) != json.dumps(v) for k, v in changes.items()):
            result[reg.files[kind][record["id"]]] = encode({**record, **changes})

    if not isinstance(patch, dict) or set(patch) != {"rows", "units", "objective", "turns"}:
        raise ValueError("地图编辑数据不完整")
    rows = patch["rows"]
    if (not isinstance(rows, list) or not 1 <= len(rows) <= 100 or
            any(not isinstance(row, list) or not 1 <= len(row) <= 100 or
                len(row) != len(rows[0]) for row in rows)):
        raise ValueError("地图必须是长宽各 1 至 100 格的矩形")
    update("maps", board, rows=rows)
    # Existing units retain their identity, team and recruitment requirements.
    original = {u["id"]: u for u in chapter["units"]}
    units = []
    for unit in patch["units"]:
        key = unit["id"]
        if key in original:
            if unit != {**original[key], "cell": unit["cell"]}:
                raise ValueError("现有单位只能调整坐标")
        elif set(unit) != {"id", "character", "team", "cell"} or not ID_RE.fullmatch(key):
            raise ValueError("新增单位必须是首发单位")
        units.append(unit)
    retained = {u["id"] for u in units}
    for unit in original.values():
        if (unit.get("hidden") or unit.get("requires_recruited")) and unit["id"] not in retained:
            raise ValueError("增援和条件出场单位不能直接移除")
    update("chapters", chapter, units=units, objectives=patch["objective"])
    turns = patch["turns"]
    for event_id, turn in turns.items():
        if event_id not in chapter["events"]:
            raise ValueError("事件不属于本章")
        event = reg["events"][event_id]
        if event["trigger"]["type"] != "turn_start" or type(turn) is not int:
            raise ValueError("只能编辑回合开始事件的触发回合")
        update("events", event, trigger={**event["trigger"], "turn": turn})
    return result


def merge_draft(view, base, draft):
    """Replay local edits on the latest validated view. Never write to disk."""
    board = view["board"]
    chapter = view["chapter"]
    conflicts = []

    def choose(old, local, latest, label):
        if local == old or local == latest:
            return latest
        if latest == old:
            return local
        conflicts.append(label)
        return latest

    def dimensions(rows):
        return len(rows), len(rows[0])

    old, local, latest = base["rows"], draft["rows"], board["rows"]
    if dimensions(old) == dimensions(local) == dimensions(latest):
        rows = [[choose(old[y][x], local[y][x], tile, f"地形 [{x},{y}]")
                 for x, tile in enumerate(row)] for y, row in enumerate(latest)]
    else:
        # A resize may crop a cell edited in the other window.
        rows = choose(old, local, latest, "地图尺寸与地形")

    def keyed(units):
        result = {u["id"]: u for u in units}
        if len(result) != len(units):
            raise ValueError("草稿中的单位 ID 重复")
        return result

    previous = keyed(base["units"])
    mine = keyed(draft["units"])
    disk = keyed(chapter["units"])
    units = []
    # Preserve the current deployment order, then append local additions.
    for key in dict.fromkeys([*disk, *mine]):
        unit = choose(previous.get(key), mine.get(key), disk.get(key), f"单位 {key}")
        if unit is not None:
            units.append(unit)
    goal = choose(base["objective"], draft["objective"], chapter["objectives"], "胜利条件")
    turns = {e["id"]: e["trigger"]["turn"] for e in view["events"] if e["trigger"]["type"] == "turn_start"}
    for key, turn in draft["turns"].items():
        value = choose(base["turns"].get(key), turn, turns.get(key), f"事件 {key} 的回合")
        if value is not None:
            turns[key] = value
    if conflicts:
        raise ValueError(f"有 {len(conflicts)} 处修改冲突，请核对后再试。\n" + "、".join(conflicts[:12]))
    return dict(rows=rows, units=units, objective=goal, turns=turns)


def replace_file(target, body):
    handle = tempfile.NamedTemporaryFile(dir=target.parent, prefix=".lost-map-", delete=False)
    temp = Path(handle.name)
    try:
        with handle:
            handle.write(body)
            handle.flush()
            os.fsync(handle.fileno())
        os.replace(temp, target)
    finally:
        temp.unlink(missing_ok=True)


def publish(repo, pack, before, after):
    changed = [key for key in after if before[key] != after[key]]
    if not changed:
        return []
    if snapshot(pack) != before:
        raise ValueError(CONFLICT)
    # Keep the exact original bytes for recovery even across an interrupted save.
    backup = Path(tempfile.mkdtemp(prefix="map_backup_", dir=repo / "tests/.runtime_saves"))
    for key in changed:
        path = backup / key
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_bytes(before[key])
    written = []
    try:
        for key in changed:
            target = _safe_file(pack, key, suffix=".json")
            if target.read_bytes() != before[key]:
                raise ValueError(CONFLICT)
            replace_file(target, after[key])
            written.append(key)
        if snapshot(pack) != after:
            raise ValueError(CONFLICT)
    except Exception as exc:
        for key in reversed(written):
            try:
                target = _safe_file(pack, key, suffix=".json")
                if target.read_bytes() == after[key]:
                    replace_file(target, before[key])
            except (ValueError, OSError):
                pass
        raise ValueError(f"{exc}\n请核对源文件，原件备份在 {backup}") from exc
    return changed


def read_dialogue(graph, chapter_id, dialogue_id):
    """Return only a script referenced by this chapter, never a client-supplied path."""
    reg = graph["registry"]
    if chapter_id not in graph["manifest"]["campaign"]["chapters"]:
        raise ValueError("章节与战役不匹配")
    chapter = reg["chapters"][chapter_id]
    allowed = {chapter.get("opening_dialogue"), chapter.get("ending_dialogue")}
    for event_id in chapter["events"]:
        allowed.update(a["dialogue"] for a in reg["events"][event_id]["actions"] if a["type"] == "dialogue")
    if not dialogue_id or dialogue_id not in allowed:
        raise ValueError("对白不属于当前章节")
    return dict(file=reg.files["dialogues"][dialogue_id], lines=reg["dialogues"][dialogue_id]["lines"])


def edit(app, data):
    with exclusive(app.repo):
        pack = app.source(data["folder"])
        files = snapshot(pack)
        chapter = data["chapter"]
        if data["action"] in {"save_map", "read_dialogue"} and revision(files) != data["revision"]:
            if data["action"] == "read_dialogue":
                raise ValueError("源文件已变化。请先保存并合并草稿，或重新加载最新章节后再查看。")
            raise StaleDraft(CONFLICT)
        graph = validate_snapshot(app.repo, files)
        if data["action"] == "read_dialogue":
            return read_dialogue(graph, chapter, data["dialogue"])
        if data["action"] in {"map", "merge_map"}:
            result = view(app.repo, files, graph, chapter)
            if data["action"] == "merge_map":
                if (data["campaign"], data["board"], data["tileset"]) != (
                        result["campaign"], result["board"]["id"], result["board"]["tileset"]):
                    raise ValueError("战役、地图或图集 ID 已更换，无法合并。")
                merged = merge_draft(result, json.loads(data["base"]), json.loads(data["patch"]))
                # Individually valid moves may now overlap or point outside a smaller board.
                validate_snapshot(app.repo, apply_patch(graph, files, chapter, merged))
                result["merged"] = merged
            if (pack / "media").exists():
                _, slots = media.catalog(pack, app.repo)
                index, blobs, _ = media.load(pack, slots)
                relative = graph["resources"]["tilesets"][result["board"]["tileset"]]
                binding = next((item for key, item in index["slots"].items()
                                if slots[key].get("path") == "res://" + relative), None)
                if binding:
                    result["png"] = base64.b64encode(blobs[binding["file"]]).decode("ascii")
            return result
        if data["action"] != "save_map":
            raise ValueError("未知地图操作")
        after = apply_patch(graph, files, chapter, json.loads(data["patch"]))
        validate_snapshot(app.repo, after)
        changed = publish(app.repo, pack, files, after)
        return dict(changed=changed, revision=revision(after))
