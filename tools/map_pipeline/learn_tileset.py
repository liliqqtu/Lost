"""Self-learning tileset analyzer: cluster subtiles + mine TMX adjacency & components."""
from __future__ import annotations

import argparse
import base64
import gzip
import json
import os
import struct
import xml.etree.ElementTree as ET
import zlib
from collections import Counter, defaultdict
from pathlib import Path
from PIL import Image

from fe8_terrain_map import (
    build_tile_metadata,
    load_catalog,
    read_mapchip_subtiles,
    read_mapchip_terrains,
    tile_is_visible,
)
from tmx_io import GID_MASK, render_tmx_preview, write_tmx

ROOT = Path(__file__).resolve().parents[2]
MAPS_ROOT = Path(r"E:\Dream\资源\FE-Repo-main\FE-Repo-main\Maps")

PROFILES = {
    "fort": {
        "image": ROOT / "assets/graphics/Tilesets/FE8 - Fort - 3c003d3e.png",
        "mapchip": Path(
            r"E:\Dream\资源\FE-Repo-main\FE-Repo-main\Tilesets\[A] Vanilla + Custom Palettes - Tilesets\[FE8] Fort - Tileset\1. Fort - Tileset.mapchip_config"
        ),
        "tmx_tokens": ["3C00", "3C 00"],
        "tsx": ROOT / "tools/tiled/FE8_Fort.tsx",
        "catalog_json": ROOT / "tools/tiled/FE8_Fort_catalog.json",
        "learned_json": ROOT / "tools/tiled/FE8_Fort_learned.json",
        "prefix": "fe8_fort",
    },
    "abandoned_temple": {
        "image": ROOT / "assets/graphics/Tilesets/FE8 - Abandoned temple.png",
        "mapchip": Path(
            r"E:\Dream\资源\FE-Repo-main\FE-Repo-main\Tilesets\[A] Vanilla + Custom Palettes - Tilesets\[FE8] Mountainous + Customs - Tileset\1. Mountainous + Customs - Tileset.mapchip_config"
        ),
        "tmx_tokens": ["6C00", "6C 00"],
        "tsx": ROOT / "tools/tiled/FE8_Abandoned_temple.tsx",
        "catalog_json": ROOT / "tools/tiled/FE8_Abandoned_temple_catalog.json",
        "learned_json": ROOT / "tools/tiled/FE8_Abandoned_temple_learned.json",
        "prefix": "fe8_temple",
    },
    "village": {
        "image": ROOT / "assets/graphics/Tilesets/FE8 - Village - 0e000f10.png",
        "mapchip": Path(
            r"E:\Dream\资源\FE-Repo-main\FE-Repo-main\Tilesets\[A] Vanilla + Custom Palettes - Tilesets\[FE8] Village - Tileset\1. Village - Tileset.mapchip_config"
        ),
        "tmx_tokens": ["0E00", "0E 00"],
        "tsx": ROOT / "tools/tiled/FE8_Village.tsx",
        "catalog_json": ROOT / "tools/tiled/FE8_Village_catalog.json",
        "learned_json": ROOT / "tools/tiled/FE8_Village_learned.json",
        "prefix": "fe8_village",
    },
    "castle": {
        "image": ROOT / "assets/graphics/Tilesets/FE8 - Castle - 1800481a.png",
        "mapchip": Path(
            r"E:\Dream\资源\FE-Repo-main\FE-Repo-main\Tilesets\[A] Vanilla + Custom Palettes - Tilesets\[FE8] Castle + Customs - Tileset\1. Castle + Customs - Tileset.mapchip_config"
        ),
        "tmx_tokens": ["1800", "18 00"],
        "tsx": ROOT / "tools/tiled/FE8_Castle.tsx",
        "catalog_json": ROOT / "tools/tiled/FE8_Castle_catalog.json",
        "learned_json": ROOT / "tools/tiled/FE8_Castle_learned.json",
        "prefix": "fe8_castle",
    },
    "fields": {
        "image": ROOT / "assets/graphics/Tilesets/FE8 - Fields - 01000203.png",
        "mapchip": Path(
            r"E:\Dream\资源\FE-Repo-main\FE-Repo-main\Tilesets\[A] Vanilla + Custom Palettes - Tilesets\[FE8] Fields + Customs - Tileset\1. Fields + Customs - Tileset.mapchip_config"
        ),
        "tmx_tokens": ["0100", "01 00"],
        "tsx": ROOT / "tools/tiled/FE8_Fields.tsx",
        "catalog_json": ROOT / "tools/tiled/FE8_Fields_catalog.json",
        "learned_json": ROOT / "tools/tiled/FE8_Fields_learned.json",
        "prefix": "fe8_fields",
    },
}


