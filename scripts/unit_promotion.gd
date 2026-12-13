class_name UnitPromotion
extends RefCounted

## 战中与常规转职服务（不直接碰 Unit 私有字段；背包/技能/装备全部经 Unit 接口）

const RANGER_CLASS_PATH := "res://data/class_data/ranger_te.tres"
const NOMAD_TROOPER_CLASS_PATH := "res://data/class_data/nomad_trooper_m.tres"
const RANGER_BATTLE_FRAMES := "res://data/battle_animation_tres/Ranger_M_frames.tres"
const NOMAD_TROOPER_BATTLE_FRAMES := "res://data/battle_animation_tres/Nomad_Trooper_M_frames.tres"
const RANGER_MAP_FRAMES := "res://data/map_sprite_frames/Ranger_M_map_sprite.tres"
const NOMAD_TROOPER_MAP_FRAMES := "res://data/map_sprite_frames/Nomad_Trooper_M_map_sprite.tres"
const SEEK_SKILL_PATH := "res://data/skills/seek.tres"
const SNAPPED_BOW_PATH := "res://data/items/weapon_snapped_string_bow.tres"
const STEEL_SWORD_PATH := "res://data/items/fe8/steel_sword.tres"

const ROUTE_RANGER := "ranger"
const ROUTE_NOMAD_TROOPER := "nomad_trooper"

const BRANCHES := [
	{
		"route_id": ROUTE_RANGER,
		"option_title": "装弦求索｜游侠",
		"route_tag": "求索线",
		"confirm_text": "不再缩在一格内，即使无近战反击也要直面全局，确定转职为【游侠】？",
		"class_path": RANGER_CLASS_PATH,
		"battle_frames_path": RANGER_BATTLE_FRAMES,
		"map_frames_path": RANGER_MAP_FRAMES,
		"stat_deltas": {"hp": 3, "str": 2, "mag": 0, "skl": 2, "spd": 2, "luk": 0, "def_h": 2, "res": 2, "con": 1, "move": 1},
		"min_move": 8,
		"weapons_summary": "仅弓（弓升至 S / 251） · 常规弓2-3 / 长弓·断弦2-4",
		"weapon_types": [Weapon.WeaponType.BOW],
		"skill_summary": "「仿徨」蜕变为「求索」（全弓最大射程 +1）",
		"keep_lost": false,
		"grant_steel_sword": false,
	},
	{
		"route_id": ROUTE_NOMAD_TROOPER,
		"option_title": "拔剑自保｜游牧骑兵",
		"route_tag": "逃避线",
		"confirm_text": "收缩边界以剑保住身侧之人，确定保留【仿徨】并转职为【游牧骑兵】？",
		"class_path": NOMAD_TROOPER_CLASS_PATH,
		"battle_frames_path": NOMAD_TROOPER_BATTLE_FRAMES,
		"map_frames_path": NOMAD_TROOPER_MAP_FRAMES,
		"stat_deltas": {"hp": 3, "str": 2, "mag": 0, "skl": 1, "spd": 2, "luk": 0, "def_h": 3, "res": 2, "con": 1, "move": 1},
		"min_move": 8,
		"weapons_summary": "剑B + 弓S（获赠钢剑） · 弓受仿徨压制仍为1-1/1-2",
		"weapon_types": [Weapon.WeaponType.SWORD, Weapon.WeaponType.BOW],
		"skill_summary": "保留「仿徨」（全弓射程 -1）",
		"keep_lost": true,
		"grant_steel_sword": true,
	},
]

