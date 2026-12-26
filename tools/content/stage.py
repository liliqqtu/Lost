#!/usr/bin/env python3
"""Stage a separate LOCAL Godot campaign project for export testing.

The repository includes third-party assets. This tool does not grant rights,
publish, or distribute the result. Use only on a trusted local checkout.
"""
from __future__ import annotations

import argparse
import json
import os
from pathlib import Path
import re
import shutil
import sys
import tempfile

if __package__:
    from .campaign import prepare, RUNTIME_ROOT, SCENE
    from .build import BuildError, RUNTIME_MARKER
    from .native_identity import native_dependencies
    from .validate import InputError
else:
    from campaign import prepare, RUNTIME_ROOT, SCENE
    from build import BuildError, RUNTIME_MARKER
    from native_identity import native_dependencies
    from validate import InputError

SOURCE_DIRS = ("assets", "data", "scene", "scripts", "themes")
SOURCE_FILES = ("Global.gd", "Global.gd.uid", "default_bus_layout.tres", "icon.svg", "icon.svg.import")


def _set_property(text: str, section: str, key: str, value: str) -> str:
    """Edit a single project setting, refusing ambiguous duplicate sections/keys."""
    match = list(re.finditer(rf"^\[{re.escape(section)}\]$", text, re.M))
    if not match:
        return text.rstrip() + f"\n\n[{section}]\n\n{key}={value}\n"
    if len(match) != 1:
        raise ValueError(f"ambiguous project section {section}")
    start = match[0].end()
    following = re.search(r"^\[.+\]$", text[start:], re.M)
    end = start + following.start() if following else len(text)
    piece = text[start:end]
    pattern = rf"^{re.escape(key)}=.*$"
    count = len(re.findall(pattern, piece, re.M))
    if count > 1:
        raise ValueError(f"ambiguous project key {section}/{key}")
    if count:
        piece = re.sub(pattern, lambda _: f"{key}={value}", piece, flags=re.M)
    else:
        piece = piece.rstrip() + f"\n{key}={value}\n\n"
    return text[:start] + piece + text[end:]


def project_config(source: str, pack_id: str) -> str:
    for section, key, value in (
        ("application", "config/name", json.dumps("Lost Content " + pack_id)),
        ("application", "run/main_scene", json.dumps(SCENE)),
        ("application", "config/use_custom_user_dir", "true"),
        ("application", "config/custom_user_dir_name", json.dumps("LostContent_" + pack_id)),
        # Generated resource hashes are exact bytes; keep Godot text resources
        # in the staged export rather than converting them to binary resources.
        ("editor", "export/convert_text_resources_to_binary", "false"),
        ("content", "default_pack", json.dumps(pack_id)),
    ):
        source = _set_property(source, section, key, value)
    return source


def export_presets(linux_template: Path | None = None, windows_template: Path | None = None) -> str:
    presets = []
    for i, (name, platform, suffix, template) in enumerate((
        ("Content Linux", "Linux", ".x86_64", linux_template),
        ("Content Windows", "Windows Desktop", ".exe", windows_template),
    )):
        template_text = json.dumps(str(template.absolute()) if template else "")
        if template is not None and not template.is_file():
            raise ValueError(f"missing export template: {template}")
        presets.append(f'''[preset.{i}]
name="{name}"
platform="{platform}"
runnable=true
dedicated_server=false
custom_features=""
export_filter="all_resources"
include_filter="content_runtime/*/*.json,content_runtime/*/*/*.json,themes/*/theme.cfg,assets/*.json,assets/*.cfg,data/*.json,data/*.cfg,scene/*.json,scene/*.cfg,scripts/*.json,scripts/*.cfg,themes/*.json,themes/*.cfg,data/terrain/tileset_catalog.json,assets/audio/audio_index.json,assets/fonts/fusion/OFL.txt,assets/fonts/fusion/LICENSES/*/*.txt"
exclude_filter="tests/*,tools/*,docs/*,examples/*"
export_path="local_export{suffix}"
patches=PackedStringArray()
encrypt_pck=false
encrypt_directory=false
; Keep exact source bytes for native gameplay integrity checks. This is a
; local authoring export, not code obfuscation or DRM.
script_export_mode=0

[preset.{i}.options]
custom_template/debug=""
custom_template/release={template_text}
binary_format/architecture="x86_64"
binary_format/embed_pck=false
texture_format/s3tc_bptc=true
texture_format/etc2_astc=false
application/modify_resources=false
codesign/enable=false
''')
    return "\n".join(presets)


