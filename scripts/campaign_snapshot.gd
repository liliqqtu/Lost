extends RefCounted

const CODEC = preload("res://scripts/save_codec.gd")

const CHAPTERS = {
	"level_0": {"scene": "res://scene/level/level_0/level_0.tscn", "title": "序章 一寸之遥的呼吸"},
	"level_1": {"scene": "res://scene/level/level_1/level_1.tscn", "title": "第一章 向崖底纵越之人"},
	"level_2": {"scene": "res://scene/level/level_2/level_2.tscn", "title": "第二章 风缘花亭"},
	"level_3": {"scene": "res://scene/level/level_3/level_3.tscn", "title": "第三章 守门的勇者"},
	"level_4": {"scene": "res://scene/level/level_4/level_4.tscn", "title": "第四章 白石关开市"},
	"level_5": {"scene": "res://scene/level/level_5/level_5.tscn", "title": "第五章 灰苇渡"},
	"level_6": {"scene": "res://scene/level/level_6/level_6.tscn", "title": "第六章 换防之前"},
	"level_7": {"scene": "res://scene/level/level_7/level_7.tscn", "title": "第七章 水册上的名字"},
	"level_8": {"scene": "res://scene/level/level_8/level_8.tscn", "title": "第八章 长堤回声"},
	"level_9": {"scene": "res://scene/level/level_9/level_9.tscn", "title": "第九章 无人应铃"},
	"level_10": {"scene": "res://scene/level/level_10/level_10.tscn", "title": "第十章 退回来的信"},
	"level_11": {"scene": "res://scene/level/level_11/level_11.tscn", "title": "第十一章 谁签的字"},
	"level_12": {"scene": "res://scene/level/level_12/level_12.tscn", "title": "第十二章 白桥两端"},
	"level_13": {"scene": "res://scene/level/level_13/level_13.tscn", "title": "第十三章 迟到的军号"},
	"level_14": {"scene": "res://scene/level/level_14/level_14.tscn", "title": "第十四章 交铃之日"},
	"level_15": {"scene": "res://scene/level/level_15/level_15.tscn", "title": "第十五章 弓架下的印"},
	"level_16": {"scene": "res://scene/level/level_16/level_16.tscn", "title": "第十六章 霜门初响"},
	"level_17": {"scene": "res://scene/level/level_17/level_17.tscn", "title": "第十七章 再过长堤"},
	"level_18": {"scene": "res://scene/level/level_18/level_18.tscn", "title": "第十八章 渡口不认印"},
	"level_19": {"scene": "res://scene/level/level_19/level_19.tscn", "title": "第十九章 守枪人的席位"},
	"level_20": {"scene": "res://scene/level/level_20/level_20.tscn", "title": "第二十章 雪线上的车辙"},
	"level_21": {"scene": "res://scene/level/level_21/level_21.tscn", "title": "第二十一章 出城的人"},
	"level_22": {"scene": "res://scene/level/level_22/level_22.tscn", "title": "第二十二章 内门失守"},
	"level_23": {"scene": "res://scene/level/level_23/level_23.tscn", "title": "第二十三章 王的证人"},
	"level_24": {"scene": "res://scene/level/level_24/level_24.tscn", "title": "终章 换夜的人来了"},
}
const BATTLE_REVISIONS := {"level_8": 2, "level_9": 2}

static func resume_legacy_campaign(data: Dictionary) -> void:
	var flags: Dictionary = data.get("story_flags", {}) if data.get("story_flags") is Dictionary else {}
	var id: String = data.get("chapter_id", "")
	var kind: String = data.get("save_kind", "")
	if kind == "cleared" and flags.get("demon_king_resealed", false):
		return
	var old_chapter: bool = int(data.get("chapter_revision", 1)) < int(BATTLE_REVISIONS.get(id, 1))
	var old_finale: bool = kind == "cleared" and flags.get("first_bell_recovered", false) \
		and flags.get("bells_separated", false) and not flags.get("third_bell_returned", false)
	if kind == "cleared" and flags.get("ferry_ledger_handed", false) \
			and not flags.get("first_bell_handed_over", false) and not flags.get("bells_separated", false):
		_set_chapter_start(data, "level_19")
	elif old_chapter or old_finale:
		if kind == "battle":
			data["party"] = data.get("units", []).filter(func(record): return int(record.fields.get("team", -1)) == 0)
		flags.erase("first_bell_recovered")
		flags.erase("bells_separated")
		data["story_flags"] = flags
		_set_chapter_start(data, "level_8")
	elif kind == "cleared" and flags.get("second_bell_secured", false) and not flags.get("bells_separated", false):
		_set_chapter_start(data, "level_7")
	else:
		return