const WT := Weapon.WeaponType
const ITEM_ROUTES := {
	&"reyn": {&"herocrest": ["hero_m", "ranger_m"]},
	&"bren": {&"herocrest": ["warrior_m", "hero_m"]},
	&"cade": {&"knightscrest": ["general_m", "great_knight_m"]},
	&"shuoen": {&"knightscrest": ["general_m", "great_knight_m"]},
	&"chloe": {&"knightscrest": ["paladin_f", "general_f"]},
	&"miko": {&"knightscrest": ["paladin_f", "great_knight_f"], &"orionsbolt": ["ranger_f"]},
	&"adaella": {&"elysianwhip": ["falcon_knight_f", "wyvern_lord_f"]},
	&"shuluo": {&"elysianwhip": ["wyvern_lord_m", "wyvern_knight_m"]},
	&"vera": {&"guidingring": ["valkyrie_f", "bishop_f"]},
	&"lyra": {&"guidingring": ["bishop_f", "sage_f"]},
	&"liting": {&"guidingring": ["bishop_f", "sage_f"]},
	&"yarui": {&"guidingring": ["bishop_f", "sage_f"]},
	&"rohan": {&"oceanseal": ["assassin_m", "rogue_m"]},
}

const PROMOTION_STATS := ["hp", "str", "mag", "skl", "spd", "luk", "def_h", "res", "con", "move"]
# 转职职业名、支持的武器及按 PROMOTION_STATS 排列的基础加成。
const ITEM_CLASSES := {
	"hero_m": ["勇者", [WT.SWORD, WT.AXE], [4, 1, 0, 2, 2, 0, 2, 2, 1, 1]],
	"warrior_m": ["勇士", [WT.AXE, WT.BOW], [3, 1, 0, 2, 0, 0, 3, 3, 2, 1]],
	"ranger_m": ["游侠", [WT.SWORD, WT.BOW], [3, 2, 0, 1, 1, 0, 3, 2, 1, 2]],
	"general_m": ["将军", [WT.LANCE, WT.AXE, WT.SWORD], [4, 2, 0, 2, 3, 0, 2, 3, 2, 1]],
	"great_knight_m": ["重骑士", [WT.LANCE, WT.AXE], [3, 1, 0, 1, 2, 0, 2, 2, 2, 2]],
	"paladin_f": ["圣骑士", [WT.SWORD, WT.LANCE], [2, 1, 0, 1, 2, 0, 2, 1, 1, 1]],
	"general_f": ["将军", [WT.LANCE, WT.AXE, WT.SWORD], [4, 2, 0, 3, 2, 0, 3, 3, 2, 1]],
	"great_knight_f": ["重骑士", [WT.SWORD, WT.LANCE, WT.AXE], [3, 1, 0, 1, 2, 0, 3, 2, 2, 1]],
	"ranger_f": ["游侠", [WT.SWORD, WT.BOW], [3, 2, 0, 1, 1, 0, 2, 2, 1, 1]],
	"falcon_knight_f": ["圣天马骑士", [WT.SWORD, WT.LANCE], [5, 2, 0, 0, 0, 0, 2, 2, 1, 1]],
	"wyvern_lord_f": ["龙骑统帅", [WT.LANCE], [4, 2, 0, 2, 0, 0, 2, 2, 1, 1]],
	"wyvern_lord_m": ["龙骑统帅", [WT.LANCE, WT.AXE], [4, 2, 0, 2, 0, 0, 2, 2, 1, 1]],
	"wyvern_knight_m": ["飞龙骑士", [WT.LANCE], [3, 1, 0, 2, 3, 0, 1, 1, 1, 1]],
	"valkyrie_f": ["女武神", [WT.ANIMA, WT.STAFF], [3, 0, 2, 1, 1, 0, 2, 3, 1, 2]],
	"bishop_f": ["司祭", [WT.LIGHT, WT.STAFF], [3, 0, 2, 1, 2, 0, 2, 2, 1, 1]],
	"sage_f": ["贤者", [WT.ANIMA, WT.LIGHT, WT.STAFF], [3, 0, 1, 1, 2, 0, 1, 3, 1, 1]],
	"assassin_m": ["刺客", [WT.SWORD], [3, 1, 0, 0, 0, 0, 2, 2, 1, 0]],
	"rogue_m": ["侠盗", [WT.SWORD], [2, 1, 0, 1, 0, 0, 2, 2, 1, 0]],
}

