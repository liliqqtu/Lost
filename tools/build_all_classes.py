import os
import shutil
from PIL import Image

ROOT_DIR = r"E:\Dream\Lost"
MAP_DIR = os.path.join(ROOT_DIR, "data", "map_sprite_frames")
CLASS_DIR = os.path.join(ROOT_DIR, "data", "class_data")
ENEMY_DIR = os.path.join(ROOT_DIR, "scene", "character", "units", "enemy")
SPIRT_DIR = os.path.join(ROOT_DIR, "assets", "graphics", "map spirt")
CARD_DIR = os.path.join(ROOT_DIR, "assets", "graphics", "Class Card")

os.makedirs(MAP_DIR, exist_ok=True)
os.makedirs(CLASS_DIR, exist_ok=True)
os.makedirs(ENEMY_DIR, exist_ok=True)

# 71 组职业配置定义:
# tag: 唯一标识 (与 battle_animation_tres 对应: <tag>_frames.tres)
# cls_key: 资源与场景文件名基准 (lowercase)
# gender: F / M
# cn_name: 职业中文名
# cn_info: 职业描述
# is_promoted: 是否上位职业
# mount_type: 0 (FOOT), 1 (MOUNTED_MALE), 2 (MOUNTED_FEMALE)
# obj: 敌军行为 0 (NONE), 1 (RAID_VILLAGE), 2 (LOOT_CHEST)
# rank_field: 主要武器熟练上限字段
# con: 基础体格
# move: 基础移动力
# stand_name: map spirt 待机贴图
# walk_name: map spirt 行走贴图
# card_name: Class Card 职业卡贴图
CLASSES_CONFIG = [
    ("Archer_F", "archer_f", "F", "弓箭手", "使用弓箭远距离杀伤敌人的女性步兵", False, 0, 0, "rank_bow", 6, 5, "Archer (F) {IS}-stand.png", "Archer (F) {IS}-walk.png", "Archer (F) Bow {L95}.png"),
    ("Archer_M", "archer_m", "M", "弓箭手", "使用弓箭远距离杀伤敌人的男性步兵", False, 0, 0, "rank_bow", 7, 5, "Archer (M) {IS}-stand.png", "Archer (M) {IS}-walk.png", "Archer (M) Bow {IS}.png"),
    ("Assassin_F", "assassin_f", "F", "刺客", "身手矫捷、擅长一击必杀的女性暗杀者", True, 0, 0, "rank_sword", 6, 6, "Assassin (F) Thief Head {Pushwall}-stand.png", "Assassin (F) Thief Head {Pushwall}-walk.png", "Assassin (F) Knives (Pushwall, L95).png"),
    ("Assassin_M", "assassin_m", "M", "刺客", "身手矫捷、擅长一击必杀的男性暗杀者", True, 0, 0, "rank_sword", 8, 6, "Assassin (M) Legault {IS}-stand.png", "Assassin (M) Legault {IS}-walk.png", "Assassin (M) Dual-Swords {Scraiza, Sword of HaE}.png"),
    ("Bard_M", "bard_m", "M", "吟游诗人", "用悠扬琴音鼓舞同伴再次行动的游吟诗人", False, 0, 0, "", 5, 5, "Bard (M) Elffin {IS}-stand.png", "Bard (M) Elffin {IS}-walk.png", "Fancy Bard (M) {MeatOfJustice}.png"),
    ("Berserker_F", "berserker_f", "F", "狂战士", "挥舞巨斧、拥有极高致命一击的凶悍狂战士", True, 0, 1, "rank_axe", 10, 6, "Berserker (F) Axe {Unknown}-stand.png", "Berserker (F) Axe {Unknown}-walk.png", "Berserker (F) Fixed Leg Axe {ZoramineFae, Der}.png"),
    ("Berserker_M", "berserker_m", "M", "狂战士", "挥舞巨斧、拥有极高致命一击的凶悍狂战士", True, 0, 1, "rank_axe", 13, 6, "Berserker (M) Axe {IS}-stand.png", "Berserker (M) Axe {IS}-walk.png", "Berserker (M) Axe {IS}.png"),
    ("Bishop_F", "bishop_f", "F", "司祭", "精通治愈与光魔法的高阶女性神职人员", True, 0, 0, "rank_light", 6, 6, "Bishop (F) Serra {IS}-stand.png", "Bishop (F) Serra {IS}-walk.png", "Bishop (F) Staff {L95}.png"),
    ("Bishop_M", "bishop_m", "M", "司祭", "精通治愈与光魔法的高阶男性神职人员", True, 0, 0, "rank_light", 8, 6, "Bishop (M) {IS}-stand.png", "Bishop (M) {IS}-walk.png", "Bishop (M) Staff {IS}.png"),
    ("Brigand_M", "brigand_m", "M", "山贼", "地区盘头蛇，擅长山中作战并破坏村庄", False, 0, 1, "rank_axe", 11, 5, "Brigand (M) Axe {IS}-stand.png", "Brigand (M) Axe {IS}-walk.png", "Brigand (M) Axe {IS}.png"),
    ("Cavalier_F", "cavalier_f", "F", "轻骑士", "骑乘战马、攻防机动平衡的女性骑兵", False, 2, 0, "rank_lance", 8, 7, "Cavalier (F) Lance {SALVAGED, Pikmin}-stand.png", "Cavalier (F) Lance {SALVAGED, Pikmin}-walk.png", "Cavalier (F) Lance {RobertFPY}.png"),
    ("Cavalier_M", "cavalier_m", "M", "轻骑士", "骑乘战马、攻防机动平衡的男性骑兵", False, 1, 0, "rank_lance", 10, 7, "Cavalier (M) Lance {IS}-stand.png", "Cavalier (M) Lance {IS}-walk.png", "Cavalier (M) Lance {IS}.png"),
    ("Cleric_F", "cleric_f", "F", "修女", "使用法杖治愈受创伤者的神职少女", False, 0, 0, "rank_staff", 5, 5, "Cleric (F) Generic {IS}-stand.png", "Cleric (F) Generic {IS}-walk.png", "Cleric (F) Staff {flasuban}.png"),
    ("Dancer_F", "dancer_f", "F", "舞者", "以优美舞姿鼓舞同伴、恢复行动力的舞姬", False, 0, 0, "", 4, 5, "Dancer (F) Larum {IS}-stand.png", "Dancer (F) Larum {IS}-walk.png", "Dancer (F) {Orihara_Saki}.png"),
    ("Druid_F", "druid_f", "F", "德鲁伊", "掌握远古暗黑魔法奥义的高阶女性魔道士", True, 0, 0, "rank_dark", 7, 6, "Druid (F) {IS}-stand.png", "Druid (F) {IS}-walk.png", "Druid (F) Magic {L95}.png"),
    ("Druid_M", "druid_m", "M", "德鲁伊", "掌握远古暗黑魔法奥义的高阶男性魔道士", True, 0, 0, "rank_dark", 9, 6, "Druid (M) {IS}-stand.png", "Druid (M) {IS}-walk.png", "Druid (M) Magic {IS}.png"),
    ("Falcon_Knight_F", "falcon_knight_f", "F", "隼骑士", "骑乘飞马在上空疾驰、枪剑双修的天空勇士", True, 2, 0, "rank_lance", 7, 8, "Pegasi (F) T2 Lance {IS}-stand.png", "Pegasi (F) T2 Lance {IS}-walk.png", "Falcoknight (F) Lance {IS}.png"),
    ("Fighter_F", "fighter_f", "F", "战士", "手握战斧、力量过人的勇悍女武士", False, 0, 0, "rank_axe", 9, 5, "Fighter (F) Axe {Alusq}-stand.png", "Fighter (F) Axe {Alusq}-walk.png", "Fighter (F) Axe {Jj09, HyperGammaSpaces, Kyrads}.png"),
    ("Fighter_M", "fighter_m", "M", "战士", "手握战斧、力量过人的勇猛战士", False, 0, 0, "rank_axe", 11, 5, "Fighter (M) Axe {IS}-stand.png", "Fighter (M) Axe {IS}-walk.png", "Fighter (M) Axe {IS}.png"),
    ("General_F", "general_f", "F", "将军", "身披超重型铠甲、防守坚固如山的重装大将", True, 0, 0, "rank_lance", 13, 5, "General (F) Red Bean's Amelia {IS, Blood}-stand.png", "General (F) Red Bean's Amelia {IS, Blood}-walk.png", "General (U) Cape Lance {IS}.png"),
    ("General_M", "general_m", "M", "将军", "身披超重型铠甲、防守坚固如山的重装大将", True, 0, 0, "rank_lance", 15, 5, "General (U) Lance {IS}-stand.png", "General (U) Lance {IS}-walk.png", "General (U) Cape Lance {IS}.png"),
    ("Great_Knight_F", "great_knight_f", "F", "大骑士", "兼具重铠防护与战马机动的高阶女性重装铁骑", True, 2, 0, "rank_axe", 12, 6, "Great Knight (F) {IS, Blood}-stand.png", "Great Knight (F) {IS, Blood}-walk.png", "Great Knight (F) Axe {flasuban}.png"),
    ("Great_Knight_M", "great_knight_m", "M", "大骑士", "兼具重铠防护与战马机动的高阶男性重装铁骑", True, 1, 0, "rank_axe", 14, 6, "Great Knight (M) Axe {IS}-stand.png", "Great Knight (M) Axe {IS}-walk.png", "Great Knight (U) Axe {IS}.png"),
    ("Hero_F", "hero_f", "F", "勇者", "历经百战、剑斧全能的卓越女豪杰", True, 0, 0, "rank_sword", 10, 6, "Hero (F) {IS}-stand.png", "Hero (F) Sword {IS}-walk.png", "Hero (F)  Gerik-Style Pants Sword {Nuramon}.png"),
    ("Hero_M", "hero_m", "M", "勇者", "历经百战、剑斧全能的顶尖勇士", True, 0, 0, "rank_sword", 12, 6, "Hero (M) {IS}-stand.png", "Hero (M) Sword {IS}-walk.png", "Hero (M) Sword {IS}.png"),
    ("Knight_F", "knight_f", "F", "重甲骑士", "长枪固防、阻截敌人突进的重甲守卫", False, 0, 0, "rank_lance", 11, 4, "Knight (F) Amelia {SALVAGED, blood}-stand.png", "Knight (F) Amelia {SALVAGED, blood}-walk.png", "Knight (U) Lance {IS}.png"),
    ("Knight_M", "knight_m", "M", "重甲骑士", "长枪固防、阻截敌人突进的重甲守卫", False, 0, 0, "rank_lance", 13, 4, "Knight (U) Lance {IS}-stand.png", "Knight (U) Lance {IS}-walk.png", "Knight (U) Lance {IS}.png"),
    ("Mage_F", "mage_f", "F", "魔道士", "操控自然元素力量施展理力魔法的少女", False, 0, 0, "rank_anima", 5, 5, "Mage (F) {IS}-stand.png", "Mage (F) {IS}-walk.png", "Mage (F) Fire Magic {L95}.png"),
    ("Mage_M", "mage_m", "M", "魔道士", "操控自然元素力量施展理力魔法的少年", False, 0, 0, "rank_anima", 7, 5, "Mage (M) {IS}-stand.png", "Mage (M) {IS}-walk.png", "Mage (M) Hood Magic {IS}.png"),
    ("Mage_Knight_F", "mage_knight_f", "F", "魔法骑士", "策马奔袭、机动作战的女性魔法战骑", True, 2, 0, "rank_anima", 7, 7, "Mage Knight (F) {IS}-stand.png", "Mage Knight (F) {IS}-walk.png", "Mage Knight (F) Magic {L95}.png"),
    ("Mage_Knight_M", "mage_knight_m", "M", "魔法骑士", "策马奔袭、机动作战的男性魔法战骑", True, 1, 0, "rank_anima", 8, 7, "Mage Knight (M) {IS}-stand.png", "Mage Knight (M) {IS}-walk.png", "Mage Knight (M) Magic {IS}.png"),
    ("Manakete_F", "manakete_f", "F", "龙人", "传承远古神龙力量、可化身巨龙的龙族之裔", False, 0, 0, "", 5, 5, "Manakete (F) Fae {IS}-stand.png", "Manakete (F) Fae {IS}-walk.png", "Manakete (F) {N426, MeatOfJustice}.png"),
    ("Mercenary_M", "mercenary_m", "M", "佣兵", "手握利刃游走于战场的剑士，攻防兼备", False, 0, 0, "rank_sword", 9, 5, "Mercenary (M) {IS}-stand.png", "Mercenary (M) {IS}-walk.png", "Mercenary (M) Sword {IS}.png"),
    ("Monk_F", "monk_f", "F", "修道士", "追求神圣纯洁之道、释放光之威能的修道女", False, 0, 0, "rank_light", 5, 5, "Monk (F) Serra {IS, darkjaden}-stand.png", "Monk (F) Serra {IS, darkjaden}-walk.png", "Monk (F) Magic {RobertFPY, ltranc}.png"),
    ("Monk_M", "monk_m", "M", "修道士", "追求神圣纯洁之道、释放光之威能的修道士", False, 0, 0, "rank_light", 6, 5, "Monk (M) {IS}-stand.png", "Monk (M) {IS}-walk.png", "Monk (M) Magic {Blademaster, ltranc}.png"),
    ("Myrmidon_F", "myrmidon_f", "F", "剑士", "以灵敏迅捷步法与精妙剑技克敌的女剑士", False, 0, 0, "rank_sword", 6, 5, "Myrmidon (F) Ponytail Sword {IS}-stand.png", "Myrmidon (F) Ponytail Sword {IS}-walk.png", "Myrmidon (F) Sword and Pants {GigaExcalibur}.png"),
    ("Myrmidon_M", "myrmidon_m", "M", "剑士", "以灵敏迅捷步法与精妙剑技克敌的年轻剑士", False, 0, 0, "rank_sword", 8, 5, "Myrmidon (M) Sword {IS}-stand.png", "Myrmidon (M) Sword {IS}-walk.png", "Myrmidon (M) Sword {IS}.png"),
    ("Nomad_F", "nomad_f", "F", "游牧民", "生活在辽阔草原、身手矫健的弓骑游牧少女", False, 2, 0, "rank_bow", 6, 7, "Nomad (F) Rework {IS,MeatOfJustice, UltraFenix}-stand.png", "Nomad (F) Rework {IS,MeatOfJustice, UltraFenix}-walk.png", "Nomad (F) Bow (Non-Sacaen) {Jey the Count, Roxannity}.png"),
    ("Nomad_Trooper_F", "nomad_trooper_f", "F", "游牧骑兵", "弓剑双绝、纵横疆场的草原精锐弓骑", True, 2, 0, "rank_bow", 7, 8, "Nomad Trooper (F) {IS}-stand.png", "Nomad Trooper (F) {IS}-walk.png", "Nomad Trooper (F) Bow {Jey the Count, Pushwall}.png"),
    ("Paladin_F", "paladin_f", "F", "圣骑士", "宣誓忠诚与正义、冲锋陷阵的高贵女圣骑", True, 2, 0, "rank_lance", 9, 8, "Paladin (F) Lance - Shield {L95, Leo_Link, UltraFenix}-stand.png", "Paladin (F) Lance - Shield {L95, Leo_Link, UltraFenix}-walk.png", "Paladin (F) Lance {flasuban}.png"),
    ("Paladin_M", "paladin_m", "M", "圣骑士", "宣誓忠诚与正义、冲锋陷阵的高洁圣骑士", True, 1, 0, "rank_lance", 11, 8, "Paladin (M) Lance {IS}-stand.png", "Paladin (M) Lance {IS}-walk.png", "Paladin (M) Lance {IS}.png"),
    ("Pegasus_Knight_F", "pegasus_knight_f", "F", "天马骑士", "驾驭天马自由穿梭天际的年轻空中骑士", False, 2, 0, "rank_lance", 6, 7, "Pegasi (F) T1 Lance {IS}-stand.png", "Pegasi (F) T1 Lance {IS}-walk.png", "Pegasus Knight (F) Lance {IS}.png"),
    ("Pirate_F", "pirate_f", "F", "海盗", "精通水战与劫掠、游弋于江海的女水寇", False, 0, 1, "rank_axe", 8, 5, "Pirate (F) Axe {flasuban, Mikey_Seregon}-stand.png", "Pirate (F) Axe {flasuban, Mikey_Seregon}-walk.png", "Pirate (F) Axe {HyperGammaSpaces}.png"),
    ("Pirate_M", "pirate_m", "M", "海盗", "精通水战与劫掠、游弋于江海的强悍海寇", False, 0, 1, "rank_axe", 10, 5, "Pirate (M) Axe {IS}-stand.png", "Pirate (M) Axe {IS}-walk.png", "Pirate (M) Axe {IS}.png"),
    ("Priest_M", "priest_m", "M", "神官", "虔诚奉献神明、手持法杖治愈众生的神官", False, 0, 0, "rank_staff", 7, 5, "Priest (M) Staff {IS}-stand.png", "Priest (M) Staff {IS}-walk.png", "Priest (M) {IS}.png"),
    ("Ranger_F", "ranger_f", "F", "丛林骑士", "熟悉山林野地、精擅骑射的女游侠", True, 2, 0, "rank_bow", 8, 7, "Ranger (F) Improved Bow {flasuban}-stand.png", "Ranger (F) Improved Bow {flasuban}-walk.png", "Ranger (F) Bow {RobertFPY}.png"),
    ("Ranger_M", "ranger_m", "M", "丛林骑士", "熟悉山林野地、精擅骑射的荒野游侠", True, 1, 0, "rank_bow", 10, 7, "Ranger (M) rework {IS, UltraFenix}-stand.png", "Ranger (M) Rework {IS, UltraFenix}-walk.png", "Ranger (M) Bow {IS}.png"),
    ("Rogue_F", "rogue_f", "F", "侠盗", "技艺神乎其技、能徒手开启任何机关的高阶女盗贼", True, 0, 2, "rank_sword", 6, 6, "Rogue (F) Long Pants {Yerek}-stand.png", "Rogue (F) Long Pants {Yerek}-walk.png", "Rogue (F) No Bandanna Ponytail {VelvetKitsune, L95, Pushwall}.png"),
    ("Rogue_M", "rogue_m", "M", "侠盗", "技艺神乎其技、能徒手开启任何机关的高阶男性盗贼", True, 0, 2, "rank_sword", 7, 6, "Rogue (M) {IS}-stand.png", "Rogue (M) {IS}-walk.png", "Rogue (M) {IS}.png"),
    ("Sage_F", "sage_f", "F", "贤者", "领悟理法与杖术真谛、造诣非凡的高阶女贤者", True, 0, 0, "rank_anima", 7, 6, "Sage (F) Vanilla {IS}-stand.png", "Sage (F) Vanilla {IS}-walk.png", "Sage (F) Magic {L95}.png"),
    ("Sage_M", "sage_m", "M", "贤者", "领悟理法与杖术真谛、造诣非凡的高阶男贤者", True, 0, 0, "rank_anima", 8, 6, "Sage (M) {IS}-stand.png", "Sage (M) {IS}-walk.png", "Sage (M) Magic {IS}.png"),
    ("Shaman_F", "shaman_f", "F", "暗黑魔道士", "沟通幽冥黑夜、施展暗黑诅咒术的女性咒术师", False, 0, 0, "rank_dark", 5, 5, "Shaman (F) {IS}-stand.png", "Shaman (F) {IS}-walk.png", "Shaman (F) Magic {Uncredited}.png"),
    ("Shaman_M", "shaman_m", "M", "暗黑魔道士", "沟通幽冥黑夜、施展暗黑诅咒术的男性咒术师", False, 0, 0, "rank_dark", 7, 5, "Shaman (M) {IS}-stand.png", "Shaman (M) {IS}-walk.png", "Shaman (M) Magic {IS}.png"),
    ("Sniper_F", "sniper_f", "F", "狙击手", "百步穿杨、箭不虚发的卓越女射手", True, 0, 0, "rank_bow", 7, 6, "Sniper (F) {IS}-stand.png", "Sniper (F) {IS}-walk.png", "Sniper (F) Bow {L95}.png"),
    ("Sniper_M", "sniper_m", "M", "狙击手", "百步穿杨、箭不虚发的精锐神箭手", True, 0, 0, "rank_bow", 8, 6, "Sniper (M) {IS}-stand.png", "Sniper (M) {IS}-walk.png", "Sniper (M) Bow {IS}.png"),
    ("Soldier_F", "soldier_f", "F", "士兵", "装备铁枪、严整战阵基础中坚的女性轻装卫兵", False, 0, 0, "rank_lance", 6, 5, "Soldier (F) Echoes Lance {Feier, flasuban}-stand.png", "Soldier (F) Echoes Lance {Feier, flasuban}-walk.png", "Soldier (F) Lance {flasuban}.png"),
    ("Soldier_M", "soldier_m", "M", "士兵", "装备铁枪、严整战阵基础中坚的轻装卫兵", False, 0, 0, "rank_lance", 8, 5, "Soldier (M) Lance {IS}-stand.png", "Soldier (M) Lance {IS}-walk.png", "Soldier (M) Lance {IS}.png"),
    ("Summoner_M", "summoner_m", "M", "召唤士", "使用暗之禁忌召唤骷髅傀儡替身的高深暗术士", True, 0, 0, "rank_dark", 7, 6, "Summoner (M) {IS}-stand.png", "Summoner (M) {IS}-walk.png", "Summoner (M) {Uncredited}.png"),
    ("Swordmaster_F", "swordmaster_f", "F", "剑圣", "剑术已入化境、一击必杀的敏捷绝伦女剑圣", True, 0, 0, "rank_sword", 7, 6, "Swordmaster (F) {IS}-stand.png", "Swordmaster (F) {IS}-walk.png", "Swordmaster (F) Sword {L95}.png"),
    ("Swordmaster_M", "swordmaster_m", "M", "剑圣", "剑术已入化境、一击必杀的当世极意剑圣", True, 0, 0, "rank_sword", 9, 6, "Swordmaster (M) {IS}-stand.png", "Swordmaster (M) {IS}-walk.png", "Swordmaster (M) Sword {IS}.png"),
    ("Thief_F", "thief_f", "F", "盗贼", "身形灵巧、暗度陈仓开箱窃宝的敏捷女贼", False, 0, 2, "rank_sword", 5, 6, "Thief (F) {IS}-stand.png", "Thief (F) {IS}-walk.png", "Thief (F) Sword {L95}.png"),
    ("Thief_M", "thief_m", "M", "盗贼", "身形灵巧、暗度陈仓开箱窃宝的敏捷飞贼", False, 0, 2, "rank_sword", 6, 6, "Thief (M) {IS}-stand.png", "Thief (M) {IS}-walk.png", "Thief (M) Sword {IS}.png"),
    ("Troubadour_F", "troubadour_f", "F", "杖骑士", "骑乘白马随军奔波、救死扶伤的温婉治愈骑士", False, 2, 0, "rank_staff", 5, 7, "Troubadour (F) Rework {IS, UltraFenix}-stand.png", "Troubadour (F) Rework {IS, UltraFenix}-walk.png", "Troubadour (F) Staff {IS}.png"),
    ("Valkyrie_F", "valkyrie_f", "F", "女武神", "兼备高超战马骑术、圣光魔法与高洁治愈的女武神", True, 2, 0, "rank_light", 7, 8, "Valkyrie (F) {IS}-stand.png", "Valkyrie (F) {IS}-walk.png", "Valkyrie (F) Staff {IS}.png"),
    ("Warrior_F", "warrior_f", "F", "勇士", "斧势沉重如山、兼修弓箭的刚健强袭女豪", True, 0, 0, "rank_axe", 11, 6, "Warrior (F) Axe {FEGirls}-stand.png", "Warrior (F) Axe {FEGirls}-walk.png", "Warrior (F) Axe {Jj09}.png"),
    ("Warrior_M", "warrior_m", "M", "勇士", "斧势沉重如山、兼修弓箭的刚健重兵勇士", True, 0, 0, "rank_axe", 13, 6, "Warrior (M) Axe {IS}-stand.png", "Warrior (M) Axe {IS}-walk.png", "Warrior (M) Axe {IS}.png"),
    ("Wyvern_Knight_M", "wyvern_knight_m", "M", "翼龙骑士", "驾驭尖牙翼龙、穿透敌阵防线的迅捷制空龙骑", True, 1, 0, "rank_lance", 11, 8, "Wyvern Knight (U) Lance {IS}-stand.png", "Wyvern Knight (U) Lance {IS}-walk.png", "Wyvern Knight (U) Lance {IS}.png"),
    ("Wyvern_Lord_F", "wyvern_lord_f", "F", "龙骑统帅", "身着重龙甲、统御空域的强韧天空女霸主", True, 2, 0, "rank_lance", 10, 8, "Wyvern Lord (U) Lance Female {IS}-stand.png", "Wyvern Lord (U) Lance {IS}-walk.png", "Wyvern Lord (U) Lance {IS}.png"),
    ("Wyvern_Lord_M", "wyvern_lord_m", "M", "龙骑统帅", "身着重龙甲、统御空域的威猛天空霸主", True, 1, 0, "rank_lance", 12, 8, "Wyvern Lord (U) Lance Male {IS}-stand.png", "Wyvern Lord (U) Lance {IS}-walk.png", "Wyvern Lord (U) Lance {IS}.png"),
    ("Wyvern_Rider_F", "wyvern_rider_f", "F", "龙骑士", "骑乘凶暴飞龙、防御与机动力极佳的年轻女龙骑", False, 2, 0, "rank_lance", 9, 7, "Wyvern Rider (F) Lance {flasuban}-stand.png", "Wyvern Rider (F) Lance {flasuban}-walk.png", "Wyvern Rider (F) Helmless Lance {flasuban}.png"),
    ("Wyvern_Rider_M", "wyvern_rider_m", "M", "龙骑士", "骑乘凶暴飞龙、防御与机动力极佳的年轻龙骑士", False, 1, 0, "rank_lance", 11, 7, "Wyvern Rider (U) Lance {IS}-stand.png", "Wyvern Rider (U) Lance {IS}-walk.png", "Wyvern Rider (U) Lance {IS}.png"),
]

