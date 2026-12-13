"""Import Te promotion battle animations, map sprites, and class cards.

1. Male Nomad Trooper (Levin64 FE6 Style):
   - Battle frames -> assets/battle_animations/Nomad_Trooper-Base[M]/{Sword,Bow}
   - SpriteFrames  -> data/battle_animation_tres/Nomad_Trooper_M_frames.tres
   - Map sprites   -> assets/graphics/map spirt/Nomad Trooper (M) {IS}-{stand,walk}.png
                      + data/map_sprite_frames/Nomad_Trooper_M_map_sprite.tres
   - Class card    -> assets/graphics/Class Card/Nomad Trooper (M) Bow {IS}.png
2. Male Ranger Bow supplement ([Ranger-Base] [M] Vanilla +Lance/5. Bow):
   - Battle frames -> assets/battle_animations/Ranger-Base[M]/Bow
   - Preserves existing Ranger_M_frames.tres sword animations and merges normalized bow clips.
"""

from __future__ import annotations

import shutil
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from battle_animation_format import read_resource, write_resource  # noqa: E402
from import_battle_animation import parse_animation_script, process_frame_image  # noqa: E402
from normalize_battle_animations import DEFAULT_SOURCE, normalize_paths  # noqa: E402

ROOT = Path(__file__).resolve().parents[2]
FE_REPO = Path(r"E:\Dream\资源\FE-Repo-main\FE-Repo-main")

LEVIN64_DIR = (
    FE_REPO
    / "Battle Animations/Mounted - Cavs, Paladins, Rangers/[Nomad Trooper Reskin][M]FE6 Style by Levin64"
)
RANGER_M_BOW_DIR = (
    FE_REPO
    / "Battle Animations/Mounted - Cavs, Paladins, Rangers/[Ranger-Base] [M] Vanilla +Lance/5. Bow"
)
NOMAD_M_STAND_SRC = (
    FE_REPO / "Map Sprites/Mounted - Cavs, Paladins, Rangers/Nomad Trooper (M) {IS}-stand.png"
)
NOMAD_M_WALK_SRC = (
    FE_REPO / "Map Sprites/Mounted - Cavs, Paladins, Rangers/Nomad Trooper (M) {IS}-walk.png"
)
NOMAD_M_CARD_SRC = (
    FE_REPO / "Class Cards/Mounted - Cavs, Paladins, Rangers/Nomad Trooper (M) Bow {IS}.png"
)


def _copy_frames(src_dir: Path, dest_rel: str) -> None:
    dest_dir = ROOT / dest_rel
    dest_dir.mkdir(parents=True, exist_ok=True)
    for png in sorted(src_dir.glob("*.png")):
        if "Sheet" in png.name:
            continue
        process_frame_image(str(png), str(dest_dir / png.name))


def _pick_script(src_dir: Path) -> Path:
    candidates = [
        p
        for p in sorted(src_dir.glob("*.txt"))
        if not p.name.startswith("README") and "without_comment" not in p.name
    ]
    if not candidates:
        candidates = sorted(src_dir.glob("*.txt"))
    if not candidates:
        raise FileNotFoundError(f"No .txt script in {src_dir}")
    return candidates[0]


def _build_sprite_frames(specs: list[tuple[Path, str, str]], tres_path: Path) -> None:
    ext_resources: list[str] = []
    tex_to_id: dict[str, str] = {}
    animations: list[str] = []
    idx = 1

    all_anims: dict[str, tuple[str, list[tuple[float, str]]]] = {}
    for src_dir, dest_rel, weapon_type in specs:
        _copy_frames(src_dir, dest_rel)
        parsed, _ = parse_animation_script(str(_pick_script(src_dir)), weapon_type)
        for anim_name, frames in parsed.items():
            if anim_name.endswith("_stand"):
                continue
            all_anims[anim_name] = (dest_rel, frames)
            for _, frame_file in frames:
                res_path = f"res://{dest_rel}/{frame_file}"
                if res_path not in tex_to_id:
                    safe = f"{idx}_{weapon_type}_{frame_file.replace('.', '_')}"
                    tex_to_id[res_path] = safe
                    ext_resources.append(
                        f'[ext_resource type="Texture2D" path="{res_path}" id="{safe}"]'
                    )
                    idx += 1

    for anim_name, (dest_rel, frames) in all_anims.items():
        entries = []
        for duration, frame_file in frames:
            res_id = tex_to_id[f"res://{dest_rel}/{frame_file}"]
            entries.append(f'{{\n"duration": {duration:.1f},\n"texture": ExtResource("{res_id}")\n}}')
        loop = "true" if anim_name.endswith("_idle") else "false"
        animations.append(
            f'{{\n"frames": [{", ".join(entries)}],\n"loop": {loop},\n"name": &"{anim_name}",\n"speed": 60.0\n}}'
        )

    tres_path.parent.mkdir(parents=True, exist_ok=True)
    content = (
        '[gd_resource type="SpriteFrames" format=3]\n\n'
        + "\n".join(ext_resources)
        + "\n\n[resource]\nanimations = [\n"
        + ",\n".join(animations)
        + "\n]\n"
    )
    tres_path.write_text(content, encoding="utf-8", newline="\n")


