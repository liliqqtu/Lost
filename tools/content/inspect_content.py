#!/usr/bin/env python3
"""Inspect validated authored records or catalog trusted native content resources."""
from __future__ import annotations

import sys
sys.dont_write_bytecode = True

import argparse
from collections import defaultdict
import json
import math
from pathlib import Path
import re

if __package__:
    from .build import BuildError, _atlas_catalog, _checked_kind
    from .registry import KINDS
    from .semantic import _properties, _tiles
    from .validate import InputError, RESOURCE_RULES, _safe_file, validate_pack
else:
    from build import BuildError, _atlas_catalog, _checked_kind
    from registry import KINDS
    from semantic import _properties, _tiles
    from validate import InputError, RESOURCE_RULES, _safe_file, validate_pack

KINDS_ALIASES = {kind: kind for kind in KINDS}
KINDS_ALIASES.update(dict(zip(("character", "class", "skill", "map", "chapter", "event", "dialogue"), KINDS)))
KINDS_ALIASES.update({"item": "items", "items": "items", "tileset": "tilesets", "tilesets": "tilesets",
                      "icon": "icons", "icons": "icons", "campaign": "campaign"})
ITEM_FIELDS = (
    "display_name", "description", "item_kind", "original_id", "effect_id", "effect_implemented",
    "buy_price", "can_sell", "remaining_uses", "max_uses", "weapon_type", "required_rank",
    "weapon_exp", "might", "hit", "crit", "weight", "durability", "max_durability",
    "min_range", "max_range", "is_brave", "heal_hp",
)
MAX_NATIVE_BYTES = 4 * 1024 * 1024
MAX_CATALOG_ENTRIES = 4096


class InspectError(ValueError):
    pass


def _edges(capture):
    """Enumerate typed references without becoming another validator."""
    registry = capture["registry"]
    edges = []

    def add(kind, ident, pointer, dest_kind, dest, *, chapter=None):
        edge = {"from_kind": kind, "from_id": ident, "pointer": pointer,
                "to_kind": dest_kind, "to_id": dest}
        if chapter is not None:
            edge["chapter"] = chapter
        edges.append(edge)

    for ident, rec in registry["characters"].items():
        add("characters", ident, "/class", "classes", rec["class"])
        for group, dest in (("skills", "skills"), ("inventory", "items")):
            for i, item in enumerate(rec[group]):
                add("characters", ident, f"/{group}/{i}", dest, item)
    for ident, rec in registry["classes"].items():
        for i, skill in enumerate(rec["skills"]):
            add("classes", ident, f"/skills/{i}", "skills", skill)
    for ident, rec in registry["skills"].items():
        if "icon" in rec:
            add("skills", ident, "/icon", "icons", rec["icon"])
    for ident, rec in registry["maps"].items():
        add("maps", ident, "/tileset", "tilesets", rec["tileset"])
    event_owners = {}
    dialogue_chapters = defaultdict(set)
    for ident, rec in registry["chapters"].items():
        add("chapters", ident, "/map", "maps", rec["map"])
        for i, unit in enumerate(rec["units"]):
            add("chapters", ident, f"/units/{i}/character", "characters", unit["character"])
        for i, event in enumerate(rec["events"]):
            add("chapters", ident, f"/events/{i}", "events", event)
            event_owners[event] = ident
        for field in ("opening_dialogue", "ending_dialogue"):
            if field in rec:
                add("chapters", ident, "/"+field, "dialogues", rec[field])
                dialogue_chapters[rec[field]].add(ident)
    for ident, rec in registry["events"].items():
        chapter = event_owners[ident]
        if rec["trigger"]["type"] == "talk":
            for key in ("actor", "target"):
                add("events", ident, "/trigger/"+key, "chapter_instance", rec["trigger"][key], chapter=chapter)
        for group in ("conditions", "actions"):
            for i, op in enumerate(rec[group]):
                for field, dest in (("unit", "chapter_instance"), ("dialogue", "dialogues"), ("item", "items")):
                    if field in op:
                        add("events", ident, f"/{group}/{i}/{field}", dest, op[field], chapter=chapter)
                        if field == "dialogue":
                            dialogue_chapters[op[field]].add(chapter)
    for ident, rec in registry["dialogues"].items():
        for i, line in enumerate(rec["lines"]):
            if line["speaker"] == "narrator":
                continue
            for chapter in sorted(dialogue_chapters[ident]):
                add("dialogues", ident, f"/lines/{i}/speaker", "chapter_instance", line["speaker"], chapter=chapter)
    manifest = capture["manifest"]
    if "campaign" in manifest:
        for i, chapter in enumerate(manifest["campaign"]["chapters"]):
            add("campaign", manifest["id"], f"/campaign/chapters/{i}", "chapters", chapter)
    return sorted(edges, key=lambda edge: (edge["from_kind"], edge["from_id"], edge["pointer"],
                                           edge.get("chapter", ""), edge["to_kind"], edge["to_id"]))


