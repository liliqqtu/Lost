extends RefCounted

## 从攻击方、武器和战斗结果选择音乐与音效。地图演出和战斗特写共用这些选曲与音效规则。

const HEAVY_DAMAGE := 20
const RANGED_SPELLS := {
	"light_brand": "lightning", "runesword": "nosferatu", "wind_sword": "wind",
}
const SPELL_ALIASES := {
	"火炎": "fire", "火焰": "fire", "闪电": "thunder", "雷电": "thunder",
	"疾风": "wind", "暴风": "wind", "烈火": "elfire", "业火": "elfire",
	"熔流": "flux", "暗黑": "flux", "闪光": "lightning", "神圣": "lightning", "光耀": "shine",
	"luce": "lightning",
}
const BASIC_SPELLS := {
	Weapon.WeaponType.ANIMA: "fire", Weapon.WeaponType.LIGHT: "lightning", Weapon.WeaponType.DARK: "flux",
}
const SPELL_CUES := {
	"fire": [&"res://assets/audio/se/combat/241_fire_charge.wav", &"res://assets/audio/se/combat/247_fire_spell_hitting.wav"],
	"thunder": [&"res://assets/audio/se/combat/288_lightning_charging.wav", &"res://assets/audio/se/combat/327_single_lightning_strike_promotion_bolting.wav"],
	"elfire": [&"res://assets/audio/se/combat/241_fire_charge.wav", &"res://assets/audio/se/combat/248_elfire_spell_hitting.wav"],
	"wind": [&"res://assets/audio/se/combat/949_excalibur_wind_clouds.wav", &"res://assets/audio/se/combat/704_excalibur_cutting.wav"],
	"flux": [&"res://assets/audio/se/combat/266_flux_charging.wav", &""],
	"lightning": [&"res://assets/audio/se/combat/288_lightning_charging.wav", &"res://assets/audio/se/combat/289_lightning_strike.wav"],
	"shine": [&"res://assets/audio/se/combat/745_magic_shine.wav", &"res://assets/audio/se/combat/700_shine_attack.wav"],
	"divine": [&"res://assets/audio/se/combat/295_divine_charging.wav", &"res://assets/audio/se/combat/297_divine_strike.wav"],
	"bolting": [&"res://assets/audio/se/combat/244_bolting_static.wav", &"res://assets/audio/se/combat/245_bolting_strike.wav"],
	"fimbulvetr": [&"res://assets/audio/se/combat/290_fimbulvetr_wind.wav", &"res://assets/audio/se/combat/291_fimbulvetr_ice.wav"],
	"excalibur": [&"res://assets/audio/se/combat/703_excalibur_forming.wav", &"res://assets/audio/se/combat/704_excalibur_cutting.wav"],
	"nosferatu": [&"res://assets/audio/se/combat/292_nosferatu_symbol.wav", &"res://assets/audio/se/combat/293_nosferatu_drain.wav"],
	"luna": [&"res://assets/audio/se/combat/701_luna_symbol.wav", &"res://assets/audio/se/combat/702_luna_hitting.wav"],
	"purge": [&"res://assets/audio/se/combat/256_purge_charging.wav", &"res://assets/audio/se/combat/257_purge_strike.wav"],
	"aura": [&"res://assets/audio/se/combat/705_aura_flash.wav", &"res://assets/audio/se/combat/707_aura_strike.wav"],
	"ivaldi": [&"res://assets/audio/se/combat/745_magic_shine.wav", &"res://assets/audio/se/combat/707_aura_strike.wav"],
	"eclipse": [&"res://assets/audio/se/combat/246_shaman_charging.wav", &"res://assets/audio/se/combat/737_eclipse_striking.wav"],
	"fenrir": [&"res://assets/audio/se/combat/304_fenrir_symbols.wav", &"res://assets/audio/se/combat/307_fenrir_hit.wav"],
	"gleipnir": [&"res://assets/audio/se/combat/940_gleipnir_rune_and_fire.wav", &"res://assets/audio/se/combat/941_gleipnir_hitting.wav"],
	"naglfar": [&"res://assets/audio/se/combat/943_naglfar_rune_and_vortex.wav", &"res://assets/audio/se/combat/944_naglfar_hitting.wav"],
	"dragonstone": [&"res://assets/audio/se/combat/222_mamkute_yowl.wav", &""],
	"demon_surge": [&"res://assets/audio/se/combat/950_demon_surge.wav", &""],
}
const STAFF_CUES := {
	"heal": AudioCatalog.SE_STAFF_HEAL,
	"mend": AudioCatalog.SE_STAFF_MEND,
	"recover": AudioCatalog.SE_STAFF_RECOVER,
	"physic": AudioCatalog.SE_STAFF_MEND,
	"fortify": AudioCatalog.SE_STAFF_RESERVE,
	"latona": AudioCatalog.SE_STAFF_RESERVE,
	"restore": &"res://assets/audio/se/map/130_rest_staff_map.wav",
	"barrier": &"res://assets/audio/se/map/136_barrier_staff_map.wav",
	"berserk": &"res://assets/audio/se/map/135_berserk_staff_map.wav",
	"silence": &"res://assets/audio/se/map/131_silence_staff_map.wav",
	"sleep": &"res://assets/audio/se/map/133_sleep_staff_map.wav",
}
const STATUS_STAVES := ["restore", "barrier", "berserk", "silence", "sleep", "latona"]



