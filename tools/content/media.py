"""Optional, non-gameplay campaign media. Only validated PNG and PCM bytes reach Godot."""
from __future__ import annotations

import contextlib
import hashlib
import io
import json
import os
from pathlib import Path
import re
import struct
import tempfile
import zipfile
import zlib

if __package__:
    from .build import _atlas_catalog
    from .validate import _read_json, _safe_file, _reject_duplicate_keys, ID_RE
else:
    from build import _atlas_catalog
    from validate import _read_json, _safe_file, _reject_duplicate_keys, ID_RE

SCENE = "res://addons/lost_media/campaign.tscn"
MAX_FILE = 16 * 1024 * 1024
MAX_TOTAL = 64 * 1024 * 1024
MAX_ARCHIVE = MAX_TOTAL + 512 * 1024
MAX_INDEX = 192 * 1024
MAX_SLOTS = 256
AUDIO = {"title_music": "标题音乐", "player_music": "我军回合", "enemy_music": "敌军回合",
         "ally_music": "友军回合", "victory_music": "胜利音乐", "phase_sound": "回合切换",
         "cursor_sound": "地图光标", "confirm_sound": "确认操作"}


def digest(data):
    return hashlib.sha256(data).hexdigest()


def catalog(pack, repo):
    manifest = _read_json(_safe_file(pack, "manifest.json", suffix=".json"))
    slots = {"cover": {"name": "战役封面", "size": [240, 160]}}
    for key, name in AUDIO.items():
        slots[key] = dict(name=name, seconds=10 if key.endswith("_sound") else 300)
    for kind, prefix, size in [("chapters", "backdrop", [240, 160]), ("characters", "portrait", [96, 80])]:
        for relative in manifest["content"][kind]:
            record = _read_json(_safe_file(pack, relative, suffix=".json"))
            if not ID_RE.fullmatch(record["id"]):
                raise ValueError("无效章节或角色 ID")
            slots[prefix+"."+record["id"]] = dict(name=record["name"], size=size)
    used = set()
    for alias, relative in manifest["resources"]["tilesets"].items():
        if relative in used:
            continue
        used.add(relative)
        _atlas_catalog(repo, relative)
        text = (repo / relative).read_text(encoding="utf-8")
        match = re.search(r'^\[ext_resource type="Texture2D" [^\n]*?path="res://(assets/graphics/Tilesets/[^"]+\.png)"', text, re.M)
        if match:
            texture = _safe_file(repo, match[1], suffix=".png", prefix=("assets", "graphics", "Tilesets"))
            with texture.open("rb") as f:
                width, height = struct.unpack(">II", f.read(24)[16:24])
            slots["atlas."+alias] = dict(name=alias, size=[width, height], path="res://"+relative)
    return manifest["id"], slots


def validate_png(data, size):
    if not data.startswith(b"\x89PNG\r\n\x1a\n"):
        raise ValueError("请导入 PNG 图片")
    pos = 8
    packed = bytearray()
    channels = 0
    while pos + 12 <= len(data):
        n, tag = struct.unpack_from(">I4s", data, pos)
        chunk = data[pos+8:pos+8+n]
        pos += 12+n
        if pos > len(data) or zlib.crc32(tag+chunk) != struct.unpack_from(">I", data, pos-4)[0]:
            raise ValueError("PNG 数据损坏")
        if tag == b"IHDR" and not channels and n == 13 and pos == 33:
            w, h, depth, kind, compression, filt, interlace = struct.unpack(">IIBBBBB", chunk)
            if [w,h] != size or depth != 8 or kind not in (2,6) or compression or filt or interlace or w*h > 4194304:
                raise ValueError(f"需要 {size[0]}×{size[1]} 的 8 位 RGB/RGBA PNG")
            channels = 3 if kind == 2 else 4
        elif tag == b"IDAT" and channels:
            packed.extend(chunk)
        elif tag == b"IEND" and n == 0 and pos == len(data) and channels and packed:
            stride = 1 + w * channels
            decoder = zlib.decompressobj()
            try:
                pixels = decoder.decompress(packed, stride*h+1)
            except zlib.error as exc:
                raise ValueError("PNG 解码失败") from exc
            if len(pixels) != stride*h or not decoder.eof or decoder.unused_data or max(pixels[::stride]) > 4:
                raise ValueError("PNG 像素数据不完整")
            return
        elif not channels or tag not in (b"sRGB", b"gAMA", b"pHYs", b"cHRM"):
            raise ValueError("仅支持普通静态 PNG，请通过工坊重新导入")
    raise ValueError("PNG 文件不完整")


def validate_wave(data, seconds):
    if len(data) <= 44:
        raise ValueError("音频文件为空")
    fmt = struct.unpack_from("<4sI4s4sIHHIIHH4sI", data)
    rate, channels = fmt[7], fmt[6]
    if (channels not in (1, 2) or rate not in (22050, 44100, 48000) or
            fmt != (b"RIFF", len(data)-8, b"WAVE", b"fmt ", 16, 1, channels, rate,
                    2*rate*channels, 2*channels, 16, b"data", len(data)-44) or
            (len(data)-44) % (2*channels)):
        raise ValueError("需要标准 16 位 PCM WAV，请通过工坊重新导入")
    if len(data)-44 > seconds * rate * 2 * channels:
        raise ValueError(f"音频最长 {seconds} 秒")


