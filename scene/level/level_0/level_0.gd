extends Level

const DIALOGUE := preload("res://scripts/chapter_dialogue.gd")
const LAYOUTS := preload("res://scene/level/chapter_layouts.gd")
const ROSTER := preload("res://scene/level/chapter_roster.gd")
const RULES := preload("res://scene/level/chapter_rules.gd")
const MAP_EVENT_SCRIPT := preload("res://scripts/map_event.gd")
const ACTION_REINFORCE_SCRIPT := preload("res://scripts/action_reinforce.gd")
const PROLOGUE_OPENING := preload("res://scene/level/level_0/prologue_opening.gd")
const SECRET_BOOK_TRES := preload("res://data/items/fe8/secret_book.tres")
var chapter := 0
var story := DIALOGUE.new(0)
@onready var enemy_node: Node2D = $Units/Enemy

func _setup_units() -> void:
	ROSTER.build(self, LAYOUTS.get_layout(chapter, SaveManager.is_hard_difficulty()))
	##支援系统测试（5G）：预置 1 点支援值——忒与伊萨尔相邻即可触发"支援"升 C（对话内容 "1"）
	##正式门槛按支援对在 data/support/te_isar.tres 里配置（共同出战一章 +1 点）
	SupportStore.add_points("忒", "伊萨尔", 1)


func get_talk_dialogue(unit: Unit, target: Unit) -> Dictionary:
	var pair := [unit.unit_id, target.unit_id]
	if &"te" in pair and &"isar" in pair:
		return story.collect(["师徒照面"])
	return {}

func get_opening_dialogue() -> Dictionary:
	return story.collect(["驿站没点灯/进门", "驿站没点灯/围堵", "驿站没点灯/饮药", "驿站没点灯/北林"])


func _start_level_flow() -> void:
	await play_chapter_title()
	if not is_inside_tree() or is_queued_for_deletion():
		return
	await PROLOGUE_OPENING.play(self, story)


func get_village_reward(cell: Vector2i) -> Item:
	if cell == Vector2i(-2, -2):
		return SECRET_BOOK_TRES
	return super.get_village_reward(cell)


func get_village_dialogue(cell: Vector2i, unit: Unit) -> Dictionary:
	if cell == Vector2i(-2, -2):
		var branch := "荒沙驿站民居/伊萨尔访问" if unit != null and unit.unit_id == &"isar" else "荒沙驿站民居/忒访问"
		return story.collect([branch])
	return {}

func get_ending_dialogue() -> Dictionary:
	return story.collect(["两壶水"])

func get_boss_battle_dialogue(attacker: Unit, defender: Unit) -> Dictionary:
	var boss := attacker if attacker.unit_name == "扎卡" else defender
	if boss.unit_name != "扎卡":
		return {}
	var other := defender if boss == attacker else attacker
	var branch: String = {"忒": "对忒", "伊萨尔": "对伊萨尔"}.get(other.unit_name, "通用")
	return story.collect(["与扎卡首次交战/" + branch])

func get_boss_defeat_dialogue(boss: Unit, _killer: Unit) -> Dictionary:
	return story.collect(["扎卡退场"]) if boss.unit_name == "扎卡" else {}

func get_next_chapter_path() -> String:
	return "res://scene/level/level_1/level_1.tscn"

func get_next_chapter_title() -> String:
	return "第一章 向崖底纵越之人"

func run_map_event(event: MapEvent) -> void:
	await super.run_map_event(event)
	battle_manager.cutscene_focus = $Units/Isar
	await play_chapter_dialogue(story.collect(["山脊来客"]))
	battle_manager.cutscene_focus = null

func _prepare_chapter_clear() -> void:
	var isar := get_node_or_null("Units/Isar")
	if isar != null and not isar in battle_manager.units and not battle_manager.phases.map_events[0].done:
		var event := battle_manager.phases.map_events[0]
		event.done = true
		await run_map_event(event)

func _setup_map_events() -> void:
	var reinforce: ActionReinforce = ACTION_REINFORCE_SCRIPT.new()
	reinforce.placed_node_name = "Isar"
	reinforce.walk_to = Vector2i(-1, 0)
	var event: MapEvent = MAP_EVENT_SCRIPT.new()
	event.trigger_turn = 2
	event.actions.append(reinforce)
	battle_manager.set_map_events([event], run_map_event)


func _on_level_ready() -> void:
	battle_manager.chapter_rules = RULES.new(self, 0)
	##预摆的 Isar 先隐藏：等第 2 回合地图事件登场（淡入 + 走位演出）
	if has_node("Units/Isar"):
		$Units/Isar.visible = false


##==================== 运输队种子（override 基类虚钩子） ====================

##测试数据：运输队初始有铁剑、铁斧、伤药*2（都是独立实例）
func _seed_convoy() -> void:
	if not ConvoyStore.items.is_empty():
		return
	var sword := _create_iron_sword()
	sword.durability = 40
	ConvoyStore.add(sword)
	var axe := _create_iron_axe()
	axe.durability = 38
	ConvoyStore.add(axe)
	var potion1: Consumable = POTION_TRES.duplicate()
	ConvoyStore.add(potion1)
	var potion2: Consumable = POTION_TRES.duplicate()
	ConvoyStore.add(potion2)
