extends RefCounted

## 结合关卡场景的出场格、阵容表和存档，创建并配置首发单位与增援。单位 ID 用于关联这三份数据。

const UNIT := preload("res://scene/character/unit.tscn")
const ARCHETYPES := preload("res://scene/level/enemy_archetypes.gd")
const PLAYER_SCENE_PATH := "res://scene/character/units/player_team/%s/%s.tscn"
const BOSS_CLASS_DATA := {
	0: "res://data/class_data/boss_zaka.tres",
	1: "res://data/class_data/boss_brett.tres",
	2: "res://data/class_data/story_boss_2.tres",
	4: "res://data/class_data/story_boss_4.tres",
	5: "res://data/class_data/story_boss_5.tres",
	6: "res://data/class_data/story_boss_6.tres",
	7: "res://data/class_data/story_boss_7.tres",
	8: "res://data/class_data/story_boss_8.tres",
	9: "res://data/class_data/story_boss_9.tres",
	10: "res://data/class_data/story_boss_10.tres",
	11: "res://data/class_data/story_boss_11.tres",
	12: "res://data/class_data/story_boss_12.tres",
	13: "res://data/class_data/story_boss_13.tres",
	14: "res://data/class_data/story_boss_14.tres",
	15: "res://data/class_data/story_boss_15.tres",
	16: "res://data/class_data/story_boss_16.tres",
	17: "res://data/class_data/story_boss_17.tres",
	18: "res://data/class_data/story_boss_18.tres",
	20: "res://data/class_data/story_boss_16.tres",
	21: "res://data/class_data/story_boss_21.tres",
	22: "res://data/class_data/story_boss_22.tres",
	23: "res://data/class_data/story_boss_23.tres",
	24: "res://data/class_data/story_boss_24.tres",
}
const CLASS_TRAITS: Array[StringName] = [
	&"armor", &"cavalry", &"flier", &"dragon", &"monster", &"swordsman",
]
const RANK_FIELDS := [
	&"rank_sword", &"rank_lance", &"rank_axe", &"rank_bow",
	&"rank_anima", &"rank_dark", &"rank_light", &"rank_staff",
]


## 先收集场景里的预摆格再清理节点，运行时按当前难度真正创建单位。
static func build(level: Level, definitions: Array) -> void:
	var scene_cells := read_scene_cells(level.units_node)
	_clear_preauthored_units(level)
	var saved_party := _collect_saved_party(level)
	var restoring: bool = SaveManager.pending_restore.get("chapter_scene", "") == level.scene_file_path
	for entry in definitions:
		var id: String = entry[0]
		var team: int = entry[3]
		var options: Dictionary = entry[4] if entry.size() > 4 else {}
		var include_standalone: bool = not restoring and options.get("standalone", false)
		if options.get("optional", false) and not saved_party.has(id) and not include_standalone:
			continue
		if entry[1] == null and not scene_cells.has(id):
			push_error("关卡 %s 缺少单位 %s 的预摆格" % [level.scene_file_path, id])
			continue
		var cell: Vector2i = scene_cells[id] if entry[1] == null else Vector2i(entry[1], entry[2])
		var actor := spawn(level, id, cell, team, options)
		if options.get("hidden_start", false) or options.has("wave"):
			actor.hide()
		elif not options.get("map_only", false):
			level.battle_manager.add_unit(actor)


## 读场景坐标时用单位 ID 建索引，要求唯一 ID 并对齐格子边界。
static func read_scene_cells(units_node: Node) -> Dictionary:
	var cells := {}
	var nodes := units_node.get_children()
	var enemy_root := units_node.get_node_or_null("Enemy")
	if enemy_root != null:
		nodes.append_array(enemy_root.get_children())
	for actor in nodes:
		if not actor is Unit:
			continue
		var id := str(actor.unit_id)
		var position: Vector2 = actor.position
		var cell := Vector2i((position / Global.TILE_SIZE).round())
		if id.is_empty() or cells.has(id) or not position.is_equal_approx(Vector2(cell) * Global.TILE_SIZE):
			push_error("预摆单位需要唯一 unit_id 和对齐网格的位置：%s" % actor.get_path())
			continue
		cells[id] = cell
	return cells


static func entry_node_name(entry: Array) -> String:
	var id: String = entry[0]
	var options: Dictionary = entry[4] if entry.size() > 4 else {}
	return str(options.get("node_name", id.capitalize().replace(" ", "")))


static func find_unit_node(units_node: Node, entry: Array) -> Unit:
	var node_name := entry_node_name(entry)
	var direct := units_node.get_node_or_null(node_name) as Unit
	if direct != null:
		return direct
	var enemy_root: Node = units_node.get_node_or_null("Enemy")
	if enemy_root != null:
		return enemy_root.get_node_or_null(node_name) as Unit
	return null


