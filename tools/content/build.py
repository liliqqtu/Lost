#!/usr/bin/env python3
"""Compile validated Lost v1 data into resources and normalized descriptors.

This prototype emits text only. It never executes Godot, events or dialogues.
Chapter, event and dialogue descriptors are for an isolated runtime runner;
existing game resources stay untouched.
"""
from __future__ import annotations

import argparse
import hashlib
import json
from pathlib import Path, PurePosixPath
import re
import shutil
import stat
import sys
import tempfile

if __package__:
    from .validate import ID_RE, InputError, RESOURCE_RULES, _path_parts, _safe_file, validate_pack
    from .native_identity import native_dependencies
else:
    from validate import ID_RE, InputError, RESOURCE_RULES, _path_parts, _safe_file, validate_pack
    from native_identity import native_dependencies

OUTPUT_PREFIX = Path("tests/.runtime_saves/content_build")
RUNTIME_OUTPUT_PREFIX = Path("content_runtime")
MARKER = ".lost-content-build.json"
RUNTIME_MARKER = "content_build_manifest.json"
FORMAT_VERSION = 1
RUNTIME_FORMAT_VERSION = 2
STAT_KEYS = ("max_hp", "str", "mag", "skl", "spd", "def_h", "res", "luk", "con", "move")
CAP_KEYS = ("hp", "str", "mag", "skl", "spd", "def_h", "res", "luk", "con", "move")
GROWTH_KEYS = ("hp", "str", "mag", "skl", "spd", "def_h", "res", "luk")
WEAPON_TYPES = ("sword", "lance", "axe", "bow", "anima", "dark", "light", "staff")
RANKS = {rank: index - 1 for index, rank in enumerate(("unusable", "E", "D", "C", "B", "A", "S"))}
TRIGGERS = {trigger: index for index, trigger in enumerate(("passive", "post_action_no_attack", "post_action_all", "act_again"))}
STRIKE_EFFECTS = {effect: index for index, effect in enumerate(("none", "sol", "lethality", "astra"))}
MOUNT_TYPES = {"foot": 0, "mounted_male": 1, "mounted_female": 2}
ENEMY_OBJECTIVES = {"none": 0, "raid_village": 1, "loot_chest": 2}
TEAM_IDS = {"player": 0, "enemy": 1, "ally": 2}
MAX_TILESET_BYTES = 4 * 1024 * 1024
SHELL = "scene/character/units/enemy/myrmidon_m.tscn"
SKILL_SCRIPT = "scripts/skill.gd"
CLASS_SCRIPT = "scripts/class_data.gd"
ITEM_SCRIPT = "scripts/item.gd"


class BuildError(RuntimeError):
    """Recoverable compiler error; no user or legacy assets are replaced."""


def _quoted(value: str) -> str:
    # JSON strings are also Godot Variant quoted-string syntax. Keep Unicode
    # intact, escaping quotes, backslashes, and all control characters.
    return json.dumps(value, ensure_ascii=False)


def _string_name(value: str) -> str:
    return "&" + _quoted(value)


def _ref(identifier: str) -> str:
    return f"ExtResource({_quoted(identifier)})"


def _typed_array(type_expr: str, values) -> str:
    return f"Array[{type_expr}]([{', '.join(values)}])"


def _int_dict(pairs) -> str:
    return "{" + ", ".join(f"{key}: {int(value)}" for key, value in pairs) + "}"


def _bool(value: bool) -> str:
    return "true" if value else "false"


