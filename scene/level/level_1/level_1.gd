extends Level

const DIALOGUE := preload("res://scripts/chapter_dialogue.gd")
const LAYOUTS := preload("res://scene/level/chapter_layouts.gd")
const ROSTER := preload("res://scene/level/chapter_roster.gd")
const RULES := preload("res://scene/level/chapter_rules.gd")
const MAP_EVENT_SCRIPT := preload("res://scripts/map_event.gd")
const HERO_CREST_TRES := preload("res://data/items/fe8/hero_crest.tres")
const CONVOY_IDS := ["convoy_a", "convoy_b", "convoy_c"]
var chapter := 1
var story := DIALOGUE.new(1)
@onready var enemy_node: Node2D = $Units/Enemy

func get_tile_objects() -> Dictionary:
	return {
		Vector2i(5, 7): {
			"shop_type": ShopPanel.ShopType.ARMORY,
			"stock": ["iron_sword", "iron_lance", "iron_axe", "iron_bow", "javelin", "hand_axe", "vulnerary", "chest_key"],
		},
		Vector2i(13, 9): {"enemy_target": true},
		Vector2i(12, 17): {"hp": 20, "defense": 4, "replacement": "fe8_mountainous_14_29_0"},
		Vector2i(14, 17): {"reward": preload("res://data/items/fe8/steel_sword.tres")},
		Vector2i(14, 19): {"reward": preload("res://data/items/fe8/vulnerary.tres")},
	}

func get_village_reward(cell: Vector2i) -> Item:
	if cell == Vector2i(13, 9):
		return preload("res://data/items/fe8/chest_key.tres")
	return super.get_village_reward(cell)

##==================== 单位摆放 ====================

func _setup_units() -> void:
	ROSTER.build(self, LAYOUTS.get_layout(chapter, SaveManager.is_hard_difficulty()))


func _setup_map_events() -> void:
	var events: Array[MapEvent] = []
	for turn in [2, 3]:
		var event := MAP_EVENT_SCRIPT.new()
		event.trigger_turn = turn
		events.append(event)
	battle_manager.set_map_events(events, _run_turn_event)


func _run_turn_event(event: MapEvent) -> void:
	var turn := event.trigger_turn
	for entry in LAYOUTS.get_layout(chapter, SaveManager.is_hard_difficulty()):
		if entry.size() < 5 or int(entry[4].get("wave", 0)) != turn:
			continue
		var actor := ROSTER.find_unit_node(units_node, entry)
		if actor == null or actor.visible:
			continue
		if not Pathfinder.can_stop_at(actor, actor.cell, battle_manager.units):
			continue
		actor.show()
		battle_manager.add_unit(actor)
		battle_manager.cutscene_focus = actor
		await get_tree().create_timer(0.18).timeout
	battle_manager.cutscene_focus = null


func _on_level_ready() -> void:
	battle_manager.chapter_rules = RULES.new(self, 1)

func _prepare_chapter_start() -> void:
	var reyn: Unit = $Units/Reyn
	reyn.hp = maxi(1, reyn.max_hp / 2)
	reyn.update_hp_bar()

func get_talk_dialogue(unit: Unit, target: Unit) -> Dictionary:
	var pair := [unit.unit_id, target.unit_id]
	if (&"te" in pair or &"reyn" in pair) and &"garr" in pair and target.unit_id == &"garr" and target.team == 2:
		var garr_key := "雷恩说得加尔" if &"reyn" in pair else "忒说得加尔"
		var data := story.collect([garr_key])
		if &"reyn" in pair:
			data["unlisted"] = true
		data["recruit"] = true
		data["callback"] = func():
			target.talk = ""
		return data
	if &"te" in pair and target.team == 2:
		var key: String = {&"reyn": "忒说得雷恩", &"vera": "忒说得薇拉"}.get(target.unit_id, "")
		if not key.is_empty():
			var keys := [key]
			var vera: Unit = battle_manager.chapter_rules.unit("vera") if target.unit_id == &"reyn" else null
			var vera_can_join := vera != null and vera.team == 2 and vera.hp > 0 and vera.carried_by == null
			if vera_can_join:
				keys.append("薇拉接手")
			var data := story.collect(keys)
			data["recruit"] = true
			if vera_can_join:
				data["callback"] = func():
					vera.team = 0
					if vera.talk == unit.unit_name:
						vera.talk = ""
			return data
	if &"reyn" in pair and &"vera" in pair and unit.team == 0 and target.team == 0:
		var progress: Dictionary = battle_manager.chapter_rules.progress
		if not progress.get("reyn_vera_talk", false):
			var data := story.collect(["前后接应"])
			data["unlisted"] = true
			data["callback"] = func(): progress["reyn_vera_talk"] = true
			return data
	return {}

func get_opening_dialogue() -> Dictionary:
	return story.collect(["车折在坡底"])

