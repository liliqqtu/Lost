"""Generate a pre-classified Tiled .tsx tileset from FE8 .mapchip_config and sync JSON catalog."""
from __future__ import annotations

import argparse
import json
import os
import xml.etree.ElementTree as ET
from collections import defaultdict
from pathlib import Path
from PIL import Image

from fe8_terrain_map import (
    build_tile_metadata,
    load_catalog,
    read_mapchip_terrains,
    tile_is_visible,
)

ROOT = Path(__file__).resolve().parents[2]
DEFAULT_IMAGE = ROOT / "assets/graphics/Tilesets/FE8 - Fort - 3c003d3e.png"
DEFAULT_MAPCHIP = Path(
    r"E:\Dream\资源\FE-Repo-main\FE-Repo-main\Tilesets\[A] Vanilla + Custom Palettes - Tilesets\[FE8] Fort - Tileset\1. Fort - Tileset.mapchip_config"
)
DEFAULT_TSX = ROOT / "tools/tiled/FE8_Fort.tsx"
DEFAULT_JSON = ROOT / "tools/tiled/FE8_Fort_catalog.json"

# Starter WangSets so Tiled opens with ready-made Terrain brushes for user refinement.
STARTER_WANGSETS = [
    {
        "name": "Outdoor_Ground",
        "type": "corner",
        "tile": 6,
        "colors": [
            ("Grass", "#4fa64f", 6),
            ("Road", "#d9c27e", 21 * 32 + 25),
            ("Forest", "#24592c", 9 * 32 + 1),
        ],
        "tiles": [
            (6, "0,1,0,1,0,1,0,1"),
            (5 * 32 + 7, "0,1,0,1,0,1,0,1"),
            (5 * 32 + 13, "0,1,0,1,0,1,0,1"),
            (6 * 32 + 6, "0,1,0,1,0,1,0,1"),
            (21 * 32 + 25, "0,2,0,2,0,2,0,2"),
            (24 * 32 + 26, "0,2,0,2,0,2,0,2"),
            (9 * 32 + 1, "0,3,0,3,0,3,0,3"),
        ],
    },
    {
        "name": "Interior_Architecture",
        "type": "corner",
        "tile": 13 * 32 + 10,
        "colors": [
            ("WallCap", "#e6d8a8", 13 * 32 + 10),
            ("CobbleFloor", "#8a8578", 25 * 32 + 21),
            ("TanFloor", "#c2a86b", 22 * 32 + 17),
            ("Carpet", "#8a36a8", 14 * 32 + 19),
        ],
        "tiles": [
            (13 * 32 + 10, "0,1,0,1,0,1,0,1"),
            (14 * 32 + 10, "0,1,0,1,0,1,0,1"),
            (25 * 32 + 21, "0,2,0,2,0,2,0,2"),
            (25 * 32 + 22, "0,2,0,2,0,2,0,2"),
            (22 * 32 + 17, "0,3,0,3,0,3,0,3"),
            (23 * 32 + 17, "0,3,0,3,0,3,0,3"),
            (14 * 32 + 19, "0,4,0,4,0,4,0,4"),
        ],
    },
]


def _append_property(props_el: ET.Element, name: str, value: object) -> None:
    prop = ET.SubElement(props_el, "property", {"name": name})
    if isinstance(value, bool):
        prop.set("type", "bool")
        prop.set("value", "true" if value else "false")
    else:
        prop.set("value", str(value))


