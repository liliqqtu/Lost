"""
FE8 全魔物职业完整资源与场景构建流水线
----------------------------------------
从 FE-Repo-main 检索并导入《圣魔之光石》全部 20 种魔物职业（含下位/上位/特殊/魔王）：
1. 战斗动画（488x160 穿刺帧方案 A 合成 -> 248x160 + SpriteFrames .tres + normalize_paths 规范化）
2. 地图精灵（stand / walk 拷贝，16x48 自动对齐补齐为 16x96，支持 16x96 与 32x96，生成 map_sprite.tres）
3. 职业卡（Class Card 拷贝）
4. ClassData (.tres，含 FE8 原版上限、特性标签 monster/flier/cavalry/dragon、职业卡)
5. 敌军单位预设场景（scene/character/units/enemy/<cls_key>.tscn）
"""

import os
import re
import sys
import shutil
import subprocess
from pathlib import Path
from typing import Dict, List, Tuple
from PIL import Image

SCRIPT_DIR = Path(__file__).resolve().parent
PROJECT_ROOT = SCRIPT_DIR.parents[1]
sys.path.insert(0, str(SCRIPT_DIR))

from import_battle_animation import process_frame_image
from normalize_battle_animations import normalize_paths

sys.stdout.reconfigure(encoding="utf-8")
sys.stderr.reconfigure(encoding="utf-8")

REPO_ROOT = Path(r"E:\Dream\资源\FE-Repo-main\FE-Repo-main")
BA_REPO = REPO_ROOT / "Battle Animations"
MS_REPO = REPO_ROOT / "Map Sprites"
CC_REPO = REPO_ROOT / "Class Cards"
GODOT_BIN = r"E:\Godot\Godot_v4.7-stable_mono_win64\Godot_v4.7-stable_mono_win64_console.exe"

BA_OUT = PROJECT_ROOT / "assets" / "battle_animations"
TRES_OUT = PROJECT_ROOT / "data" / "battle_animation_tres"
SPIRT_OUT = PROJECT_ROOT / "assets" / "graphics" / "map spirt"
MAP_OUT = PROJECT_ROOT / "data" / "map_sprite_frames"
CARD_OUT = PROJECT_ROOT / "assets" / "graphics" / "Class Card"
CLASS_OUT = PROJECT_ROOT / "data" / "class_data"
ENEMY_OUT = PROJECT_ROOT / "scene" / "character" / "units" / "enemy"

# Mode mapping for normal weapons & monster/dragonstone
STANDARD_MODE_MAP = {
    1: ["{wpn}"],
    3: ["{wpn}_crit", "{wpn}_critical"],
    5: ["{wpn}_ranged"],
    6: ["{wpn}_ranged_crit"],
    7: ["{wpn}_dodge"],
    8: ["{wpn}_dodge_ranged"],
    9: ["{wpn}_stand"],
    10: ["{wpn}_idle"],
    12: ["{wpn}_miss"],
}

HANDAXE_MODE_MAP = {
    1: ["axe_ranged"],
    3: ["axe_ranged_crit"],
    5: ["axe_ranged"],
    6: ["axe_ranged_crit"],
}

UNARMED_MODE_MAP = {
    7: ["unarmed_dodge"],
    8: ["unarmed_dodge_ranged"],
    9: ["unarmed_stand"],
    10: ["unarmed_idle"],
}

MAGIC_MODE_MAP = {
    1: ["magic_start"],
    3: ["magic_start_crit"],
    5: ["magic_ranged"],
    6: ["magic_ranged_crit"],
    7: ["magic_dodge"],
    8: ["magic_dodge_ranged"],
    9: ["magic_stand"],
    10: ["magic_idle"],
    12: ["magic_miss"],
}