func _start_level_flow() -> void:
	await play_chapter_title()
	if not is_inside_tree() or is_queued_for_deletion():
		return
	var landed := false
	for clip in get_opening_dialogue().clips:
		if clip.bg == null and not landed:
			landed = true
			await _show_descent()
		await play_chapter_dialogue(clip)
	battle_manager.begin_battle()

func _show_descent() -> void:
	var reyn: Unit = $Units/Reyn
	var convoy := get_node_or_null("Units/ConvoyB") as Unit
	battle_manager.state = BattleManager.State.EVENT
	battle_manager.cursor.set_process(false)
	if convoy != null:
		battle_manager.cutscene_focus = convoy
		await get_tree().create_timer(0.28).timeout
	battle_manager.cutscene_focus = reyn
	var position_on_road := reyn.global_position
	reyn.global_position -= Vector2(0, 36)
	var tween := create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.tween_property(reyn, "global_position", position_on_road, 0.32)
	await tween.finished
	await battle_manager.combat.play_map_text(reyn, "腿伤", Color("#ffd28b"))
	battle_manager.cutscene_focus = null

func get_ending_dialogue() -> Dictionary:
	var keys := []
	var progress: Dictionary = battle_manager.chapter_rules.progress
	if not progress.get("joined_reyn", false):
		keys.append("车队出谷/雷恩尚未说得")
	if not progress.get("joined_vera", false):
		keys.append("车队出谷/薇拉尚未说得")
	keys.append("车队出谷/共同对白")
	if progress.get("joined_garr", false):
		keys.append("车队出谷/加尔随队")
	keys.append("车队出谷/车队完好" if progress.get("convoy_intact", false) else "车队出谷/车队受损")
	return story.collect(keys)

func _are_all_convoys_intact() -> bool:
	if battle_manager.chapter_rules == null:
		return false
	for id in CONVOY_IDS:
		var wagon: Unit = battle_manager.chapter_rules.unit(id)
		if wagon == null or wagon.hp <= 0:
			return false
	return true

func _prepare_chapter_clear() -> void:
	var progress: Dictionary = battle_manager.chapter_rules.progress
	if not progress.has("convoy_intact"):
		progress["convoy_intact"] = _are_all_convoys_intact()
	var reyn: Unit = null
	for id in ["reyn", "vera"]:
		var actor := units_node.get_node_or_null(id.capitalize()) as Unit
		if actor == null:
			# 旧版本章中存档可能已经移除了退场友军。
			actor = load("res://scene/character/units/player_team/%s/%s.tscn" % [id, id]).instantiate()
			actor.name = id.capitalize()
			units_node.add_child(actor)
			SaveManager.fallen_units.erase(id)
		progress["joined_" + str(actor.unit_id)] = actor.team == 0
		actor.team = 0
		actor.hp = maxi(actor.hp, 1)
		actor.show()
		if not actor in battle_manager.units:
			battle_manager.add_unit(actor)
		if id == "reyn":
			reyn = actor
	var garr: Unit = battle_manager.chapter_rules.unit("garr")
	progress["joined_garr"] = garr != null and garr.team == 0 and garr.hp > 0
	if progress.get("convoy_intact", false) and not progress.get("hero_crest_rewarded", false) and reyn != null:
		progress["hero_crest_rewarded"] = true
		var crest := HERO_CREST_TRES.duplicate(true) as Item
		var to_convoy := not reyn.add_item(crest)
		progress["hero_crest_to_convoy"] = to_convoy
		if to_convoy:
			ConvoyStore.add(crest)

func _after_ending_dialogue() -> void:
	var progress: Dictionary = battle_manager.chapter_rules.progress
	if progress.get("hero_crest_rewarded", false):
		var suffix := "（已送入运输队）" if progress.get("hero_crest_to_convoy", false) else ""
		await battle_manager.open_dialogue("", ["雷恩获得了%s！%s" % [HERO_CREST_TRES.display_name, suffix]])
	await play_chapter_dialogue(story.collect(["车队出谷/车队离去"]))

func get_boss_battle_dialogue(attacker: Unit, defender: Unit) -> Dictionary:
	var boss := attacker if attacker.unit_name == "布雷特" else defender
	if boss.unit_name != "布雷特":
		return {}
	var other := defender if boss == attacker else attacker
	var branch: String = {"雷恩": "对雷恩", "忒": "对忒", "伊萨尔": "对伊萨尔", "加尔": "对加尔"}.get(other.unit_name, "通用")
	return story.collect(["与布雷特首次交战/" + branch])

func get_boss_defeat_dialogue(boss: Unit, _killer: Unit) -> Dictionary:
	return story.collect(["布雷特击破"]) if boss.unit_name == "布雷特" else {}

func get_next_chapter_path() -> String:
	return "res://scene/level/level_2/level_2.tscn"

func get_next_chapter_title() -> String:
	return "第二章 风缘花亭"