def generate_map_sprite(tag, stand_name, walk_name):
    stand_p = os.path.join(SPIRT_DIR, stand_name)
    im = Image.open(stand_p)
    h_stand = im.height // 3
    
    tres_path = os.path.join(MAP_DIR, f"{tag}_map_sprite.tres")
    content = f'''[gd_resource type="SpriteFrames" format=3]

[ext_resource type="Texture2D" path="res://assets/graphics/map spirt/{stand_name}" id="1_stand"]
[ext_resource type="Texture2D" path="res://assets/graphics/map spirt/{walk_name}" id="2_walk"]

[sub_resource type="AtlasTexture" id="AtlasTexture_s0"]
atlas = ExtResource("1_stand")
region = Rect2(0, 0, 16, {h_stand})

[sub_resource type="AtlasTexture" id="AtlasTexture_s1"]
atlas = ExtResource("1_stand")
region = Rect2(0, {h_stand}, 16, {h_stand})

[sub_resource type="AtlasTexture" id="AtlasTexture_s2"]
atlas = ExtResource("1_stand")
region = Rect2(0, {h_stand * 2}, 16, {h_stand})

[sub_resource type="AtlasTexture" id="AtlasTexture_w0"]
atlas = ExtResource("2_walk")
region = Rect2(0, 0, 32, 32)

[sub_resource type="AtlasTexture" id="AtlasTexture_w1"]
atlas = ExtResource("2_walk")
region = Rect2(0, 32, 32, 32)

[sub_resource type="AtlasTexture" id="AtlasTexture_w2"]
atlas = ExtResource("2_walk")
region = Rect2(0, 64, 32, 32)

[sub_resource type="AtlasTexture" id="AtlasTexture_w3"]
atlas = ExtResource("2_walk")
region = Rect2(0, 96, 32, 32)

[sub_resource type="AtlasTexture" id="AtlasTexture_w4"]
atlas = ExtResource("2_walk")
region = Rect2(0, 128, 32, 32)

[sub_resource type="AtlasTexture" id="AtlasTexture_w5"]
atlas = ExtResource("2_walk")
region = Rect2(0, 160, 32, 32)

[sub_resource type="AtlasTexture" id="AtlasTexture_w6"]
atlas = ExtResource("2_walk")
region = Rect2(0, 192, 32, 32)

[sub_resource type="AtlasTexture" id="AtlasTexture_w7"]
atlas = ExtResource("2_walk")
region = Rect2(0, 224, 32, 32)

[sub_resource type="AtlasTexture" id="AtlasTexture_w8"]
atlas = ExtResource("2_walk")
region = Rect2(0, 256, 32, 32)

[sub_resource type="AtlasTexture" id="AtlasTexture_w9"]
atlas = ExtResource("2_walk")
region = Rect2(0, 288, 32, 32)

[sub_resource type="AtlasTexture" id="AtlasTexture_w10"]
atlas = ExtResource("2_walk")
region = Rect2(0, 320, 32, 32)

[sub_resource type="AtlasTexture" id="AtlasTexture_w11"]
atlas = ExtResource("2_walk")
region = Rect2(0, 352, 32, 32)

[sub_resource type="AtlasTexture" id="AtlasTexture_w12"]
atlas = ExtResource("2_walk")
region = Rect2(0, 384, 32, 32)

[sub_resource type="AtlasTexture" id="AtlasTexture_w13"]
atlas = ExtResource("2_walk")
region = Rect2(0, 416, 32, 32)

[sub_resource type="AtlasTexture" id="AtlasTexture_w14"]
atlas = ExtResource("2_walk")
region = Rect2(0, 448, 32, 32)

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
    with open(tres_path, "w", encoding="utf-8") as f:
        f.write(content)

def generate_class_data(cls_key, cn_name, cn_info, card_name, is_promoted, mount_type, obj):
    tres_path = os.path.join(CLASS_DIR, f"{cls_key}.tres")
    cap_hp = 60 if is_promoted else 50
    cap_stat = 28 if is_promoted else 20
    is_promo_str = "true" if is_promoted else "false"
    
    ext_skill = ""
    skill_field = ""
    if mount_type in (1, 2):
        ext_skill = '[ext_resource type="Resource" path="res://data/skills/flourish.tres" id="3_skill"]\n'
        skill_field = 'skills = [ExtResource("3_skill")]\n'
        
    content = f'''[gd_resource type="Resource" script_class="ClassData" format=3]

