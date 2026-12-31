"""Build or verify a reproducible source-only Lost Creator ZIP. Never uploads."""
from __future__ import annotations

import argparse
import hashlib
import io
import json
from pathlib import Path
import stat
import subprocess
import sys
import tempfile
import zipfile

ROOT = Path(__file__).resolve().parents[2]
PREFIX = "LostCreator/"
# Every file is named. Never collect a tree, a runtime dependency closure, a
# workspace export, the Git history or a user's current campaign by wildcard.
FILES = (
    "LostCreator.cmd",
    *(f"schemas/{kind}.schema.json" for kind in
      ("manifest", "character", "class", "skill", "map", "chapter", "event", "dialogue")),
    *(f"tools/content/{name}.py" for name in
      ("build", "campaign", "cli_io", "media", "native_identity", "new", "preview", "registry", "semantic", "validate")),
    "tools/content/requirements.txt",
    *(f"tools/creator/{name}.py" for name in ("app", "assets", "editor", "sources", "workshop")),
    *(f"tools/creator/web/{name}" for name in
      ("index.html", "app.js", "style.css", "editor.css", "seize.js", "editor.js", "media.css", "media.js", "ridge.svg")),
)
FIRST = "examples/content/first_pack/"
EXAMPLE = ("manifest", "characters/guard", "characters/lin", "classes/road_warden", "skills/resolve",
           "chapters/first_watch", "maps/roadside", "dialogues/watch_warning", "events/watch_reinforcement")
KIT = "tools/release/kit/"
REVIEW = "内部审阅候选包 · 未获发布确认。MIT 为拟采用的代码许可。署名和非代码材料的授权范围待确认。"


def text_file(path):
    current = ROOT
    for part in Path(path).parts:
        if part in (".", "..") or not part or part != Path(part).name:
            raise ValueError(f"unsafe name: {path}")
        current /= part
        st = current.lstat()
        if stat.S_ISLNK(st.st_mode) or getattr(st, "st_file_attributes", 0) & 0x400:
            raise ValueError(f"link refused: {current}")
    if not stat.S_ISREG(st.st_mode) or st.st_size > 1024 * 1024:
        raise ValueError(f"not a small regular source file: {path}")
    s = current.read_text(encoding="utf-8")
    if "\0" in s:
        raise ValueError(f"binary input refused: {path}")
    return s


def encode_json(data):
    return json.dumps(data, sort_keys=True, indent=2, ensure_ascii=False) + "\n"


def catalog():
    # Authoring-only literal metadata. Never read the legacy .tres, ROM,
    # texture or item tables. This catalog is not a playable Godot project.
    source = json.loads(text_file(KIT + "catalog.json"))
    entries = {}
    for alias, kind in source["items"].items():
        if (alias, kind) not in {("weapon_iron_sword", "Weapon"), ("consumable_potion", "Consumable")}:
            raise ValueError("unknown reference item")
        entries[f"data/items/{alias}.tres"] = (
            f'[gd_resource type="Resource" script_class="{kind}" format=3]\n\n[resource]\n')
    tiles = ['[gd_resource type="TileSet" format=3]', '', '[sub_resource type="TileSetAtlasSource" id="Palette"]']
    for key, name in source["tiles"].items():
        x, y = map(int, key.split("_"))
        slot = f"{x}:{y}/0"
        tiles.extend([f"{slot} = 0", f'{slot}/custom_data_0 = "{name}"',
                      f'{slot}/custom_data_1 = "fe8_fort_{key}"'])
    tiles.extend(['', '[resource]', 'custom_data_layer_0/name = "Name"',
                  'custom_data_layer_1/name = "图块ID"', 'sources/0 = SubResource("Palette")', ''])
    entries["data/terrain/chapter_2_tileset.tres"] = "\n".join(tiles)
    return entries


def sources():
    result = {name: text_file(name) for name in FILES}
    result["AUTHORING_ONLY"] = "Lost Creator · local authoring without game runtime\n"
    result["README.md"] = text_file(KIT + "README.md")
    result["NOTICE.txt"] = text_file(KIT + "NOTICE.txt")
    result["LICENSE-MIT.template"] = text_file(KIT + "LICENSE-MIT.template")
    result.update(catalog())
    for name in EXAMPLE:
        part = name + ".json"
        data = json.loads(text_file(FIRST + part))
        if name == "manifest":
            data["name"] = "最小模板"
            data["id"] = "starter"
            data["resources"]["items"]["vulnerary"] = "data/items/consumable_potion.tres"
        result[FIRST + part] = encode_json(data)
        if name == "manifest":
            data.update(id="demo", name="渡口演练", campaign={"chapters": ["first_watch"]})
        result["examples/content/demo/" + part] = encode_json(data)
    return {name: value.encode("utf-8") for name, value in result.items()}


def digest(data):
    return hashlib.sha256(data).hexdigest()


def checksums(files):
    return "".join(f"{digest(files[name])}  {name}\n" for name in sorted(files)).encode()


def approval_record():
    record = json.loads(text_file("tools/release/approval.json"))
    if not isinstance(record, dict):
        raise ValueError("审批记录必须为 JSON 对象")
    return record