class _ResourceText:
    """Render a text resource using only fixed section/property names."""
    def __init__(self, header: str):
        self.header = header
        self.external: dict[str, tuple[str, str]] = {}
        self.fields: list[str] = []

    def add_external(self, identifier: str, resource_type: str, relative_path: str) -> str:
        if not re.fullmatch(r"[a-z0-9_]+", identifier):
            raise BuildError("invalid internal resource reference")
        entry = (resource_type, relative_path)
        if identifier in self.external and self.external[identifier] != entry:
            raise BuildError("duplicate internal resource reference")
        self.external[identifier] = entry
        return _ref(identifier)

    def field(self, name: str, expression: str):
        self.fields.append(f"{name} = {expression}")

    def render(self, section: str) -> bytes:
        references = [
            f"[ext_resource type={_quoted(kind)} path={_quoted('res://' + path)} id={_quoted(identifier)}]"
            for identifier, (kind, path) in self.external.items()
        ]
        return ("\n\n".join(part for part in (self.header, "\n".join(references), section + "\n" + "\n".join(self.fields)) if part) + "\n").encode("utf-8")


def _skill(record, resources) -> bytes:
    out = _ResourceText('[gd_resource type="Resource" script_class="Skill" format=3]')
    out.field("script", out.add_external("script", "Script", SKILL_SCRIPT))
    out.field("skill_id", _string_name(record["id"]))
    out.field("display_name", _quoted(record["name"]))
    out.field("description", _quoted(record["description"]))
    if "icon" in record:
        out.field("icon", out.add_external("icon", "Texture2D", resources["icons"][record["icon"]]))
    out.field("trigger", str(TRIGGERS[record.get("trigger", "passive")]))
    for key in ("min_range_delta", "max_range_delta", "hp_threshold_percent", "aura_range"):
        out.field(key, str(int(record.get(key, 0))))
    modifiers = record.get("stat_modifiers", {})
    out.field("stat_modifiers", _int_dict((_quoted(key), modifiers[key]) for key in sorted(modifiers)))
    out.field("strike_effect", str(STRIKE_EFFECTS[record.get("strike_effect", "none")]))
    # Ensure an integral numeric input is emitted as a float (the native
    # exported Variant is inferred as float from its 1.0 default).
    out.field("strike_chance_per_skl", repr(float(record.get("strike_chance_per_skl", 1))))
    return out.render("[resource]")


def _skill_array(out: _ResourceText, ids: list[str], output: Path) -> str:
    skill_type = out.add_external("skill_type", "Script", SKILL_SCRIPT)
    values = [
        out.add_external(f"skill_{i}", "Resource", (output / "skills" / f"{skill_id}.tres").as_posix())
        for i, skill_id in enumerate(ids)
    ]
    return _typed_array(skill_type, values)


def _class(record, output: Path) -> bytes:
    out = _ResourceText('[gd_resource type="Resource" script_class="ClassData" format=3]')
    out.field("script", out.add_external("script", "Script", CLASS_SCRIPT))
    out.field("job_name", _quoted(record["name"]))
    out.field("job_info", _quoted(record.get("description", "")))
    out.field("class_power", str(int(record.get("class_power", 3))))
    out.field("is_promoted", _bool(record.get("is_promoted", False)))
    for key in CAP_KEYS:
        out.field(f"cap_{key}", str(int(record["caps"][key])))
    for key in GROWTH_KEYS:
        out.field(f"growths_{key}", str(int(record["growths"][key])))
    out.field("skills", _skill_array(out, record["skills"], output))
    out.field("mount_type", str(MOUNT_TYPES[record.get("mount_type", "foot")]))
    out.field("enemy_objective", str(ENEMY_OBJECTIVES[record.get("enemy_objective", "none")]))
    out.field("class_traits", _typed_array("StringName", (_string_name(t) for t in record.get("class_traits", []))))
    # Authored classes must not infer combat traits from the package path or
    # display name. Existing native classes retain compatibility behavior.
    out.field("explicit_traits_only", "true")
    return out.render("[resource]")


