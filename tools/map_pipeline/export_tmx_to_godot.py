"""Export a Tiled .tmx + .tsx map into Godot TileSet (.tres) and Level TileMapLayer (.tscn)."""
from __future__ import annotations

import argparse
import base64
import json
import re
import struct
from pathlib import Path

from fe8_terrain_map import load_catalog
from tmx_io import GID_MASK, load_tsx_info, read_tmx

ROOT = Path(__file__).resolve().parents[2]
DEFAULT_TMX = ROOT / "tools/tiled/level_2_draft.tmx"
DEFAULT_TRES = ROOT / "data/terrain/chapter_2_tileset.tres"
DEFAULT_TSCN = ROOT / "scene/level/level_2/level_2.tscn"

PROP_ORDER = ["Name", "地形ID", "图块ID", "状态", "对应图块ID", "地面规则", "飞行可通行"]


def _res_path(path: Path) -> str:
    rel = path.resolve().relative_to(ROOT.resolve()).as_posix()
    return f"res://{rel}"


def _resolve_uid(tres_path: Path) -> str:
    if tres_path.exists():
        m = re.search(r'uid="(uid://[^"]+)"', tres_path.read_text(encoding="utf-8").splitlines()[0])
        if m:
            return f' uid="{m.group(1)}"'
    return ""


def _build_tres_text(
    tsx: dict,
    used_tids: set[int],
    catalog: dict,
    story_floor: tuple[int, int],
    story_wall: tuple[int, int],
    tres_path: Path,
) -> str:
    cols = tsx["columns"]
    for fx, fy in (story_floor, story_wall):
        used_tids.add(fy * cols + fx)

    uid_attr = _resolve_uid(tres_path)
    lines = [
        f'[gd_resource type="TileSet" format=3{uid_attr}]\n',
        f'[ext_resource type="Texture2D" path="{_res_path(tsx["image_path"])}" id="tex0"]\n',
        '\n[sub_resource type="TileSetAtlasSource" id="Atlas0"]\ntexture = ExtResource("tex0")\n',
    ]

    for tid in sorted(used_tids):
        tx, ty = tid % cols, tid // cols
        props = tsx["props"].get(tid)
        if not props or not props.get("Name"):
            raise ValueError(f"Tile id={tid} ({tx},{ty}) has no Name property in .tsx")
        lines.append(f"{tx}:{ty}/0 = 0\n")
        for idx, pname in enumerate(PROP_ORDER):
            val = props.get(pname, False if pname == "飞行可通行" else "")
            if val == "" and pname in ("状态", "对应图块ID"):
                continue
            lines.append(f"{tx}:{ty}/0/custom_data_{idx} = {json.dumps(val, ensure_ascii=False)}\n")

    lines.append("\n[resource]\n")
    for idx, field in enumerate(catalog["fields"]):
        lines.append(
            f'custom_data_layer_{idx}/name = "{field["name"]}"\n'
            f'custom_data_layer_{idx}/type = {field["godot_variant_type"]}\n'
        )
    lines.append('sources/0 = SubResource("Atlas0")\n')
    lines.append(f"metadata/story_floor = Vector3i(0, {story_floor[0]}, {story_floor[1]})\n")
    lines.append(f"metadata/story_wall = Vector3i(0, {story_wall[0]}, {story_wall[1]})\n")
    return "".join(lines)


def _build_tile_map_data(gids: list[int], width: int, cols: int) -> str:
    payload = bytearray(b"\x00\x00")
    for idx, raw_gid in enumerate(gids):
        gid = raw_gid & GID_MASK
        if gid == 0:
            continue
        tid = gid - 1
        tx, ty = tid % cols, tid // cols
        x, y = idx % width, idx // width
        payload += struct.pack("<6h", x, y, 0, tx, ty, 0)
    return base64.b64encode(payload).decode("ascii")