def import_nomad_trooper_m() -> None:
    # 1. Class card & map sprite sheets
    card_dest = ROOT / "assets/graphics/Class Card" / NOMAD_M_CARD_SRC.name
    shutil.copy2(NOMAD_M_CARD_SRC, card_dest)

    stand_dest = ROOT / "assets/graphics/map spirt" / NOMAD_M_STAND_SRC.name
    walk_dest = ROOT / "assets/graphics/map spirt" / NOMAD_M_WALK_SRC.name
    shutil.copy2(NOMAD_M_STAND_SRC, stand_dest)
    shutil.copy2(NOMAD_M_WALK_SRC, walk_dest)

    # 2. Map SpriteFrames resource (matching Ranger_M_map_sprite.tres atlas layout)
    stand_res = f"res://assets/graphics/map spirt/{NOMAD_M_STAND_SRC.name}"
    walk_res = f"res://assets/graphics/map spirt/{NOMAD_M_WALK_SRC.name}"
    map_tres = ROOT / "data/map_sprite_frames/Nomad_Trooper_M_map_sprite.tres"
    atlas_subs = []
    for i in range(3):
        atlas_subs.append(
            f'[sub_resource type="AtlasTexture" id="AtlasTexture_s{i}"]\n'
            f'atlas = ExtResource("1_stand")\nregion = Rect2(0, {i * 32}, 16, 32)'
        )
    for i in range(15):
        atlas_subs.append(
            f'[sub_resource type="AtlasTexture" id="AtlasTexture_w{i}"]\n'
            f'atlas = ExtResource("2_walk")\nregion = Rect2(0, {i * 32}, 32, 32)'
        )

    def _seq(prefix: str, ids: list[int], durs: list[float]) -> str:
        return ", ".join(
            f'{{\n"duration": {d:.1f},\n"texture": SubResource("AtlasTexture_{prefix}{i}")\n}}'
            for i, d in zip(ids, durs)
        )

    map_content = (
        '[gd_resource type="SpriteFrames" format=3]\n\n'
        f'[ext_resource type="Texture2D" path="{stand_res}" id="1_stand"]\n'
        f'[ext_resource type="Texture2D" path="{walk_res}" id="2_walk"]\n\n'
        + "\n\n".join(atlas_subs)
        + '\n\n[resource]\nanimations = [{\n'
        f'"frames": [{_seq("s", [0, 1, 2, 1], [1.0, 1.0, 1.0, 1.0])}],\n"loop": true,\n"name": &"idle",\n"speed": 5.0\n}}, {{\n'
        f'"frames": [{_seq("w", [12, 13, 14, 13], [1.0, 1.0, 1.0, 1.0])}],\n"loop": true,\n"name": &"idle_selected",\n"speed": 5.0\n}}, {{\n'
        f'"frames": [{_seq("w", [4, 5, 6, 7], [1.0, 1.0, 1.0, 1.0])}],\n"loop": true,\n"name": &"move_down",\n"speed": 7.0\n}}, {{\n'
        f'"frames": [{_seq("w", [0, 1, 2, 3], [1.0, 1.0, 1.0, 1.0])}],\n"loop": true,\n"name": &"move_left",\n"speed": 7.0\n}}, {{\n'
        f'"frames": [{_seq("w", [8, 9, 10, 11], [1.0, 1.0, 1.0, 1.0])}],\n"loop": true,\n"name": &"move_up",\n"speed": 7.0\n}}]\n'
    )
    map_tres.write_text(map_content, encoding="utf-8", newline="\n")

    # 3. Battle animations SpriteFrames (Sword + Bow from Levin64) + normalize
    nomad_tres = ROOT / "data/battle_animation_tres/Nomad_Trooper_M_frames.tres"
    _build_sprite_frames(
        [
            (LEVIN64_DIR / "1. Sword", "assets/battle_animations/Nomad_Trooper-Base[M]/Sword", "sword"),
            (LEVIN64_DIR / "5. Bow", "assets/battle_animations/Nomad_Trooper-Base[M]/Bow", "bow"),
        ],
        nomad_tres,
    )
    normalize_paths([nomad_tres], DEFAULT_SOURCE, write=True)
    # Add bow arrow-release impact timing alongside Sword impacts for Levin64.
    n_txt, n_anims, _ = read_resource(nomad_tres)
    write_resource(
        nomad_tres,
        n_txt,
        n_anims,
        {
            "version": 1,
            "aliases": {
                "sword_critical": "sword_crit",
                "sword_stand": "sword_idle",
                "sword_mode_11": "sword_idle",
                "sword_idle_ranged": "sword_idle",
                "sword_dodge_ranged": "sword_dodge",
                "bow_critical": "bow_crit",
                "bow_stand": "bow_idle",
                "bow_mode_11": "bow_idle",
                "bow_idle_ranged": "bow_idle",
                "bow_dodge_ranged": "bow_dodge",
            },
            "impacts": {
                "sword": 0.6,
                "sword_crit": 2.0,
                "sword_miss": 0.6333333333333333,
                "bow": 1.0,
                "bow_ranged": 1.0,
                "bow_crit": 1.4666667,
                "bow_ranged_crit": 1.4666667,
            },
        },
    )


