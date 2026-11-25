extends RefCounted

const UNIT := preload("res://scene/character/unit.tscn")
const BRIGAND := preload("res://scene/character/units/enemy/brigand.tscn")
const PLAYER_SCENE_PATH := "res://scene/character/units/player_team/%s/%s.tscn"
const RANK_FIELDS := [&"rank_sword", &"rank_lance", &"rank_axe", &"rank_bow",
	&"rank_anima", &"rank_dark", &"rank_light", &"rank_staff"]

static func build(level, definitions: Array) -> void:
	var saved_party := {}
	var data: Dictionary = SaveManager.pending_restore
	if data.get("chapter_scene", "") == level.scene_file_path:
		for record in data.get("party", []):
			saved_party[record.id] = true
		for record in data.get("units", []):
			saved_party[record.id] = true
	for entry in definitions:
		var id: String = entry[0]
		var cell := Vector2i(entry[1], entry[2])
		var team: int = entry[3]
		var options: Dictionary = entry[4] if entry.size() > 4 else {}
		if options.get("optional", false) and not saved_party.has(id):
			continue
		var actor := spawn(level, id, cell, team, options)
		if not options.has("wave"):
			level.battle_manager.add_unit(actor)
		else:
			actor.hide()

static func spawn(level, id: String, cell: Vector2i, team: int, options: Dictionary) -> Unit:
	var path := PLAYER_SCENE_PATH % [id, id]
	var actor: Unit
	if ResourceLoader.exists(path, "PackedScene"):
		actor = load(path).instantiate()
	else:
		var template := options.get("enemy_scene") as PackedScene if team == 1 else null
		if template != null:
			actor = template.instantiate()
		else:
			actor = BRIGAND.instantiate() if team == 1 else UNIT.instantiate()
			actor.unit_name = "袭击者" if team == 1 else "伤员"
			actor.lv = 4
			actor.max_hp = 18 if team == 1 else 15
			actor.def_h = 3
		actor.unit_name = options.get("name", actor.unit_name)
		actor.lv = options.get("lv", actor.lv)
		actor.max_hp = options.get("hp", actor.max_hp)
		actor.hp = actor.max_hp
		actor.str = options.get("str", actor.str)
		actor.def_h = options.get("def", actor.def_h)
		for stat in [&"mag", &"skl", &"spd", &"res", &"luk", &"con"]:
			if options.has(stat):
				actor.set(stat, options[stat])
		if team == 1:
			if options.get("boss", false):
				actor.class_data = load("res://data/class_data/story_boss_%d.tres" % level.chapter)
				actor.class_data.class_card = level.story.portrait(actor.unit_name)
			var item: String = options.get("weapon", "iron_axe")
			if item == "iron_bow":
				_set_sprites(actor, "Nomad_map_sprite", "Ranger_M")
			elif item == "iron_lance":
				_set_sprites(actor, "Mercenary_map_sprite", "Soldier_M")
			elif options.get("monster", false):
				_set_sprites(actor, "story_beast", "StoryBeast")
				actor.class_data = load("res://data/class_data/story_beast.tres")
			if template == null or options.has("weapon") or options.has("items"):
				_set_inventory(actor, options.get("items", [item]))
	actor.name = id.capitalize().replace(" ", "")
	actor.unit_id = StringName(id)
	actor.cell = cell
	actor.position = Vector2(cell) * Global.TILE_SIZE
	actor.team = team
	actor.is_boss = options.get("boss", actor.is_boss)
	actor.move = options.get("move", actor.move)
	actor.ai_mode = options.get("ai_mode", actor.ai_mode)
	actor.ai_alert_range = options.get("ai_alert_range", actor.ai_alert_range)
	if id == "reyn" and level.chapter == 2:
		actor.set_meta("no_combat", true)
	if options.get("wounded", false):
		actor.hp = maxi(1, actor.max_hp / 2)
	level.units_node.add_child(actor)
	return actor

static func _set_sprites(actor: Unit, map_name: String, battle_name: String) -> void:
	var map_path := "res://data/map_sprite_frames/%s.tres" % map_name
	if ResourceLoader.exists(map_path):
		actor.get_node("MapSprite2D").sprite_frames = load(map_path)
	var battle_path := "res://data/battle_animation_tres/%s_frames.tres" % battle_name
	if ResourceLoader.exists(battle_path):
		actor.battle_frames = load(battle_path)

static func _set_inventory(actor: Unit, ids: Array) -> void:
	for item in actor.inventory.duplicate():
		actor.remove_item(item)
	for id in ids:
		var path := "res://data/items/fe8/%s.tres" % id
		var template := load(path) as Item
		if template == null or not actor.add_item(template.duplicate() as Item):
			continue
		var weapon := template as Weapon
		if weapon != null:
			var type := weapon.weapon_type
			var rank := maxi(Weapon.WeaponRank.E, weapon.required_rank)
			actor.set(RANK_FIELDS[type], maxi(actor.get_weapon_rank(type), rank))
			actor.weapon_xp[type] = maxi(actor.get_weapon_xp(type), Weapon.WEXP_THRESHOLDS[rank])
