"""用已校验的 FE8U 底版构建 Lost 序章样片与地址报告。"""

import argparse
import csv
from dataclasses import dataclass
import hashlib
from pathlib import Path
import re
import shutil
import struct
import subprocess
import sys
import tempfile

from PIL import Image


HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]
BASE_SHA1 = "c25b145e37456171ada4b0d440bf88a19f4d509f"
ROM_BUS_BASE = 0x08000000
PAYLOAD_START = 0xF00000
PAYLOAD_LIMIT = 0xF08000
CHAPTER_POINTER = 0x8B3658
MSG_TABLE = 0x15D48C
ITEM_FONT_TABLE = 0x58C7EC
TALK_FONT_TABLE = 0x58F6F4
ARRIVAL_TEXT_ID = 0xD24


@dataclass(frozen=True)
class PatchSite:
    name: str
    offset: int
    size: int


def require(condition, message):
    if not condition:
        raise ValueError(message)


def word_at(data, offset):
    return struct.unpack_from("<I", data, offset)[0]


def bytes_directive(data):
    return "BYTE " + " ".join(f"${byte:02X}" for byte in data)


def read_arrival_line():
    # 从当前剧本提取第一个伊萨尔台词。后续编辑剧本会同步进入样片。
    story = (ROOT / "docs/story/level/level_0.md").read_text(encoding="utf-8")
    section = re.search(r"^## 山脊来客\s*\n(.*?)(?=^## |\Z)", story, re.M | re.S)
    line = re.search(r"^\*\*伊萨尔\*\*\s*(\S[^\n]*)", section[1], re.M) if section else None
    require(line is not None, "序章「山脊来客」缺少伊萨尔的第一句对白。")
    return line[1].strip()