def _parse_tmx_gids(path: Path) -> tuple[int, int, list[int]] | None:
    try:
        root = ET.parse(path).getroot()
        w, h = int(root.get("width")), int(root.get("height"))
        data = root.find("layer/data")
        if data is None:
            return None
        enc, comp = data.get("encoding"), data.get("compression")
        if enc == "base64":
            raw = base64.b64decode(data.text.strip())
            if comp == "zlib":
                raw = zlib.decompress(raw)
            elif comp == "gzip":
                raw = gzip.decompress(raw)
            gids = [g & GID_MASK for g in struct.unpack(f"<{w * h}I", raw)]
        elif enc == "csv":
            gids = [int(x) & GID_MASK for x in data.text.strip().split(",") if x.strip()]
        else:
            return None
        return (w, h, gids) if len(gids) == w * h else None
    except Exception:
        return None


def _find_reference_maps(tokens: list[str], extra_tmx: list[Path]) -> list[tuple[int, int, list[int], str]]:
    maps = []
    for p in sorted(MAPS_ROOT.rglob("*.tmx")):
        up = p.name.upper()
        if any(tok in up or tok in up.replace(" ", "") for tok in tokens):
            parsed = _parse_tmx_gids(p)
            if parsed is not None:
                maps.append((*parsed, p.name))
    for p in extra_tmx:
        if p.exists():
            parsed = _parse_tmx_gids(p)
            if parsed is not None:
                maps.append((*parsed, p.name))
    return maps


def _cluster_subtile_families(
    visible_tids: list[int],
    subtiles: list[tuple[int, tuple[int, ...]]],
    meta_by_tid: dict[int, dict],
) -> dict[int, str]:
    """Group tiles sharing 8x8 subtile indices within the same (pal, terrain_id)."""
    buckets: dict[tuple[int, str], list[int]] = defaultdict(list)
    for tid in visible_tids:
        pal, _ = subtiles[tid]
        buckets[(pal, str(meta_by_tid[tid]["地形ID"]))].append(tid)

    families: dict[int, str] = {}
    for (pal, terrain_id), tids in sorted(buckets.items()):
        parent = {t: t for t in tids}

        def find(a: int) -> int:
            while parent[a] != a:
                parent[a] = parent[parent[a]]
                a = parent[a]
            return a

        sub_owner: dict[int, int] = {}
        for tid in tids:
            for sid in subtiles[tid][1]:
                if sid == 0:
                    continue
                if sid in sub_owner:
                    ra, rb = find(tid), find(sub_owner[sid])
                    if ra != rb:
                        parent[rb] = ra
                else:
                    sub_owner[sid] = tid

        groups: dict[int, list[int]] = defaultdict(list)
        for tid in tids:
            groups[find(tid)].append(tid)
        for idx, (_, members) in enumerate(sorted(groups.items(), key=lambda kv: -len(kv[1]))):
            fname = f"p{pal}_{terrain_id}_{idx}"
            for m in members:
                families[m] = fname
    return families