static func _set_chapter_start(data: Dictionary, id: String) -> void:
	data["save_kind"] = "chapter_start"
	data["chapter_id"] = id
	data["chapter_scene"] = CHAPTERS[id].scene
	data["chapter_name"] = CHAPTERS[id].title
	data["chapter_revision"] = BATTLE_REVISIONS.get(id, 1)
	data["turn_count"] = 1

static func chapter_id(scene: String) -> String:
	return scene.get_file().get_basename()

static func all_units(level: Node) -> Array[Unit]:
	var result: Array[Unit] = []
	for node in level.units_node.find_children("*", "", true, false):
		if node is Unit and not node.is_queued_for_deletion():
			result.append(node)
	return result

static func unit_key(level: Node, unit: Unit) -> String:
	return str(unit.unit_id) if unit.unit_id != &"" else str(level.units_node.get_path_to(unit))

static func capture(level: Node) -> Dictionary:
	var bm = level.battle_manager
	var records: Array = []
	var units := all_units(level)
	for unit in units:
		var record = CODEC.unit_state(unit)
		record.merge({"id": unit_key(level, unit), "cell": CODEC.encode(unit.cell),
			"visible": unit.visible, "registered": bm.units.has(unit),
			"casual_withdrawn": unit.get_meta("casual_withdrawn", false),
			"clear_insight_halved": bool(unit.get_meta("clear_insight_halved", false)),
			"hold_string_ready": bool(unit.get_meta("hold_string_ready", false)),
			"hold_string_cell": CODEC.encode(unit.get_meta("hold_string_cell", Unit.OFF_MAP_CELL)),
			"hold_pass_cell": CODEC.encode(unit.get_meta("hold_pass_cell", Unit.OFF_MAP_CELL)),
			"carried": unit_key(level, unit.carried_unit) if is_instance_valid(unit.carried_unit) else ""})
		records.append(record)
	var events: Array = []
	for event in bm.phases.map_events:
		events.append(event.done)
	var interactables = {}
	var wall_health := {}
	for node in level.get_tree().get_nodes_in_group("interactables"):
		if level.is_ancestor_of(node):
			var path := str(level.get_path_to(node))
			interactables[path] = node.used
			if node.kind == Interactable.Kind.WALL:
				wall_health[path] = node.wall_hp
	var id = chapter_id(level.scene_file_path)
	var data = {"version": 2, "save_kind": "battle", "chapter_id": id,
		"chapter_scene": level.scene_file_path, "chapter_name": CHAPTERS.get(id, {}).get("title", id),
		"turn_count": bm.turn, "units": records, "events": events, "interactables": interactables,
		"wall_health": wall_health,
		"boss_quotes": bm._boss_quotes_played.duplicate(), "cursor": CODEC.encode(bm.cursor.cell),
		"selection": bm.save_selection_context(unit_key(level, bm.selected_unit) if is_instance_valid(bm.selected_unit) else ""), "convoy": CODEC.encode(ConvoyStore.items),
		"support": SupportStore.export_state(), "fallen": SaveManager.fallen_units.duplicate(),
		"play_time_seconds": SaveManager.play_time_seconds(), "difficulty": SaveManager.difficulty}
	data["gold"] = maxi(0, int(SaveManager.party_funds.get("gold", 0)))
	data["chapter_revision"] = BATTLE_REVISIONS.get(id, 1)
	data["story_flags"] = level.story_flags.duplicate(true)
	if bm.fog != null and bm.fog.enabled:
		data["fog"] = bm.fog.export_state()
	if bm.chapter_rules != null:
		data["chapter_progress"] = bm.chapter_rules.progress.duplicate(true)
	for unit in units:
		if unit.unit_id == &"te":
			data.merge({"protagonist_name": unit.unit_name, "protagonist_level": unit.lv,
				"protagonist_class": unit.class_data.job_name if unit.class_data else ""})
	return data

static func next_chapter(level: Node) -> Dictionary:
	var data = capture(level)
	data.save_kind = "chapter_start" if level.get_next_chapter_path() != "" else "cleared"
	data.chapter_scene = level.get_next_chapter_path()
	data.chapter_id = chapter_id(data.chapter_scene) if data.chapter_scene != "" else "cleared"
	data.chapter_revision = BATTLE_REVISIONS.get(data.chapter_id, 1)
	data.chapter_name = level.get_next_chapter_title() if data.chapter_scene != "" else "已通关"
	data.turn_count = 1
	data["party"] = []
	for record in data.units:
		if int(record.fields.team) == 0:
			data.party.append(record)
	for field in ["units", "events", "interactables", "wall_health", "boss_quotes", "selection", "chapter_progress", "fog"]:
		data.erase(field)
	return data