# 20 FE8 Monster definitions
# anim_specs entries: (src_subpath_under_BA, dest_anim_subdir, weapon_family, txt_override_or_None)
MONSTERS = [
    {
        "tag": "Revenant",
        "cls_key": "revenant",
        "cn_name": "僵尸",
        "cn_info": "失去灵魂、依靠本能袭击活人的腐朽魔物",
        "is_promoted": False,
        "mount_type": 0,
        "traits": ["monster"],
        "ranks": [],
        "con": 8,
        "move": 4,
        "caps": (50, 20, 10, 20, 20, 20, 20, 30),
        "power": 2,
        "anim_folder": "Revenant-Base[U]",
        "anims": [
            (r"Monsters - Basic Types\[Zombie-Base] [U] Revenant Vanilla +Weapons\8. Monster", "Monster", "monster", None),
        ],
        "stand": r"Monsters - Basic Types\Zombie (U) {IS}-stand.png",
        "walk": r"Monsters - Basic Types\Zombie (U) {IS}-walk.png",
        "card": r"Monsters - Basic Types\Revenant {IS}.png",
    },
    {
        "tag": "Entombed",
        "cls_key": "entombed",
        "cn_name": "腐尸王",
        "cn_info": "历经岁月侵蚀却更具攻击性的上位僵尸魔物",
        "is_promoted": True,
        "mount_type": 0,
        "traits": ["monster"],
        "ranks": [],
        "con": 12,
        "move": 5,
        "caps": (60, 25, 15, 25, 22, 23, 22, 30),
        "power": 3,
        "anim_folder": "Entombed-Base[U]",
        "anims": [
            (r"Monsters - Basic Types\[Zombie-Base] [U] Vanilla Entombed +Ranged\8. Monster", "Monster", "monster", None),
        ],
        "stand": r"Monsters - Basic Types\Zombie (U) Entombed {IS}-stand.png",
        "walk": r"Monsters - Basic Types\Zombie (U) {IS}-walk.png",
        "card": r"Monsters - Basic Types\Revenant Entombed {IS}.png",
    },
    {
        "tag": "Bonewalker",
        "cls_key": "bonewalker",
        "cn_name": "骷髅兵",
        "cn_info": "被黑魔法驱使、手持兵器作战的骸骨魔物",
        "is_promoted": False,
        "mount_type": 0,
        "traits": ["monster"],
        "ranks": ["rank_sword", "rank_lance", "rank_bow"],
        "con": 8,
        "move": 5,
        "caps": (50, 20, 10, 20, 20, 20, 20, 30),
        "power": 3,
        "anim_folder": "Bonewalker-Base[U]",
        "anims": [
            (r"Monsters - Basic Types\[Skeleton-Base] [U] Bonewalker Vanilla +Weapons\1. Sword", "Sword", "sword", "Sword.txt"),
            (r"Monsters - Basic Types\[Skeleton-Base] [U] Bonewalker Vanilla +Weapons\2. Lance", "Lance", "lance", "Lance.txt"),
            (r"Monsters - Basic Types\[Skeleton-Base] [U] Bonewalker Vanilla +Weapons\5. Bow", "Bow", "bow", "Bow.txt"),
            (r"Monsters - Basic Types\[Skeleton-Base] [U] Bonewalker Vanilla +Weapons\8. Unarmed", "Unarmed", "unarmed", None),
        ],
        "stand": r"Monsters - Basic Types\Bonewalker (U) Sword {IS}-stand.png",
        "walk": r"Monsters - Basic Types\Bonewalker (U) Sword {IS}-walk.png",
        "card": r"Monsters - Basic Types\Bonewalker Sword {IS}.png",
    },
    {
        "tag": "Wight",
        "cls_key": "wight",
        "cn_name": "死灵骑士",
        "cn_info": "装备精良兵器、具备高超战斗技巧的高阶骷髅兵",
        "is_promoted": True,
        "mount_type": 0,
        "traits": ["monster"],
        "ranks": ["rank_sword", "rank_lance", "rank_axe", "rank_bow"],
        "con": 10,
        "move": 6,
        "caps": (60, 26, 15, 27, 25, 25, 22, 30),
        "power": 3,
        "anim_folder": "Wight-Base[U]",
        "anims": [
            (r"Monsters - Basic Types\[Skeleton-Base] [U] Wight Repal by Teraspark +Weapons\1. Sword", "Sword", "sword", None),
            (r"Monsters - Basic Types\[Skeleton-Base] [U] Wight Repal by Teraspark +Weapons\2. Lance", "Lance", "lance", None),
            (r"Monsters - Basic Types\[Skeleton-Base] [U] Wight Repal by Teraspark +Weapons\3. Axe (Handaxe Ranged)", "Axe", "axe", None),
            (r"Monsters - Basic Types\[Skeleton-Base] [U] Wight Repal by Teraspark +Weapons\5. Bow", "Bow", "bow", None),
            (r"Monsters - Basic Types\[Skeleton-Base] [U] Wight Repal by Teraspark +Weapons\8. Unarmed", "Unarmed", "unarmed", None),
        ],
        "stand": r"Monsters - Basic Types\Bonewalker (U) Wight Sword {IS}-stand.png",
        "walk": r"Monsters - Basic Types\Bonewalker (U) Wight Sword {IS}-walk.png",
        "card": r"Monsters - Basic Types\Bonewalker Wight Sword {IS}.png",
    },
    {
        "tag": "Bael",
        "cls_key": "bael",
        "cn_name": "巨蜘蛛",
        "cn_info": "潜伏在暗处的巨大毒蛛魔物，擅长在山地爬行突袭",
        "is_promoted": False,
        "mount_type": 0,
        "traits": ["monster"],
        "ranks": [],
        "con": 10,
        "move": 5,
        "caps": (50, 20, 10, 20, 20, 20, 20, 30),
        "power": 3,
        "anim_folder": "Bael-Base[U]",
        "anims": [
            (r"Monsters - Basic Types\[Spider-Base] [U] Vanilla FE8 Bael\8. Monster", "Monster", "monster", None),
        ],
        "stand": r"Monsters - Basic Types\Bael (U) {IS}-stand.png",
        "walk": r"Monsters - Basic Types\Bael (U) {IS}-walk.png",
        "card": r"Monsters - Basic Types\Bael {IS}.png",
    },
    {
        "tag": "Elder_Bael",
        "cls_key": "elder_bael",
        "cn_name": "长老蜘蛛",
        "cn_info": "体格硕大、拥有剧毒尖牙的上位巨蛛魔物",
        "is_promoted": True,
        "mount_type": 0,
        "traits": ["monster"],
        "ranks": [],
        "con": 14,
        "move": 6,
        "caps": (60, 27, 15, 25, 24, 26, 22, 30),
        "power": 3,
        "anim_folder": "Elder_Bael-Base[U]",
        "anims": [
            (r"Monsters - Basic Types\[Spider-Base] [U] Elder Bael Vanilla\8. Monster", "Monster", "monster", None),
        ],
        "stand": r"Monsters - Basic Types\Bael (U) Elder {IS}-stand.png",
        "walk": r"Monsters - Basic Types\Bael (U) Elder {IS}-walk.png",
        "card": r"Monsters - Basic Types\Bael Elder {IS}.png",
    },
    {
        "tag": "Mauthe_Doog",
        "cls_key": "mauthe_doog",
        "cn_name": "地狱犬",
        "cn_info": "速度极快、成群猎杀旅人的魔界恶犬",
        "is_promoted": False,
        "mount_type": 0,
        "traits": ["monster"],
        "ranks": [],
        "con": 9,
        "move": 7,
        "caps": (50, 20, 10, 20, 20, 20, 20, 30),
        "power": 3,
        "anim_folder": "Mauthe_Doog-Base[U]",
        "anims": [
            (r"Monsters - Basic Types\[Wolf-Base] [U] Hellhound Vanilla\8. Monster", "Monster", "monster", None),
        ],
        "stand": r"Monsters - Basic Types\Wolf (U) {IS}-stand.png",
        "walk": r"Monsters - Basic Types\Wolf (U) {IS}-walk.png",
        "card": r"Monsters - Basic Types\Mauthe Doog {IS}.png",
    },
    {
        "tag": "Gwyllgi",
        "cls_key": "gwyllgi",
        "cn_name": "冥界魔狼",
        "cn_info": "全身燃起妖炎、迅猛无比的上位魔狼",
        "is_promoted": True,
        "mount_type": 0,
        "traits": ["monster"],
        "ranks": [],
        "con": 12,
        "move": 7,
        "caps": (60, 26, 15, 28, 28, 22, 22, 30),
        "power": 3,
        "anim_folder": "Gwyllgi-Base[U]",
        "anims": [
            (r"Monsters - Basic Types\[Wolf-Base] [U] Gwyllgi Vanilla\8. Monster", "Monster", "monster", None),
        ],
        "stand": r"Monsters - Basic Types\Wolf (U) Gwyllgi {IS}-stand.png",
        "walk": r"Monsters - Basic Types\Wolf (U) Gwyllgi {IS}-walk.png",
        "card": r"Monsters - Basic Types\Mauthe Doog Gwyllgi {IS}.png",
    },
    {
        "tag": "Tarvos",
        "cls_key": "tarvos",
        "cn_name": "半人马",
        "cn_info": "挥舞巨斧在战场驰骋的半人半兽魔物",
        "is_promoted": False,
        "mount_type": 1,
        "traits": ["monster", "cavalry"],
        "ranks": ["rank_axe"],
        "con": 12,
        "move": 7,
        "caps": (50, 20, 10, 20, 20, 20, 20, 30),
        "power": 3,
        "anim_folder": "Centaur-Base[M]",
        "anims": [
            (r"Monsters - Basic Types\[Centaur-Base] [M] Vanilla FE8 Maelduin\3. Axe", "Axe", "axe", None),
            (r"Monsters - Basic Types\[Centaur-Base] [M] Vanilla FE8 Maelduin\4. Handaxe", "Handaxe", "handaxe", None),
            (r"Monsters - Basic Types\[Centaur-Base] [M] Vanilla FE8 Maelduin\8. Unarmed", "Unarmed", "unarmed", None),
        ],
        "stand": r"Monsters - Basic Types\Tarvos (M) Axe {IS}-stand.png",
        "walk": r"Monsters - Basic Types\Tarvos (M) Axe {IS}-walk.png",
        "card": r"Monsters - Basic Types\Tarvos (M) Axe {IS}.png",
    },
    {
        "tag": "Maelduin",
        "cls_key": "maelduin",
        "cn_name": "狂暴人马",
        "cn_info": "兼修战斧与强弓、冲锋陷阵的上位半人马战士",
        "is_promoted": True,
        "mount_type": 1,
        "traits": ["monster", "cavalry"],
        "ranks": ["rank_axe", "rank_bow"],
        "con": 14,
        "move": 7,
        "caps": (60, 28, 15, 25, 25, 25, 22, 30),
        "power": 3,
        "anim_folder": "Centaur-Base[M]",
        "anims": [
            (r"Monsters - Basic Types\[Centaur-Base] [M] Vanilla FE8 Maelduin\3. Axe", "Axe", "axe", None),
            (r"Monsters - Basic Types\[Centaur-Base] [M] Vanilla FE8 Maelduin\4. Handaxe", "Handaxe", "handaxe", None),
            (r"Monsters - Basic Types\[Centaur-Base] [M] Vanilla FE8 Maelduin\5. Bow", "Bow", "bow", None),
            (r"Monsters - Basic Types\[Centaur-Base] [M] Vanilla FE8 Maelduin\8. Unarmed", "Unarmed", "unarmed", None),
        ],
        "stand": r"Monsters - Basic Types\Tarvos (M) Maelduin Axe {IS}-stand.png",
        "walk": r"Monsters - Basic Types\Tarvos (M) Maelduin Axe {IS}-walk.png",
        "card": r"Monsters - Basic Types\Tarvos (M) Maelduin Axe {IS}.png",
    },
    {
        "tag": "Gargoyle",
        "cls_key": "gargoyle",
        "cn_name": "石像鬼",
        "cn_info": "长有双翼、手持长枪从空中俯冲袭来的飞行魔物",
        "is_promoted": False,
        "mount_type": 0,
        "traits": ["monster", "flier"],
        "ranks": ["rank_lance"],
        "con": 10,
        "move": 7,
        "caps": (50, 20, 10, 20, 20, 20, 20, 30),
        "power": 3,
        "anim_folder": "Goyle-Base[U]",
        "anims": [
            (r"Monsters - Basic Types\[Goyle-Base] [U] Vanilla FE8 Deathgoyle\2. Lance", "Lance", "lance", None),
            (r"Monsters - Basic Types\[Goyle-Base] [U] Vanilla FE8 Deathgoyle\8. Unarmed", "Unarmed", "unarmed", None),
        ],
        "stand": r"Monsters - Basic Types\Goyle (U) T1 Lance {IS}-stand.png",
        "walk": r"Monsters - Basic Types\Goyle (U) T1 Lance {IS}-walk.png",
        "card": r"Monsters - Basic Types\Gargoyle Lance {IS}.png",
    },
    {
        "tag": "Deathgoyle",
        "cls_key": "deathgoyle",
        "cn_name": "死神石像鬼",
        "cn_info": "在黑暗天空中疾驰的上位石像鬼，破坏力惊人",
        "is_promoted": True,
        "mount_type": 0,
        "traits": ["monster", "flier"],
        "ranks": ["rank_lance", "rank_sword", "rank_bow"],
        "con": 12,
        "move": 8,
        "caps": (60, 27, 15, 27, 26, 26, 23, 30),
        "power": 3,
        "anim_folder": "Goyle-Base[U]",
        "anims": [
            (r"Monsters - Basic Types\[Goyle-Base] [U] Vanilla FE8 Deathgoyle\1. Sword", "Sword", "sword", None),
            (r"Monsters - Basic Types\[Goyle-Base] [U] Vanilla FE8 Deathgoyle\2. Lance", "Lance", "lance", None),
            (r"Monsters - Basic Types\[Goyle-Base] [U] Vanilla FE8 Deathgoyle\5. Bow", "Bow", "bow", None),
            (r"Monsters - Basic Types\[Goyle-Base] [U] Vanilla FE8 Deathgoyle\8. Unarmed", "Unarmed", "unarmed", None),
        ],
        "stand": r"Monsters - Basic Types\Goyle (U) T2 Lance {IS}-stand.png",
        "walk": r"Monsters - Basic Types\Goyle (U) T2 Lance {IS}-walk.png",
        "card": r"Monsters - Basic Types\Gargoyle Deathgoyle Lance {IS}.png",
    },
    {
        "tag": "Mogall",
        "cls_key": "mogall",
        "cn_name": "魔眼",
        "cn_info": "漂浮在半空中释放暗黑射线与邪眼的怪异眼球魔物",
        "is_promoted": False,
        "mount_type": 0,
        "traits": ["monster", "flier"],
        "ranks": ["rank_dark"],
        "con": 6,
        "move": 5,
        "caps": (50, 10, 20, 20, 20, 20, 20, 30),
        "power": 3,
        "anim_folder": "Mogall-Base[U]",
        "anims": [
            (r"Monsters - Basic Types\[Mogall-Base] [U] Vanilla FE8 Arch Mogall\8. Monster", "Monster", "monster", None),
            (r"Monsters - Basic Types\[Mogall-Base] [U] Vanilla FE8 Arch Mogall\6. Magic", "Magic", "magic", None),
        ],
        "stand": r"Monsters - Basic Types\Mogall (U) {IS}-stand.png",
        "walk": r"Monsters - Basic Types\Mogall (U) {IS}-walk.png",
        "card": r"Monsters - Basic Types\Mogall {IS}.png",
    },
    {
        "tag": "Arch_Mogall",
        "cls_key": "arch_mogall",
        "cn_name": "大魔眼",
        "cn_info": "魔力深厚、可施放高阶暗黑光束的上位魔眼",
        "is_promoted": True,
        "mount_type": 0,
        "traits": ["monster", "flier"],
        "ranks": ["rank_dark"],
        "con": 9,
        "move": 6,
        "caps": (60, 15, 28, 26, 25, 22, 28, 30),
        "power": 3,
        "anim_folder": "Mogall-Base[U]",
        "anims": [
            (r"Monsters - Basic Types\[Mogall-Base] [U] Vanilla FE8 Arch Mogall\8. Monster", "Monster", "monster", None),
            (r"Monsters - Basic Types\[Mogall-Base] [U] Vanilla FE8 Arch Mogall\6. Magic", "Magic", "magic", None),
        ],
        "stand": r"Monsters - Basic Types\Mogall (U) Arch Mogall {IS}-stand.png",
        "walk": r"Monsters - Basic Types\Mogall (U) Arch Mogall {IS}-walk.png",
        "card": r"Monsters - Basic Types\Mogall Arch Mogall {IS}.png",
    },
    {
        "tag": "Cyclops",
        "cls_key": "cyclops",
        "cn_name": "独眼巨人",
        "cn_info": "身材魁梧、力量压倒性的单眼巨汉魔物",
        "is_promoted": True,
        "mount_type": 0,
        "traits": ["monster"],
        "ranks": ["rank_axe", "rank_bow"],
        "con": 18,
        "move": 5,
        "caps": (60, 30, 10, 24, 23, 27, 20, 30),
        "power": 3,
        "anim_folder": "Cyclops-Base[U]",
        "anims": [
            (r"Monsters - Basic Types\[Cyclops-Base] [U] Vanilla +Bow\3. Axe", "Axe", "axe", None),
            (r"Monsters - Basic Types\[Cyclops-Base] [U] Vanilla +Bow\4. Handaxe", "Handaxe", "handaxe", None),
            (r"Monsters - Basic Types\[Cyclops-Base] [U] Vanilla +Bow\5. Bow", "Bow", "bow", None),
            (r"Monsters - Basic Types\[Cyclops-Base] [U] Vanilla +Bow\8. Unarmed", "Unarmed", "unarmed", None),
        ],
        "stand": r"Monsters - Basic Types\Cyclops (U) Axe {IS}-stand.png",
        "walk": r"Monsters - Basic Types\Cyclops (U) Axe {IS}-walk.png",
        "card": r"Monsters - Basic Types\Cyclops Axe {IS}.png",
    },
    {
        "tag": "Gorgon",
        "cls_key": "gorgon",
        "cn_name": "蛇发女妖",
        "cn_info": "以妖异邪眼将对手石化并操纵暗魔法的上位魔物",
        "is_promoted": True,
        "mount_type": 0,
        "traits": ["monster"],
        "ranks": ["rank_dark"],
        "con": 11,
        "move": 6,
        "caps": (60, 20, 28, 28, 27, 23, 28, 30),
        "power": 3,
        "anim_folder": "Gorgon-Base[F]",
        "anims": [
            (r"Monsters - Basic Types\[Gorgon-Base] [F] Vanilla\6. Magic", "Magic", "magic", None),
        ],
        "stand": r"Monsters - Basic Types\Gorgon (U) {IS}-stand.png",
        "walk": r"Monsters - Basic Types\Gorgon (U) {IS}-walk.png",
        "card": r"Monsters - Basic Types\Gorgon {IS}.png",
    },
    {
        "tag": "Gorgon_Egg",
        "cls_key": "gorgon_egg",
        "cn_name": "魔卵",
        "cn_info": "孕育着蛇发女妖、表面布满魔力裂纹的魔物之卵",
        "is_promoted": False,
        "mount_type": 0,
        "traits": ["monster"],
        "ranks": [],
        "con": 20,
        "move": 0,
        "caps": (50, 0, 0, 0, 0, 20, 20, 30),
        "power": 2,
        "anim_folder": "Gorgon_Egg-Base[U]",
        "anims": [
            (r"Monsters - Basic Types\[Gorgon-Custom] [U] Gorgon Eggs by Ryn\8. Unarmed (Medium)", "Unarmed", "unarmed", None),
        ],
        "stand": r"Monsters - Basic Types\Gorgon Egg (U) Black {IS}-stand.png",
        "walk": r"Monsters - Basic Types\Gorgon Egg (U) Black {IS}-walk.png",
        "card": r"Monsters - Basic Types\Gorgon Egg (U) {Ryn}.png",
    },
    {
        "tag": "Dracozombie",
        "cls_key": "dracozombie",
        "cn_name": "尸龙",
        "cn_info": "靠死灵之力苏醒的腐朽巨龙，喷吐致命腐浊吐息",
        "is_promoted": True,
        "mount_type": 0,
        "traits": ["monster", "dragon"],
        "ranks": [],
        "con": 20,
        "move": 5,
        "caps": (80, 30, 20, 25, 22, 30, 25, 30),
        "power": 4,
        "anim_folder": "Dracozombie-Base[U]",
        "anims": [
            (r"Monsters - Dragons and Special\[Manakete-Base] [U] Vanilla FE8 Dracozombie +FE7\8. Dragonstone", "Dragonstone", "dragonstone", None),
        ],
        "stand": r"Monsters - Dragons and Special\Dracozombie (U) {IS}-stand.png",
        "walk": r"Monsters - Dragons and Special\Dracozombie (U) {IS}-walk.png",
        "card": r"Monsters - Dragons and Special\Dracozombie {IS}.png",
    },
    {
        "tag": "Demon_King",
        "cls_key": "demon_king",
        "cn_name": "魔王",
        "cn_info": "统御一切魔物的灾厄化身弗莫提斯",
        "is_promoted": True,
        "mount_type": 0,
        "traits": ["monster"],
        "ranks": ["rank_dark"],
        "con": 20,
        "move": 0,
        "caps": (120, 30, 30, 30, 26, 30, 30, 30),
        "power": 5,
        "anim_folder": "Demon_King-Base[U]",
        "anims": [
            (r"Monsters - Dragons and Special\[Boss-Base] [U] Vanilla Demon King +FE6-7\8. Monster (Arm)", "Monster", "monster", None),
            (r"Monsters - Dragons and Special\[Boss-Base] [U] Vanilla Demon King +FE6-7\6. Magic {SHYUTERz}", "Magic", "magic", "Magic.txt"),
        ],
        "stand": r"Monsters - Dragons and Special\Demon King (U) Stationary {IS}-stand.png",
        "walk": r"Monsters - Dragons and Special\Demon King (U) {IS}-walk.png",
        "card": r"Monsters - Dragons and Special\Demon King Fomortiis {IS}.png",
    },
    {
        "tag": "Phantom",
        "cls_key": "phantom",
        "cn_name": "亡灵战士",
        "cn_info": "由召唤士以暗魔法唤出的短暂替身亡灵",
        "is_promoted": False,
        "mount_type": 0,
        "traits": ["monster"],
        "ranks": ["rank_axe"],
        "con": 6,
        "move": 5,
        "caps": (50, 20, 10, 20, 20, 20, 20, 30),
        "power": 2,
        "anim_folder": "Phantom-Base[U]",
        "anims": [
            (r"Monsters - Basic Types\[Skeleton-Base] [U] Bonewalker Vanilla +Weapons\3. Axe {VilkalizeR}", "Axe", "axe", None),
            (r"Monsters - Basic Types\[Skeleton-Base] [U] Bonewalker Vanilla +Weapons\4. Handaxe (Slim)", "Handaxe", "handaxe", None),
            (r"Monsters - Basic Types\[Skeleton-Base] [U] Bonewalker Vanilla +Weapons\8. Unarmed", "Unarmed", "unarmed", None),
        ],
        "stand": r"Monsters - Basic Types\Phantom (U) {IS}-stand.png",
        "walk": r"Monsters - Basic Types\Phantom (U) {IS}-walk.png",
        "card": r"Monsters - Dragons and Special\Phantom (U) Axe {IS}.png",
    },
]


