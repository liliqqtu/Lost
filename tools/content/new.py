#!/usr/bin/env python3
"""Create a new Lost authoring pack without modifying an existing pack."""
from __future__ import annotations

import argparse
import json
from pathlib import Path
import shutil
import tempfile
import sys

if __package__:
    from .validate import ID_RE, _path_parts, validate_pack
else:
    from validate import ID_RE, _path_parts, validate_pack


KINDS = ("characters", "classes", "skills", "maps", "chapters", "events", "dialogues")


def create_pack(repo_root: Path, parent: Path, pack_id: str, name: str,
                *, empty: bool = False) -> Path:
    """Create a fresh directory, validate before publishing, never replace another pack."""
    if not ID_RE.fullmatch(pack_id):
        raise ValueError("invalid pack ID: use lowercase letters, digits and underscore")
    _path_parts(pack_id)
    if not name.strip() or len(name) > 120:
        raise ValueError("pack name must contain 1–120 characters")
    # The caller chooses an existing directory; no implicit external path creation.
    parent = parent.absolute()
    if not parent.is_dir() or parent.is_symlink():
        raise ValueError("destination parent must be an existing real directory")
    target = parent / pack_id
    if target.exists() or target.is_symlink():
        raise FileExistsError(f"pack already exists: {target}")
    with tempfile.TemporaryDirectory(prefix=".lost-new-", dir=parent) as work:
        payload = Path(work) / "pack"
        if empty:
            payload.mkdir()
            manifest = {"schema_version": 1, "id": pack_id, "name": name,
                        "content": {kind: [] for kind in KINDS},
                        "resources": {"items": {}, "tilesets": {}}}
            for kind in KINDS:
                (payload / kind).mkdir()
        else:
            # The sample contains only original JSON, not binary assets or scripts.
            shutil.copytree(repo_root / "examples/content/first_pack", payload)
            manifest = json.loads((payload / "manifest.json").read_text(encoding="utf-8"))
            manifest["id"] = pack_id
            manifest["name"] = name
            manifest["campaign"] = {"chapters": ["first_watch"]}
        (payload / "manifest.json").write_text(
            json.dumps(manifest, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
        issues = validate_pack(payload, repo_root)
        if issues:
            raise ValueError("\n".join(f"{i.code} {i.file}#{i.path or '/'}: {i.message}" for i in issues))
        if target.exists() or target.is_symlink():
            raise FileExistsError(f"pack appeared during creation: {target}")
        # Rename within the same filesystem; destination was required to be absent.
        payload.rename(target)
    return target


def main(argv=None) -> int:
    root = Path(__file__).resolve().parents[2]
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("id")
    parser.add_argument("--name", help="display name (defaults to ID)")
    parser.add_argument("--parent", type=Path, default=root / "examples/content",
                        help="existing parent directory; default examples/content")
    parser.add_argument("--empty", action="store_true",
                        help="create an empty valid authoring manifest, without a campaign")
    args = parser.parse_args(argv)
    try:
        target = create_pack(root, args.parent, args.id, args.name or args.id, empty=args.empty)
    except (OSError, ValueError) as exc:
        print(f"CONTENT NEW FAILED: {exc}", file=sys.stderr)
        return 1
    print(f"CONTENT NEW PASSED: {target}")
    return 0


if __name__ == "__main__":
    if __package__:
        from .cli_io import configure_cli_streams
    else:
        from cli_io import configure_cli_streams

    configure_cli_streams()
    raise SystemExit(main())
