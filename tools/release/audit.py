"""Inventory the local Git distribution surface without copying any assets."""
from __future__ import annotations

import argparse
import collections
import csv
import hashlib
import json
from pathlib import Path
import stat
import subprocess
import sys

ROOT = Path(__file__).resolve().parents[2]
BINARY = {".exe", ".dll", ".apk", ".pck", ".aab", ".so", ".jar", ".dylib", ".bin"}
ARCHIVES = {".zip", ".7z", ".rar", ".gz", ".tar", ".xz"}
MEDIA = {".png", ".jpg", ".jpeg", ".webp", ".bmp", ".svg", ".gif", ".mp4", ".webm", ".mov",
         ".mp3", ".ogg", ".wav", ".flac", ".opus", ".ttf", ".otf", ".woff", ".woff2", ".fnt"}
PRIVATE = {".pem", ".pfx", ".p12", ".jks", ".keystore", ".key", ".gba", ".gb", ".nds", ".sav"}


def group(path):
    lower = path.lower()
    suffix = Path(lower).suffix
    if suffix in PRIVATE or Path(lower).name.startswith(".env") or lower.startswith((".godot/", "tests/.runtime_saves/", "content_runtime/")):
        return "never_ship"
    if suffix in BINARY:
        return "binaries"
    if suffix in ARCHIVES:
        return "archives"
    if suffix in {".import", ".uid"}:
        return "godot_metadata"
    if lower.startswith("tools/raw_assets/"):
        return "raw_sources"
    if lower.startswith("assets/fonts/fusion/"):
        return "fusion_fonts" if suffix in MEDIA else "fusion_notices"
    if lower.startswith("assets/fonts/"):
        return "other_fonts"
    if lower.startswith("data/items/fe8/"):
        return "fe8_item_data"
    if lower.startswith("assets/graphics/item icons/fe8/"):
        return "rom_icons"
    if lower.startswith("assets/battle_animations/"):
        if lower.endswith("/credits.txt"):
            return "animation_credits"
        return "battle_art" if suffix in MEDIA else "animation_data"
    if lower.startswith("assets/graphics/"):
        return "graphics/" + path.split("/")[2]
    if lower.startswith("assets/audio/"):
        return "audio/" + path.split("/")[2] if suffix in MEDIA else "audio_metadata"
    if suffix in MEDIA or lower.startswith("assets/"):
        return "other_media"
    if lower.startswith(("data/story/", "docs/story/")):
        return "story"
    if lower.startswith("examples/"):
        return "examples"
    if suffix in {".gd", ".py", ".js", ".html", ".css", ".ps1", ".cmd", ".gdshader", ".gdshaderinc"}:
        return "code"
    return "other_data_and_docs"


def git(*args):
    return subprocess.check_output(["git", "-C", str(ROOT), *args])


def inventory():
    tracked = set(git("ls-files", "-z", "--cached").decode().strip("\0").split("\0"))
    extras = set(git("ls-files", "-z", "--others", "--exclude-standard").decode().strip("\0").split("\0"))
    entries = []
    # Reject symlink ancestors too. Avoid resolving any untrusted path outside the tree.
    checked = {ROOT}
    for name in sorted((tracked | extras) - {""}):
        path = ROOT / name
        item = dict(path=name, tracked=name in tracked, group=group(name))
        try:
            for folder in reversed(path.parents):
                if not folder.is_relative_to(ROOT) or folder in checked:
                    continue
                st = folder.lstat()
                if not stat.S_ISDIR(st.st_mode) or getattr(st, "st_file_attributes", 0) & 0x400:
                    raise ValueError("unsafe ancestor")
                checked.add(folder)
            st = path.lstat()
            if not stat.S_ISREG(st.st_mode) or getattr(st, "st_file_attributes", 0) & 0x400:
                raise ValueError("not a regular file")
            with path.open("rb") as stream:
                item.update(bytes=st.st_size, sha256=hashlib.file_digest(stream, "sha256").hexdigest())
        except (OSError, ValueError) as exc:
            item.update(error=type(exc).__name__, group="unreadable")
        entries.append(item)
    return entries


def summary(entries):
    counts = collections.Counter(e["group"] for e in entries)
    return dict(head=git("rev-parse", "HEAD").decode().strip(), files=len(entries),
                tracked=sum(e["tracked"] for e in entries), bytes=sum(e.get("bytes", 0) for e in entries),
                root_license_present=(ROOT / "LICENSE").is_file(), counts=dict(sorted(counts.items())))


def ledger_rows(entries):
    """Review by file, preserving duplicate paths and protecting spreadsheet cells."""
    yield ("文件路径", "类别", "已跟踪", "字节数", "SHA256", "同内容文件数", "核查线索",
           "来源链接", "权利人", "许可证", "商用与修改范围", "署名要求", "证据位置", "处理状态")
    counts = collections.Counter(e["sha256"] for e in entries if "sha256" in e)
    hints = {"rom_icons": "docs/fe8_item_catalog.md", "fe8_item_data": "docs/fe8_item_catalog.md",
             "battle_art": "docs/assets.md 与对应 CREDITS.txt", "fusion_fonts": "assets/fonts/fusion/LICENSES",
             "fusion_notices": "assets/fonts/fusion/OFL.txt", "raw_sources": "核查原文件及上游来源"}
    for e in entries:
        group_name = e["group"]
        sha = e.get("sha256", "")
        name = e["path"]
        if name.lstrip().startswith(("=", "+", "-", "@")) or name.startswith(("\t", "\r", "\n")):
            name = "'" + name
        state = "排除" if group_name in {"never_ship", "unreadable", "rom_icons", "raw_sources", "binaries"} else "待核"
        hint = hints.get(group_name, "docs/assets.md" if group_name.startswith("graphics/") else "")
        yield (name, group_name, "是" if e["tracked"] else "否", e.get("bytes", ""), sha,
               counts[sha], hint, "", "", "", "", "", "", state)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--out", type=Path, required=True, help="new local report, outside the repository")
    parser.add_argument("--ledger", type=Path, help="optional new UTF-8 CSV for rights review")
    args = parser.parse_args()
    paths = [p.resolve() for p in (args.out, args.ledger) if p]
    if len(set(paths)) != len(paths) or any(p.exists() or p.is_relative_to(ROOT) for p in paths):
        parser.error("use distinct new files outside the repository")
    entries = inventory()
    totals = summary(entries)
    counts = totals["counts"]
    totals["status"] = "REVIEW_REQUIRED"
    with args.out.open("x", encoding="utf-8", newline="\n") as f:
        json.dump(dict(summary=totals, files=entries), f, ensure_ascii=False, indent=2)
        f.write("\n")
    if args.ledger:
        with args.ledger.open("x", encoding="utf-8-sig", newline="") as f:
            csv.writer(f).writerows(ledger_rows(entries))
    print(json.dumps(totals, ensure_ascii=False, indent=2))
    # This is an inventory, never an authorization to redistribute the tree.
    return 2 if counts.get("never_ship") or counts.get("unreadable") else 0


if __name__ == "__main__":
    sys.exit(main())