def _character(record, resources, output: Path) -> bytes:
    out = _ResourceText('[gd_scene format=3]')
    shell = out.add_external("shell", "PackedScene", SHELL)
    class_res = out.add_external("class_resource", "Resource", (output / "classes" / f"{record['class']}.tres").as_posix())
    item_type = out.add_external("item_type", "Script", ITEM_SCRIPT)
    # Keep inventory order and duplicate aliases. The Unit._ready() runtime
    # owns/duplicates each template instance and chooses the first equippable.
    references = {}
    inventory = []
    for alias in record["inventory"]:
        path = resources["items"][alias]
        if path not in references:
            references[path] = out.add_external(f"item_{len(references)}", "Resource", path)
        inventory.append(references[path])
    out.field("unit_id", _string_name(record["id"]))
    out.field("unit_name", _quoted(record["name"]))
    out.field("info", _quoted(record.get("description", "")))
    out.field("class_data", class_res)
    # The visual shell happens to be an enemy scene; do not inherit enemy
    # defaults. Chapter instances will decide team, boss role, AI, and cell.
    for key, value in (("team", "0"), ("is_boss", "false"), ("has_convoy", "false"), ("drop_last_item", "false"),
                       ("position", "Vector2(0, 0)"), ("lv", str(int(record["level"]))), ("exp", "0")):
        out.field(key, value)
    for key in STAT_KEYS:
        out.field(key, str(int(record["stats"][key])))
    out.field("hp", str(int(record["stats"]["max_hp"])))
    out.field("inventory", _typed_array(item_type, inventory))
    out.field("current_weapon", "null")
    out.field("personal_skills", _skill_array(out, record["skills"], output))
    ranks = record.get("weapon_ranks", {})
    xp = record.get("weapon_xp", {})
    for kind in WEAPON_TYPES:
        out.field(f"rank_{kind}", str(RANKS[ranks.get(kind, "unusable")]))
    # Match Unit.get_weapon_xp(): omitted usable type starts at E (1 XP).
    out.field("weapon_xp", _int_dict(
        (str(i), xp.get(kind, 1)) for i, kind in enumerate(WEAPON_TYPES)
        if ranks.get(kind, "unusable") != "unusable"
    ))
    for key, value in (("talk", '""'), ("cmd", "0"), ("ai_mode", "0"), ("ai_alert_range", "4"), ("rescue", "false"), ("status", "0")):
        out.field(key, value)
    return out.render(f"[node name={_quoted(record['id'])} instance={shell}]")



def _atlas_catalog(repo_root: Path, relative: str) -> dict[str, list[int]]:
    """Resolve stable 图块ID metadata from one real atlas/source binding.

    This is a deliberately narrow reader of repository-owned literal native
    TileSet text, not a general .tres parser. No resource or script loads.
    """
    prefixes, suffix = RESOURCE_RULES["tilesets"]
    parts = _path_parts(relative)
    prefix = next((p for p in prefixes if parts[:len(p)] == p), None)
    if prefix is None:
        raise BuildError("chapter TileSet outside the permitted resource directories")
    path = _safe_file(repo_root, relative, suffix=suffix, prefix=prefix)
    with path.open("rb") as handle:
        raw = handle.read(MAX_TILESET_BYTES + 1)
    if len(raw) > MAX_TILESET_BYTES:
        raise BuildError(f"chapter TileSet too large: {relative}")
    text = raw.decode("utf-8").replace("\r\n", "\n")
    if not text.startswith('[gd_resource type="TileSet"') or text.count("\n[resource]\n") != 1:
        raise BuildError(f"unsupported TileSet text: {relative}")
    before, top = text.split("\n[resource]\n")
    atlas_heads = list(re.finditer(r'^\[sub_resource type="TileSetAtlasSource" id="([^"\n]+)"\]$', before, re.M))
    sources = list(re.finditer(r'^sources/.*$', top, re.M))
    source = re.fullmatch(r'sources/(\d+) = SubResource\("([^"\n]+)"\)', sources[0].group()) if len(sources) == 1 else None
    if len(atlas_heads) != 1 or source is None or atlas_heads[0].group(1) != source.group(2):
        raise BuildError(f"chapter TileSet must bind exactly one literal atlas source: {relative}")
    source_id = int(source.group(1))
    stable_layers = re.findall(r'^custom_data_layer_(\d+)/name = "图块ID"$', top, re.M)
    if len(stable_layers) != 1:
        raise BuildError(f"chapter TileSet needs one 图块ID layer: {relative}")
    layer = int(stable_layers[0])
    # Only read atlas-local properties, not arbitrary other subresources.
    atlas = before[atlas_heads[0].end():].split("\n[", 1)[0]
    slots = set(re.findall(r'^(\d+:\d+/\d+) = \d+$', atlas, re.M))
    catalog = {}
    for slot, x, y, alternative, literal in re.findall(
        rf'^((\d+):(\d+)/(\d+))/custom_data_{layer} = ("(?:[^"\\]|\\.)*")$', atlas, re.M
    ):
        try:
            tile_id = json.loads(literal)
        except ValueError as exc:
            raise BuildError(f"invalid tile ID literal in {relative}") from exc
        if not tile_id:
            continue
        if slot not in slots or tile_id in catalog:
            raise BuildError(f"unbound or ambiguous tile ID {tile_id!r} in {relative}")
        tile = [source_id, int(x), int(y), int(alternative)]
        if any(value > 2147483647 for value in tile):
            raise BuildError(f"tile coordinate or source exceeds native integer range: {tile_id!r}")
        catalog[tile_id] = tile
    if not catalog:
        raise BuildError(f"chapter TileSet contains no resolved stable tile IDs: {relative}")
    return catalog