def parse_script_modes(txt_path: Path) -> Tuple[Dict[int, List[Tuple[float, str]]], Dict[int, List[Tuple[int, int, float]]]]:
    """Parse FEditor/FEBuilder .txt animation script into per-mode frames and events."""
    lines = txt_path.read_text(encoding="utf-8", errors="ignore").splitlines()
    current_mode = None
    mode_frames: Dict[int, List[Tuple[float, str]]] = {}
    mode_events: Dict[int, List[Tuple[int, int, float]]] = {}
    ticks = 0.0

    for raw in lines:
        line = raw.strip()
        if not line or line.startswith("#"):
            continue
        m = re.match(r"^///\s*-\s*Mode\s+(\d+)", line, re.IGNORECASE)
        if m:
            current_mode = int(m.group(1))
            mode_frames[current_mode] = []
            mode_events[current_mode] = []
            ticks = 0.0
            continue
        if line.startswith("~~~"):
            current_mode = None
            continue
        if current_mode is not None:
            fm = re.match(r"^(\d+)\s+p-\s+([^\s#]+)", line)
            cm = re.match(r"^C([0-9A-Fa-f]{2})(?:\s|$)", line)
            if fm:
                dur = float(fm.group(1))
                mode_frames[current_mode].append((dur, fm.group(2)))
                ticks += dur
            elif cm:
                mode_events[current_mode].append((int(cm.group(1), 16), len(mode_frames[current_mode]), ticks))
    return mode_frames, mode_events


