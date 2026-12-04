"""Shared TMX read/write, stamp extraction, and PNG preview helpers."""
from __future__ import annotations

import base64
import os
import struct
import xml.etree.ElementTree as ET
import zlib
from pathlib import Path
from PIL import Image, ImageDraw

GID_MASK = 0x1FFFFFFF


def read_tmx(tmx_path: Path) -> dict:
    """Parse orthogonal TMX tile layers and object layers into plain Python dicts."""
    root = ET.parse(tmx_path).getroot()
    width = int(root.get("width"))
    height = int(root.get("height"))

    tilesets = []
    for ts in root.findall("tileset"):
        src = ts.get("source", "")
        tsx_path = (tmx_path.parent / src).resolve() if src else None
        tilesets.append({"firstgid": int(ts.get("firstgid", "1")), "source": src, "tsx_path": tsx_path})

    layers = {}
    for layer in root.findall("layer"):
        lname = layer.get("name", "Main")
        data = layer.find("data")
        enc = data.get("encoding", "")
        comp = data.get("compression", "")
        if enc == "base64":
            raw = base64.b64decode(data.text.strip())
            if comp == "zlib":
                raw = zlib.decompress(raw)
            gids = list(struct.unpack(f"<{width * height}I", raw))
        elif enc == "csv":
            gids = [int(v.strip()) for v in data.text.strip().split(",") if v.strip()]
        else:
            raise ValueError(f"Unsupported TMX encoding={enc!r} compression={comp!r}")
        layers[lname] = gids

    objects = []
    for og in root.findall("objectgroup"):
        gname = og.get("name", "Labels")
        for obj in og.findall("object"):
            objects.append(
                {
                    "group": gname,
                    "name": obj.get("name", ""),
                    "x": int(float(obj.get("x", "0"))) // 16,
                    "y": int(float(obj.get("y", "0"))) // 16,
                    "w": max(1, int(float(obj.get("width", "16"))) // 16),
                    "h": max(1, int(float(obj.get("height", "16"))) // 16),
                }
            )
    return {"width": width, "height": height, "tilesets": tilesets, "layers": layers, "objects": objects}


def write_tmx(
    tmx_path: Path,
    width: int,
    height: int,
    tsx_path: Path,
    layers: dict[str, list[int]],
    objects: list[dict] | None = None,
) -> None:
    """Write a standard base64+zlib TMX readable by Tiled."""
    rel_tsx = os.path.relpath(tsx_path, tmx_path.parent).replace("\\", "/")
    root = ET.Element(
        "map",
        {
            "version": "1.10",
            "tiledversion": "1.11.0",
            "orientation": "orthogonal",
            "renderorder": "right-down",
            "width": str(width),
            "height": str(height),
            "tilewidth": "16",
            "tileheight": "16",
            "infinite": "0",
        },
    )
    ET.SubElement(root, "tileset", {"firstgid": "1", "source": rel_tsx})
    for lname, gids in layers.items():
        if len(gids) != width * height:
            raise ValueError(f"Layer {lname} expected {width * height} gids, got {len(gids)}")
        layer_el = ET.SubElement(root, "layer", {"name": lname, "width": str(width), "height": str(height)})
        data_el = ET.SubElement(layer_el, "data", {"encoding": "base64", "compression": "zlib"})
        packed = struct.pack(f"<{len(gids)}I", *gids)
        data_el.text = base64.b64encode(zlib.compress(packed)).decode("ascii")

    if objects:
        og = ET.SubElement(root, "objectgroup", {"name": "Labels"})
        for idx, obj in enumerate(objects, start=1):
            ET.SubElement(
                og,
                "object",
                {
                    "id": str(idx),
                    "name": obj["name"],
                    "x": str(obj["x"] * 16),
                    "y": str(obj["y"] * 16),
                    "width": str(obj["w"] * 16),
                    "height": str(obj["h"] * 16),
                },
            )

    tree = ET.ElementTree(root)
    ET.indent(tree, space=" ")
    tmx_path.parent.mkdir(parents=True, exist_ok=True)
    tree.write(tmx_path, encoding="utf-8", xml_declaration=True)


def load_tsx_info(tsx_path: Path) -> dict:
    """Load tileset image path, columns, tile properties, and WangSets from a .tsx."""
    root = ET.parse(tsx_path).getroot()
    cols = int(root.get("columns", "32"))
    img_el = root.find("image")
    img_path = (tsx_path.parent / img_el.get("source")).resolve()
    props: dict[int, dict[str, object]] = {}
    for tile_el in root.findall("tile"):
        tid = int(tile_el.get("id"))
        tprops: dict[str, object] = {}
        pel = tile_el.find("properties")
        if pel is not None:
            for p in pel.findall("property"):
                val = p.get("value", "")
                tprops[p.get("name", "")] = (val.lower() == "true") if p.get("type") == "bool" else val
        props[tid] = tprops

    wangsets = {}
    ws_parent = root.find("wangsets")
    if ws_parent is not None:
        for ws in ws_parent.findall("wangset"):
            colors = {i + 1: c.get("name") for i, c in enumerate(ws.findall("wangcolor"))}
            wtiles = [
                {"tileid": int(wt.get("tileid")), "wangid": [int(x) for x in wt.get("wangid").split(",")]}
                for wt in ws.findall("wangtile")
            ]
            wangsets[ws.get("name")] = {"type": ws.get("type"), "colors": colors, "tiles": wtiles}
    return {"columns": cols, "image_path": img_path, "props": props, "wangsets": wangsets}


def extract_stamps(stamps_tmx: Path) -> dict[str, list[list[int]]]:
    """Extract named stamp matrices (2D gid lists) from object boxes on ch2_stamps.tmx."""
    parsed = read_tmx(stamps_tmx)
    w = parsed["width"]
    gids = next(iter(parsed["layers"].values()))
    stamps: dict[str, list[list[int]]] = {}
    for obj in parsed["objects"]:
        name = obj["name"].strip()
        if not name:
            continue
        matrix = []
        for dy in range(obj["h"]):
            row = []
            for dx in range(obj["w"]):
                row.append(gids[(obj["y"] + dy) * w + (obj["x"] + dx)] & GID_MASK)
            matrix.append(row)
        stamps[name] = matrix
    return stamps


def render_tmx_preview(
    tmx_path: Path,
    out_png: Path,
    scale: int = 2,
    tsx_override: Path | None = None,
    overlay_labels: bool = False,
) -> None:
    """Render a TMX to PNG (optionally drawing Labels boxes for stamp sheets)."""
    parsed = read_tmx(tmx_path)
    w, h = parsed["width"], parsed["height"]
    tsx_path = tsx_override or parsed["tilesets"][0]["tsx_path"]
    tsx = load_tsx_info(tsx_path)
    tex = Image.open(tsx["image_path"]).convert("RGBA")
    cols = tsx["columns"]

    canvas = Image.new("RGBA", (w * 16, h * 16), (20, 24, 30, 255))
    for gids in parsed["layers"].values():
        for idx, raw_gid in enumerate(gids):
            gid = raw_gid & GID_MASK
            if gid == 0:
                continue
            tid = gid - 1
            tx, ty = tid % cols, tid // cols
            x, y = idx % w, idx // w
            tile = tex.crop((tx * 16, ty * 16, (tx + 1) * 16, (ty + 1) * 16))
            canvas.paste(tile, (x * 16, y * 16), tile)

    scaled = canvas.resize((w * 16 * scale, h * 16 * scale), Image.Resampling.NEAREST)
    if overlay_labels and parsed["objects"]:
        draw = ImageDraw.Draw(scaled)
        for obj in parsed["objects"]:
            x0, y0 = obj["x"] * 16 * scale, obj["y"] * 16 * scale
            x1, y1 = (obj["x"] + obj["w"]) * 16 * scale - 1, (obj["y"] + obj["h"]) * 16 * scale - 1
            draw.rectangle([x0, y0, x1, y1], outline=(255, 220, 60, 255), width=2)
            draw.text((x0 + 2, max(0, y0 - 12)), obj["name"], fill=(255, 240, 140, 255))
    scaled.save(out_png)