def _infer_roles_and_patterns(
    maps: list[tuple[int, int, list[int], str]],
    meta_by_tid: dict[int, dict],
) -> tuple[dict[int, dict], dict[str, list[list[int]]]]:
    freq: Counter[int] = Counter()
    shadow_counts: dict[int, Counter[tuple[bool, bool]]] = defaultdict(Counter)
    wall_adj: dict[int, Counter[tuple[bool, bool, bool, bool, str]]] = defaultdict(Counter)
    pillar_tops: Counter[tuple[int, int]] = Counter()
    patterns_2x2: Counter[tuple[int, ...]] = Counter()
    patterns_3x2: Counter[tuple[int, ...]] = Counter()

    def tid_at(gids: list[int], w: int, h: int, x: int, y: int) -> int:
        if 0 <= x < w and 0 <= y < h:
            return gids[y * w + x] - 1
        return -1

    def t_id(tid: int) -> str:
        return str(meta_by_tid.get(tid, {}).get("地形ID", "void"))

    for w, h, gids, _ in maps:
        for y in range(h):
            for x in range(w):
                tid = tid_at(gids, w, h, x, y)
                if tid < 0 or tid not in meta_by_tid:
                    continue
                freq[tid] += 1
                kind = t_id(tid)

                up = tid_at(gids, w, h, x, y - 1)
                dn = tid_at(gids, w, h, x, y + 1)
                lt = tid_at(gids, w, h, x - 1, y)
                rt = tid_at(gids, w, h, x + 1, y)

                if kind in ("floor", "ruins"):
                    top_w = t_id(up) in ("wall", "breakable_wall")
                    left_w = t_id(lt) in ("wall", "breakable_wall")
                    shadow_counts[tid][(top_w, left_w)] += 1
                elif kind in ("wall", "breakable_wall"):
                    wn = t_id(up) in ("wall", "breakable_wall")
                    ws = t_id(dn) in ("wall", "breakable_wall")
                    ww = t_id(lt) in ("wall", "breakable_wall")
                    we = t_id(rt) in ("wall", "breakable_wall")
                    below_kind = t_id(dn)
                    wall_adj[tid][(wn, ws, ww, we, below_kind)] += 1
                elif kind == "pillar" and up >= 0:
                    pillar_tops[(up, tid)] += 1

                if x + 1 < w and y + 1 < h:
                    blk2 = tuple(tid_at(gids, w, h, x + dx, y + dy) for dy in range(2) for dx in range(2))
                    if all(t >= 0 for t in blk2) and any(t_id(t) in ("stairs", "door", "wall", "pillar") for t in blk2):
                        patterns_2x2[blk2] += 1
                if x + 2 < w and y + 1 < h:
                    blk3 = tuple(tid_at(gids, w, h, x + dx, y + dy) for dy in range(2) for dx in range(3))
                    if all(t >= 0 for t in blk3) and any(t_id(t) == "stairs" for t in blk3):
                        patterns_3x2[blk3] += 1

    tile_stats: dict[int, dict] = {}
    for tid, meta in meta_by_tid.items():
        kind = str(meta["地形ID"])
        role = kind
        shadow = "none"
        if tid in shadow_counts:
            (tw, lw), _ = shadow_counts[tid].most_common(1)[0]
            shadow = "nw" if (tw and lw) else "n" if tw else "w" if lw else "none"
            role = f"{kind}_shadow_{shadow}" if shadow != "none" else f"{kind}_clean"
        elif tid in wall_adj:
            (wn, ws, ww, we, below), _ = wall_adj[tid].most_common(1)[0]
            if wn and below in ("floor", "plains", "road", "ruins") and not ws:
                role = "wall_facade"
            elif wn and ws and ww and we:
                role = "wall_t_or_cross"
            elif (ww or we) and not wn and not ws:
                role = "wall_cap_h"
            elif (wn or ws) and not ww and not we:
                role = "wall_cap_v"
            else:
                role = "wall_corner_or_junc"
        tile_stats[tid] = {"count": freq[tid], "role": role, "shadow": shadow}

    # Pick diverse, high-frequency learned components (GIDs = tid + 1).
    learned_blocks: dict[str, list[list[int]]] = {}
    for idx, (blk, cnt) in enumerate(patterns_3x2.most_common(6), start=1):
        if cnt >= 2:
            learned_blocks[f"learned_stair_3x2_{idx}"] = [
                [blk[0] + 1, blk[1] + 1, blk[2] + 1],
                [blk[3] + 1, blk[4] + 1, blk[5] + 1],
            ]
    seen_2x2 = set()
    for idx, (blk, cnt) in enumerate(patterns_2x2.most_common(30)):
        if cnt < 4 or blk in seen_2x2 or len(set(blk)) == 1:
            continue
        kinds = {t_id(t) for t in blk}
        if "wall" in kinds and ("floor" in kinds or "stairs" in kinds or "door" in kinds):
            seen_2x2.add(blk)
            k = len([n for n in learned_blocks if n.startswith("learned_junc_2x2_")]) + 1
            learned_blocks[f"learned_junc_2x2_{k}"] = [[blk[0] + 1, blk[1] + 1], [blk[2] + 1, blk[3] + 1]]
            if k >= 6:
                break
    for idx, ((up, base), cnt) in enumerate(pillar_tops.most_common(4), start=1):
        if cnt >= 3 and up != base:
            learned_blocks[f"learned_pillar_1x2_{idx}"] = [[up + 1], [base + 1]]

    return tile_stats, learned_blocks


def _append_prop(props_el: ET.Element, name: str, value: object) -> None:
    p = ET.SubElement(props_el, "property", {"name": name})
    if isinstance(value, bool):
        p.set("type", "bool")
        p.set("value", "true" if value else "false")
    else:
        p.set("value", str(value))


