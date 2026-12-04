import os
import shutil

from PIL import Image
from scripts.map_idle_sheets import pad_legacy_idle

repo_dir = r"E:\Dream\资源\FE-Repo-main\FE-Repo-main\Map Sprites"
dest_dir = r"E:\Dream\Lost\assets\graphics\map spirt"

# 建立 repo 文件索引
file_map = {}
for root, _, files in os.walk(repo_dir):
    for f in files:
        if f.endswith(".png"):
            file_map[f.lower()] = os.path.join(root, f)

# 71 组职业对照清单 (职业标识, stand文件名, walk文件名)
manifest = [
    ("Archer-Base[F]", "Archer (F) {IS}-stand.png", "Archer (F) {IS}-walk.png"),
    ("Archer-Base[M]", "Archer (M) {IS}-stand.png", "Archer (M) {IS}-walk.png"),
    ("Assassin-Base[F]", "Assassin (F) Thief Head {Pushwall}-stand.png", "Assassin (F) Thief Head {Pushwall}-walk.png"),
    ("Assassin-Base[M]", "Assassin (M) Legault {IS}-stand.png", "Assassin (M) Legault {IS}-walk.png"),
    ("Bard-Base[M]", "Bard (M) Elffin {IS}-stand.png", "Bard (M) Elffin {IS}-walk.png"),
    ("Berserker-Base[F]", "Berserker (F) Axe {Unknown}-stand.png", "Berserker (F) Axe {Unknown}-walk.png"),
    ("Berserker-Base[M]", "Berserker (M) Axe {IS}-stand.png", "Berserker (M) Axe {IS}-walk.png"),
    ("Bishop-Base[F]", "Bishop (F) Serra {IS}-stand.png", "Bishop (F) Serra {IS}-walk.png"),
    ("Bishop-Base[M]", "Bishop (M) {IS}-stand.png", "Bishop (M) {IS}-walk.png"),
    ("Brigand-Base[M]", "Brigand (M) Axe {IS}-stand.png", "Brigand (M) Axe {IS}-walk.png"),
    ("Cavalier-Base[F]", "Cavalier (F) Lance {SALVAGED, Pikmin}-stand.png", "Cavalier (F) Lance {SALVAGED, Pikmin}-walk.png"),
    ("Cavalier-Base[M]", "Cavalier (M) Lance {IS}-stand.png", "Cavalier (M) Lance {IS}-walk.png"),
    ("Cleric-Base[F]", "Cleric (F) Generic {IS}-stand.png", "Cleric (F) Generic {IS}-walk.png"),
    ("Dancer-Base[F]", "Dancer (F) Larum {IS}-stand.png", "Dancer (F) Larum {IS}-walk.png"),
    ("Druid-Base[F]", "Druid (F) {IS}-stand.png", "Druid (F) {IS}-walk.png"),
    ("Druid-Base[M]", "Druid (M) {IS}-stand.png", "Druid (M) {IS}-walk.png"),
    ("Falcon_Knight-Base[F]", "Pegasi (F) T2 Lance {IS}-stand.png", "Pegasi (F) T2 Lance {IS}-walk.png"),
    ("Fighter-Base[F]", "Fighter (F) Axe {Alusq}-stand.png", "Fighter (F) Axe {Alusq}-walk.png"),
    ("Fighter-Base[M]", "Fighter (M) Axe {IS}-stand.png", "Fighter (M) Axe {IS}-walk.png"),
    ("General-Base[F]", "General (F) Red Bean's Amelia {IS, Blood}-stand.png", "General (F) Red Bean's Amelia {IS, Blood}-walk.png"),
    ("General-Base[M]", "General (U) Lance {IS}-stand.png", "General (U) Lance {IS}-walk.png"),
    ("Great_Knight-Base[F]", "Great Knight (F) {IS, Blood}-stand.png", "Great Knight (F) {IS, Blood}-walk.png"),
    ("Great_Knight-Base[M]", "Great Knight (M) Axe {IS}-stand.png", "Great Knight (M) Axe {IS}-walk.png"),
    ("Hero-Base[F]", "Hero (F) {IS}-stand.png", "Hero (F) Sword {IS}-walk.png"),
    ("Hero-Base[M]", "Hero (M) {IS}-stand.png", "Hero (M) Sword {IS}-walk.png"),
    ("Knight-Base[F]", "Knight (F) Amelia {SALVAGED, blood}-stand.png", "Knight (F) Amelia {SALVAGED, blood}-walk.png"),
    ("Knight-Base[M]", "Knight (U) Lance {IS}-stand.png", "Knight (U) Lance {IS}-walk.png"),
    ("Mage-Base[F]", "Mage (F) {IS}-stand.png", "Mage (F) {IS}-walk.png"),
    ("Mage-Base[M]", "Mage (M) {IS}-stand.png", "Mage (M) {IS}-walk.png"),
    ("Mage_Knight-Base[F]", "Mage Knight (F) {IS}-stand.png", "Mage Knight (F) {IS}-walk.png"),
    ("Mage_Knight-Base[M]", "Mage Knight (M) {IS}-stand.png", "Mage Knight (M) {IS}-walk.png"),
    ("Manakete-Base[F]", "Manakete (F) Fae {IS}-stand.png", "Manakete (F) Fae {IS}-walk.png"),
    ("Mercenary-Base[M]", "Mercenary (M) {IS}-stand.png", "Mercenary (M) {IS}-walk.png"),
    ("Monk-Base[F]", "Monk (F) Serra {IS, darkjaden}-stand.png", "Monk (F) Serra {IS, darkjaden}-walk.png"),
    ("Monk-Base[M]", "Monk (M) {IS}-stand.png", "Monk (M) {IS}-walk.png"),
    ("Myrmidon-Base[F]", "Myrmidon (F) Ponytail Sword {IS}-stand.png", "Myrmidon (F) Ponytail Sword {IS}-walk.png"),
    ("Myrmidon-Base[M]", "Myrmidon (M) Sword {IS}-stand.png", "Myrmidon (M) Sword {IS}-walk.png"),
    ("Nomad-Base[F]", "Nomad (F) Rework {IS,MeatOfJustice, UltraFenix}-stand.png", "Nomad (F) Rework {IS,MeatOfJustice, UltraFenix}-walk.png"),
    ("Nomad_Trooper-Base[F]", "Nomad Trooper (F) {IS}-stand.png", "Nomad Trooper (F) {IS}-walk.png"),
    ("Paladin-Base[F]", "Paladin (F) Lance - Shield {L95, Leo_Link, UltraFenix}-stand.png", "Paladin (F) Lance - Shield {L95, Leo_Link, UltraFenix}-walk.png"),
    ("Paladin-Base[M]", "Paladin (M) Lance {IS}-stand.png", "Paladin (M) Lance {IS}-walk.png"),
    ("Pegasus_Knight-Base[F]", "Pegasi (F) T1 Lance {IS}-stand.png", "Pegasi (F) T1 Lance {IS}-walk.png"),
    ("Pirate-Base[F]", "Pirate (F) Axe {flasuban, Mikey_Seregon}-stand.png", "Pirate (F) Axe {flasuban, Mikey_Seregon}-walk.png"),
    ("Pirate-Base[M]", "Pirate (M) Axe {IS}-stand.png", "Pirate (M) Axe {IS}-walk.png"),
    ("Priest-Base[M]", "Priest (M) Staff {IS}-stand.png", "Priest (M) Staff {IS}-walk.png"),
    ("Ranger-Base[F]", "Ranger (F) Improved Bow {flasuban}-stand.png", "Ranger (F) Improved Bow {flasuban}-walk.png"),
    ("Ranger-Base[M]", "Ranger (M) rework {IS, UltraFenix}-stand.png", "Ranger (M) Rework {IS, UltraFenix}-walk.png"),
    ("Rogue-Base[F]", "Rogue (F) Long Pants {Yerek}-stand.png", "Rogue (F) Long Pants {Yerek}-walk.png"),
    ("Rogue-Base[M]", "Rogue (M) {IS}-stand.png", "Rogue (M) {IS}-walk.png"),
    ("Sage-Base[F]", "Sage (F) Vanilla {IS}-stand.png", "Sage (F) Vanilla {IS}-walk.png"),
    ("Sage-Base[M]", "Sage (M) {IS}-stand.png", "Sage (M) {IS}-walk.png"),
    ("Shaman-Base[F]", "Shaman (F) {IS}-stand.png", "Shaman (F) {IS}-walk.png"),
    ("Shaman-Base[M]", "Shaman (M) {IS}-stand.png", "Shaman (M) {IS}-walk.png"),
    ("Sniper-Base[F]", "Sniper (F) {IS}-stand.png", "Sniper (F) {IS}-walk.png"),
    ("Sniper-Base[M]", "Sniper (M) {IS}-stand.png", "Sniper (M) {IS}-walk.png"),
    ("Soldier-Base[F]", "Soldier (F) Echoes Lance {Feier, flasuban}-stand.png", "Soldier (F) Echoes Lance {Feier, flasuban}-walk.png"),
    ("Soldier-Base[M]", "Soldier (M) Lance {IS}-stand.png", "Soldier (M) Lance {IS}-walk.png"),
    ("Summoner-Base[M]", "Summoner (M) {IS}-stand.png", "Summoner (M) {IS}-walk.png"),
    ("Swordmaster-Base[F]", "Swordmaster (F) {IS}-stand.png", "Swordmaster (F) {IS}-walk.png"),
    ("Swordmaster-Base[M]", "Swordmaster (M) {IS}-stand.png", "Swordmaster (M) {IS}-walk.png"),
    ("Thief-Base[F]", "Thief (F) {IS}-stand.png", "Thief (F) {IS}-walk.png"),
    ("Thief-Base[M]", "Thief (M) {IS}-stand.png", "Thief (M) {IS}-walk.png"),
    ("Troubadour-Base[F]", "Troubadour (F) Rework {IS, UltraFenix}-stand.png", "Troubadour (F) Rework {IS, UltraFenix}-walk.png"),
    ("Valkyrie-Base[F]", "Valkyrie (F) {IS}-stand.png", "Valkyrie (F) {IS}-walk.png"),
    ("Warrior-Base[F]", "Warrior (F) Axe {FEGirls}-stand.png", "Warrior (F) Axe {FEGirls}-walk.png"),
    ("Warrior-Base[M]", "Warrior (M) Axe {IS}-stand.png", "Warrior (M) Axe {IS}-walk.png"),
    ("Wyvern_Knight-Base[M]", "Wyvern Knight (U) Lance {IS}-stand.png", "Wyvern Knight (U) Lance {IS}-walk.png"),
    ("Wyvern_Lord-Base[F]", "Wyvern Lord (U) Lance Female {IS}-stand.png", "Wyvern Lord (U) Lance {IS}-walk.png"),
    ("Wyvern_Lord-Base[M]", "Wyvern Lord (U) Lance Male {IS}-stand.png", "Wyvern Lord (U) Lance {IS}-walk.png"),
    ("Wyvern_Rider-Base[F]", "Wyvern Rider (F) Lance {flasuban}-stand.png", "Wyvern Rider (F) Lance {flasuban}-walk.png"),
    ("Wyvern_Rider-Base[M]", "Wyvern Rider (U) Lance {IS}-stand.png", "Wyvern Rider (U) Lance {IS}-walk.png"),
]

copied_count = 0
for tag, s_name, w_name in manifest:
    s_src = file_map.get(s_name.lower())
    w_src = file_map.get(w_name.lower())
    if not s_src or not w_src:
        print(f"ERROR: missing source for {tag}: s={s_src}, w={w_src}")
        continue
    
    s_dst = os.path.join(dest_dir, s_name)
    w_dst = os.path.join(dest_dir, w_name)
    
    with Image.open(s_src) as stand_sheet:
        if stand_sheet.size == (16, 48):
            pad_legacy_idle(stand_sheet).save(s_dst)
        elif stand_sheet.size == (16, 96):
            shutil.copy2(s_src, s_dst)
        else:
            raise ValueError(f"Unexpected idle sheet size for {s_name}: {stand_sheet.size}")
    shutil.copy2(w_src, w_dst)
    copied_count += 2

print(f"Successfully copied {copied_count} files ({copied_count // 2} pairs) to {dest_dir}!")