def finalized(files, approval):
    # Confirm every reviewed byte, including template, docs, demo and artwork.
    expected = digest(checksums(files))
    failures = []
    holder = approval.get("copyright_holder")
    notice = approval.get("noncode_notice")
    year = approval.get("year")
    if approval.get("code_license") != "MIT" or type(year) is not int or not 1900 <= year <= 9999:
        failures.append("MIT 年份或许可选择无效")
    placeholders = {"待确认", "暂不确定", "tbd", "todo", "pending", "<copyright holder>", "null"}
    if (not isinstance(holder, str) or not holder.strip() or not holder.isprintable()
            or holder.strip().lower() in placeholders):
        failures.append("MIT 版权署名待确认")
    if not isinstance(notice, str) or not notice.strip() or notice.strip().lower() in placeholders:
        failures.append("文档、插图和示例的分发说明待确认")
    if approval.get("reviewed_payload_sha256") != expected:
        failures.append("当前载荷尚未核对，或复核后文件已变化")
    if failures:
        raise ValueError("；".join(failures))
    template = files["LICENSE-MIT.template"].decode()
    copyright_line = "Copyright (c) <YEAR> <COPYRIGHT HOLDER>"
    if (copyright_line not in template.splitlines() or template.count("<YEAR>") != 1
            or template.count("<COPYRIGHT HOLDER>") != 1):
        raise ValueError("MIT 模板缺少标准署名行或含重复占位符")
    rendered = template.replace(copyright_line, f"Copyright (c) {year} {holder}")
    if "<YEAR>" in rendered or "<COPYRIGHT HOLDER>" in rendered:
        raise ValueError("MIT 署名含未替换的占位符")
    del files["LICENSE-MIT.template"]
    files["LICENSE"] = rendered.encode()
    files["NOTICE.txt"] += ("\n代码许可见 LICENSE。\n" + notice + "\n").encode()
    # Bind the actual LICENSE and NOTICE bytes, including approval-only fields.
    return digest(checksums(files))


def build(public=False):
    files = sources()
    fingerprint = digest(checksums(files))
    if public:
        approval = approval_record()
        if finalized(files, approval) != approval.get("reviewed_final_sha256"):
            raise ValueError("最终许可和文件尚未复核或已变化，请用 --review-notices 检查")
    else:
        files["NOTICE.txt"] += ("\n" + REVIEW + "\n").encode()
    files["SHA256SUMS"] = checksums(files)
    stream = io.BytesIO()
    # Stored (no compression) for byte-for-byte builds across zlib versions.
    with zipfile.ZipFile(stream, "w") as archive:
        for name, body in sorted(files.items()):
            item = zipfile.ZipInfo(PREFIX + name, date_time=(2000, 1, 1, 0, 0, 0))
            item.create_system = 3
            item.external_attr = 0o100644 << 16
            archive.writestr(item, body)
    return stream.getvalue(), fingerprint, len(files)


def verify(data, public=False):
    expected, _, _ = build(public)
    if data != expected:
        raise ValueError("ZIP 与当前清单不一致或含额外内容")
    with tempfile.TemporaryDirectory(prefix="lost-kit-check-") as tmp:
        # Unpack only the byte-exact, locally reconstructed archive.
        with zipfile.ZipFile(io.BytesIO(expected)) as archive:
            archive.extractall(tmp)
        directory = Path(tmp) / PREFIX
        for args in (["tools/content/validate.py", "examples/content/demo"],
                     ["tools/content/new.py", "verify_trial", "--name", "独立校验"],
                     ["tools/content/validate.py", "examples/content/verify_trial"]):
            subprocess.run([sys.executable, "-B", "-E", *args], cwd=directory, check=True)
        # Exercise the actual imported workshop from the ZIP, excluding the
        # development checkout from sys.path.
        probe = """
from pathlib import Path
from tools.creator.app import Workshop, LocalServer
from tools.creator.editor import edit
from tools.creator.assets import update
app = Workshop(Path.cwd())
if not app.authoring_only or app.engine:
    raise RuntimeError("unexpected runtime mode")
view = edit(app, dict(action="map", folder="demo", chapter="first_watch"))
if view["png"] or len(view["tiles"]) < 2:
    raise RuntimeError("invalid palette")
update(app, dict(action="media", folder="demo"))
app._run("test", "verify_trial", "", "")
if not app.status().get("ok"):
    raise RuntimeError(app.status())
"""
        subprocess.run([sys.executable, "-B", "-E", "-c", probe], cwd=directory, check=True)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    mode = parser.add_mutually_exclusive_group(required=True)
    mode.add_argument("--out", type=Path, help="new ZIP path outside this working tree")
    mode.add_argument("--verify", type=Path, help="compare to local source, then smoke-test in isolation")
    mode.add_argument("--check", action="store_true", help="verify entirely in memory and a temporary directory")
    mode.add_argument("--review-notices", action="store_true", help="preview final terms and hash without a ZIP")
    parser.add_argument("--public", action="store_true", help="require approved inputs and final notices")
    args = parser.parse_args()
    try:
        if args.review_notices:
            if args.public:
                parser.error("review notices separately from --public")
            files = sources()
            final = finalized(files, approval_record())
            print(files["LICENSE"].decode(), files["NOTICE.txt"].decode(), sep="\n")
            print("reviewed_final_sha256:", final)
            return 0
        data, fingerprint, count = build(args.public)
        if args.verify:
            data = args.verify.read_bytes()
        verify(data, args.public)
        if args.out:
            if args.out.resolve().is_relative_to(ROOT):
                raise ValueError("请将发行产物写到仓库外的新文件")
            with args.out.open("xb") as stream:
                stream.write(data)
        print("PUBLIC" if args.public else "REVIEW ONLY", "files:", count)
        print("reviewed_payload_sha256:", fingerprint)
        print("ZIP SHA256:", digest(data))
    except (ValueError, OSError, subprocess.CalledProcessError) as exc:
        print(f"BLOCKED: {exc}", file=sys.stderr)
        return 2
    return 0


if __name__ == "__main__":
    sys.exit(main())