def validate(index, slots, read):
    if (not isinstance(index, dict) or set(index) != {"version","slots"} or
            type(index["version"]) is not int or index["version"] != 1 or
            not isinstance(index["slots"], dict) or len(index["slots"]) > MAX_SLOTS):
        raise ValueError("不支持的资源包清单")
    files = {}
    total = 0
    for key, record in index["slots"].items():
        if key not in slots:
            raise ValueError(f"当前战役没有此资源位置：{key}")
        if (not isinstance(record, dict) or set(record) != {"file", "label", "credit"} or
                not all(isinstance(v, str) and len(v) <= 180 for v in record.values())):
            raise ValueError(f"素材说明格式错误：{key}")
        name = record["file"]
        spec = slots[key]
        suffix = ".png" if "size" in spec else ".wav"
        if not re.fullmatch("[0-9a-f]{64}" + re.escape(suffix), name):
            raise ValueError("资源文件名无效")
        if name not in files:
            data = read(name)
            total += len(data)
            if len(data) > MAX_FILE or total > MAX_TOTAL or digest(data)+suffix != name:
                raise ValueError("素材超限或与清单不符：" + key)
            files[name] = data
        if suffix == ".png":
            validate_png(files[name], spec["size"])
        else:
            validate_wave(files[name], spec["seconds"])
    return files


def directory(root):
    if root.is_symlink() or not root.is_dir() or getattr(root.lstat(), "st_file_attributes", 0) & 0x400:
        raise ValueError("资源目录必须是本地真实文件夹")


def load(pack, slots):
    root = pack / "media"
    if not root.exists() and not root.is_symlink():
        return {"version": 1, "slots": {}}, {}, ""
    directory(root)
    if not (root / "pack.json").exists() and not (root / "pack.json").is_symlink():
        return {"version": 1, "slots": {}}, {}, ""
    path = _safe_file(root, "pack.json", suffix=".json")
    with path.open("rb") as stream:
        raw = stream.read(MAX_INDEX+1)
    index = parse(raw)

    def read(name):
        with _safe_file(root, name, suffix=Path(name).suffix).open("rb") as stream:
            return stream.read(MAX_FILE+1)

    return index, validate(index, slots, read), digest(raw)


def parse(raw):
    if len(raw) > MAX_INDEX:
        raise ValueError("资源清单过大")
    return json.loads(raw.decode("utf-8"), object_pairs_hook=_reject_duplicate_keys)


def archive(index, files):
    stream = io.BytesIO()
    with zipfile.ZipFile(stream, "w", compression=zipfile.ZIP_STORED) as bundle:
        bundle.writestr("pack.json", json.dumps(index, ensure_ascii=False).encode())
        for name, data in files.items():
            bundle.writestr(name, data)
    return stream.getvalue()


def unpack(raw, slots):
    if len(raw) > MAX_ARCHIVE:
        raise ValueError("资源包超过 64 MiB")
    try:
        with zipfile.ZipFile(io.BytesIO(raw)) as z:
            members = z.infolist()
            names = set(z.namelist())
            if (len(members) > MAX_SLOTS+1 or len(names) != len(members) or "pack.json" not in names or
                    any(i.file_size > MAX_FILE or i.compress_type not in (0,8) or i.flag_bits & 1 for i in members)
                    or sum(i.file_size for i in members) > MAX_TOTAL+MAX_INDEX):
                raise ValueError("资源包目录异常或体积超限")
            with z.open("pack.json") as f:
                index = parse(f.read(MAX_INDEX+1))
            files = validate(index, slots, z.read)
            if names != set(files) | {"pack.json"}:
                raise ValueError("压缩包包含未声明的文件")
            return index, files
    except (KeyError, zipfile.BadZipFile, zlib.error) as exc:
        raise ValueError("无法读取资源包，请使用工坊导出的 ZIP") from exc


@contextlib.contextmanager
def staged(pack, repo, pack_id):
    """Freeze the validated presentation for a single process. Never alter gameplay build hashes."""
    if not (pack / "media").exists() and not (pack / "media").is_symlink():
        yield ""
        return
    actual, slots = catalog(pack, repo)
    if actual != pack_id:
        raise ValueError("战役 ID 在编译后发生变化")
    index, files, _ = load(pack, slots)
    if not files:
        yield ""
        return
    runtime = {"pack": actual, "slots": {key: {"file": record["file"], "path": slots[key].get("path","")}
                                        for key, record in index["slots"].items()}}
    with tempfile.TemporaryDirectory(prefix="lost-media-") as tmp:
        path = Path(tmp) / "presentation.zip"
        path.write_bytes(archive(runtime, files))
        yield str(path)


def environment(path, env=None):
    result = dict(os.environ if env is None else env)
    result["LOST_MEDIA_ARCHIVE"] = path
    return result