## 有专属人物场景时直接实例化，通用敌军和 NPC 则使用模板与阵容参数。
static func spawn(level: Level, id: String, cell: Vector2i, team: int, options: Dictionary) -> Unit:
	var path := PLAYER_SCENE_PATH % [id, id]
	var actor: Unit
	var hard := SaveManager.is_hard_difficulty()
	var is_player_scene := ResourceLoader.exists(path, "PackedScene")
	if is_player_scene:
		actor = (load(path) as PackedScene).instantiate() as Unit
	else:
		actor = _instantiate_generic_actor(team, options, hard)
		_configure_enemy_or_npc(level, actor, team, options)
	actor.name = str(options.get("node_name", id.capitalize().replace(" ", "")))
	actor.unit_id = StringName(id)
	actor.cell = cell
	actor.position = Vector2(cell) * Global.TILE_SIZE
	actor.team = team
	actor.is_boss = bool(options.get("boss", actor.is_boss))
	actor.move = int(options.get("move", actor.move))
	actor.ai_mode = options.get("ai_mode", actor.ai_mode)
	actor.ai_alert_range = int(options.get("ai_alert_range", actor.ai_alert_range))
	actor.drop_last_item = bool(options.get("drop", actor.drop_last_item))
	var ch := _level_chapter(level)
	if id == "reyn" and ch == 2:
		actor.set_meta("no_combat", true)
	if options.get("wounded", false):
		actor.hp = maxi(1, actor.max_hp / 2)
	var parent := _target_parent(level.units_node, team)
	parent.add_child(actor)
	return actor


static func _clear_preauthored_units(level: Level) -> void:
	for child in level.units_node.get_children():
		if child is Unit:
			level.units_node.remove_child(child)
			child.free()
	var enemy_root: Node = level.units_node.get_node_or_null("Enemy")
	if enemy_root != null:
		for child in enemy_root.get_children():
			if child is Unit:
				enemy_root.remove_child(child)
				child.free()


## 恢复同一章时，队伍名单和战中单位记录都可用于判断可选成员是否在场。
static func _collect_saved_party(level: Level) -> Dictionary:
	var saved_party := {}
	var data: Dictionary = SaveManager.pending_restore
	if data.get("chapter_scene", "") == level.scene_file_path:
		for record in data.get("party", []):
			saved_party[record.id] = true
		for record in data.get("units", []):
			saved_party[record.id] = true
	return saved_party


static func _target_parent(units_node: Node, team: int) -> Node:
	if team == 1:
		var enemy_root: Node = units_node.get_node_or_null("Enemy")
		if enemy_root != null:
			return enemy_root
	return units_node


static func _level_chapter(level: Level) -> int:
	var value: Variant = level.get("chapter")
	return int(value) if value != null else 0


static func _instantiate_generic_actor(team: int, options: Dictionary, hard: bool) -> Unit:
	var template := options.get("unit_scene") as PackedScene
	if template == null and team == 1:
		template = options.get("enemy_scene") as PackedScene
	var scene_path := str(options.get("scene_path", ""))
	if template == null and not scene_path.is_empty() and ResourceLoader.exists(scene_path, "PackedScene"):
		template = load(scene_path) as PackedScene
	var type_key: String = options.get("type", "")
	if template != null:
		return template.instantiate() as Unit
	if team == 1:
		var chosen := type_key if not type_key.is_empty() else "brigand"
		var actor := ARCHETYPES.instantiate_scene(chosen)
		var spec := ARCHETYPES.get_spec(chosen)
		var lv := int(options.get("lv", 1))
		var stats := ARCHETYPES.compute_stats(chosen, lv, hard)
		actor.unit_name = spec.get("name", actor.unit_name)
		actor.lv = lv
		actor.max_hp = int(stats["hp"])
		actor.hp = actor.max_hp
		actor.str = int(stats["str"])
		actor.mag = int(stats["mag"])
		actor.skl = int(stats["skl"])
		actor.spd = int(stats["spd"])
		actor.def_h = int(stats["def"])
		actor.res = int(stats["res"])
		actor.luk = int(stats["luk"])
		actor.move = int(stats["move"])
		actor.con = int(stats["con"])
		if bool(spec.get("monster", false)):
			_set_sprites(actor, "story_beast", "StoryBeast")
			actor.class_data = load("res://data/class_data/story_beast.tres")
		return actor
	var ally := UNIT.instantiate() as Unit
	ally.unit_name = "伤员"
	ally.lv = 4
	ally.max_hp = 15
	ally.def_h = 3
	return ally


