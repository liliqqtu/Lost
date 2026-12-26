extends RefCounted

## 第一章开场导演：
## 1. 北口师徒步入并切 BG 发现车队 -> 2. 镜头下移至谷底车队与加尔/布雷特认亲 ->
## 3. 镜头切西侧山路，雷恩与薇拉登崖 -> 4. 回切车队决裂并在地图击杀 2 名护卫 ->
## 5. 雷恩纵跃崖底半血落地、山贼吐槽 -> 演出战（躲斧 ->「我即是英雄」-> 佣兵必杀斩杀山贼）->
## 6. 薇拉下山与战前收束，正式开战。

const CUTSCENE_BATTLE := preload("res://scripts/action_cutscene_battle.gd")
const COMBAT_AUDIO := preload("res://scripts/combat_audio.gd")

const WEST_CLIMB_PATH: Array[Vector2i] = [
	Vector2i(0, 5), Vector2i(1, 5), Vector2i(2, 5),
	Vector2i(2, 4), Vector2i(3, 4), Vector2i(4, 4),
]
const VERA_LOOKOUT_PATH: Array[Vector2i] = [
	Vector2i(0, 5), Vector2i(1, 5), Vector2i(2, 5),
	Vector2i(2, 4), Vector2i(3, 4),
]
const VERA_DESCEND_PATH: Array[Vector2i] = [
	Vector2i(3, 4), Vector2i(4, 4), Vector2i(4, 5), Vector2i(5, 5),
]
const BANDIT_ATTACK_ORIGIN := Vector2i(6, 8)
const BANDIT_ADVANCE_PATH: Array[Vector2i] = [
	Vector2i(6, 8), Vector2i(7, 8), Vector2i(7, 7), Vector2i(7, 6),
]


