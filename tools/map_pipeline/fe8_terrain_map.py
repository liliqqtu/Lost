"""GBA FE8 .mapchip_config reader, 8x8 subtile decoder, and Godot terrain mapper."""
from __future__ import annotations

import json
import struct
from pathlib import Path
from PIL import Image

BASE_FE8_TERRAIN_MAP: dict[int, tuple[str, str]] = {
    0x00: ("无效", "void"),
    0x01: ("平原", "plains"),
    0x02: ("道路", "road"),
    0x03: ("村庄", "village"),
    0x04: ("村庄", "village"),
    0x05: ("民居", "house"),
    0x06: ("武器店", "armory"),
    0x07: ("道具店", "vendor"),
    0x08: ("斗技场", "arena"),
    0x0A: ("要塞", "fort"),
    0x0B: ("门", "door"),
    0x0C: ("森林", "forest"),
    0x0D: ("森林", "forest"),
    0x0E: ("平原", "plains"),
    0x10: ("山地", "mountain"),
    0x11: ("森林", "forest"),
    0x12: ("桥梁", "bridge"),
    0x13: ("桥梁", "bridge"),
    0x14: ("河流", "river"),
    0x15: ("湖泊", "lake"),
    0x17: ("地板", "floor"),
    0x19: ("墙壁", "wall"),
    0x1A: ("墙壁", "wall"),
    0x1B: ("可破坏墙壁", "breakable_wall"),
    0x1D: ("柱子", "pillar"),
    0x1E: ("门", "door"),
    0x1F: ("宝座", "throne"),
    0x20: ("宝箱", "chest"),
    0x21: ("宝箱", "chest"),
    0x22: ("地板", "floor"),
    0x25: ("遗迹", "ruins"),
    0x26: ("建筑", "building"),
    0x2C: ("墙壁", "wall"),
    0x2D: ("楼梯", "stairs"),
    0x2E: ("建筑", "building"),
    0x34: ("逃脱口", "escape"),
    0x35: ("遗迹", "ruins"),
    0x3C: ("桥梁", "bridge"),
    0x3F: ("墙壁", "wall"),
}

PROFILE_TERRAIN_OVERRIDES: dict[str, dict[int, tuple[str, str]]] = {
    "fort": {},
    "abandoned_temple": {
        0x10: ("河流", "river"),
        0x11: ("山地", "mountain"),
        0x12: ("高山", "peak"),
        0x26: ("高山", "peak"),
        0x3C: ("墙壁", "wall"),
    },
    "village": {
        0x15: ("河流", "river"),
        0x16: ("河流", "river"),
        0x1C: ("门", "door"),
        0x26: ("河流", "river"),
        0x38: ("民居", "house"),
        0x39: ("建筑", "building"),
        0x3D: ("建筑", "building"),
        0x3E: ("地板", "floor"),
        0x40: ("建筑", "building"),
    },
    "castle": {
        0x3C: ("墙壁", "wall"),
    },
    "fields": {
        0x10: ("河流", "river"),
        0x11: ("山地", "mountain"),
        0x12: ("高山", "peak"),
        0x16: ("湖泊", "lake"),
        0x23: ("要塞", "fort"),
        0x26: ("高山", "peak"),
        0x33: ("墙壁", "wall"),
        0x34: ("桥梁", "bridge"),
        0x37: ("门", "door"),
    },
}