# 按 Weapon.WeaponType 顺序排列。rank_* 是熟练度上限，weapon_xp 决定当前等级。
const WEAPON_RANK_FIELDS := ["rank_sword", "rank_lance", "rank_axe", "rank_bow", "rank_anima", "rank_dark", "rank_light", "rank_staff"]
const WEAPON_LABELS := ["剑", "枪", "斧", "弓", "理", "暗", "光", "杖"]
const NEW_WEAPON_RANK_CAP := Weapon.WeaponRank.B


static func get_te_branches() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for spec in BRANCHES:
		var item: Dictionary = spec.duplicate(true)
		item["class_data"] = load(spec["class_path"]) as ClassData
		item["map_frames"] = load(spec["map_frames_path"]) as SpriteFrames
		item["battle_frames"] = load(spec["battle_frames_path"]) as SpriteFrames
		out.append(item)
	return out


static func find_branch(route_id: String) -> Dictionary:
	for spec in get_te_branches():
		if spec["route_id"] == route_id:
			return spec
	return {}


static func preview_gains(unit: Unit, branch: Dictionary) -> Dictionary:
	var cd: ClassData = branch.get("class_data")
	var deltas: Dictionary = branch.get("stat_deltas", {})
	var gains := {}
	if unit == null:
		return deltas.duplicate()
	for key in deltas:
		var raw_delta: int = int(deltas[key])
		var cap: int = 99
		if cd != null and ("cap_" + key) in cd:
			cap = int(cd.get("cap_" + key))
		var cur: int = int(unit.max_hp if key == "hp" else unit.get(key))
		if key == "move":
			var target_move := maxi(cur + raw_delta, int(branch.get("min_move", 8)))
			gains[key] = clampi(target_move, cur, cap) - cur
		else:
			gains[key] = maxi(0, mini(cur + raw_delta, cap) - cur)
	return gains


