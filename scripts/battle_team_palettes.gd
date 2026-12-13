extends RefCounted
## 原图阵营色，按阴影到高光排列。同一色阶的素材变体放在同一组。
## 空表表示图集没有可替换的阵营服色。其余像素沿用原图。

const DEFAULT_RAMP := [[0x3838D0, 0x3838C0, 0x2840C0], [0x6898F8, 0x5888F8, 0x5080F8], [0x68E8F8, 0x48D8F8, 0x90C8E0]]
const SIZE := 12
const ARCHER := [[0x3838C0], [0x5080F8], [0x68E8F8]]
const BISHOP := [[0x2050B0], [0x0898E8], [0x78D0F8]]
const CAVALIER := [[0x3838C0], [0x4070F8, 0x4070E8], [0x80B8F8, 0x70E0F8], [0xA8F8F8]]
const CLERIC := [[0x3838C0], [0x5888F8], [0x68E8F8]]
const FIGHTER := [[0x3838D0], [0x5888F8], [0x68E8F8]]
const GENERAL := [[0x4058A0], [0x6090E0], [0x78C8F8]]
const HERO := [[0x2858D8], [0x40B8F8], [0x80F8F8]]
const KNIGHT := [[0x4048B8], [0x4068F0], [0x80B8F8], [0xA8F8F8]]
const MONK := [[0x1830A8], [0x4868C0], [0x70B0D8], [0xA0E0F0]]
const MYRMIDON := [[0x3838C0], [0x5080F8], [0x48D8F8], [0xA8F8F8]]
const RANGER := [[0x2020A8], [0x4068F0], [0x78C0F8], [0x80F8F8]]
const NOMAD := [[0x2020A8], [0x4068F0, 0x4070F8], [0x78C0F8, 0x78C8F8], [0x80F8F8]]
const ROGUE := [[0x3838C0], [0x5898F8], [0x58F0F8]]
const SAGE := [[0x2828B0], [0x5888F8], [0x68E8F8], [0xA8F8F8]]
const SHAMAN := [[0x1858D8], [0x5898F8], [0x68E8F8]]
const SNIPER := [[0x3838C0], [0x5080F8], [0x58E0F8], [0xB0F8F8]]
const SOLDIER := [[0x2020A8], [0x4068F0], [0x5898F8], [0xA8F8F8]]
const SWORDMASTER := [[0x000088], [0x3860E8], [0x80B8F8], [0xA8F8F8]]
const MAGE_KNIGHT := [[0x384888], [0x5890D0], [0x80D0F0]]
const VILLAGER := [[0x303880], [0x4870D0], [0x68C0E8]]
const WARRIOR := [[0x3030C0], [0x5888F8], [0x68E8F8]]