def _chapter(record, registry, resources, output: Path, repo_root: Path, atlases: dict, *, campaign: bool = False) -> bytes:
    map_record = registry["maps"][record["map"]]
    tileset = resources["tilesets"][map_record["tileset"]]
    if tileset not in atlases:
        atlases[tileset] = _atlas_catalog(repo_root, tileset)
    catalog = atlases[tileset]
    try:
        cells = [[catalog[tile_id] for tile_id in row] for row in map_record["rows"]]
    except KeyError as exc:
        raise BuildError(f"validated tile ID no longer resolves in {tileset}: {exc}") from exc
    units = []
    for unit in record["units"]:
        placement = {
            "id": unit["id"],
            "scene_path": "res://" + (output / "characters" / f"{unit['character']}.tscn").as_posix(),
            "team": TEAM_IDS[unit["team"]],
            "cell": [int(x) for x in unit["cell"]],
            "hidden": unit.get("hidden", False),
        }
        # Standalone v1 packs retain the exact historical descriptor bytes.
        if campaign:
            placement["character"] = unit["character"]
        if "requires_recruited" in unit:
            placement["requires_recruited"] = unit["requires_recruited"]
        units.append(placement)
    descriptor = {
        "id": record["id"],
        "name": record["name"],
        "tileset": "res://" + tileset,
        "cells": cells,
        "units": units,
        "events": list(record["events"]),
        "objectives": dict(record["objectives"]),
    }
    for field in ("opening_dialogue", "ending_dialogue"):
        if field in record:
            descriptor[field] = record[field]
    return (json.dumps(descriptor, ensure_ascii=False, sort_keys=True, indent=2) + "\n").encode("utf-8")



def _event(record, resources) -> bytes:
    # New dictionaries keep the validated snapshot immutable. The runtime
    # receives no author-provided paths; only a manifest item alias becomes
    # the validated project-local template path.
    actions = []
    for original in record["actions"]:
        action = dict(original)
        if action["type"] == "give_item":
            alias = action.pop("item")
            action["item_path"] = "res://" + resources["items"][alias]
        actions.append(action)
    trigger = dict(record["trigger"])
    if trigger["type"] == "turn_start":
        trigger["turn"] = int(trigger["turn"])
    descriptor = {
        "id": record["id"],
        "once": record["once"],
        "trigger": trigger,
        "conditions": list(record["conditions"]),
        "actions": actions,
    }
    return (json.dumps(descriptor, ensure_ascii=False, sort_keys=True, indent=2) + "\n").encode("utf-8")