static func promote(unit: Unit, route_id: String, story_flags: Dictionary = {}, deliver_convoy: bool = true) -> Dictionary:
	var branch := find_branch(route_id)
	if unit == null or branch.is_empty():
		return {"ok": false}
	var old_class_name := unit.class_data.job_name if unit.class_data != null else ""
	var old_battle_frames := unit.battle_frames
	var new_class: ClassData = branch["class_data"]
	var gains := preview_gains(unit, branch)

	unit.class_data = new_class
	unit.lv = 1
	unit.exp = 0
	var hp_gain: int = int(gains.get("hp", 0))
	if hp_gain > 0:
		unit.max_hp += hp_gain
		unit.hp = mini(unit.hp + hp_gain, unit.max_hp)
	for key in ["str", "mag", "skl", "spd", "luk", "def_h", "res", "con", "move"]:
		var d: int = int(gains.get(key, 0))
		if d > 0:
			unit.set(key, int(unit.get(key)) + d)
	unit.update_hp_bar()

	# 武器熟练度与武器升级
	unit.rank_bow = Weapon.WeaponRank.S
	unit.weapon_xp[Weapon.WeaponType.BOW] = maxi(int(unit.weapon_xp.get(Weapon.WeaponType.BOW, 0)), Weapon.WEXP_THRESHOLDS[Weapon.WeaponRank.S])
	if route_id == ROUTE_NOMAD_TROOPER:
		unit.rank_sword = maxi(int(unit.rank_sword), Weapon.WeaponRank.B)
		unit.weapon_xp[Weapon.WeaponType.SWORD] = maxi(int(unit.weapon_xp.get(Weapon.WeaponType.SWORD, 0)), Weapon.WEXP_THRESHOLDS[Weapon.WeaponRank.B])

	# 技能蜕变：求索移除仿徨换求索；逃避保留仿徨
	if not bool(branch.get("keep_lost", false)):
		var seek_skill := load(SEEK_SKILL_PATH) as Skill
		unit.replace_personal_skill(&"lost", seek_skill)

	# 外观刷新（战斗动画 + 地图精灵 + 阵营调色）
	if branch.get("battle_frames") != null:
		unit.battle_frames = branch["battle_frames"]
	if branch.get("map_frames") != null:
		unit.set_map_sprite_frames(branch["map_frames"])

	# 双线均可激活「断弦」；逃避线额外获赠钢剑（满包转运输队）
	var granted_items: Array[String] = []
	if bool(branch.get("grant_steel_sword", false)) and ResourceLoader.exists(STEEL_SWORD_PATH):
		var steel := (load(STEEL_SWORD_PATH) as Item).duplicate() as Item
		if unit.add_item(steel):
			unit.equip_item(steel)
			granted_items.append(steel.display_name)
		elif deliver_convoy and ConvoyStore.add(steel):
			granted_items.append(steel.display_name + "（已送入运输队）")

	if not _has_item_id(unit, &"snapped_string_bow") and ResourceLoader.exists(SNAPPED_BOW_PATH):
		if not story_flags.get("snapped_string_bow_granted", false) and not _convoy_has_item(&"snapped_string_bow"):
			var snapped := (load(SNAPPED_BOW_PATH) as Item).duplicate() as Item
			if unit.add_item(snapped):
				if route_id == ROUTE_RANGER:
					unit.equip_item(snapped)
				granted_items.append(snapped.display_name)
			elif deliver_convoy and ConvoyStore.add(snapped):
				granted_items.append(snapped.display_name + "（已送入运输队）")
			story_flags["snapped_string_bow_granted"] = true

	# 确保身上尽量装备合法武器
	if unit.current_weapon == null or not unit.can_equip(unit.current_weapon):
		for item in unit.inventory:
			if item is Weapon and unit.can_equip(item):
				unit.equip_item(item)
				break

	# 清零再移动并刷新单次行动
	unit.canto_remaining = 0
	unit.has_acted = false
	unit.remove_grayscale()

	story_flags["te_promotion_route"] = route_id
	story_flags["te_ch12_promoted"] = true
	story_flags["snapped_bow_repaired"] = true
	if route_id == ROUTE_RANGER:
		story_flags["te_seek_awakened"] = true
	SupportStore.set_story_flags(story_flags)

	return {
		"ok": true,
		"route_id": route_id,
		"unit_name": unit.unit_name,
		"old_class_name": old_class_name,
		"new_class_name": new_class.job_name if new_class != null else "",
		"old_battle_frames": old_battle_frames,
		"new_battle_frames": unit.battle_frames,
		"gains": gains,
		"granted_items": granted_items,
	}


static func _has_item_id(unit: Unit, id: StringName) -> bool:
	for it in unit.inventory:
		if it != null and it.item_id == id:
			return true
	return false


static func _convoy_has_item(id: StringName) -> bool:
	for it in ConvoyStore.items:
		if it != null and it.item_id == id:
			return true
	return false



static func can_promote_with_item(unit: Unit, item: Item) -> bool:
	return not get_branches_for_item(unit, item).is_empty()


static func get_branches_for_item(unit: Unit, item: Item) -> Array[Dictionary]:
	var branches: Array[Dictionary] = []
	if not is_instance_valid(unit) or item == null or item.item_kind != &"promotion" or item.remaining_uses <= 0:
		return branches
	if unit.lv < 10 or unit.class_data == null or unit.class_data.is_promoted:
		return branches
	if unit.unit_id in [&"te", &"elaine"] or unit.class_data.job_name == "舞者":
		return branches
	var by_item: Dictionary = ITEM_ROUTES.get(unit.unit_id, {})
	# 旧档保存了道具实例的 effect_id，仍能使用原有骑士勋章。
	var effect := &"knightscrest" if item.effect_id == &"knightcrest" else item.effect_id
	if effect == &"masterseal":
		for routes in by_item.values():
			_append_item_branches(branches, routes)
	else:
		_append_item_branches(branches, by_item.get(effect, []))
	return branches