const RAMPS := {
	"Archer_F_frames": ARCHER, "Archer_M_frames": ARCHER,
	"Assassin_F_frames": [], "Assassin_M_frames": [],
	"Bard_M_frames": [[0x283870], [0x5868B0], [0x7098E8]],
	"Berserker_F_frames": [[0x2858A0], [0x48A0C8], [0x68D0F8]], "Berserker_M_frames": FIGHTER,
	"Bishop_F_frames": BISHOP, "Bishop_M_frames": BISHOP,
	"Brigand_M_frames": [[0x3838D0], [0x6898F8], [0x68E8F8]],
	"Cavalier_F_frames": CAVALIER, "Cavalier_M_frames": CAVALIER,
	"Cleric_F_frames": CLERIC, "Dancer_F_frames": FIGHTER,
	"Druid_F_frames": [[0x381898], [0x3888F8], [0x50E0F8]], "Druid_M_frames": ROGUE,
	"Falcon_Knight_F_frames": [[0x0810A8], [0x2858D8, 0x5858E0], [0x70A8F8, 0x78B0F8], [0x80D0F8]],
	"Fighter_F_frames": FIGHTER, "Fighter_M_frames": FIGHTER,
	"Garr_frames": [[0x3838D0], [0x6898F8], [0x68E8F8]],
	"General_F_frames": GENERAL, "General_M_frames": GENERAL,
	"Great_Knight_F_frames": [[0x304060], [0x487898], [0x98C0C8], [0xC8D0E0]],
	"Great_Knight_M_frames": [[0x284860, 0x383860], [0x5888A0, 0x606080], [0x9090A8], [0xA0B8D0]],
	"Hero_F_frames": HERO, "Hero_M_frames": HERO,
	"Isar": [[0x2828B0], [0x5888F8], [0x60D8E8], [0xA8F8F8]],
	"Knight_F_frames": KNIGHT, "Knight_M_frames": KNIGHT,
	"Mage_F_frames": [[0x1010A8], [0x3858C8], [0x60B8F0]],
	"Mage_Knight_F_frames": MAGE_KNIGHT, "Mage_Knight_M_frames": MAGE_KNIGHT,
	"Mage_M_frames": [[0x3838C0], [0x5888F8], [0x68E8F8], [0xA8F8F8]],
	"Magic_frames": [], "Manakete_F_frames": [],
	"Mercenary_M_frames": [[0x2840C0], [0x5888F8], [0x90C8E0]],
	"Monk_F_frames": MONK, "Monk_M_frames": MONK,
	"Myrmidon_F_frames": MYRMIDON, "Myrmidon_M_frames": MYRMIDON,
	"Nomad_F_frames": NOMAD, "Nomad_Trooper_F_frames": RANGER,
	"Nomad_Trooper_M_frames": [[0x2020A8], [0x4068F0], [0x78C0F8]],
	"Paladin_F_frames": [[0x2050B8, 0x7878B8], [0x5888F8, 0x9898D8], [0xC8C8F8]],
	"Paladin_M_frames": [[0x4038A8], [0x4860F0], [0x88B0F0], [0x90D8F8, 0xB0E8F8], [0xD8F8F8]],
	"Pegasus_Knight_F_frames": [[0x2858D8, 0x5858E0], [0x5898F8, 0x78B0F8], [0x40C0D8]],
	"Pirate_F_frames": FIGHTER, "Pirate_M_frames": FIGHTER,
	"Priest_M_frames": CLERIC,
	"Ranger_F_frames": RANGER, "Ranger_M_frames": RANGER,
	"Rogue_F_frames": ROGUE, "Rogue_M_frames": ROGUE,
	"Sage_F_frames": SAGE, "Sage_M_frames": SAGE,
	"Shaman_F_frames": SHAMAN, "Shaman_M_frames": SHAMAN,
	"Sniper_F_frames": SNIPER, "Sniper_M_frames": SNIPER,
	"Soldier_F_frames": SOLDIER, "Soldier_M_frames": SOLDIER,
	"StoryBeast_frames": [], "Summoner_M_frames": ROGUE,
	"Revenant_frames": [], "Entombed_frames": [],
	"Bonewalker_frames": [], "Wight_frames": [],
	"Bael_frames": [], "Elder_Bael_frames": [],
	"Mauthe_Doog_frames": [], "Gwyllgi_frames": [],
	"Tarvos_frames": [], "Maelduin_frames": [],
	"Gargoyle_frames": [], "Deathgoyle_frames": [],
	"Mogall_frames": [], "Arch_Mogall_frames": [],
	"Cyclops_frames": [], "Gorgon_frames": [], "Gorgon_Egg_frames": [],
	"Dracozombie_frames": [], "Demon_King_frames": [], "Phantom_frames": [],
	"Swordmaster_F_frames": SWORDMASTER, "Swordmaster_M_frames": SWORDMASTER,
	"Te": NOMAD,
	"Thief_F_frames": [[0x0058A8], [0x0880F0], [0x58A8F8]], "Thief_M_frames": [[0x3838D0], [0x5888F8], [0x58D0F8]],
	"Transporter_frames": [[0x3870C0], [0x50A0D0], [0x80B8F0, 0x78D8F0], [0x98E8F0]],
	"Troubadour_F_frames": [[0x4068F0], [0x80B8F8]],
	"Valkyrie_F_frames": [[0x181898], [0x4040E0], [0x4098F8], [0x60F0F8]],
	"Villager_F_frames": VILLAGER, "Villager_M_frames": VILLAGER,
	"Warrior_F_frames": WARRIOR, "Warrior_M_frames": WARRIOR,
	"Wyvern_Knight_M_frames": [[0x507070], [0x88A8A8], [0xA8C8C8], [0xC0E0E0]],
	"Wyvern_Lord_F_frames": [], "Wyvern_Lord_M_frames": [[0x3868E0], [0x28B8F8]],
	"Wyvern_Rider_F_frames": [[0x086080], [0x107888], [0x30A0B8], [0x40D0D8]],
	"Wyvern_Rider_M_frames": [[0x1058A8], [0x1878B0], [0x40A0D8, 0x5080F8], [0x50C8F8, 0x60D8F8]],
}


## RGB 是原图颜色，W 是从 0 到 1 的明暗位置。负值填充未使用的槽位。
static func shader_colors(frames: SpriteFrames) -> PackedVector4Array:
	var name_key := frames.resource_path.get_file().get_basename() if frames else ""
	var ramp: Array = RAMPS.get(name_key, DEFAULT_RAMP)
	if not RAMPS.has(name_key) and frames and frames.get_meta("general_armor_palette", false):
		ramp = GENERAL
	var colors := PackedVector4Array()
	for shade in range(ramp.size()):
		var lightness := float(shade) / maxi(1, ramp.size() - 1)
		for rgb: int in ramp[shade]:
			var source := Color.hex((rgb << 8) | 0xff)
			colors.append(Vector4(source.r, source.g, source.b, lightness))
	while colors.size() < SIZE:
		colors.append(Vector4(0.0, 0.0, 0.0, -1.0))
	return colors