def select_txt_file(src_dir: Path, txt_override: str | None) -> Path:
    if txt_override and (src_dir / txt_override).is_file():
        return src_dir / txt_override
    txts = [f for f in sorted(os.listdir(src_dir)) if f.endswith(".txt") and not f.startswith("README") and "without_comment" not in f]
    if not txts:
        txts = [f for f in sorted(os.listdir(src_dir)) if f.endswith(".txt") and not f.startswith("README")]
    if not txts:
        raise FileNotFoundError(f"No .txt script in {src_dir}")
    return src_dir / txts[0]


def copy_and_normalize_frames(src_dir: Path, dest_dir: Path) -> None:
    dest_dir.mkdir(parents=True, exist_ok=True)
    for fn in sorted(os.listdir(src_dir)):
        if fn.lower().endswith(".png") and "Sheet" not in fn:
            src_png = src_dir / fn
            dest_png = dest_dir / fn
            if not dest_png.exists():
                process_frame_image(str(src_png), str(dest_png))


def resolve_frame_name(dest_dir: Path, frame_name: str) -> str:
    """Resolve script frame reference, falling back by trailing _NNN index when script prefixes differ."""
    if (dest_dir / frame_name).is_file():
        return frame_name
    m = re.search(r"_(\d+\.png)$", frame_name, re.IGNORECASE)
    if m:
        suffix = "_" + m.group(1)
        for fn in sorted(os.listdir(dest_dir)):
            if fn.endswith(suffix):
                return fn
    return frame_name