static func _append_item_branches(branches: Array[Dictionary], routes: Array) -> void:
	for route_id: String in routes:
		var spec: Array = ITEM_CLASSES[route_id]
		var resource_stem := route_id.capitalize().replace(" ", "_")
		var class_path := "res://data/class_data/%s.tres" % route_id
		var map_path := "res://data/map_sprite_frames/%s_map_sprite.tres" % resource_stem
		var battle_path := "res://data/battle_animation_tres/%s_frames.tres" % resource_stem
		var new_class := load(class_path) as ClassData
		var map_frames := load(map_path) as SpriteFrames
		var battle_frames := load(battle_path) as SpriteFrames
		if new_class == null or not new_class.is_promoted or map_frames == null or battle_frames == null:
			continue
		var deltas := {}
		for i in PROMOTION_STATS.size():
			deltas[PROMOTION_STATS[i]] = spec[2][i]
		var weapon_labels: PackedStringArray = []
		for type: int in spec[1]:
			weapon_labels.append(WEAPON_LABELS[type])
		var skill_labels: PackedStringArray = []
		for skill in new_class.skills:
			if skill != null:
				skill_labels.append(skill.display_name)
		branches.append({
			"route_id": route_id,
			"option_title": spec[0],
			"route_tag": "进阶职业",
			"confirm_text": "确定转职为【%s】？" % spec[0],
			"class_path": class_path,
			"class_data": new_class,
			"map_frames_path": map_path,
			"map_frames": map_frames,
			"battle_frames_path": battle_path,
			"battle_frames": battle_frames,
			"stat_deltas": deltas,
			"min_move": 0,
			"weapons_summary": "、".join(weapon_labels),
			"weapon_types": spec[1].duplicate(),
			"skill_summary": "无职业技能" if skill_labels.is_empty() else "、".join(skill_labels),
			"keep_lost": false,
			"grant_steel_sword": false,
		})


static func promote_with_item(unit: Unit, item: Item, route_id: String) -> Dictionary:
	if not is_instance_valid(unit) or not unit.inventory.has(item):
		return {"ok": false, "reason": "转职道具不在该单位的背包中"}
	for branch in get_branches_for_item(unit, item):
		if branch.route_id == route_id and unit.remove_item(item):
			return _apply_item_branch(unit, branch)
	return {"ok": false, "reason": "该道具无法用于所选转职路线"}


static func _apply_item_branch(unit: Unit, branch: Dictionary) -> Dictionary:
	var old_class_name := unit.class_data.job_name
	var old_battle_frames := unit.battle_frames
	var gains := preview_gains(unit, branch)
	unit.class_data = branch.class_data
	unit.lv = 1
	unit.exp = 0
	unit.max_hp += gains.hp
	unit.hp = mini(unit.hp + gains.hp, unit.max_hp)
	for stat in PROMOTION_STATS:
		if stat != "hp" and gains[stat] > 0:
			unit.set(stat, int(unit.get(stat)) + gains[stat])
	unit.update_hp_bar()

	for type in WEAPON_RANK_FIELDS.size():
		if type not in branch.weapon_types:
			unit.set(WEAPON_RANK_FIELDS[type], Weapon.WeaponRank.UNUSABLE)
			continue
		if not unit.can_use_weapon(type):
			unit.set(WEAPON_RANK_FIELDS[type], NEW_WEAPON_RANK_CAP)
		unit.weapon_xp[type] = maxi(unit.get_weapon_xp(type), Weapon.WEXP_THRESHOLDS[Weapon.WeaponRank.E])
	var equipped := unit.current_weapon
	if equipped != null and not unit.can_equip(equipped):
		var slot_index := unit.inventory.find(equipped)
		if unit.remove_item(equipped):
			unit.add_item(equipped, slot_index)

	unit.battle_frames = branch.battle_frames
	unit.set_map_sprite_frames(branch.map_frames)
	return {
		"ok": true,
		"route_id": branch.route_id,
		"unit_name": unit.unit_name,
		"old_class_name": old_class_name,
		"new_class_name": unit.class_data.job_name,
		"old_battle_frames": old_battle_frames,
		"new_battle_frames": unit.battle_frames,
		"gains": gains,
		"granted_items": [],
	}
