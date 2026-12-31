"""Bounded snapshots and independent copies of authored campaigns."""
from __future__ import annotations

import json
from pathlib import Path
import tempfile

from tools.content import media
from tools.content.registry import KINDS
from tools.content.validate import (ID_RE, MAX_CONTENT_FILES, MAX_JSON_BYTES, MAX_TOTAL_JSON_BYTES,
                                    _read_json, _safe_file, validate_pack)

CONFLICT = "源文件已被其他窗口或 AI 修改。未覆盖新内容，请重新加载后再编辑。"


def snapshot(pack):
    """Only manifest-listed JSON, never a recursive copy of a user directory."""
    path = _safe_file(pack, "manifest.json", suffix=".json")
    manifest = _read_json(path)
    content = manifest["content"]
    with path.open("rb") as stream:
        files = {"manifest.json": stream.read(MAX_JSON_BYTES + 1)}
    if len(files["manifest.json"]) > MAX_JSON_BYTES:
        raise ValueError("战役清单过大")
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


def _check_campaign(pack, repo):
    issues = validate_pack(pack, repo)
    if issues:
        raise ValueError("\n".join(f"{i.code} {i.file}#{i.path or '/'}: {i.message}" for i in issues[:12]))


def duplicate_campaign(repo: Path, source: Path, key: str, title: str) -> Path:
    """Publish a self-contained copy only after JSON and bound media validate."""
    if not ID_RE.fullmatch(key):
        raise ValueError("战役 ID 无效。")
    target = source.parent / key
    if target.exists() or target.is_symlink():
        raise FileExistsError("同名目录已存在。")
    _check_campaign(source, repo)
    files = snapshot(source)
    manifest = json.loads(files["manifest.json"])
    if "campaign" not in manifest or manifest["id"] == key:
        raise ValueError("请复制独立战役，并选择新的 ID。")
    manifest.update(id=key, name=title)
    with tempfile.TemporaryDirectory(prefix=".lost-copy-", dir=source.parent) as temp:
        payload = Path(temp) / "pack"
        payload.mkdir()
        for relative, body in files.items():
            dest = payload / relative
            dest.parent.mkdir(parents=True, exist_ok=True)
            if relative == "manifest.json":
                body = (json.dumps(manifest, ensure_ascii=False, indent=2) + "\n").encode()
            dest.write_bytes(body)

        # Resolve slot names against the staged JSON. Copy only referenced
        # blobs, preserving the exact credits and leaving stale media behind.
        _, slots = media.catalog(payload, repo)
        _, blobs, version = media.load(source, slots)
        if version:
            root = payload / "media"
            root.mkdir()
            (root / ".gdignore").touch()
            with _safe_file(source / "media", "pack.json", suffix=".json").open("rb") as stream:
                raw = stream.read(media.MAX_INDEX + 1)
            if media.digest(raw) != version:
                raise ValueError(CONFLICT)
            (root / "pack.json").write_bytes(raw)
            for name, body in blobs.items():
                (root / name).write_bytes(body)
        del blobs
        _check_campaign(payload, repo)
        if snapshot(source) != files or media.load(source, slots)[2] != version:
            raise ValueError(CONFLICT)
        if target.exists() or target.is_symlink():
            raise FileExistsError("复制期间出现同名目录，未覆盖。")
        payload.rename(target)
    return target