def build_monster_battle_frames(m: dict) -> Path:
    tag = m["tag"]
    anim_folder = m["anim_folder"]
    all_anims: Dict[str, List[Tuple[float, str]]] = {}
    txt_sources: List[Path] = []
    impacts: Dict[str, float] = {}
    aliases: Dict[str, str] = {}

    for src_rel, sub_dir, family, txt_override in m["anims"]:
        src_dir = BA_REPO / src_rel
        dest_dir = BA_OUT / anim_folder / sub_dir
        copy_and_normalize_frames(src_dir, dest_dir)
        txt_path = select_txt_file(src_dir, txt_override)
        txt_sources.append(txt_path)
        mode_frames, mode_events = parse_script_modes(txt_path)

        if family == "handaxe":
            mode_map = HANDAXE_MODE_MAP
        elif family == "unarmed":
            mode_map = UNARMED_MODE_MAP
        elif family == "magic":
            mode_map = MAGIC_MODE_MAP
        else:
            mode_map = STANDARD_MODE_MAP

        # Special split for magic when Mode 1 / Mode 3 has C05 & C01
        if family == "magic":
            for mode_id, base_name in ((1, "magic"), (3, "magic_crit")):
                frames = mode_frames.get(mode_id, [])
                events = mode_events.get(mode_id, [])
                if not frames:
                    continue
                rel_frames = [(d, f"{anim_folder}/{sub_dir}/{resolve_frame_name(dest_dir, fn)}") for d, fn in frames]
                release = next((idx for code, idx, _ in events if code == 0x05), None)
                wait = next((idx for code, idx, _ in events if code == 0x01 and release is not None and idx >= release), None)
                if release is not None and wait is not None:
                    start_f = rel_frames[:release] or rel_frames[:1]
                    loop_f = rel_frames[release:wait] or [(1.0, rel_frames[max(0, release - 1)][1])]
                    end_f = rel_frames[wait:] or [(1.0, rel_frames[0][1])]
                    suffix = "_crit" if mode_id == 3 else ""
                    all_anims["magic_start" + suffix] = start_f
                    all_anims["magic_loop" + suffix] = loop_f
                    all_anims["magic_end" + suffix] = end_f
                else:
                    # Fallback if a magic mode omits C05/C01: emit whole clip under start/end and static loop
                    suffix = "_crit" if mode_id == 3 else ""
                    all_anims["magic_start" + suffix] = rel_frames
                    if "magic_loop" not in all_anims:
                        all_anims["magic_loop"] = [(4.0, rel_frames[min(len(rel_frames) - 1, 1)][1])]
                        all_anims["magic_end"] = [(2.0, rel_frames[-1][1])]

            for mode_id in (7, 8, 9, 10, 12):
                frames = mode_frames.get(mode_id, [])
                if not frames:
                    continue
                rel_frames = [(d, f"{anim_folder}/{sub_dir}/{resolve_frame_name(dest_dir, fn)}") for d, fn in frames]
                for alias in mode_map.get(mode_id, []):
                    all_anims.setdefault(alias.format(wpn="magic"), rel_frames)
            continue

        for mode_id, frames in mode_frames.items():
            if not frames:
                continue
            if family == "handaxe" and mode_id not in HANDAXE_MODE_MAP:
                continue
            if family == "unarmed" and mode_id not in UNARMED_MODE_MAP:
                continue
            rel_frames = [(d, f"{anim_folder}/{sub_dir}/{resolve_frame_name(dest_dir, fn)}") for d, fn in frames]
            hit_ticks = [t for code, _, t in mode_events.get(mode_id, []) if code in (0x1A, 0x08, 0x09, 0x0A, 0x0B, 0x0C)]
            if mode_id == 12 and not hit_ticks:
                hit_ticks = [t for code, _, t in mode_events.get(mode_id, []) if code == 0x04]
            hit_sec = (hit_ticks[0] / 60.0) if hit_ticks else None

            for raw_name in mode_map.get(mode_id, []):
                anim_name = raw_name.format(wpn=family)
                all_anims.setdefault(anim_name, rel_frames)
                if hit_sec is not None and anim_name not in impacts:
                    impacts[anim_name] = hit_sec

    # Canonicalize loop / idle / crit / dodge / miss aliases cleanly
    canonical = {}
    for k, v in all_anims.items():
        if k.endswith("_critical") or k.endswith("_stand") or k.endswith("_idle_ranged") or k.endswith("_dodge_ranged"):
            continue
        canonical[k] = v

    # Ensure every weapon family has an *_idle
    seen_prefixes = set()
    for name in list(canonical):
        p = name.split("_")[0]
        if p in ("sword", "lance", "axe", "bow", "magic", "dragonstone", "monster", "unarmed"):
            seen_prefixes.add(p)
    for p in seen_prefixes:
        if f"{p}_idle" not in canonical:
            base_anim = canonical.get(p) or canonical.get(f"{p}_start") or canonical.get(f"{p}_ranged")
            if base_anim:
                canonical[f"{p}_idle"] = [base_anim[0]]

    # Build ext_resource table
    unique_paths = []
    seen = set()
    for frames in canonical.values():
        for _, rel_path in frames:
            if rel_path not in seen:
                seen.add(rel_path)
                unique_paths.append(rel_path)

    ext_lines = []
    path_to_id = {}
    for idx, rel_path in enumerate(unique_paths, 1):
        res_id = f"{idx}_{Path(rel_path).stem}"
        path_to_id[rel_path] = res_id
        ext_lines.append(f'[ext_resource type="Texture2D" path="res://assets/battle_animations/{rel_path}" id="{res_id}"]')

    anim_blocks = []
    for anim_name, frames in canonical.items():
        is_loop = anim_name.endswith("_idle") or anim_name.startswith("magic_loop")
        frame_strs = []
        for dur, rel_path in frames:
            frame_strs.append('{\n"duration": %.1f,\n"texture": ExtResource("%s")\n}' % (dur, path_to_id[rel_path]))
        anim_blocks.append(
            '{\n"frames": [%s],\n"loop": %s,\n"name": &"%s",\n"speed": 60.0\n}'
            % (", ".join(frame_strs), "true" if is_loop else "false", anim_name)
        )

    # Set up helpful aliases
    for p in seen_prefixes:
        if f"{p}_crit" in canonical:
            aliases[f"{p}_critical"] = f"{p}_crit"
        if f"{p}_idle" in canonical:
            aliases[f"{p}_stand"] = f"{p}_idle"
        if f"{p}_dodge" in canonical:
            aliases[f"{p}_dodge_ranged"] = f"{p}_dodge"

    import json
    filtered_impacts = {k: v for k, v in impacts.items() if k in canonical and not k.endswith("_idle") and not k.endswith("_dodge") and not k.startswith("magic_")}

    content = (
        '[gd_resource type="SpriteFrames" format=3]\n\n'
        + "\n".join(ext_lines) + "\n\n"
        + "[resource]\n"
        + "animations = [\n" + ",\n".join(anim_blocks) + "\n]\n"
        + "metadata/battle_animation_version = 1\n"
        + "metadata/battle_animation_aliases = " + json.dumps(aliases, ensure_ascii=False) + "\n"
        + "metadata/battle_animation_impacts = " + json.dumps(filtered_impacts, ensure_ascii=False) + "\n"
    )

    dest_tres = TRES_OUT / f"{tag}_frames.tres"
    dest_tres.write_text(content, encoding="utf-8", newline="\n")
    return dest_tres