## 播放第一章完整地图与特写开场演出，并在结束时切入第一回合。
static func play(level: Level, story: RefCounted) -> void:
	var bm := level.battle_manager
	var rules = bm.chapter_rules if bm != null else null
	var te: Unit = rules.unit("te") if rules != null else null
	var isar: Unit = rules.unit("isar") if rules != null else null
	var reyn: Unit = rules.unit("reyn") if rules != null else null
	var vera: Unit = rules.unit("vera") if rules != null else null
	if bm == null or te == null or isar == null or reyn == null or vera == null:
		await level.play_chapter_dialogue(level.get_opening_dialogue())
		if bm != null:
			await bm.begin_battle()
		return

	bm.state = BattleManager.State.EVENT
	if bm.cursor != null:
		bm.cursor.set_process(false)

	var garr: Unit = rules.unit("garr")
	var convoy_b: Unit = rules.unit("convoy_b")
	var boss: Unit = rules.unit("boss")
	var soldier_a: Unit = rules.unit("soldier_a")
	var soldier_d: Unit = rules.unit("soldier_d")
	var soldier_f: Unit = rules.unit("soldier_f")
	var bandit_intro: Unit = rules.unit("bandit_intro")

	var te_cell := te.cell
	var isar_cell := isar.cell
	var reyn_cell := reyn.cell
	var vera_cell := vera.cell
	var soldier_a_cell := soldier_a.cell if soldier_a != null else Vector2i.ZERO
	var bandit_cell := bandit_intro.cell if bandit_intro != null else Vector2i(7, 6)

	var cam_anchor := Node2D.new()
	cam_anchor.name = "OpeningCameraAnchor"
	level.add_child(cam_anchor)

	# 演前布位：师徒放在地图最北一行，雷恩与薇拉先隐身待西侧切镜后走出，伏兵小兵后撤一拍。
	_place_unit(te, Vector2i(te_cell.x, 0))
	_place_unit(isar, Vector2i(isar_cell.x, 0))
	reyn.hp = reyn.max_hp
	reyn.update_hp_bar()
	reyn.hide()
	vera.hide()
	_place_unit(reyn, WEST_CLIMB_PATH[0])
	_place_unit(vera, VERA_LOOKOUT_PATH[0])
	if bandit_intro != null:
		_place_unit(bandit_intro, BANDIT_ATTACK_ORIGIN)
	if soldier_a != null:
		_place_unit(soldier_a, soldier_a_cell + Vector2i(0, 1))

	cam_anchor.global_position = (te.global_position + isar.global_position) * 0.5
	bm.cutscene_focus = cam_anchor
	# 章节标题黑幕淡出后，镜头停在最北方待机多久再开始走路
	await level.get_tree().create_timer(1.28).timeout
	if not _alive(level):
		return

	# 镜头 1：忒与伊萨尔自地图最北格走到场景初始瓦片，切 BG 寒暄发现车队。
	await _walk_pair(
		level,
		te, _vertical_path(te.cell, te_cell),
		isar, _vertical_path(isar.cell, isar_cell),
		0.48
	)
	if not _alive(level):
		return
	await level.play_chapter_dialogue(story.collect(["车折在坡底/师徒先至"]))
	if not _alive(level):
		return

	# 镜头 2：切回战场地图，摄像机下移对准山谷车队，布雷特与商人/旧山头兄弟加尔对峙。
	var valley_focus: Node2D = convoy_b if convoy_b != null else garr
	if valley_focus != null:
		await _pan_camera(level, cam_anchor, valley_focus.global_position, 0.45)
	if not _alive(level):
		return
	await level.play_chapter_dialogue(story.collect(["车折在坡底"]))
	if not _alive(level):
		return

	# 镜头 3：摄像机切至西侧小路，雷恩与薇拉先后沿新小路登上山崖高台。
	var west_mid := Vector2(Vector2i(2, 4)) * Global.TILE_SIZE
	await _pan_camera(level, cam_anchor, west_mid, 0.45)
	if not _alive(level):
		return
	reyn.show()
	vera.show()
	await _walk_pair(level, reyn, WEST_CLIMB_PATH, vera, VERA_LOOKOUT_PATH, 0.32)
	if not _alive(level):
		return
	await level.play_chapter_dialogue(story.collect(["车折在坡底/西侧小路"]))
	if not _alive(level):
		return

	# 镜头 4：摄像机切回车队与护卫前排，布雷特与加尔谈崩发怒，地图直接击杀 2 名护卫士兵。
	var frontline_focus: Vector2 = garr.global_position if garr != null else valley_focus.global_position
	await _pan_camera(level, cam_anchor, frontline_focus, 0.42)
	if not _alive(level):
		return
	await level.play_chapter_dialogue(story.collect(["车折在坡底/裂痕与屠戮"]))
	if not _alive(level):
		return

	if soldier_a != null and soldier_f != null and soldier_f in bm.units:
		await _walk_path(soldier_a, [soldier_a.cell, soldier_a_cell], 0.36)
		if not _alive(level):
			return
		await _map_kill(level, bm, soldier_a, soldier_f)
	elif soldier_a != null:
		_place_unit(soldier_a, soldier_a_cell)
	if not _alive(level):
		return

	if bandit_intro != null and soldier_d != null and soldier_d in bm.units:
		await _map_kill(level, bm, bandit_intro, soldier_d)
		if not _alive(level):
			return
		var step_path := BANDIT_ADVANCE_PATH.duplicate()
		step_path[step_path.size() - 1] = bandit_cell
		await _walk_path(bandit_intro, step_path, 0.40)
	elif bandit_intro != null:
		_place_unit(bandit_intro, bandit_cell)
	if not _alive(level):
		return

	# 镜头 5：雷恩向崖底纵跃扣半血自嘲，薇拉循山路下谷；山贼吐槽后演出战斗（闪避 -> 我即是英雄 -> 必杀）。
	var cliff_mid := (reyn.global_position + Vector2(reyn_cell) * Global.TILE_SIZE) * 0.5
	await _pan_camera(level, cam_anchor, cliff_mid, 0.3)
	if not _alive(level):
		return
	await _play_cliff_leap(level, bm, cam_anchor, reyn, reyn_cell)
	if not _alive(level):
		return
	await _walk_to_spawn(level, vera, VERA_DESCEND_PATH, vera_cell, 0.12)
	if not _alive(level):
		return

	await level.play_chapter_dialogue(story.collect(["车折在坡底/纵跃崖底"]))
	if not _alive(level):
		return

	if bandit_intro != null and is_instance_valid(bandit_intro) and bandit_intro in bm.units:
		await _play_hero_counter_cutscene(level, bm, story, bandit_intro, reyn)
		if not _alive(level):
			return

	# 镜头 6：布雷特与众人战前收尾，回归忒并正式开启第 1 回合。
	var finale_pos := boss.global_position if boss != null else (Vector2(reyn_cell) * Global.TILE_SIZE)
	await _pan_camera(level, cam_anchor, (finale_pos + Vector2(reyn_cell) * Global.TILE_SIZE) * 0.5, 0.35)
	if not _alive(level):
		return
	await level.play_chapter_dialogue(story.collect(["车折在坡底/战前呛声"]))
	if not _alive(level):
		return

	await _pan_camera(level, cam_anchor, te.global_position, 0.35)
	bm.cutscene_focus = null
	if is_instance_valid(cam_anchor):
		cam_anchor.queue_free()
	if bm.cursor != null:
		bm.cursor.set_cell(te.cell)
	await bm.begin_battle()


static func _alive(level: Level) -> bool:
	return is_instance_valid(level) and level.is_inside_tree() and not level.is_queued_for_deletion()


static func _place_unit(unit: Unit, cell: Vector2i) -> void:
	unit.cell = cell
	unit.global_position = Vector2(cell) * Global.TILE_SIZE


static func _vertical_path(start: Vector2i, dest: Vector2i) -> Array[Vector2i]:
	var path: Array[Vector2i] = [start]
	var cur := start
	while cur.y != dest.y:
		cur.y += 1 if dest.y > cur.y else -1
		path.append(cur)
	while cur.x != dest.x:
		cur.x += 1 if dest.x > cur.x else -1
		path.append(cur)
	return path