static func restore(level: Node, data: Dictionary) -> bool:
	level.story_flags = data.get("story_flags", {}).duplicate(true)
	if data.get("save_kind") != "battle":
		_apply_party(level, data)
		return false
	var bm = level.battle_manager
	var existing = {}
	for unit in all_units(level):
		existing[unit_key(level, unit)] = unit
	bm.units.clear()
	var restored = {}
	for record in data.units:
		var unit: Unit = existing.get(record.id)
		if unit == null:
			var path: String = record.get("scene", "")
			if path == "res://scene/character/units/level_0/brigand.tscn":
				path = "res://scene/character/units/enemy/brigand.tscn"
			var packed = load(path) if path != "" and ResourceLoader.exists(path) else load("res://scene/character/unit.tscn")
			unit = packed.instantiate()
			level.units_node.add_child(unit)
		existing.erase(record.id)
		CODEC.apply_unit(unit, record)
		unit.cell = CODEC.decode(record.cell)
		unit.global_position = Vector2(unit.cell) * Global.TILE_SIZE
		unit.visible = record.visible
		if record.get("casual_withdrawn", false):
			unit.set_meta("casual_withdrawn", true)
		else:
			unit.remove_meta("casual_withdrawn")
		if record.get("clear_insight_halved", false):
			unit.set_meta("clear_insight_halved", true)
			if bm.tactical_skills != null and not bm.tactical_skills._clear_insight_targets.has(unit):
				bm.tactical_skills._clear_insight_targets.append(unit)
		else:
			unit.remove_meta("clear_insight_halved")
		if record.get("hold_string_ready", false):
			unit.set_meta("hold_string_ready", true)
			unit.set_meta("hold_string_cell", CODEC.decode(record.get("hold_string_cell", CODEC.encode(unit.cell))))
		else:
			unit.remove_meta("hold_string_ready")
			unit.remove_meta("hold_string_cell")
		var hold_pass_cell: Vector2i = CODEC.decode(record.get("hold_pass_cell", CODEC.encode(Unit.OFF_MAP_CELL)))
		if hold_pass_cell != Unit.OFF_MAP_CELL:
			unit.set_meta("hold_pass_cell", hold_pass_cell)
		else:
			unit.remove_meta("hold_pass_cell")
		unit.carried_by = null
		unit.carried_unit = null
		unit.rescue = false
		restored[record.id] = unit
		if record.registered:
			bm.units.append(unit)
	for unit in existing.values():
		unit.get_parent().remove_child(unit)
		unit.queue_free()
	for record in data.units:
		var unit: Unit = restored[record.id]
		var carried: Unit = restored.get(record.get("carried", ""))
		if carried != null:
			unit.carried_unit = carried
			carried.carried_by = unit
			carried.rescue = true
	for i in mini(bm.phases.map_events.size(), data.get("events", []).size()):
		bm.phases.map_events[i].done = data.events[i]
	for path in data.get("interactables", {}):
		var node = level.get_node_or_null(NodePath(path))
		if node is Interactable:
			node.used = data.interactables[path]
			if node.kind == Interactable.Kind.WALL:
				var health: Dictionary = data.get("wall_health", {})
				node.wall_hp = clampi(int(health.get(path, node.wall_hp)), 0, node.wall_hp)
	bm._boss_quotes_played = data.get("boss_quotes", {}).duplicate()
	bm.turn = int(data.turn_count)
	bm.cursor.set_cell(CODEC.decode(data.cursor))
	if bm.chapter_rules != null:
		bm.chapter_rules.restore_progress(data.get("chapter_progress", {}))
	if bm.fog != null and data.has("fog"):
		bm.fog.import_state(data.get("fog", {}))
	bm.restore_selection_context(data.get("selection", {}), restored)
	return true

static func _apply_party(level: Node, data: Dictionary) -> void:
	var party = {}
	for record in data.get("party", []):
		party[record.id] = record
	for unit in all_units(level):
		if unit.unit_id == &"":
			continue
		if SaveManager.fallen_units.has(str(unit.unit_id)):
			level.battle_manager.units.erase(unit)
			unit.get_parent().remove_child(unit)
			unit.queue_free()
		elif party.has(str(unit.unit_id)):
			CODEC.apply_unit(unit, party[str(unit.unit_id)])
			unit.remove_meta("casual_withdrawn")
			unit.visible = true
			unit.hp = unit.max_hp
			unit.reset_turn_state()
			unit.update_hp_bar()
			SupportStore.mark_deployed(unit.unit_name)
