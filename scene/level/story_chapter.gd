extends Level

## 把通用 Level 接到各章的阵容、回合事件、地图交互和剧情段落。具体规则由分章模块执行。

const DIALOGUE := preload("res://scripts/chapter_dialogue.gd")
const LAYOUTS := preload("res://scene/level/chapter_layouts.gd")
const ROSTER := preload("res://scene/level/chapter_roster.gd")
const RULES := preload("res://scene/level/chapter_rules.gd")
const CATALOG := preload("res://scene/level/story_chapter_catalog.gd")
const SNAPSHOT := preload("res://scripts/campaign_snapshot.gd")

@export_range(2, 24, 1) var chapter := 2
@onready var story := DIALOGUE.new(chapter)
var rules: RefCounted


func _on_level_ready() -> void:
	if chapter in [10, 12]:
		var box := get_node_or_null("Interactables")
		if box != null:
			for child in box.get_children():
				var it := child as Interactable
				if it != null and it.kind == Interactable.Kind.VILLAGE and it.reward == null:
					it.queue_free()
	CATALOG.attach_markers(self, rules, chapter, tile_map)
	if chapter in [3, 13]:
		battle_manager.fog.configure(true, 4 if SaveManager.is_hard_difficulty() else 5, 4)


## 从当前章节和难度取出阵容，交给 ChapterRoster 读取预摆格并生成单位。
func _setup_units() -> void:
	rules = RULES.new(self, chapter)
	battle_manager.chapter_rules = rules
	ROSTER.build(self, LAYOUTS.get_layout(chapter, SaveManager.is_hard_difficulty()))
	var te: Unit = rules.unit("te")
	if te != null:
		cursor_node.set_cell(te.cell)


func get_tile_objects() -> Dictionary:
	match chapter:
		4:
			return {
				Vector2i(4, 10): {"replacement": "fe8_village_04_30", "enemy_target": true},
				Vector2i(22, 10): {"replacement": "fe8_village_04_30", "enemy_target": true},
				Vector2i(4, 16): {"replacement": "fe8_village_04_30", "enemy_target": true},
				Vector2i(21, 16): {"replacement": "fe8_village_04_30", "enemy_target": true},
				Vector2i(6, 13): {"replacement": "fe8_village_04_30"},
				Vector2i(12, 13): {"replacement": "fe8_village_04_30"},
				Vector2i(20, 13): {
					"shop_type": ShopPanel.ShopType.ARMORY,
					"stock": ["iron_sword", "iron_lance", "iron_axe", "iron_bow", "steel_sword", "steel_lance", "steel_axe", "javelin", "hand_axe"],
				},
				Vector2i(10, 17): {
					"shop_type": ShopPanel.ShopType.VENDOR,
					"stock": ["vulnerary", "antitoxin", "pure_water", "torch_item", "fire", "lightning", "flux", "heal", "mend", "chest_key", "door_key"],
				},
			}
		10:
			return {
				Vector2i(8, 11): {
					"shop_type": ShopPanel.ShopType.VENDOR,
					"stock": ["vulnerary", "antitoxin", "pure_water", "torch_item", "fire", "lightning", "flux", "heal", "mend", "chest_key", "door_key"],
				},
				Vector2i(12, 11): {
					"shop_type": ShopPanel.ShopType.ARMORY,
					"stock": ["iron_sword", "iron_lance", "iron_axe", "iron_bow", "steel_sword", "steel_lance", "steel_axe", "steel_bow", "javelin", "hand_axe", "short_spear"],
				},
			}
		11:
			return {
				Vector2i(5, 5): {"hp": 35, "defense": 6, "replacement": "fe8_castle_17_22"},
				Vector2i(2, 8): {"reward": load("res://data/items/fe8/master_seal.tres")},
			}
		15:
			return {
				Vector2i(6, 4): {"reward": load("res://data/items/fe8/silver_bow.tres")},
			}
	return {}