def _write_learned_tsx(
    image_path: Path,
    tsx_path: Path,
    meta_by_tid: dict[int, dict],
    subtiles: list[tuple[int, tuple[int, ...]]],
    families: dict[int, str],
    tile_stats: dict[int, dict],
) -> None:
    image = Image.open(image_path).convert("RGBA")
    cols, rows = image.width // 16, image.height // 16
    rel_image = os.path.relpath(image_path, tsx_path.parent).replace("\\", "/")
    root_el = ET.Element(
        "tileset",
        {
            "version": "1.10",
            "tiledversion": "1.12.1",
            "name": tsx_path.stem,
            "tilewidth": "16",
            "tileheight": "16",
            "tilecount": str(cols * rows),
            "columns": str(cols),
        },
    )
    ET.SubElement(root_el, "image", {"source": rel_image, "width": str(image.width), "height": str(image.height)})

    for tid in sorted(meta_by_tid):
        meta = meta_by_tid[tid]
        pal = subtiles[tid][0]
        st = tile_stats[tid]
        tile_el = ET.SubElement(root_el, "tile", {"id": str(tid)})
        props_el = ET.SubElement(tile_el, "properties")
        for key, val in meta.items():
            _append_prop(props_el, key, val)
        _append_prop(props_el, "pal", str(pal))
        _append_prop(props_el, "family", families.get(tid, ""))
        _append_prop(props_el, "role", st["role"])
        _append_prop(props_el, "shadow", st["shadow"])
        _append_prop(props_el, "ref_count", str(st["count"]))
        _append_prop(props_el, "learn_summary", f"{meta['Name']}|p{pal}|{st['role']}|sh:{st['shadow']}")

    # Auto-populate a WangSet grouped by top learned terrain/role tiles.
    wangsets_el = ET.SubElement(root_el, "wangsets")
    ws_el = ET.SubElement(wangsets_el, "wangset", {"name": "Learned_Terrain", "type": "corner", "tile": "6"})
    color_defs = [
        ("Plains", "#4fa64f", "plains", "none"),
        ("Road", "#d9c27e", "road", "none"),
        ("Forest", "#24592c", "forest", "none"),
        ("FloorClean", "#8a8578", "floor", "none"),
        ("FloorShadowN", "#5c574e", "floor", "n"),
        ("FloorShadowW", "#423f38", "floor", "w"),
        ("Wall", "#e6d8a8", "wall", "none"),
    ]
    active_colors = []
    for cname, col, tid_key, sh in color_defs:
        cands = [
            tid for tid, m in meta_by_tid.items()
            if m["地形ID"] == tid_key and (sh == "none" or tile_stats[tid]["shadow"] == sh)
        ]
        if cands:
            cands.sort(key=lambda t: -tile_stats[t]["count"])
            active_colors.append((len(active_colors) + 1, cname, col, cands))
    for _, cname, col, cands in active_colors:
        ET.SubElement(ws_el, "wangcolor", {"name": cname, "color": col, "tile": str(cands[0]), "probability": "1"})
    for cidx, _, _, cands in active_colors:
        for tid in cands[:4]:
            if tile_stats[tid]["count"] > 0:
                ET.SubElement(ws_el, "wangtile", {"tileid": str(tid), "wangid": f"0,{cidx},0,{cidx},0,{cidx},0,{cidx}"})

    tree = ET.ElementTree(root_el)
    ET.indent(tree, space=" ")
    tsx_path.parent.mkdir(parents=True, exist_ok=True)
    tree.write(tsx_path, encoding="utf-8", xml_declaration=True)