def _dialogue(record) -> bytes:
    # Preserve line order, speakers, and exact Unicode text, including escapes.
    return (json.dumps(record, ensure_ascii=False, sort_keys=True, indent=2) + "\n").encode("utf-8")


def _hash(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


def _marker(pack_id: str, files: dict[str, bytes], *, native: dict[str, str] | None = None) -> bytes:
    payload = {
        "format": FORMAT_VERSION,
        "pack_id": pack_id,
        "sha256": {path: _hash(data) for path, data in sorted(files.items())},
    }
    if native is not None:
        payload["format"] = RUNTIME_FORMAT_VERSION
        payload["native_sha256"] = native
    return (json.dumps(payload, ensure_ascii=False, sort_keys=True, indent=2) + "\n").encode("utf-8")


def render_pack(capture: dict, repo_root: Path | None = None, *, runtime: bool = False) -> dict[str, bytes]:
    """Return exact bytes from the validated snapshot, before touching outputs."""
    pack_id = capture["manifest"]["id"]
    if not ID_RE.fullmatch(pack_id):
        raise BuildError("invalid pack ID")
    _path_parts(pack_id)  # Also rules out Windows device names.
    campaign = capture["manifest"].get("campaign")
    if runtime and campaign is None:
        raise BuildError("runtime build requires a manifest campaign")
    output = (RUNTIME_OUTPUT_PREFIX if runtime else OUTPUT_PREFIX) / pack_id
    resources, registry = capture["resources"], capture["registry"]
    files = {}
    for ident, rec in sorted(registry["skills"].items()):
        files[f"skills/{ident}.tres"] = _skill(rec, resources)
    for ident, rec in sorted(registry["classes"].items()):
        files[f"classes/{ident}.tres"] = _class(rec, output)
    for ident, rec in sorted(registry["characters"].items()):
        files[f"characters/{ident}.tscn"] = _character(rec, resources, output)
    atlases = {}
    root = repo_root if repo_root is not None else Path(__file__).resolve().parents[2]
    for ident, rec in sorted(registry["chapters"].items()):
        files[f"chapters/{ident}.json"] = _chapter(rec, registry, resources, output, root, atlases, campaign=campaign is not None)
    for ident, rec in sorted(registry["events"].items()):
        files[f"events/{ident}.json"] = _event(rec, resources)
    for ident, rec in sorted(registry["dialogues"].items()):
        files[f"dialogues/{ident}.json"] = _dialogue(rec)
    if campaign is not None:
        descriptor = {"id": pack_id, "name": capture["manifest"]["name"], "chapters": list(campaign["chapters"])}
        files["campaign.json"] = (json.dumps(descriptor, ensure_ascii=False, sort_keys=True, indent=2) + "\n").encode("utf-8")
    try:
        native = native_dependencies(root) if runtime else None
    except ValueError as exc:
        raise BuildError(str(exc)) from exc
    files[RUNTIME_MARKER if runtime else MARKER] = _marker(pack_id, files, native=native)
    return files


def _checked_kind(path: Path) -> str:
    """Never traverse a pre-existing symlink, junction, or nonregular file."""
    try:
        metadata = path.lstat()
    except FileNotFoundError:
        return "missing"
    if stat.S_ISLNK(metadata.st_mode) or getattr(metadata, "st_file_attributes", 0) & 0x400:
        raise BuildError(f"unsafe symbolic link or reparse point: {path}")
    if stat.S_ISDIR(metadata.st_mode):
        return "directory"
    if stat.S_ISREG(metadata.st_mode):
        return "file"
    raise BuildError(f"unsafe nonregular path: {path}")


def _parent(repo_root: Path, *, create: bool, runtime: bool = False) -> Path | None:
    current = repo_root
    if _checked_kind(current) != "directory":
        raise BuildError("project root must be a real directory")
    prefix = RUNTIME_OUTPUT_PREFIX if runtime else OUTPUT_PREFIX
    for i, part in enumerate(prefix.parts):
        current /= part
        kind = _checked_kind(current)
        if kind == "missing":
            if not create:
                return None
            # tests/ must already belong to the repository.
            if i == 0 and not runtime:
                raise BuildError("project is missing its tests directory")
            current.mkdir()
        elif kind != "directory":
            raise BuildError(f"output parent is not a directory: {current}")
    return current


def _read_owned(directory: Path, pack_id: str, *, marker_name: str = MARKER) -> dict[str, bytes] | None:
    """Check marker and every existing path before permitting replacement."""
    kind = _checked_kind(directory)
    if kind == "missing":
        return None
    if kind != "directory":
        raise BuildError("output exists but is not a directory")
    marker_path = directory / marker_name
    if _checked_kind(marker_path) != "file":
        raise BuildError(f"output directory is not owned by this compiler: {directory}")
    if marker_path.stat().st_size > 1024 * 1024:
        raise BuildError("oversized output ownership marker")
    try:
        marker = json.loads(marker_path.read_text(encoding="utf-8"))
    except (ValueError, UnicodeError) as exc:
        raise BuildError("invalid output ownership marker") from exc
    # A v1 runtime marker remains valid ownership evidence for safe rebuild
    # after this identity-format upgrade. It is not a playable v2 marker.
    fields = {"format", "pack_id", "sha256"}
    if not isinstance(marker, dict) or marker.get("pack_id") != pack_id:
        raise BuildError("output ownership marker does not identify this pack/compiler")
    legacy = set(marker) == fields and marker.get("format") == FORMAT_VERSION
    current = (marker_name == RUNTIME_MARKER and set(marker) == fields | {"native_sha256"}
               and marker.get("format") == RUNTIME_FORMAT_VERSION
               and isinstance(marker.get("native_sha256"), dict))
    if not (legacy or current):
        raise BuildError("output ownership marker does not identify this pack/compiler")
    hashes = marker["sha256"]
    if not isinstance(hashes, dict) or len(hashes) > 2049:
        raise BuildError("invalid output ownership file list")
    files = {}
    expected = {marker_name}
    expected_dirs = set()
    for relative, digest in hashes.items():
        if not re.fullmatch(r"(?:skills|classes)/[a-z][a-z0-9_]{0,63}\.tres|characters/[a-z][a-z0-9_]{0,63}\.tscn|(?:chapters|events|dialogues)/[a-z][a-z0-9_]{0,63}\.json|campaign\.json", relative) or not isinstance(digest, str) or not re.fullmatch(r"[0-9a-f]{64}", digest):
            raise BuildError("unexpected output ownership file entry")
        expected.add(relative)
        if "/" in relative:
            expected_dirs.add(relative.split("/")[0])
    # Traverse only these known, flat generated subdirectories.
    for child in directory.iterdir():
        entry_kind = _checked_kind(child)
        relative = child.name
        if entry_kind == "directory" and relative in expected_dirs:
            for generated in child.iterdir():
                name = f"{relative}/{generated.name}"
                if _checked_kind(generated) != "file" or name not in expected:
                    raise BuildError(f"unknown output path; refusing to overwrite: {name}")
                if generated.stat().st_size > 4 * 1024 * 1024:
                    raise BuildError(f"oversized output file: {name}")
                files[name] = generated.read_bytes()
        elif entry_kind == "file" and relative in expected and relative in (marker_name, "campaign.json"):
            if child.stat().st_size > 4 * 1024 * 1024:
                raise BuildError(f"oversized output file: {relative}")
            files[relative] = child.read_bytes()
        else:
            raise BuildError(f"unknown output path; refusing to overwrite: {relative}")
    if set(files) != expected or any(_hash(files[name]) != digest for name, digest in hashes.items()):
        raise BuildError("generated output was changed or is incomplete; refusing replacement")
    return files


def _publish(parent: Path, pack_id: str, files: dict[str, bytes], *, marker_name: str = MARKER) -> bool:
    output = parent / pack_id
    lock = parent / f".{pack_id}.lock"
    # Serialize cooperating compiler invocations. Never remove a lock we
    # failed to create, even if it looks stale.
    try:
        lock.mkdir()
    except FileExistsError as exc:
        raise BuildError(f"another build or stale lock exists: {lock}") from exc
    stage = None
    preserve_backup = False
    try:
        previous = _read_owned(output, pack_id, marker_name=marker_name)
        if previous == files:
            return False
        stage = Path(tempfile.mkdtemp(prefix=f".{pack_id}.stage-", dir=str(parent)))
        payload = stage / "payload"
        payload.mkdir()
        for relative, data in files.items():
            target = payload / relative
            target.parent.mkdir(parents=True, exist_ok=True)
            with target.open("xb") as handle:
                handle.write(data)
        # Existing owned pack is renamed aside only after every new byte has
        # been written. New readers never see partial files in the final path.
        if previous is not None:
            output.rename(stage / "backup")
        try:
            if _checked_kind(output) != "missing":
                raise BuildError("unexpected output appeared during build")
            payload.rename(output)
        except (OSError, BuildError):
            if previous is not None:
                try:
                    if _checked_kind(output) != "missing":
                        raise BuildError("output changed during rollback")
                    (stage / "backup").rename(output)
                except (OSError, BuildError) as exc:
                    # Preserve the old output rather than deleting it.
                    preserve_backup = True
                    raise BuildError(f"could not restore old output; preserved at {stage / 'backup'}") from exc
            raise
        return True
    finally:
        if stage is not None and not preserve_backup:
            shutil.rmtree(stage)
        lock.rmdir()


def compile_pack(pack_dir: Path, repo_root: Path, *, check: bool = False, runtime: bool = False) -> tuple[Path, int, bool]:
    """Return (output dir, count of resources, changed). Raises on problems."""
    capture = {}
    issues = validate_pack(pack_dir, repo_root, capture=capture)
    if issues:
        lines = [f"{issue.code} {issue.file}#{issue.path or '/'}: {issue.message}" for issue in issues]
        raise BuildError("CONTENT VALIDATION FAILED\n" + "\n".join(lines))
    files = render_pack(capture, repo_root, runtime=runtime)
    pack_id = capture["manifest"]["id"]
    output = repo_root / (RUNTIME_OUTPUT_PREFIX if runtime else OUTPUT_PREFIX) / pack_id
    parent = _parent(repo_root, create=not check, runtime=runtime)
    marker_name = RUNTIME_MARKER if runtime else MARKER
    if check:
        if parent is None or _read_owned(output, pack_id, marker_name=marker_name) != files:
            raise BuildError("generated build missing or stale; run build.py without --check")
        return output, len(files) - 1, False
    return output, len(files) - 1, _publish(parent, pack_id, files, marker_name=marker_name)


def main(argv=None) -> int:
    repo_root = Path(__file__).resolve().parents[2]
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("pack", nargs="?", type=Path, default=repo_root / "examples/content/first_pack")
    parser.add_argument("--check", action="store_true", help="Compare generated bytes against owned output without writing")
    parser.add_argument("--runtime", action="store_true", help="Build campaign under content_runtime/<pack_id> (requires manifest campaign)")
    args = parser.parse_args(argv)
    try:
        output, count, changed = compile_pack(args.pack, repo_root, check=args.check, runtime=args.runtime)
    except (BuildError, InputError, OSError, UnicodeError) as exc:
        line = str(exc)
        if sys.stderr.encoding:
            line = line.encode(sys.stderr.encoding, errors="backslashreplace").decode(sys.stderr.encoding)
        print(line, file=sys.stderr)
        return 1
    print(f"CONTENT BUILD {'CHECK PASSED' if args.check else ('WRITTEN' if changed else 'UNCHANGED')}: {count} resources")
    print(output.relative_to(repo_root).as_posix())
    return 0


if __name__ == "__main__":
    if __package__:
        from .cli_io import configure_cli_streams
    else:
        from cli_io import configure_cli_streams

    configure_cli_streams()
    raise SystemExit(main())