def copy_and_prepare_map_sprites(m: dict) -> Tuple[str, str, int, int]:
    stand_src = MS_REPO / m["stand"]
    walk_src = MS_REPO / m["walk"]
    stand_name = stand_src.name
    walk_name = walk_src.name
    stand_dest = SPIRT_OUT / stand_name
    walk_dest = SPIRT_OUT / walk_name

    # Pad 16x48 stand sheets (3x 16x16) into 16x96 (3x 16x32, bottom-aligned) so feet match 16x96 sprites
    im = Image.open(stand_src)
    if im.size == (16, 48):
        if im.mode == "P":
            bg_idx = im.getpixel((0, 0))
            padded = Image.new("P", (16, 96), bg_idx)
            padded.putpalette(im.getpalette())
            for i in range(3):
                frame = im.crop((0, i * 16, 16, (i + 1) * 16))
                padded.paste(frame, (0, i * 32 + 16))
            padded.save(stand_dest, transparency=bg_idx)
        else:
            padded = Image.new("RGBA", (16, 96), (0, 0, 0, 0))
            for i in range(3):
                frame = im.crop((0, i * 16, 16, (i + 1) * 16))
                padded.paste(frame, (0, i * 32 + 16))
            padded.save(stand_dest)
        w_stand, h_stand = 16, 32
    else:
        shutil.copy2(stand_src, stand_dest)
        w_stand = im.width
        h_stand = im.height // 3

    shutil.copy2(walk_src, walk_dest)
    return stand_name, walk_name, w_stand, h_stand