def build_tsx(image_path: Path, mapchip_path: Path, tsx_path: Path) -> None:
    """Create FE8_Fort.tsx with mapchip-derived properties and starter WangSets."""
    catalog = load_catalog(ROOT)
    terrains = read_mapchip_terrains(mapchip_path)
    image = Image.open(image_path).convert("RGBA")
    cols = image.width // 16
    rows = image.height // 16
    tilecount = cols * rows

    rel_image = os.path.relpath(image_path, tsx_path.parent).replace("\\", "/")
    root_el = ET.Element(
        "tileset",
        {
            "version": "1.10",
            "tiledversion": "1.11.0",
            "name": tsx_path.stem,
            "tilewidth": "16",
            "tileheight": "16",
            "tilecount": str(tilecount),
            "columns": str(cols),
        },
    )
    ET.SubElement(
        root_el,
        "image",
        {"source": rel_image, "width": str(image.width), "height": str(image.height)},
    )

    for tid in range(tilecount):
        tx, ty = tid % cols, tid // cols
        gba_id = terrains[tid]
        if tid != 0 and not tile_is_visible(image, tx, ty):
            continue
        meta = build_tile_metadata(tx, ty, gba_id, catalog, prefix=tsx_path.stem.lower())
        tile_el = ET.SubElement(root_el, "tile", {"id": str(tid)})
        props_el = ET.SubElement(tile_el, "properties")
        for key, val in meta.items():
            _append_property(props_el, key, val)

    wangsets_el = ET.SubElement(root_el, "wangsets")
    for ws in STARTER_WANGSETS:
        ws_el = ET.SubElement(
            wangsets_el,
            "wangset",
            {"name": ws["name"], "type": ws["type"], "tile": str(ws["tile"])},
        )
        for cname, color, ctile in ws["colors"]:
            ET.SubElement(
                ws_el,
                "wangcolor",
                {"name": cname, "color": color, "tile": str(ctile), "probability": "1"},
            )
        for tid, wangid in ws["tiles"]:
            ET.SubElement(ws_el, "wangtile", {"tileid": str(tid), "wangid": wangid})

    tree = ET.ElementTree(root_el)
    ET.indent(tree, space=" ")
    tsx_path.parent.mkdir(parents=True, exist_ok=True)
    tree.write(tsx_path, encoding="utf-8", xml_declaration=True)


def sync_json_from_tsx(tsx_path: Path, json_path: Path) -> dict:
    """Parse a Tiled .tsx (including user-edited WangSets/properties) into AI-readable JSON."""
    root_el = ET.parse(tsx_path).getroot()
    cols = int(root_el.get("columns", "32"))
    by_terrain: dict[str, list[dict]] = defaultdict(list)
    tiles: dict[str, dict] = {}

    for tile_el in root_el.findall("tile"):
        tid = int(tile_el.get("id"))
        tx, ty = tid % cols, tid // cols
        props: dict[str, object] = {}
        props_el = tile_el.find("properties")
        if props_el is not None:
            for p in props_el.findall("property"):
                pname = p.get("name", "")
                pval = p.get("value", "")
                if p.get("type") == "bool":
                    props[pname] = pval.lower() == "true"
                else:
                    props[pname] = pval
        entry = {"id": tid, "cell": [tx, ty], "properties": props}
        tiles[str(tid)] = entry
        tname = str(props.get("Name", "未分类"))
        by_terrain[tname].append({"id": tid, "cell": [tx, ty], "tile_id": props.get("图块ID", "")})

    wangsets = []
    wangsets_el = root_el.find("wangsets")
    if wangsets_el is not None:
        for ws_el in wangsets_el.findall("wangset"):
            colors = [
                {"index": i + 1, "name": c.get("name"), "tile": int(c.get("tile", "-1"))}
                for i, c in enumerate(ws_el.findall("wangcolor"))
            ]
            wtiles = [
                {
                    "tileid": int(wt.get("tileid")),
                    "cell": [int(wt.get("tileid")) % cols, int(wt.get("tileid")) // cols],
                    "wangid": wt.get("wangid"),
                }
                for wt in ws_el.findall("wangtile")
            ]
            wangsets.append(
                {
                    "name": ws_el.get("name"),
                    "type": ws_el.get("type"),
                    "colors": colors,
                    "tiles": wtiles,
                }
            )

    summary = {
        "tsx": tsx_path.name,
        "columns": cols,
        "terrain_counts": {k: len(v) for k, v in sorted(by_terrain.items())},
        "by_terrain": dict(sorted(by_terrain.items())),
        "wangsets": wangsets,
        "tiles": tiles,
    }
    json_path.write_text(json.dumps(summary, ensure_ascii=False, indent=2), encoding="utf-8")
    return summary


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--sync-json", action="store_true", help="Only re-sync JSON from an edited .tsx without overwriting .tsx")
    parser.add_argument("--image", type=Path, default=DEFAULT_IMAGE)
    parser.add_argument("--mapchip", type=Path, default=DEFAULT_MAPCHIP)
    parser.add_argument("--tsx", type=Path, default=DEFAULT_TSX)
    parser.add_argument("--json", type=Path, default=DEFAULT_JSON)
    args = parser.parse_args()

    if not args.sync_json:
        build_tsx(args.image, args.mapchip, args.tsx)
        print(f"Generated {args.tsx}")
    summary = sync_json_from_tsx(args.tsx, args.json)
    print(f"Synced {args.json}: terrains={summary['terrain_counts']}")


if __name__ == "__main__":
    main()