## Boss 曲优先，否则根据发起交战的阵营选主动或防守曲。
static func battle_theme(attacker: Unit, defender: Unit) -> StringName:
	if attacker.is_boss or defender.is_boss:
		return AudioCatalog.BGM_BOSS
	return AudioCatalog.BGM_DEFENSE if attacker.team == 1 else AudioCatalog.BGM_ATTACK


## 优先按物品 ID 识别法术，兼容旧资源的名称，最后按武器系取默认效果。
static func spell_cues(weapon: Weapon, ranged := false) -> Array:
	if weapon == null:
		return []
	var key := String(weapon.item_id).to_lower().trim_prefix("weapon_")
	if ranged and RANGED_SPELLS.has(key):
		key = RANGED_SPELLS[key]
	if SPELL_CUES.has(key):
		return SPELL_CUES[key]
	var name := weapon.display_name.strip_edges().to_lower()
	name = SPELL_ALIASES.get(name, name)
	if SPELL_CUES.has(name):
		return SPELL_CUES[name]
	return SPELL_CUES.get(BASIC_SPELLS.get(weapon.weapon_type, ""), [])


static func play_cast(weapon: Weapon, ranged := false) -> void:
	var cues := spell_cues(weapon, ranged)
	if not cues.is_empty():
		AudioManager.play_se(cues[0], 0.0, 0.08, -4.0)


static func play_impact(weapon: Weapon, hit: bool, critical: bool, damage: int, ranged := false) -> void:
	if not hit:
		AudioManager.play_se(AudioCatalog.SE_MISS)
	elif critical:
		AudioManager.play_se(AudioCatalog.SE_CRIT)
	else:
		var cues := spell_cues(weapon, ranged)
		if not cues.is_empty() and not cues[1].is_empty():
			AudioManager.play_se(cues[1])
		else:
			AudioManager.play_se(AudioCatalog.SE_HEAVY_HIT if damage >= HEAVY_DAMAGE else AudioCatalog.SE_HIT)


static func play_defeat(unit: Unit) -> void:
	AudioManager.play_se(AudioCatalog.SE_DEFEAT_ENEMY if unit.team == 1 else AudioCatalog.SE_DEFEAT_ALLY)


static func consume_weapon(unit: Unit) -> void:
	if unit.consume_weapon_durability():
		AudioManager.play_se(AudioCatalog.SE_WEAPON_BREAK)


static func play_staff(staff: Weapon) -> void:
	var cue: StringName = STAFF_CUES.get(staff_key(staff), AudioCatalog.SE_STAFF_HEAL)
	AudioManager.play_se(cue)


static func staff_theme(staff: Weapon) -> StringName:
	return AudioCatalog.BGM_CURING if staff_key(staff) in STATUS_STAVES else AudioCatalog.BGM_HEALING


static func staff_key(staff: Weapon) -> String:
	return String(staff.item_id).to_lower().trim_prefix("staff_") if staff != null else ""