def _copy_tree(source: Path, target: Path):
    if source.is_symlink() or not source.is_dir():
        raise ValueError(f"invalid source directory: {source}")
    for path in source.rglob("*"):
        if path.is_symlink() or not (path.is_file() or path.is_dir()):
            raise ValueError(f"unsafe source path: {path}")
    shutil.copytree(source, target)


def stage(repo: Path, pack: Path, output: Path, *, linux_template=None, windows_template=None) -> Path:
    output = output.absolute()
    if output.exists() or output.is_symlink():
        raise FileExistsError(f"stage already exists: {output}")
    if not output.parent.is_dir() or output.parent.is_symlink():
        raise ValueError("stage parent must be an existing real directory")
    # Path.absolute() intentionally preserves ".."; canonicalize the existing
    # parent before checking containment, without following a destination link.
    output = output.parent.resolve() / output.name
    if output.is_relative_to(repo.resolve()):
        raise ValueError("stage outside the original Godot project to avoid recursive import")
    pack_id = prepare(pack, repo)
    if not (repo / SCENE.removeprefix("res://")).is_file():
        raise BuildError("campaign entry not installed")
    with tempfile.TemporaryDirectory(prefix=".lost-stage-", dir=output.parent) as temp:
        payload = Path(temp) / "project"
        payload.mkdir()
        for directory in SOURCE_DIRS:
            _copy_tree(repo / directory, payload / directory)
        for filename in SOURCE_FILES:
            source = repo / filename
            if source.is_symlink() or not source.is_file():
                raise ValueError(f"invalid source file: {source}")
            shutil.copy2(source, payload / filename)
        generated = payload / RUNTIME_ROOT / pack_id
        generated.parent.mkdir()
        _copy_tree(repo / RUNTIME_ROOT / pack_id, generated)
        marker = json.loads((generated / RUNTIME_MARKER).read_text(encoding="utf-8"))
        if marker.get("format") != 2 or marker.get("native_sha256") != native_dependencies(payload):
            raise BuildError("staged native gameplay dependencies differ from compiled campaign")
        config = (repo / "project.godot").read_text(encoding="utf-8")
        (payload / "project.godot").write_text(project_config(config, pack_id), encoding="utf-8")
        (payload / "export_presets.cfg").write_text(
            export_presets(linux_template, windows_template), encoding="utf-8")
        (payload / "LOCAL-EXPORT-NOTICE.txt").write_text(
            "Private local export test only. Existing third-party assets may be restricted. "
            "Do not distribute until code and asset permissions are independently resolved.\n",
            encoding="utf-8")
        if output.exists() or output.is_symlink():
            raise FileExistsError(f"stage appeared concurrently: {output}")
        payload.rename(output)
    return output


def main(argv=None):
    repo = Path(__file__).resolve().parents[2]
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("pack", type=Path)
    p.add_argument("output", type=Path, help="new directory outside original project")
    p.add_argument("--acknowledge-local-assets", action="store_true",
                   help="acknowledge assets may be restricted; local staging only")
    p.add_argument("--linux-template", type=Path)
    p.add_argument("--windows-template", type=Path)
    args = p.parse_args(argv)
    if not args.acknowledge_local_assets:
        p.error("local asset notice must be acknowledged before staging")
    try:
        out = stage(repo, args.pack, args.output,
                    linux_template=args.linux_template, windows_template=args.windows_template)
        print(f"CONTENT STAGE PASSED: {out}")
        return 0
    except (BuildError, InputError, OSError, ValueError) as exc:
        print(f"CONTENT STAGE FAILED: {exc}", file=sys.stderr)
        return 1


if __name__ == "__main__":
    if __package__:
        from .cli_io import configure_cli_streams
    else:
        from cli_io import configure_cli_streams

    configure_cli_streams()
    raise SystemExit(main())