def inspect_pack(pack: Path, kind: str, ident: str, repo_root: Path) -> dict:
    kind = KINDS_ALIASES.get(kind, kind)
    capture = {}
    issues = validate_pack(pack, repo_root, capture=capture)
    if issues:
        raise InspectError("CONTENT VALIDATION FAILED\n" + "\n".join(
            f"{x.code} {x.file}#{x.path or '/'}: {x.message}" for x in issues
        ))
    registry, resources, manifest = capture["registry"], capture["resources"], capture["manifest"]
    if kind in registry:
        candidates = registry[kind]
        source = registry.files[kind].get(ident)
    elif kind in resources:
        candidates = {alias: {"path": path} for alias, path in resources[kind].items()}
        source = "manifest.json"
    elif kind == "campaign":
        candidates = {manifest["id"]: manifest["campaign"]} if "campaign" in manifest else {}
        source = "manifest.json"
    else:
        raise InspectError(f"E_KIND unknown inspection kind {kind!r}")
    if ident not in candidates:
        available = ", ".join(sorted(candidates)[:24]) or "(none)"
        raise InspectError(f"E_REF unknown {kind} ID {ident!r}; available: {available}")
    edges = _edges(capture)
    result = {
        "pack_id": manifest["id"], "kind": kind, "id": ident, "source": source,
        "record": candidates[ident],
        "references": [x for x in edges if (x["from_kind"], x["from_id"]) == (kind, ident)],
        "referenced_by": [x for x in edges if (x["to_kind"], x["to_id"]) == (kind, ident)],
    }
    if kind == "items":
        result["native"] = _catalog_item(repo_root, candidates[ident]["path"])
    elif kind == "tilesets":
        result["native"] = _catalog_tileset(repo_root, candidates[ident]["path"])
    return result


def _read_native(repo_root: Path, relative: str, group: str) -> str:
    prefixes, suffix = RESOURCE_RULES[group]
    parts = tuple(relative.split("/"))
    prefix = next((p for p in prefixes if parts[:len(p)] == p), None)
    if prefix is None:
        raise InspectError("resource outside allowed catalog directories")
    path = _safe_file(repo_root, relative, suffix=suffix, prefix=prefix)
    with path.open("rb") as handle:
        raw = handle.read(MAX_NATIVE_BYTES + 1)
    if len(raw) > MAX_NATIVE_BYTES:
        raise InspectError("resource exceeds catalog size limit")
    return raw.decode("utf-8").replace("\r\n", "\n")


def _literal(value: str):
    # Only scalar literals explicitly serialized; no expression evaluation.
    text = value[1:] if value.startswith('&"') else value
    decoded = json.loads(text)
    if type(decoded) not in (str, int, float, bool, type(None)) or (type(decoded) is float and not math.isfinite(decoded)):
        raise ValueError("not a scalar literal")
    return decoded


def _catalog_item(repo_root: Path, relative: str) -> dict:
    text = _read_native(repo_root, relative, "items")
    header = re.match(r'^\[gd_resource type="Resource" script_class="(Item|Weapon|Consumable|Key)"(?: |\])', text)
    if header is None:
        raise InspectError("not a supported literal Item/Weapon/Consumable/Key resource")
    props = _properties(text)
    fields = {}
    for field in ("item_id", *ITEM_FIELDS):
        if field in props:
            try:
                fields[field] = _literal(props[field])
            except (ValueError, TypeError):
                continue
    native_id = fields.pop("item_id", None)
    return {"path": relative, "native_id": native_id if isinstance(native_id, str) and native_id else None,
            "resource_type": header.group(1), "explicit_fields": fields}


def _catalog_tileset(repo_root: Path, relative: str) -> dict:
    text = _read_native(repo_root, relative, "tilesets")
    terrains = _tiles(text)
    coords = _atlas_catalog(repo_root, relative)
    if set(terrains) != set(coords):
        raise InspectError("TileSet metadata/catalog disagree")
    return {"path": relative, "resource_type": "TileSet", "source_count": 1,
            "tile_count": len(coords),
            "tiles": [{"id": ident, "terrain_name": terrains[ident], "atlas": coords[ident]}
                      for ident in sorted(coords)]}


