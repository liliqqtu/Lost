"""Conservative source fingerprint for independent authored campaigns.

Campaign snapshots store native item/unit references, so generated JSON alone
cannot identify compatible gameplay. Hash *all* native code/resource data in
the trusted engine source trees, not just the author's directly named aliases.
This includes dynamic lookups and transitive scene/script dependencies.
Keep the scope small enough for the runtime to recheck before checkpoint writes:
raw imported art/audio and Godot editor/cache metadata are not gameplay data.
"""
from __future__ import annotations

import hashlib
from pathlib import Path
import stat

ROOTS = ("assets", "data", "scene", "scripts", "themes")
ROOT_FILES = ("Global.gd", "default_bus_layout.tres")
SUFFIXES = frozenset((".gd", ".gdshader", ".gdshaderinc", ".tscn", ".tres", ".res", ".scn", ".json", ".cfg"))
MAX_FILES = 4096
MAX_BYTES = 32 * 1024 * 1024


def native_dependencies(repo_root: Path) -> dict[str, str]:
    """Return stable POSIX paths and exact SHA-256; never follow links."""
    hashes: dict[str, str] = {}

    def kind(path: Path) -> str:
        metadata = path.lstat()
        if stat.S_ISLNK(metadata.st_mode) or getattr(metadata, "st_file_attributes", 0) & 0x400:
            raise ValueError(f"unsafe native dependency path: {path}")
        if stat.S_ISREG(metadata.st_mode):
            return "file"
        if stat.S_ISDIR(metadata.st_mode):
            return "directory"
        raise ValueError(f"unsafe native dependency path: {path}")

    def add(path: Path) -> None:
        relative = path.relative_to(repo_root).as_posix()
        if len(relative) > 300 or any(c in relative for c in ("\\", ":")) or any(ord(c) < 32 or ord(c) == 127 for c in relative):
            raise ValueError(f"unsafe native dependency filename: {relative}")
        if len(hashes) >= MAX_FILES or path.stat().st_size > MAX_BYTES:
            raise ValueError(f"native dependency limit exceeded: {relative}")
        with path.open("rb") as f:
            hashes[relative] = hashlib.sha256(f.read(MAX_BYTES + 1)).hexdigest()

    def walk(directory: Path) -> None:
        for child in sorted(directory.iterdir()):
            # Ignored editor metadata and cache directories are not runtime inputs.
            if child.name.startswith("."):
                continue
            child_kind = kind(child)
            if child_kind == "directory":
                walk(child)
            elif child.suffix in SUFFIXES:
                add(child)

    for name in ROOTS:
        path = repo_root / name
        if not path.exists() and not path.is_symlink():
            continue  # Minimal compiler test fixtures may omit whole trees.
        if kind(path) != "directory":
            raise ValueError(f"native dependency root is not a directory: {name}")
        walk(path)
    for name in ROOT_FILES:
        path = repo_root / name
        if not path.exists() and not path.is_symlink():
            continue
        if kind(path) != "file":
            raise ValueError(f"native dependency is not a file: {name}")
        add(path)
    if not hashes:
        raise ValueError("no native gameplay dependencies found")
    return dict(sorted(hashes.items()))