def generate_map_sprite_tres(tag: str, stand_name: str, walk_name: str, w_stand: int, h_stand: int) -> None:
    tres_path = MAP_OUT / f"{tag}_map_sprite.tres"
    walk_subs = "\n".join(
        f'[sub_resource type="AtlasTexture" id="AtlasTexture_w{i}"]\n'
        f'atlas = ExtResource("2_walk")\n'
        f'region = Rect2(0, {i * 32}, 32, 32)\n'
        for i in range(15)
    )
    content = f'''[gd_resource type="SpriteFrames" format=3]

[ext_resource type="Texture2D" path="res://assets/graphics/map spirt/{stand_name}" id="1_stand"]
[ext_resource type="Texture2D" path="res://assets/graphics/map spirt/{walk_name}" id="2_walk"]

[sub_resource type="AtlasTexture" id="AtlasTexture_s0"]
atlas = ExtResource("1_stand")
region = Rect2(0, 0, {w_stand}, {h_stand})

[sub_resource type="AtlasTexture" id="AtlasTexture_s1"]
atlas = ExtResource("1_stand")
region = Rect2(0, {h_stand}, {w_stand}, {h_stand})

[sub_resource type="AtlasTexture" id="AtlasTexture_s2"]
atlas = ExtResource("1_stand")
region = Rect2(0, {h_stand * 2}, {w_stand}, {h_stand})

{walk_subs}
[resource]
animations = [{{
"frames": [{{
"duration": 1.0,
"texture": SubResource("AtlasTexture_s0")
}}, {{
"duration": 1.0,
"texture": SubResource("AtlasTexture_s1")
}}, {{
"duration": 1.0,
"texture": SubResource("AtlasTexture_s2")
}}, {{
"duration": 1.0,
"texture": SubResource("AtlasTexture_s1")
}}],
"loop": true,
"name": &"idle",
"speed": 5.0
}}, {{
"frames": [{{
"duration": 1.0,
"texture": SubResource("AtlasTexture_w12")
}}, {{
"duration": 1.0,
"texture": SubResource("AtlasTexture_w13")
}}, {{
"duration": 1.0,
"texture": SubResource("AtlasTexture_w14")
}}, {{
"duration": 1.0,
"texture": SubResource("AtlasTexture_w13")
}}],
"loop": true,
"name": &"idle_selected",
"speed": 5.0
}}, {{
"frames": [{{
"duration": 1.0,
"texture": SubResource("AtlasTexture_w4")
}}, {{
"duration": 1.0,
"texture": SubResource("AtlasTexture_w5")
}}, {{
"duration": 1.0,
"texture": SubResource("AtlasTexture_w6")
}}, {{
"duration": 1.0,
"texture": SubResource("AtlasTexture_w7")
}}],
"loop": true,
"name": &"move_down",
"speed": 5.0
}}, {{
"frames": [{{
"duration": 1.0,
"texture": SubResource("AtlasTexture_w0")
}}, {{
"duration": 1.0,
"texture": SubResource("AtlasTexture_w1")
}}, {{
"duration": 1.0,
"texture": SubResource("AtlasTexture_w2")
}}, {{
"duration": 1.0,
"texture": SubResource("AtlasTexture_w3")
}}],
"loop": true,
"name": &"move_left",
"speed": 5.0
}}, {{
"frames": [{{
"duration": 1.0,
"texture": SubResource("AtlasTexture_w8")
}}, {{
"duration": 1.0,
"texture": SubResource("AtlasTexture_w9")
}}, {{
"duration": 1.0,
"texture": SubResource("AtlasTexture_w10")
}}, {{
"duration": 1.0,
"texture": SubResource("AtlasTexture_w11")
}}],
"loop": true,
"name": &"move_up",
"speed": 5.0
}}]
'''
    tres_path.write_text(content, encoding="utf-8", newline="\n")