def _infer_story_anchors(tsx: dict, used_tids: set[int]) -> tuple[tuple[int, int], tuple[int, int]]:
    cols = tsx["columns"]

    def pick(target_role: str, terrain_name: str, fallback: tuple[int, int]) -> tuple[int, int]:
        best = None
        best_cnt = -1
        for tid, props in tsx["props"].items():
            if props.get("Name") != terrain_name:
                continue
            cnt = int(props.get("ref_count", "0") or 0)
            score = cnt + (10000 if props.get("role") == target_role else 0) + (500 if tid in used_tids else 0)
            if score > best_cnt:
                best_cnt = score
                best = (tid % cols, tid // cols)
        return best or fallback

    return pick("floor_clean", "地板", (21, 25)), pick("wall_cap_h", "墙壁", (10, 13))


def export_to_godot(
    tmx_path: Path,
    tres_path: Path,
    tscn_path: Path,
    story_floor: tuple[int, int] | None = None,
    story_wall: tuple[int, int] | None = None,
    dry_run: bool = False,
) -> None:
    """Validate TMX+TSX and export Godot TileSet .tres and TileMapLayer .tscn."""
    parsed = read_tmx(tmx_path)
    if not parsed["tilesets"] or not parsed["tilesets"][0]["tsx_path"]:
        raise ValueError(f"TMX {tmx_path} must reference an external .tsx tileset")
    tsx_path = parsed["tilesets"][0]["tsx_path"]
    tsx = load_tsx_info(tsx_path)
    catalog = load_catalog(ROOT)

    # Flatten layers in draw order (later layers overwrite earlier ones).
    w, h = parsed["width"], parsed["height"]
    merged = [0] * (w * h)
    for gids in parsed["layers"].values():
        for i, gid in enumerate(gids):
            if (gid & GID_MASK) > 0:
                merged[i] = gid & GID_MASK

    used_tids = {g - 1 for g in merged if g > 0}
    id_to_tid = {p.get("图块ID", ""): tid for tid, p in tsx["props"].items() if p.get("图块ID")}
    for tid in list(used_tids):
        pair_id = tsx["props"].get(tid, {}).get("对应图块ID", "")
        if pair_id in id_to_tid:
            used_tids.add(id_to_tid[pair_id])
    auto_floor, auto_wall = _infer_story_anchors(tsx, used_tids)
    story_floor = story_floor or auto_floor
    story_wall = story_wall or auto_wall
    if any(tsx["props"].get(t, {}).get("Name") == "村庄" for t in used_tids):
        for cx, cy in ((4, 30), (1, 28), (4, 28)):
            ctid = cy * tsx["columns"] + cx
            if ctid in tsx["props"]:
                used_tids.add(ctid)
    tres_text = _build_tres_text(tsx, used_tids, catalog, story_floor, story_wall, tres_path)
    encoded_data = _build_tile_map_data(merged, w, tsx["columns"])

    tscn_src = tscn_path.read_text(encoding="utf-8") if tscn_path.exists() else DEFAULT_TSCN.read_text(encoding="utf-8")
    tres_res = _res_path(tres_path) if tres_path.resolve().is_relative_to(ROOT.resolve()) else str(tres_path)
    tscn_new = re.sub(
        r'path="res://data/terrain/chapter(?:_\d+)?_tileset\.tres"',
        f'path="{tres_res}"',
        tscn_src,
    )
    tscn_new = re.sub(
        r'tile_map_data = PackedByteArray\("[^"\n]*"\)',
        f'tile_map_data = PackedByteArray("{encoded_data}")',
        tscn_new,
        count=1,
    )

    if dry_run:
        print(f"[DRY-RUN] Validated {tmx_path}: {w}x{h}, {len(used_tids)} unique tiles, payload={len(encoded_data)} chars")
        return

    tres_path.parent.mkdir(parents=True, exist_ok=True)
    tres_path.write_text(tres_text, encoding="utf-8")
    tscn_path.parent.mkdir(parents=True, exist_ok=True)
    tscn_path.write_text(tscn_new, encoding="utf-8")
    print(f"Exported {tres_path} ({len(used_tids)} tiles) and updated {tscn_path}")


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--tmx", type=Path, default=DEFAULT_TMX)
    parser.add_argument("--tres", type=Path, default=DEFAULT_TRES)
    parser.add_argument("--tscn", type=Path, default=DEFAULT_TSCN)
    parser.add_argument("--floor-tile", type=str, default="", help="Override story_floor atlas x,y")
    parser.add_argument("--wall-tile", type=str, default="", help="Override story_wall atlas x,y")
    parser.add_argument("--dry-run", action="store_true", help="Validate only; do not overwrite Godot files")
    args = parser.parse_args()
    fl = tuple(int(v) for v in args.floor_tile.split(",")) if args.floor_tile else None
    wl = tuple(int(v) for v in args.wall_tile.split(",")) if args.wall_tile else None
    export_to_godot(args.tmx, args.tres, args.tscn, story_floor=fl, story_wall=wl, dry_run=args.dry_run)


if __name__ == "__main__":
    main()