static func _pan_camera(level: Level, anchor: Node2D, target_position: Vector2, duration: float) -> void:
	if not is_instance_valid(anchor) or anchor.global_position.distance_to(target_position) < 2.0:
		return
	var tween := level.create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tween.tween_property(anchor, "global_position", target_position, duration)
	await tween.finished


static func _walk_path(unit: Unit, path: Array, step_duration: float = 0.14) -> void:
	if path.is_empty():
		return
	_place_unit(unit, path[0])
	if path.size() > 1:
		unit._animate_step(path, 0, step_duration)
		await unit._end_move
		_place_unit(unit, path.back())


static func _walk_pair(
	level: Level,
	a: Unit, path_a: Array,
	b: Unit, path_b: Array,
	step_duration: float
) -> void:
	var done := [0]
	var run_one := func(unit: Unit, path: Array, delay: float) -> void:
		if delay > 0.0:
			await level.get_tree().create_timer(delay).timeout
		if is_instance_valid(unit) and unit.is_inside_tree():
			await _walk_path(unit, path, step_duration)
		done[0] += 1
	run_one.call(a, path_a, 0.0)
	run_one.call(b, path_b, 0.12)
	while done[0] < 2 and _alive(level):
		await level.get_tree().process_frame


static func _walk_to_spawn(level: Level, unit: Unit, path: Array, cell: Vector2i, step_duration: float) -> void:
	var idx := path.find(cell)
	if idx >= 0:
		await _walk_path(unit, path.slice(0, idx + 1), step_duration)
		return
	var route := path.duplicate()
	var tail := Pathfinder.find_path(level.tile_map, route.back(), cell, unit.move_table, [])
	if tail.size() > 1:
		route.append_array(tail.slice(1))
	await _walk_path(unit, route, step_duration)
	if unit.cell != cell:
		_place_unit(unit, cell)


static func _map_kill(level: Level, bm: BattleManager, attacker: Unit, victim: Unit) -> void:
	var dmg := maxi(victim.hp, 1)
	if bm.combat != null:
		await bm.combat.play_map_strike(attacker, victim.global_position, victim, true, dmg, false)
	if not _alive(level):
		return
	victim.hp = 0
	victim.update_hp_bar()
	COMBAT_AUDIO.play_defeat(victim)
	if victim.is_inside_tree():
		var fade := victim.create_tween()
		fade.tween_property(victim, "modulate:a", 0.0, 0.24)
		await fade.finished
	bm.remove_unit(victim)


static func _play_cliff_leap(
	level: Level,
	bm: BattleManager,
	cam_anchor: Node2D,
	reyn: Unit,
	target_cell: Vector2i
) -> void:
	var start_pos := reyn.global_position
	var end_pos := Vector2(target_cell) * Global.TILE_SIZE
	reyn.cell = target_cell
	var sprite := reyn.get_node_or_null("MapSprite2D") as AnimatedSprite2D
	if sprite != null:
		reyn.play_move_animation(Vector2i.RIGHT if end_pos.x >= start_pos.x else Vector2i.LEFT)
	var tween := level.create_tween().set_parallel()
	tween.tween_method(func(t: float) -> void:
		var linear := start_pos.lerp(end_pos, t)
		var arc := Vector2(0.0, -24.0 * 4.0 * t * (1.0 - t))
		reyn.global_position = linear + arc
	, 0.0, 1.0, 0.44).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.tween_property(cam_anchor, "global_position", end_pos, 0.44)
	await tween.finished
	if not _alive(level):
		return
	reyn.global_position = end_pos
	if sprite != null:
		reyn.play_idle_animation()
		sprite.flip_h = false
	COMBAT_AUDIO.play_impact(null, true, false, 12, false)
	var before_hp := reyn.hp
	var landed_hp := maxi(1, reyn.max_hp / 2)
	var loss := maxi(0, before_hp - landed_hp)
	reyn.hp = landed_hp
	reyn.update_hp_bar()
	if bm.combat != null:
		await bm.combat.play_map_text(reyn, "-%d 腿伤" % loss, Color("#ffd28b"))


static func _play_hero_counter_cutscene(
	level: Level,
	bm: BattleManager,
	story: RefCounted,
	bandit: Unit,
	reyn: Unit
) -> void:
	var action := CUTSCENE_BATTLE.new()
	action.attacker_unit = bandit
	action.defender_unit = reyn
	action.strikes = [
		{
			"side": "attacker",
			"hit": false,
			"crit": false,
			"damage": 0,
			"preview_damage": 8,
			"preview_hit": 64,
			"preview_crit": 0,
		},
		{
			"side": "defender",
			"hit": true,
			"crit": true,
			"damage": maxi(bandit.hp, 18),
			"preview_damage": 9,
			"preview_hit": 92,
			"preview_crit": 100,
			"before_dialogue": story.collect(["车折在坡底/我即是英雄"]),
		},
	]
	action.apply_damage = true
	await action.execute(level)
	if not _alive(level):
		return
	if is_instance_valid(bandit):
		if Global.map_battle_enabled and bandit.is_inside_tree():
			var fade := bandit.create_tween()
			fade.tween_property(bandit, "modulate:a", 0.0, 0.2)
			await fade.finished
		bm.remove_unit(bandit)
