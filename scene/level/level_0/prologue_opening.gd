extends RefCounted

## 序章开场导演：走入驿站 -> 室内对峙 -> 演出战斗（扎卡挥空、忒反击命中）-> 合围现身 -> 扎卡退守要塞饮药 -> 忒退入北林。

const CUTSCENE_BATTLE := preload("res://scripts/action_cutscene_battle.gd")

const TE_ENTER_PATH: Array[Vector2i] = [
	Vector2i(-7, -2), Vector2i(-6, -2), Vector2i(-5, -2),
	Vector2i(-4, -2), Vector2i(-3, -2), Vector2i(-2, -2),
]
const ZAKA_RETREAT_PATH: Array[Vector2i] = [
	Vector2i(-1, -2), Vector2i(0, -2), Vector2i(0, -1), Vector2i(0, 0),
	Vector2i(0, 1), Vector2i(0, 2), Vector2i(0, 3),
]
const TE_FOREST_PATH: Array[Vector2i] = [
	Vector2i(-2, -2), Vector2i(-2, -3), Vector2i(-2, -4), Vector2i(-2, -5),
]
const AMBUSH_SPAWNS := [
	{
		"name": "Bandit3",
		"path": [
			Vector2i(0, 6), Vector2i(0, 5), Vector2i(0, 4),
			Vector2i(0, 3), Vector2i(1, 3),
		],
	},
	{
		"name": "Bandit2",
		"path": [Vector2i(5, -2), Vector2i(4, -2)],
	},
	{
		"name": "BanditC",
		"path": [Vector2i(-5, 3), Vector2i(-4, 3), Vector2i(-3, 3)],
	},
]


static func play(level: Level, story: RefCounted) -> void:
	var bm := level.battle_manager
	var te := level.units_node.get_node_or_null("Te") as Unit
	var zaka := level.units_node.get_node_or_null("Enemy/Zaka") as Unit
	if bm == null or te == null or zaka == null:
		await level.play_chapter_dialogue(level.get_opening_dialogue())
		if bm != null:
			await bm.begin_battle()
		return

	bm.state = BattleManager.State.EVENT
	if bm.cursor != null:
		bm.cursor.set_process(false)

	var te_cell := te.cell
	var zaka_cell := zaka.cell
	_place_unit(te, TE_ENTER_PATH[0])
	_place_unit(zaka, Vector2i(-1, -2))
	zaka.hide()
	bm.cutscene_focus = te
	await level.get_tree().create_timer(0.6).timeout

	await _walk_path(te, TE_ENTER_PATH)
	await level.play_chapter_dialogue(story.collect(["驿站没点灯/进门"]))

	zaka.show()
	await _play_scripted_clash(level, zaka, te)

	bm.cutscene_focus = zaka
	await level.play_chapter_dialogue(story.collect(["驿站没点灯/围堵"]))
	await _reveal_ambushers(level, bm)

	bm.cutscene_focus = zaka
	await _walk_to_spawn(level, zaka, ZAKA_RETREAT_PATH, zaka_cell)
	await level.play_chapter_dialogue(story.collect(["驿站没点灯/饮药"]))
	await _drink_vulnerary(bm, zaka)

	bm.cutscene_focus = te
	await _walk_to_spawn(level, te, TE_FOREST_PATH, te_cell)
	await level.play_chapter_dialogue(story.collect(["驿站没点灯/北林"]))

	bm.cutscene_focus = null
	if bm.cursor != null:
		bm.cursor.set_cell(te.cell)
	await bm.begin_battle()


static func _place_unit(unit: Unit, cell: Vector2i) -> void:
	unit.cell = cell
	unit.global_position = Vector2(cell) * Global.TILE_SIZE


static func _walk_path(unit: Unit, path: Array) -> void:
	if path.is_empty():
		return
	_place_unit(unit, path[0])
	if path.size() > 1:
		unit._animate_step(path, 0,0.24)
		await unit._end_move
		_place_unit(unit, path.back())


## 保留演出途经点，最后一段走向关卡场景配置的出场格。
static func _walk_to_spawn(level: Level, unit: Unit, path: Array, cell: Vector2i) -> void:
	var waypoint_index := path.find(cell)
	if waypoint_index >= 0:
		await _walk_path(unit, path.slice(0, waypoint_index + 1))
		return
	var route := path.duplicate()
	var finish := Pathfinder.find_path(level.tile_map, route.back(), cell, unit.move_table, [])
	route.append_array(finish.slice(1))
	await _walk_path(unit, route)
	if unit.cell != cell:
		# 出场格也可能在演出路径无法步行到达的地形上。
		_place_unit(unit, cell)


static func _play_scripted_clash(level: Level, zaka: Unit, te: Unit) -> void:
	var action := CUTSCENE_BATTLE.new()
	action.attacker_unit = zaka
	action.defender_unit = te
	action.strikes = [
		{"side": "attacker", "hit": false, "crit": false, "damage": 0},
		{"side": "defender", "hit": true, "crit": false, "damage": 8},
	]
	action.apply_damage = true
	await action.execute(level)


static func _reveal_ambushers(level: Level, bm: BattleManager) -> void:
	for entry in AMBUSH_SPAWNS:
		var band := level.units_node.get_node_or_null("Enemy/" + str(entry.name)) as Unit
		if band == null:
			continue
		var path: Array = entry.path
		var cell := band.cell
		_place_unit(band, path[0])
		band.modulate.a = 0.0
		band.show()
		bm.cutscene_focus = band
		var tween := level.create_tween()
		tween.tween_property(band, "modulate:a", 1.0, 0.22)
		await tween.finished
		await _walk_to_spawn(level, band, path, cell)
		if not band in bm.units:
			bm.add_unit(band)


static func _drink_vulnerary(bm: BattleManager, unit: Unit) -> void:
	var vulnerary: Consumable = null
	for item in unit.inventory:
		if item is Consumable and (item as Consumable).heal_hp > 0:
			vulnerary = item as Consumable
			break
	if vulnerary == null:
		return
	var before := unit.hp
	if unit.use_item(vulnerary):
		var healed := unit.hp - before
		if healed > 0 and bm.combat != null:
			await bm.combat.play_map_text(unit, "+%d" % healed, Color("#a0f6ab"))