[ext_resource type="Script" path="res://scripts/class_data.gd" id="1_class"]
[ext_resource type="Texture2D" path="res://assets/graphics/Class Card/{card_name}" id="2_card"]
{ext_skill}
[resource]
script = ExtResource("1_class")
job_name = "{cn_name}"
job_info = "{cn_info}"
class_card = ExtResource("2_card")
is_promoted = {is_promo_str}
mount_type = {mount_type}
enemy_objective = {obj}
cap_hp = {cap_hp}
cap_str = {cap_stat}
cap_mag = {cap_stat}
cap_skl = {cap_stat}
cap_spd = {cap_stat}
cap_def_h = {cap_stat}
cap_res = {cap_stat}
cap_luk = 30
cap_con = 20
{skill_field}'''
    with open(tres_path, "w", encoding="utf-8") as f:
        f.write(content)

def generate_enemy_scene(tag, cls_key, cn_name, cn_info, rank_field, con, move):
    tscn_path = os.path.join(ENEMY_DIR, f"{cls_key}.tscn")
    
    script_path = "res://scene/character/units/unit.gd"
    if cls_key.startswith("brigand"):
        script_path = "res://scene/character/units/enemy/brigand.gd"
        
    rank_str = f"{rank_field} = 0\n" if rank_field else ""
    
    content = f'''[gd_scene format=3]