def supplement_ranger_m_bow() -> None:
    temp_tres = ROOT / "data/battle_animation_tres/_tmp_ranger_bow.tres"
    _build_sprite_frames(
        [(RANGER_M_BOW_DIR, "assets/battle_animations/Ranger-Base[M]/Bow", "bow")],
        temp_tres,
    )
    # Normalize the temporary bow resource against [Ranger-Base] [M] Vanilla +Lance script
    normalize_paths([temp_tres], DEFAULT_SOURCE, write=True)

    ranger_tres = ROOT / "data/battle_animation_tres/Ranger_M_frames.tres"
    orig_text, ranger_anims, ranger_tex = read_resource(ranger_tres)
    _, bow_anims, bow_tex = read_resource(temp_tres)
    temp_tres.unlink()

    # Merge missing bow animations and textures into Ranger_M_frames.tres while preserving sword/sword_idle.
    merged_anims = {k: v for k, v in ranger_anims.items() if not k.endswith("_stand")}
    path_to_ext = {p: ext for ext, p in ranger_tex.items()}
    used_ids = {ext.split('"')[1] for ext in ranger_tex}
    for k, anim in bow_anims.items():
        if k in merged_anims:
            continue
        merged_frames = []
        for dur, tid in anim["frames"]:
            path = bow_tex[tid]
            existing_ext = path_to_ext.get(path)
            if existing_ext is None:
                raw_id = tid.split('"')[1]
                new_id = f"bow_{raw_id}"
                while new_id in used_ids:
                    new_id += "_b"
                used_ids.add(new_id)
                existing_ext = f'ExtResource("{new_id}")'
                path_to_ext[path] = existing_ext
                orig_text = orig_text.replace(
                    "[resource]",
                    f'[ext_resource type="Texture2D" path="{path}" id="{new_id}"]\n\n[resource]',
                    1,
                )
            merged_frames.append((dur, existing_ext))
        merged_anims[k] = {
            "frames": merged_frames,
            "loop": anim["loop"],
            "speed": anim["speed"],
        }

    # Build clean aliases/impacts preserving version=1 contract
    metadata = {
        "version": 1,
        "aliases": {
            "bow_critical": "bow_crit",
            "bow_stand": "bow_idle",
            "bow_mode_11": "bow_idle",
            "bow_idle_ranged": "bow_idle",
            "bow_dodge_ranged": "bow_dodge",
        },
        "impacts": {
            "bow": 1.0,
            "bow_ranged": 1.0,
            "bow_crit": 1.4666667,
            "bow_ranged_crit": 1.4666667,
        },
    }
    write_resource(ranger_tres, orig_text, merged_anims, metadata)


if __name__ == "__main__":
    import_nomad_trooper_m()
    supplement_ranger_m_bow()
    print("Successfully imported Nomad_Trooper_M and Ranger_M bow animations.")
