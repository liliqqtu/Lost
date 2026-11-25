extends Level

const DIALOGUE := preload("res://scripts/chapter_dialogue.gd")
const RULES := preload("res://scene/level/chapter_rules.gd")
var story := DIALOGUE.new(1)
@onready var enemy_node: Node2D = $Units/Enemy

func get_tile_objects() -> Dictionary:
	return {
		Vector2i(5, 7): {
			"shop_type": ShopPanel.ShopType.ARMORY,
			"stock": ["iron_sword", "iron_lance", "iron_axe", "iron_bow", "javelin", "hand_axe", "vulnerary", "chest_key"],
		},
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
	_setup_player_units()
	_setup_allied_units()
	_setup_enemies()


func _setup_player_units() -> void:
	var te: Unit = $Units/Te
	te.cell = Vector2i(te.position) / Global.TILE_SIZE
	te.global_position = Vector2(te.cell) * Global.TILE_SIZE
	battle_manager.add_unit(te)

	var isar: Unit = $Units/Isar
	isar.cell = Vector2i(isar.position) / Global.TILE_SIZE
	isar.global_position = Vector2(isar.cell) * Global.TILE_SIZE
	battle_manager.add_unit(isar)


func _setup_allied_units() -> void:
	var reyn: Unit = $Units/Reyn
	reyn.cell = Vector2i(reyn.position) / Global.TILE_SIZE
	reyn.global_position = Vector2(reyn.cell) * Global.TILE_SIZE
	battle_manager.add_unit(reyn)

	var vera: Unit = $Units/Vera
	vera.cell = Vector2i(vera.position) / Global.TILE_SIZE
	vera.global_position = Vector2(vera.cell) * Global.TILE_SIZE
	battle_manager.add_unit(vera)


func _setup_enemies() -> void:
	for enemy in enemy_node.get_children():
		enemy.cell = Vector2i(enemy.global_position) / Global.TILE_SIZE
		if enemy.inventory.is_empty() and enemy.can_use_weapon(Weapon.WeaponType.AXE):
			var axe := _create_iron_axe()
			enemy.add_item(axe)
			enemy.equip_item(axe)
		battle_manager.add_unit(enemy)


func _on_level_ready() -> void:
	battle_manager.chapter_rules = RULES.new(self, 1)

func _prepare_chapter_start() -> void:
	var reyn: Unit = $Units/Reyn
	reyn.hp = reyn.max_hp - reyn.max_hp / 2
	reyn.update_hp_bar()

func get_talk_dialogue(unit: Unit, target: Unit) -> Dictionary:
	var pair := [unit.unit_id, target.unit_id]
	if &"te" in pair and target.team == 2:
		var key: String = {&"reyn": "忒说得雷恩", &"vera": "忒说得薇拉"}.get(target.unit_id, "")
		if not key.is_empty():
			var data := story.collect([key])
			data["recruit"] = true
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
	var landed := false
	for clip in get_opening_dialogue().clips:
		if clip.bg == null and not landed:
			landed = true
			await _show_descent()
		await play_chapter_dialogue(clip)
	battle_manager.begin_battle()

func _show_descent() -> void:
	var reyn: Unit = $Units/Reyn
	battle_manager.state = BattleManager.State.EVENT
	battle_manager.cursor.set_process(false)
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
	return story.collect(keys)

func _prepare_chapter_clear() -> void:
	for id in ["reyn", "vera"]:
		var actor := units_node.get_node_or_null(id.capitalize()) as Unit
		if actor == null:
			# 旧版本章中存档可能已经移除了退场友军。
			actor = load("res://scene/character/units/player_team/%s/%s.tscn" % [id, id]).instantiate()
			actor.name = id.capitalize()
			units_node.add_child(actor)
			SaveManager.fallen_units.erase(id)
		battle_manager.chapter_rules.progress["joined_" + str(actor.unit_id)] = actor.team == 0
		actor.team = 0
		actor.hp = maxi(actor.hp, 1)
		if not actor in battle_manager.units:
			battle_manager.add_unit(actor)

func get_boss_battle_dialogue(attacker: Unit, defender: Unit) -> Dictionary:
	var boss := attacker if attacker.unit_name == "布雷特" else defender
	if boss.unit_name != "布雷特":
		return {}
	var other := defender if boss == attacker else attacker
	var branch: String = {"雷恩": "对雷恩", "忒": "对忒", "伊萨尔": "对伊萨尔"}.get(other.unit_name, "通用")
	return story.collect(["与布雷特首次交战/" + branch])

func get_boss_defeat_dialogue(boss: Unit, _killer: Unit) -> Dictionary:
	return story.collect(["布雷特击破"]) if boss.unit_name == "布雷特" else {}

func get_next_chapter_path() -> String:
	return "res://scene/level/level_2/level_2.tscn"

func get_next_chapter_title() -> String:
	return "第二章 风缘花亭"