def make_glyphs(characters):
    # BMFont 的像素图按 16×16、2bpp、行优先顺序重排为 FE8 字模。
    font_path = ROOT / "assets/fonts/MyPixel13_transparent.fnt"
    font_map = {}
    for line in font_path.read_text(encoding="utf-8").splitlines():
        if line.startswith("char "):
            fields = {key: int(value) for key, value in re.findall(r"(\w+)=(-?\d+)", line)}
            font_map[fields["id"]] = fields

    with Image.open(font_path.with_suffix(".png")) as source:
        atlas = source.convert("RGBA")
    for codepoint in sorted(set(map(ord, characters)) - set(range(128))):
        glyph = font_map.get(codepoint)
        require(glyph is not None, f"项目字体缺少「{chr(codepoint)}」U+{codepoint:04X}。")
        bitmap = bytearray(64)
        for y in range(glyph["height"]):
            for x in range(glyph["width"]):
                r, _, _, alpha = atlas.getpixel((glyph["x"] + x, glyph["y"] + y))
                if not alpha:
                    continue
                pixel_x = x + glyph["xoffset"]
                pixel_y = y + glyph["yoffset"] + 2
                require(0 <= pixel_x < 16 and 0 <= pixel_y < 16, f"字模 U+{codepoint:04X} 超出 16×16。")
                value = 2 if r >= 128 else 3
                bitmap[pixel_y * 4 + pixel_x // 4] |= value << ((pixel_x % 4) * 2)
        yield codepoint, glyph["xadvance"], bitmap


def generate_inputs(stage, base, ffb, core):
    patches = ffb / "config/patch2/FE8U"
    shutil.copytree(patches / "DrawUTF8", stage / "DrawUTF8")
    shutil.copytree(patches / "FEEditor/Anti-Huffman", stage / "AntiHuffman")
    shutil.copyfile(HERE / "prologue.event", stage / "prologue.event")

    sites = [
        PatchSite("PrologueEventPointer", CHAPTER_POINTER, 4),
        PatchSite("DrawUtf8Item", 0x44D2, 10),
        PatchSite("DrawUtf8Serif", 0x450C, 8),
        PatchSite("DrawUtf8WidthChar", 0x4540, 8),
        PatchSite("DrawUtf8WidthString", 0x4574, 8),
    ]
    lines = [
        f'#include "{(core.parent / "EAstdlib.event").as_posix()}"',
        f"#define PrologueEventPointer ${CHAPTER_POINTER:X}",
        f"#define LostArrivalTextId ${ARRIVAL_TEXT_ID:X}",
        f"ORG ${PAYLOAD_START:X}",
        "LostPayloadStart:",
        '#include "prologue.event"',
        '#include "DrawUTF8/Installer.event"',
    ]
    for offset in (0x2BA4, 0xA24A, 0x464470):
        name = f"{offset:X}.bin"
        size = (stage / "AntiHuffman" / name).stat().st_size
        sites.append(PatchSite(f"AntiHuffman_{offset:X}", offset, size))
        lines += ["PUSH", f"ORG ${offset:X}", f'#incbin "AntiHuffman/{name}"', "POP"]

    arrival = read_arrival_line()
    text_entries = (
        ("LostTextTeName", 0x212, "忒", b"", b"\0"),
        ("LostTextIsarName", 0x213, "伊萨尔", b"", b"\0"),
        ("LostTextIsarArrival", ARRIVAL_TEXT_ID, arrival, b"\x09", b"\x03\0"),
    )
    for label, text_id, value, prefix, suffix in text_entries:
        offset = MSG_TABLE + text_id * 4
        sites.append(PatchSite(f"TextPointer_{text_id:X}", offset, 4))
        # Anti-Huffman 用第 31 位区分直接读取与原来的压缩文本。
        lines += [
            "PUSH", f"ORG ${offset:X}", f"WORD ({label}|$88000000)", "POP",
            "ALIGN 4", f"{label}:", bytes_directive(prefix + value.encode("utf-8") + suffix),
        ]

    buckets = {}
    for codepoint, width, bitmap in make_glyphs("".join(entry[2] for entry in text_entries)):
        buckets.setdefault(codepoint & 0xFF, []).append((codepoint, width, bitmap))

    for font_name, table in (("Item", ITEM_FONT_TABLE), ("Talk", TALK_FONT_TABLE)):
        for low_byte, glyphs in buckets.items():
            offset = table + low_byte * 4
            first = f"LostGlyph{font_name}{glyphs[0][0]:X}"
            sites.append(PatchSite(f"{font_name}FontBucket_{low_byte:02X}", offset, 4))
            # 中文字模链放在同一索引的英文链前面，保留英文表的原始头指针。
            lines += ["PUSH", f"ORG ${offset:X}", f"POIN {first}", "POP"]
            for index, (codepoint, width, bitmap) in enumerate(glyphs):
                following = f"WORD ${word_at(base, offset):08X}"
                if index + 1 < len(glyphs):
                    following = f"POIN LostGlyph{font_name}{glyphs[index + 1][0]:X}"
                label = f"LostGlyph{font_name}{codepoint:X}"
                header = bytes([codepoint >> 8 & 0xFF, width, codepoint >> 16, 0])
                lines += ["ALIGN 4", f"{label}:", following, bytes_directive(header + bitmap)]

    lines += ["ALIGN 4", "LostPayloadEnd:"]
    buildfile = stage / "build.event"
    buildfile.write_text("\n".join(lines) + "\n", encoding="ascii")
    return buildfile, sites


def load_symbols(sym_file):
    symbols = {}
    for line in sym_file.read_text(encoding="utf-8-sig").splitlines():
        match = re.fullmatch(r"([^=]+)=\$([0-9a-fA-F]+)", line)
        require(match is not None, f"无法读取 EA 符号行：{line}")
        symbols[match[1]] = int(match[2], 16)
    return symbols


def verify_patch(base, built, sites, symbols):
    end = symbols["LostPayloadEnd"]
    require(PAYLOAD_START < end <= PAYLOAD_LIMIT, "样片超出预留的 ROM 空间。")
    payload = PatchSite("LostPayload", PAYLOAD_START, end - PAYLOAD_START)
    require(len(built) == len(base), "样片 ROM 容量发生变化。")

    # 对所有固定写入和追加数据校验区间。任何意外写入都会让构建失败。
    cursor = 0
    for site in sorted([*sites, payload], key=lambda entry: entry.offset):
        require(site.offset >= cursor, f"{site.name} 与其它写入区重叠。")
        require(base[cursor:site.offset] == built[cursor:site.offset], f"{site.name} 之前出现预期外的 ROM 改动。")
        cursor = site.offset + site.size
    require(base[cursor:] == built[cursor:], "预算区间之外出现预期外的 ROM 改动。")
    require(word_at(built, CHAPTER_POINTER) == ROM_BUS_BASE + symbols["LostPrologueEvents"], "序章指针未连接。")
    require(word_at(built, symbols["LostPrologueEvents"]) == ROM_BUS_BASE + symbols["LostPrologueTurns"], "回合表未连接。")
    require(word_at(built, MSG_TABLE + ARRIVAL_TEXT_ID * 4) == (0x88000000 | symbols["LostTextIsarArrival"]), "中文对白指针未连接。")


def write_addresses(path, base, built, sites, symbols):
    with path.open("w", encoding="utf-8", newline="") as handle:
        rows = csv.writer(handle)
        rows.writerow(["kind", "name", "rom_offset", "gba_address", "size", "before", "after"])
        for site in sorted(sites, key=lambda entry: entry.offset):
            end = site.offset + site.size
            rows.writerow([
                "patch", site.name, f"0x{site.offset:06X}", f"0x{ROM_BUS_BASE + site.offset:08X}",
                site.size, base[site.offset:end].hex(" "), built[site.offset:end].hex(" "),
            ])
        for name, offset in sorted(symbols.items(), key=lambda item: (item[1], item[0])):
            rows.writerow(["symbol", name, f"0x{offset:06X}", f"0x{ROM_BUS_BASE + offset:08X}", "", "", ""])


def publish_build(product, output):
    # mGBA 在 Windows 上会锁定载入的 ROM。整组产物按内容发布，避免覆盖旧 ROM。
    files = {path.name: path.read_bytes() for path in sorted(product.iterdir())}
    digest = hashlib.sha256()
    for data in files.values():
        digest.update(struct.pack("<I", len(data)))
        digest.update(data)
    destination = output / digest.hexdigest()[:16]
    try:
        product.rename(destination)
    except OSError:
        # 相同内容的重复构建或并发构建可复用已经发布的目录。
        if not destination.is_dir():
            raise
        require(all((destination / name).read_bytes() == data for name, data in files.items()),
                f"产物目录已存在且内容不同：{destination}")
    return destination


def build(options):
    base = options.rom.read_bytes()
    sha1 = hashlib.sha1(base).hexdigest()
    require(len(base) == 0x1000000 and base[0xAC:0xB0] == b"BE8E" and sha1 == BASE_SHA1,
            f"底版与构建目标不匹配。所读 SHA-1：{sha1}")
    require(base[PAYLOAD_START:PAYLOAD_LIMIT] == b"\xff" * (PAYLOAD_LIMIT - PAYLOAD_START),
            "构建使用的保留区不是空白。")
    core = (options.ffb / "app/Event Assembler/Core.exe").resolve()
    require(core.is_file(), f"找不到 Event Assembler：{core}")
    output = HERE / "out"
    output.mkdir(exist_ok=True)

    # 每次复制已校验的底版。ROM、符号表与地址清单全部通过检查后一起发布。
    with tempfile.TemporaryDirectory(prefix="build-", dir=output) as directory:
        stage = Path(directory)
        product = stage / "product"
        product.mkdir()
        rom = product / "Lost.gba"
        rom.write_bytes(base)
        sym_file = product / "Lost.sym"
        buildfile, sites = generate_inputs(stage, base, options.ffb, core)
        args = [str(core), "A", "FE8", f"-input:{buildfile}", f"-output:{rom}", f"-symOutput:{sym_file}"]
        result = subprocess.run(args, cwd=core.parent, capture_output=True, timeout=60, check=False)
        print(result.stdout.decode("utf-8", errors="replace").strip())
        require(result.returncode == 0 and sym_file.is_file(),
                "Event Assembler 构建失败。\n" + result.stderr.decode("utf-8", errors="replace"))

        symbols = load_symbols(sym_file)
        built = rom.read_bytes()
        verify_patch(base, built, sites, symbols)
        address_file = product / "addresses.csv"
        write_addresses(address_file, base, built, sites, symbols)
        destination = publish_build(product, output)

    print(f"底版 SHA-1 {sha1}")
    print(f"产物 SHA-256 {hashlib.sha256(built).hexdigest()}")
    print(f"ROM 与地址报告已输出到 {destination}")
    return destination / "Lost.gba"


def main():
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument("--rom", type=Path, default=Path(r"E:\FFB\ROM\fire-emblem-sacred-stones-us.gba"))
    cli.add_argument("--ffb", type=Path, default=Path(r"E:\FFB"), help="FEBuilderGBA 工具和补丁目录")
    cli.add_argument("--play", action="store_true", help="构建成功后在 mGBA 中打开样片")
    cli.add_argument("--mgba", type=Path, default=Path(r"E:\mGBA\mGBA.exe"))
    options = cli.parse_args()
    try:
        rom = build(options)
        if options.play:
            subprocess.Popen([str(options.mgba.resolve()), str(rom)], cwd=rom.parent)
    except (ValueError, OSError, KeyError, subprocess.TimeoutExpired) as error:
        print(f"构建失败：{error}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