static func _configure_enemy_or_npc(level: Level, actor: Unit, team: int, options: Dictionary) -> void:
	actor.unit_name = options.get("name", actor.unit_name)
	if options.has("info"):
		actor.info = str(options["info"])
	actor.lv = int(options.get("lv", actor.lv))
	actor.max_hp = int(options.get("hp", actor.max_hp))
	actor.hp = actor.max_hp
	actor.str = int(options.get("str", actor.str))
	actor.def_h = int(options.get("def", actor.def_h))
	for stat in [&"mag", &"skl", &"spd", &"res", &"luk", &"con"]:
		if options.has(stat):
			actor.set(stat, options[stat])
	if options.has("class_data"):
		actor.class_data = load(str(options["class_data"]))
	if options.has("map_sprite") or options.has("battle_sprite"):
		_set_sprites(actor, str(options.get("map_sprite", "")), str(options.get("battle_sprite", "")))
	if team != 1:
		if options.has("items"):
			_set_inventory(actor, options["items"])
		return
	var ch := _level_chapter(level)
	if options.get("boss", false):
		var boss_path: String = BOSS_CLASS_DATA.get(ch, "")
		if not boss_path.is_empty() and ResourceLoader.exists(boss_path):
			actor.class_data = _build_boss_class_data(actor.class_data, load(boss_path) as ClassData, level, actor.unit_name)
	var type_key: String = options.get("type", "")
	var default_item: String = options.get("weapon", ARCHETYPES.get_spec(type_key).get("weapon", "iron_axe"))
	if type_key.is_empty():
		if default_item == "iron_bow":
			_set_sprites(actor, "Nomad_map_sprite", "Ranger_M")
		elif default_item == "iron_lance":
			_set_sprites(actor, "Mercenary_map_sprite", "Soldier_M")
		elif options.get("monster", false):
			_set_sprites(actor, "story_beast", "StoryBeast")
			actor.class_data = load("res://data/class_data/story_beast.tres")
	if options.get("enemy_scene") == null or options.has("weapon") or options.has("items") or not type_key.is_empty():
		_set_inventory(actor, options.get("items", [default_item]))


## 合并专属 Boss 职业与基础兵种特征。复制资源后再写入肖像和数值上限。
static func _build_boss_class_data(base_cd: ClassData, raw_boss_cd: ClassData, level: Level, boss_name: String) -> ClassData:
	var cd := raw_boss_cd.duplicate() as ClassData
	var story_obj: Variant = level.get("story")
	if cd.class_card == null and story_obj != null:
		cd.class_card = story_obj.portrait(boss_name)
	if base_cd == null:
		return cd
	cd.is_promoted = cd.is_promoted or base_cd.is_promoted
	if cd.mount_type == ClassData.MountType.FOOT and base_cd.mount_type != ClassData.MountType.FOOT:
		cd.mount_type = base_cd.mount_type
	for trait_name in CLASS_TRAITS:
		if base_cd.has_trait(trait_name) and not cd.class_traits.has(trait_name):
			cd.class_traits.append(trait_name)
	if cd.skills.is_empty() and not base_cd.skills.is_empty():
		cd.skills = base_cd.skills.duplicate()
	cd.cap_hp = maxi(cd.cap_hp, base_cd.cap_hp)
	cd.cap_str = maxi(cd.cap_str, base_cd.cap_str)
	cd.cap_skl = maxi(cd.cap_skl, base_cd.cap_skl)
	cd.cap_spd = maxi(cd.cap_spd, base_cd.cap_spd)
	cd.cap_def_h = maxi(cd.cap_def_h, base_cd.cap_def_h)
	cd.cap_res = maxi(cd.cap_res, base_cd.cap_res)
	return cd


static func _set_sprites(actor: Unit, map_name: String, battle_name: String) -> void:
	var map_path := "res://data/map_sprite_frames/%s.tres" % map_name
	if ResourceLoader.exists(map_path):
		actor.get_node("MapSprite2D").sprite_frames = load(map_path)
	var battle_path := "res://data/battle_animation_tres/%s_frames.tres" % battle_name
	if ResourceLoader.exists(battle_path):
		actor.battle_frames = load(battle_path)


## 从模板复制物品，再通过 Unit 接口入包和装备，确保装备引用指向包内实例。
static func _set_inventory(actor: Unit, ids: Array) -> void:
	for item in actor.inventory.duplicate():
		actor.remove_item(item)
	var primary_weapon: Weapon = null
	for id in ids:
		var path := "res://data/items/fe8/%s.tres" % id
		if not ResourceLoader.exists(path):
			path = "res://data/items/%s.tres" % id
		if not ResourceLoader.exists(path):
			path = "res://data/items/weapon_%s.tres" % id
		var template := load(path) as Item
		if template == null:
			continue
		var inst := template.duplicate() as Item
		if not actor.add_item(inst):
			continue
		var weapon := inst as Weapon
		if weapon == null:
			continue
		var wtype := weapon.weapon_type
		var rank := maxi(Weapon.WeaponRank.E, weapon.required_rank)
		actor.set(RANK_FIELDS[wtype], maxi(actor.get_weapon_rank(wtype), rank))
		actor.weapon_xp[wtype] = maxi(actor.get_weapon_xp(wtype), Weapon.WEXP_THRESHOLDS[rank])
		if primary_weapon == null and weapon.weapon_type != Weapon.WeaponType.STAFF:
			primary_weapon = weapon
	if primary_weapon != null:
		actor.equip_item(primary_weapon)