[ext_resource type="Script" path="{script_path}" id="1_unit"]
[ext_resource type="SpriteFrames" path="res://data/battle_animation_tres/{tag}_frames.tres" id="2_battle"]
[ext_resource type="Shader" path="res://data/shader/UnitShader.gdshader" id="3_shader"]
[ext_resource type="SpriteFrames" path="res://data/map_sprite_frames/{tag}_map_sprite.tres" id="4_map"]
[ext_resource type="Resource" path="res://data/class_data/{cls_key}.tres" id="5_class"]

[sub_resource type="ShaderMaterial" id="ShaderMaterial_unit"]
shader = ExtResource("3_shader")
shader_parameter/grayscale = false
shader_parameter/red_tint = false
shader_parameter/remove_background = true

[node name="{tag.split('_')[0]}" type="Node2D"]
script = ExtResource("1_unit")
class_data = ExtResource("5_class")
unit_name = "{cn_name}"
info = "{cn_info}"
team = 1
{rank_str}con = {con}
move = {move}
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
    with open(tscn_path, "w", encoding="utf-8") as f:
        f.write(content)

def main():
    print("Building all 71 classes...")
    base_names = set()
    for tag, cls_key, gender, cn_name, cn_info, is_promoted, mount_type, obj, rank, con, move, s_name, w_name, c_name in CLASSES_CONFIG:
        generate_map_sprite(tag, s_name, w_name)
        generate_class_data(cls_key, cn_name, cn_info, c_name, is_promoted, mount_type, obj)
        generate_enemy_scene(tag, cls_key, cn_name, cn_info, rank, con, move)
        
        # Shortcut without _f/_m (e.g. archer.tscn -> male by default or unique)
        base = cls_key[:-2]
        base_names.add(base)
        
    for base in base_names:
        # If no ungendered scene exists, create it aliasing or copying the male/canonical one
        base_tscn = os.path.join(ENEMY_DIR, f"{base}.tscn")
        m_tscn = os.path.join(ENEMY_DIR, f"{base}_m.tscn")
        f_tscn = os.path.join(ENEMY_DIR, f"{base}_f.tscn")
        
        # brigand.tscn already exists, don't overwrite if existing
        if base == "brigand":
            continue
            
        src = m_tscn if os.path.exists(m_tscn) else f_tscn
        if os.path.exists(src):
            shutil.copy2(src, base_tscn)
            
        base_tres = os.path.join(CLASS_DIR, f"{base}.tres")
        m_tres = os.path.join(CLASS_DIR, f"{base}_m.tres")
        f_tres = os.path.join(CLASS_DIR, f"{base}_f.tres")
        if base not in ("cleric", "mercenary"):
            src_tres = m_tres if os.path.exists(m_tres) else f_tres
            if os.path.exists(src_tres):
                shutil.copy2(src_tres, base_tres)

    print("Successfully built all class map sprites, class data, and enemy scenes!")

if __name__ == "__main__":
    main()