def run_learn(profile_name: str, extra_tmx: list[Path], stamp_tmx: Path | None) -> None:
    cfg = PROFILES[profile_name]
    catalog = load_catalog(ROOT)
    image = Image.open(cfg["image"]).convert("RGBA")
    terrains = read_mapchip_terrains(cfg["mapchip"])
    subtiles = read_mapchip_subtiles(cfg["mapchip"])

    meta_by_tid: dict[int, dict] = {}
    for tid in range(1024):
        tx, ty = tid % 32, tid // 32
        if tid != 0 and not tile_is_visible(image, tx, ty):
            continue
        meta_by_tid[tid] = build_tile_metadata(tx, ty, terrains[tid], catalog, prefix=cfg["prefix"], profile=profile_name)

    families = _cluster_subtile_families(sorted(meta_by_tid), subtiles, meta_by_tid)
    maps = _find_reference_maps(cfg["tmx_tokens"], extra_tmx)
    tile_stats, learned_blocks = _infer_roles_and_patterns(maps, meta_by_tid)

    _write_learned_tsx(cfg["image"], cfg["tsx"], meta_by_tid, subtiles, families, tile_stats)

    learned_doc = {
        "profile": profile_name,
        "reference_maps": [m[3] for m in maps],
        "shadow_tables": {
            fam: {
                sh: [
                    [tid % 32, tid // 32]
                    for tid in (
                        lambda cands: [
                            x for x in cands
                            if tile_stats[x]["count"] >= max(2, tile_stats[cands[0]]["count"] // 4)
                        ][:4]
                    )(
                        sorted(
                            [t for t, f in families.items() if f == fam and tile_stats[t]["shadow"] == sh],
                            key=lambda x: -tile_stats[x]["count"],
                        )
                    )
                ]
                for sh in ("none", "w", "n", "nw")
            }
            for fam in sorted(set(families.values()))
            if any(meta_by_tid[t]["地形ID"] == "floor" for t, f in families.items() if f == fam)
        },
        "learned_blocks_count": len(learned_blocks),
    }
    cfg["learned_json"].write_text(json.dumps(learned_doc, ensure_ascii=False, indent=2), encoding="utf-8")

    # Sync concise catalog JSON right after writing .tsx.
    from build_tsx_from_mapchip import sync_json_from_tsx
    sync_json_from_tsx(cfg["tsx"], cfg["catalog_json"])

    if stamp_tmx is not None:
        _append_or_write_stamps(stamp_tmx, cfg["tsx"], learned_blocks)

    print(f"[{profile_name}] Learned from {len(maps)} TMXs: {len(meta_by_tid)} tiles -> {cfg['tsx'].name}, blocks={len(learned_blocks)}")


def _append_or_write_stamps(stamp_tmx: Path, tsx_path: Path, learned_blocks: dict[str, list[list[int]]]) -> None:
    """Record learned components into a dedicated stamp sheet section (preserving curated stamps)."""
    from tmx_io import read_tmx

    if stamp_tmx.exists():
        existing = read_tmx(stamp_tmx)
        old_w, old_h = existing["width"], existing["height"]
        old_gids = next(iter(existing["layers"].values()))
        kept_objs = [o for o in existing["objects"] if not o["name"].startswith("learned_")]
    else:
        old_w, old_h, old_gids, kept_objs = 28, 1, [0] * 28, []

    base_y = max((o["y"] + o["h"] for o in kept_objs), default=0) + 2
    cols_used = max(old_w, 28)
    rows_needed = base_y + ((len(learned_blocks) + 3) // 4) * 4 + 2
    grid = [0] * (cols_used * rows_needed)
    for y in range(min(old_h, rows_needed)):
        for x in range(min(old_w, cols_used)):
            if not any(o["x"] <= x < o["x"] + o["w"] and o["y"] <= y < o["y"] + o["h"] for o in existing["objects"] if o["name"].startswith("learned_")) if stamp_tmx.exists() else True:
                grid[y * cols_used + x] = old_gids[y * old_w + x]

    objs = list(kept_objs)
    cx, cy, row_h = 1, base_y, 0
    for name, mat in learned_blocks.items():
        mh, mw = len(mat), len(mat[0])
        if cx + mw + 1 >= cols_used:
            cx = 1
            cy += row_h + 2
            row_h = 0
        for dy, row in enumerate(mat):
            for dx, gid in enumerate(row):
                grid[(cy + dy) * cols_used + (cx + dx)] = gid
        objs.append({"name": name, "x": cx, "y": cy, "w": mw, "h": mh})
        cx += mw + 3
        row_h = max(row_h, mh)

    write_tmx(stamp_tmx, cols_used, rows_needed, tsx_path, {"Tiles": grid}, objs)
    render_tmx_preview(stamp_tmx, stamp_tmx.with_name(stamp_tmx.stem + "_preview.png"), scale=2, overlay_labels=True)


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--profile", choices=list(PROFILES), required=True)
    parser.add_argument("--stamps", type=Path, default=None)
    parser.add_argument("--extra-tmx", type=Path, nargs="*", default=[])
    args = parser.parse_args()
    run_learn(args.profile, args.extra_tmx, args.stamps)


if __name__ == "__main__":
    main()