def _candidate_paths(repo_root, group):
    prefixes, suffix = RESOURCE_RULES[group]
    for prefix in prefixes:
        root = repo_root.joinpath(*prefix)
        # Check all ancestors before iterating a catalog root.
        current = repo_root
        for part in prefix:
            current = current / part
            if _checked_kind(current) != "directory":
                break
        else:
            todo = [root]
            while todo:
                directory = todo.pop()
                for child in sorted(directory.iterdir(), reverse=True):
                    try:
                        kind = _checked_kind(child)
                    except BuildError:
                        continue  # Never traverse symlinks/junctions or special files.
                    if kind == "directory":
                        todo.append(child)
                    elif kind == "file" and child.suffix == suffix:
                        yield child.relative_to(repo_root).as_posix()


def catalog(repo_root: Path, group: str, query: str = "") -> dict:
    groups = ("items", "tilesets") if group == "all" else (group,)
    result = {"items": [], "tilesets": [], "unsupported": [], "duplicate_native_ids": {}}
    for name in groups:
        reader = _catalog_item if name == "items" else _catalog_tileset
        seen = 0
        candidates = _candidate_paths(repo_root, name)
        for path in candidates:
            seen += 1
            if seen > MAX_CATALOG_ENTRIES:
                raise InspectError("catalog entry limit exceeded")
            try:
                row = reader(repo_root, path)
            except (BuildError, InputError, InspectError, OSError, ValueError) as exc:
                result["unsupported"].append({"group": name, "path": path, "reason": str(exc)})
                continue
            result[name].append(row)
        result[name].sort(key=lambda row: row["path"])
    duplicates = defaultdict(list)
    for row in result["items"]:
        if row["native_id"]:
            duplicates[row["native_id"]].append(row["path"])
    result["duplicate_native_ids"] = {ident: paths for ident, paths in sorted(duplicates.items()) if len(paths) > 1}
    result["unsupported"].sort(key=lambda row: (row["group"], row["path"]))
    if query:
        query = query.casefold()
        for name in ("items", "tilesets", "unsupported"):
            result[name] = [row for row in result[name] if query in json.dumps(row, ensure_ascii=False).casefold()]
        visible = {row["native_id"] for row in result["items"]}
        result["duplicate_native_ids"] = {k: v for k, v in result["duplicate_native_ids"].items() if k in visible}
    return result


def main(argv=None):
    root = Path(__file__).resolve().parents[2]
    args = list(sys.argv[1:] if argv is None else argv)
    try:
        if args and args[0] == "catalog":
            parser = argparse.ArgumentParser(description="Catalog existing resource paths and literal metadata")
            parser.add_argument("catalog", choices=["catalog"])
            parser.add_argument("group", nargs="?", choices=["all", "items", "tilesets"], default="all")
            parser.add_argument("--query", default="", help="Filter case-insensitively by resource path or literal metadata")
            options = parser.parse_args(args)
            result = catalog(root, options.group, options.query)
        else:
            parser = argparse.ArgumentParser(description=__doc__, epilog="Or: inspect_content.py catalog [items|tilesets|all] [--query TEXT]")
            parser.add_argument("pack", type=Path)
            parser.add_argument("kind", choices=sorted(KINDS_ALIASES))
            parser.add_argument("id")
            options = parser.parse_args(args)
            result = inspect_pack(options.pack, options.kind, options.id, root)
        output = json.dumps(result, ensure_ascii=False, sort_keys=True, indent=2, allow_nan=False)
        if sys.stdout.encoding:
            try:
                output.encode(sys.stdout.encoding)
            except UnicodeEncodeError:
                output = json.dumps(result, ensure_ascii=True, sort_keys=True, indent=2, allow_nan=False)
        print(output)
    except (InspectError, BuildError, InputError, OSError, ValueError) as exc:
        line = str(exc)
        if sys.stderr.encoding:
            line = line.encode(sys.stderr.encoding, errors="backslashreplace").decode(sys.stderr.encoding)
        print(line, file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    if __package__:
        from .cli_io import configure_cli_streams
    else:
        from cli_io import configure_cli_streams

    configure_cli_streams()
    raise SystemExit(main())