func get_village_reward(cell: Vector2i) -> Item:
	if chapter == 4:
		var rewards := {
			Vector2i(4, 10): "res://data/items/fe8/steel_sword.tres",
			Vector2i(22, 10): "res://data/items/fe8/red_gem.tres",
			Vector2i(4, 16): "res://data/items/fe8/hand_axe.tres",
			Vector2i(21, 16): "res://data/items/fe8/mend.tres",
			Vector2i(6, 13): "res://data/items/fe8/door_key.tres",
			Vector2i(12, 13): "res://data/items/fe8/pure_water.tres",
		}
		var path: String = rewards.get(cell, "")
		if not path.is_empty() and ResourceLoader.exists(path):
			return load(path) as Item
	return super.get_village_reward(cell)


func chapter_objectives() -> Array[String]:
	if CATALOG.CHAPTER_OBJECTIVES.has(chapter):
		var out: Array[String] = []
		out.assign(CATALOG.CHAPTER_OBJECTIVES[chapter])
		if chapter == 24:
			out.append_array(rules.late.bell_status())
		return out
	return Array(CATALOG.FINALE.OBJECTIVES.get(chapter, []), TYPE_STRING, "", null)


func _prepare_chapter_start() -> void:
	SupportStore.set_story_flags(story_flags)
	for actor in battle_manager.units:
		actor.talk = ""
	if chapter == 2:
		var reyn: Unit = rules.unit("reyn")
		if reyn != null:
			reyn.team = 2
			reyn.hp = maxi(1, reyn.max_hp / 2)
			reyn.update_hp_bar()
	elif chapter == 3:
		var reyn: Unit = rules.unit("reyn")
		if reyn != null:
			reyn.team = 0
	elif chapter == 4:
		story_flags.erase("chloe_following")
	_set_talk("chloe", "艾莲", 2)
	_set_talk("rohan", "忒", 4)
	_set_talk("cade", "忒", 6)
	_set_talk("liting", "忒", 7)
	_set_talk("sergeant", "凯德", 11)
	_set_talk("shuluo", "忒", 18)
	if rules.late != null and rules.late.has_method("prepare_chapter_start"):
		rules.late.prepare_chapter_start()


func _set_talk(id: String, partner: String, target_chapter: int) -> void:
	if chapter != target_chapter:
		return
	var actor: Unit = rules.unit(id)
	if actor != null:
		actor.talk = partner


func _setup_map_events() -> void:
	var events: Array[MapEvent] = []
	for turn in range(1, 7):
		var event := MapEvent.new()
		event.trigger_turn = turn
		events.append(event)
	battle_manager.set_map_events(events, _run_chapter_turn)


## 让当前波次的预摆增援现身并加入战斗，再按章节触发玩家回合事件。
func _run_chapter_turn(event: MapEvent) -> void:
	var turn := event.trigger_turn
	if turn == 1 and chapter == 6:
		battle_manager.cutscene_focus = rules.unit("adaella")
		await play_sections(["侧门回报"])
		battle_manager.cutscene_focus = null
	if chapter == 8:
		await rules.on_player_turn(turn)
	if rules.progress.get("gate", false) and chapter in [3, 4]:
		return
	for entry in LAYOUTS.get_layout(chapter, SaveManager.is_hard_difficulty()):
		if entry.size() < 5 or int(entry[4].get("wave", 0)) != turn:
			continue
		if rules.progress.get(entry[4].get("stop_when", ""), false):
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
	if chapter >= 10:
		await rules.on_player_turn(turn)


## 按段落名收集对白、肖像和背景，再交给关卡的通用对话流程。
func play_sections(keys: Array, omit: Array = [], substitutions: Dictionary = {}, audio: Dictionary = {}) -> void:
	var data := story.collect(keys, omit, substitutions)
	if not audio.is_empty():
		data["audio"] = audio
	await play_chapter_dialogue(data)