def generate_class_data_tres(m: dict, card_name: str) -> None:
    hp, str_, mag, skl, spd, def_h, res, luk = m["caps"]
    traits_str = ", ".join(f'&"{t}"' for t in m["traits"])
    ext_skill = ""
    skill_field = ""
    if m["mount_type"] in (1, 2):
        ext_skill = '[ext_resource type="Resource" path="res://data/skills/flourish.tres" id="3_skill"]\n'
        skill_field = 'skills = [ExtResource("3_skill")]\n'

    content = f'''[gd_resource type="Resource" script_class="ClassData" format=3]

[ext_resource type="Script" path="res://scripts/class_data.gd" id="1_class"]
[ext_resource type="Texture2D" path="res://assets/graphics/Class Card/{card_name}" id="2_card"]
{ext_skill}
[resource]
script = ExtResource("1_class")
job_name = "{m["cn_name"]}"
job_info = "{m["cn_info"]}"
class_card = ExtResource("2_card")
class_power = {m["power"]}
is_promoted = {"true" if m["is_promoted"] else "false"}
mount_type = {m["mount_type"]}
cap_hp = {hp}
cap_str = {str_}
cap_mag = {mag}
cap_skl = {skl}
cap_spd = {spd}
cap_def_h = {def_h}
cap_res = {res}
cap_luk = {luk}
cap_con = {m["con"]}
cap_move = {max(m["move"], 8)}
class_traits = Array[StringName]([{traits_str}])
{skill_field}'''
    (CLASS_OUT / f"{m['cls_key']}.tres").write_text(content, encoding="utf-8", newline="\n")


def generate_enemy_tscn(m: dict) -> None:
    tag = m["tag"]
    cls_key = m["cls_key"]
    ranks_str = "".join(f"{r} = 0\n" for r in m["ranks"])
    node_name = tag.replace("_", "")
    content = f'''[gd_scene format=3]

[ext_resource type="Script" path="res://scene/character/units/unit.gd" id="1_unit"]
[ext_resource type="SpriteFrames" path="res://data/battle_animation_tres/{tag}_frames.tres" id="2_battle"]
[ext_resource type="Shader" path="res://data/shader/UnitShader.gdshader" id="3_shader"]
[ext_resource type="SpriteFrames" path="res://data/map_sprite_frames/{tag}_map_sprite.tres" id="4_map"]
[ext_resource type="Resource" path="res://data/class_data/{cls_key}.tres" id="5_class"]

[sub_resource type="ShaderMaterial" id="ShaderMaterial_unit"]
shader = ExtResource("3_shader")
shader_parameter/team = 1
shader_parameter/grayscale = false
shader_parameter/red_tint = false
shader_parameter/remove_background = true

[node name="{node_name}" type="Node2D"]
script = ExtResource("1_unit")
class_data = ExtResource("5_class")
unit_name = "{m["cn_name"]}"
info = "{m["cn_info"]}"
team = 1
{ranks_str}con = {m["con"]}
move = {m["move"]}
battle_frames = ExtResource("2_battle")

[node name="MapSprite2D" type="AnimatedSprite2D" parent="."]
material = SubResource("ShaderMaterial_unit")
position = Vector2(8, 0)
sprite_frames = ExtResource("4_map")
animation = &"idle"
autoplay = "idle"

[node name="hp" type="ProgressBar" parent="."]
custom_maximum_size = Vector2(-1, 2)
offset_top = 14.0
offset_right = 16.0
offset_bottom = 16.0
show_percentage = false
'''
    (ENEMY_OUT / f"{cls_key}.tscn").write_text(content, encoding="utf-8", newline="\n")


def main():
    import argparse
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--no-godot", action="store_true", help="Skip Godot headless import step")
    args = parser.parse_args()

    for d in (BA_OUT, TRES_OUT, SPIRT_OUT, MAP_OUT, CARD_OUT, CLASS_OUT, ENEMY_OUT):
        d.mkdir(parents=True, exist_ok=True)

    generated_tres = []
    for m in MONSTERS:
        print(f"Building FE8 Monster: {m['tag']} ({m['cn_name']})...")
        tres_p = build_monster_battle_frames(m)
        generated_tres.append(tres_p)

        stand_name, walk_name, w_stand, h_stand = copy_and_prepare_map_sprites(m)
        generate_map_sprite_tres(m["tag"], stand_name, walk_name, w_stand, h_stand)

        card_src = CC_REPO / m["card"]
        shutil.copy2(card_src, CARD_OUT / card_src.name)
        generate_class_data_tres(m, card_src.name)
        generate_enemy_tscn(m)

    print(f"\nGenerated {len(MONSTERS)} FE8 monster classes (animations, map sprites, class cards, class data, enemy scenes).")

    if not args.no_godot and os.path.exists(GODOT_BIN):
        print("Running Godot headless import to register new textures & resources...")
        res = subprocess.run(
            [GODOT_BIN, "--headless", "--path", str(PROJECT_ROOT), "--editor", "--quit"],
            capture_output=True, text=True, encoding="utf-8", errors="ignore"
        )
        print("Godot import exit code:", res.returncode)
        if res.returncode != 0:
            print(res.stdout[-1500:])
            print(res.stderr[-1500:])
    else:
        print("Godot binary not found at", GODOT_BIN)


if __name__ == "__main__":
    main()