PROFILE_TILE_OVERRIDES: dict[str, dict[tuple[int, int], tuple[str, str]]] = {
    "fort": {
        (3, 13): ("墙壁", "wall"),
        (4, 13): ("墙壁", "wall"),
        (3, 15): ("墙壁", "wall"),
        (6, 15): ("墙壁", "wall"),
    },
    "village": {
        (26, 24): ("平原", "plains"),
        (27, 24): ("平原", "plains"),
        (28, 24): ("平原", "plains"),
        (29, 24): ("平原", "plains"),
        (30, 22): ("平原", "plains"),
        (31, 22): ("平原", "plains"),
        (4, 30): ("地板", "floor"),
        (1, 28): ("地板", "floor"),
        (4, 28): ("地板", "floor"),
    },
    "abandoned_temple": {
        (10, 28): ("楼梯", "stairs"),
        (4, 30): ("楼梯", "stairs"),
        (5, 30): ("楼梯", "stairs"),
        (6, 30): ("楼梯", "stairs"),
        (7, 31): ("楼梯", "stairs"),
        (20, 17): ("楼梯", "stairs"),
        (21, 17): ("楼梯", "stairs"),
        (11, 28): ("墙壁", "wall"),
        (9, 28): ("墙壁", "wall"),
        (9, 29): ("墙壁", "wall"),
        (9, 30): ("墙壁", "wall"),
        (10, 30): ("墙壁", "wall"),
        (12, 25): ("遗迹", "ruins"),
        (13, 25): ("遗迹", "ruins"),
        (20, 15): ("遗迹", "ruins"),
    },
}


def load_catalog(root: Path) -> dict:
    """Load the project's canonical terrain catalog JSON."""
    return json.loads((root / "data/terrain/tileset_catalog.json").read_text(encoding="utf-8"))


def read_mapchip_terrains(mapchip_path: Path) -> list[int]:
    """Return the 1024 GBA terrain IDs from the trailing table of a 9216-byte .mapchip_config."""
    data = mapchip_path.read_bytes()
    if len(data) < 9216:
        raise ValueError(f"Expected >= 9216 bytes in {mapchip_path}, got {len(data)}")
    return list(data[8192:9216])


def read_mapchip_subtiles(mapchip_path: Path) -> list[tuple[int, tuple[int, ...]]]:
    """Decode each 16x16 metatile's dominant 4bpp palette index and 4 quadrant 8x8 tile indices."""
    data = mapchip_path.read_bytes()
    if len(data) < 8192:
        raise ValueError(f"Expected >= 8192 bytes in {mapchip_path}, got {len(data)}")
    entries: list[tuple[int, tuple[int, ...]]] = []
    for tid in range(1024):
        quads = struct.unpack_from("<4H", data, tid * 8)
        pal = (quads[0] >> 12) & 0xF
        sub_ids = tuple(q & 0x3FF for q in quads)
        entries.append((pal, sub_ids))
    return entries


def tile_is_visible(image: Image.Image, tx: int, ty: int) -> bool:
    """Return True if the 16x16 cell has non-black opaque pixels."""
    crop = image.crop((tx * 16, ty * 16, (tx + 1) * 16, (ty + 1) * 16)).convert("RGBA")
    return any(a > 16 and (r > 12 or g > 12 or b > 12) for r, g, b, a in crop.getdata())


def build_tile_metadata(
    tx: int,
    ty: int,
    gba_id: int,
    catalog: dict,
    prefix: str = "fe8_fort",
    profile: str = "fort",
) -> dict[str, object]:
    """Map one (tx, ty) tile + GBA terrain ID into the 7 Godot custom_data properties."""
    terrain_table = {**BASE_FE8_TERRAIN_MAP, **PROFILE_TERRAIN_OVERRIDES.get(profile, {})}
    tile_overrides = PROFILE_TILE_OVERRIDES.get(profile, {})
    name, terrain_id = tile_overrides.get((tx, ty), terrain_table.get(gba_id, ("无效", "void")))
    rule_entry = catalog["terrain_rules"][terrain_id]
    tile_id = f"{prefix}_{tx:02d}_{ty:02d}"
    state = ""
    pair_id = ""
    if gba_id == 0x20:
        tile_id = f"{prefix}_chest_open"
        state = "开启"
        pair_id = f"{prefix}_chest_closed"
    elif gba_id == 0x21:
        tile_id = f"{prefix}_chest_closed"
        state = "关闭"
        pair_id = f"{prefix}_chest_open"
    return {
        "Name": name,
        "地形ID": terrain_id,
        "图块ID": tile_id,
        "状态": state,
        "对应图块ID": pair_id,
        "地面规则": rule_entry["ground_rule"],
        "飞行可通行": bool(rule_entry["flying_passable"]),
        "gba_terrain_hex": f"0x{gba_id:02x}",
    }