func trigger_te_promotion(options: Dictionary = {}) -> Dictionary:
	if story_flags.get("te_ch12_promoted", false):
		return {}
	var te: Unit = rules.unit("te") if rules != null else null
	if te == null or te.carried_by != null or battle_manager.promotion == null:
		return {}
	return await battle_manager.promotion.run_branch_promotion(
		te,
		UnitPromotion.get_te_branches(),
		story_flags,
		options
	)


func get_opening_dialogue() -> Dictionary:
	return CATALOG.opening_dialogue(self, rules, story, chapter)


func _chloe_follows() -> bool:
	return rules.unit("chloe") != null or story_flags.get("chloe_following", false)


func _prepare_chapter_clear() -> void:
	CATALOG.prepare_chapter_clear(self, rules, chapter)
	if rules.late != null and rules.late.has_method("prepare_chapter_clear"):
		rules.late.prepare_chapter_clear()
	SupportStore.set_story_flags(story_flags)


func get_ending_dialogue() -> Dictionary:
	return CATALOG.ending_dialogue(self, rules, story, chapter)


func _absent_party(names: Array) -> Array:
	var present := battle_manager.units.map(func(actor): return actor.unit_name)
	return names.filter(func(speaker): return speaker not in present)


## 组织地图上的剧情交谈和说得选项，返回本次对话需要的段落及回调。
func get_talk_dialogue(actor: Unit, target: Unit) -> Dictionary:
	var pair := [actor.unit_id, target.unit_id]
	if chapter == 2 and &"elaine" in pair:
		if &"chloe" in pair and target.team == 2:
			return _recruit("艾莲说得克洛伊")
		if &"vera" in pair and not rules.progress.get("ward_talk", false):
			var data := story.collect(["病房接应"])
			data["unlisted"] = true
			data["callback"] = func(): rules.progress["ward_talk"] = true
			return data
	if chapter == 4 and &"te" in pair and &"rohan" in pair and target.team == 2:
		return _recruit("忒说得罗安")
	if chapter == 6 and &"te" in pair and &"cade" in pair:
		return story.collect(["换人断后"])
	if chapter == 7 and actor.unit_id == &"te" and target.unit_id == &"liting" and target.team == 2:
		return _recruit("说得莉汀")
	if chapter == 11 and actor.unit_id == &"cade" and target.unit_id == &"sergeant" and target.team == 2 \
			and not rules.progress.get("sergeant_opened", false):
		var data := story.collect(["旧班放行"])
		data["callback"] = func(): rules.on_sergeant_talked()
		return data
	if chapter == 12 and actor.team == 0 and target.unit_id == &"shuoen" and target.team == 2 \
			and rules.progress.get("all_escorts_safe", false):
		var data := story.collect(["走完再回头"], [], {"我方来人": actor.unit_name})
		data["unlisted"] = true
		data["recruit"] = true
		return data
	if chapter == 18 and actor.unit_id == &"te" and target.unit_id == &"shuluo" and target.team == 2:
		return _recruit("忒说得舒洛")
	return {}


func _recruit(key: String) -> Dictionary:
	var data := story.collect([key])
	data["recruit"] = true
	return data


func get_boss_battle_dialogue(attacker: Unit, defender: Unit) -> Dictionary:
	if not attacker.is_boss and not defender.is_boss:
		return {}
	return CATALOG.boss_lines(story, chapter, false)


func get_boss_defeat_dialogue(boss: Unit, _killer: Unit) -> Dictionary:
	return CATALOG.boss_lines(story, chapter, true) if boss.is_boss else {}


func get_next_chapter_path() -> String:
	return SNAPSHOT.CHAPTERS.get("level_%d" % (chapter + 1), {}).get("scene", "")


func get_next_chapter_title() -> String:
	return SNAPSHOT.CHAPTERS.get("level_%d" % (chapter + 1), {}).get("title", "")
