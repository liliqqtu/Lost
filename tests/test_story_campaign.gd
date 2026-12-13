extends "res://tests/test_case.gd"

const SNAPSHOT := preload("res://scripts/campaign_snapshot.gd")
const OLD_LEVELS := preload("res://tests/test_campaign_save.gd")
const ROSTER := preload("res://scene/level/chapter_roster.gd")
const BRIGAND := preload("res://scene/character/units/enemy/brigand.tscn")
const STORY_UNIT_IDS := [&"elaine", &"chloe", &"oren", &"rohan", &"adaella", &"cade"]

class QuietChapter extends "res://scene/level/story_chapter.gd":
	func _start_level_flow() -> void:
		pass
	func _on_battle_victory() -> void:
		pass

var failures := 0
var level
var bm: BattleManager
var rules

func _ready() -> void:
	for chapter in range(2, 7):
		_load_chapter(chapter)
		var opening: Dictionary = level.get_opening_dialogue()
		check(not opening.lines.is_empty(), "opening has authored story lines in chapter %d" % chapter)
		check(opening.clips.any(func(clip): return clip.bg != null and clip.bg.get_size() == Vector2(240, 160)),
			"chapter %d opens with an imported 240×160 CG" % chapter)
		check(level.tile_map.get_used_cells().size() >= 250, "chapter %d includes an editable battle map" % chapter)
		_check_spawn_cells()
		match chapter:
			2: await _chapter_two()
			3: await _chapter_three()
			4: await _chapter_four()
			5: await _chapter_five()
			6: await _chapter_six()
		level.queue_free()
		await get_tree().process_frame
		SaveManager.activate_game_data({})
	_test_chapter_one()
	print("STORY_CAMPAIGN: %d failures" % failures)
	quit(1 if failures else 0)

func _load_chapter(chapter: int) -> void:
	level = load(SNAPSHOT.CHAPTERS["level_%d" % chapter].scene).instantiate()
	level.set_script(QuietChapter)
	level.chapter = chapter
	add_child(level)
	bm = level.battle_manager
	rules = bm.chapter_rules
	bm.interaction.talk_scene = null

func _check_spawn_cells() -> void:
	var cells := {}
	for unit in bm.units:
		check(Pathfinder.get_terrain_cost(bm.tile_map, unit.cell, unit.move_table) > 0, "%s spawns on passable terrain" % unit.unit_id)
		check(not cells.has(unit.cell), "spawn is unique at %s" % str(unit.cell))
		if unit.unit_id in STORY_UNIT_IDS:
			_check_story_unit_scene(unit)
		cells[unit.cell] = true

func _check_story_unit_scene(unit: Unit) -> void:
	var id := unit.unit_id
	check(unit.scene_file_path == "res://scene/character/units/player_team/%s/%s.tscn" % [id, id],
		"%s is spawned from its editable character scene" % id)
	check(unit.class_data != null and unit.class_data.class_card != null and unit.battle_frames != null,
		"%s has its class portrait and battle animation" % id)
	var sprite: AnimatedSprite2D = unit.get_node("MapSprite2D")
	# 奥伦使用勇者的职业地图精灵，其余角色保留剧情专用精灵。
	var expected := "Hero_M_map_sprite" if id == &"oren" else "story_%s" % id
	check(sprite.sprite_frames.resource_path == "res://data/map_sprite_frames/%s.tres" % expected,
		"%s uses its configured map sprite" % id)
	for animation in [&"idle", &"move_up", &"move_down", &"move_left"]:
		check(sprite.sprite_frames.has_animation(animation), "%s has %s" % [id, animation])
	check(unit.hp_bar != null and unit.personal_skills.is_empty() and unit.get_all_active_skills().is_empty(),
		"%s has a health bar and starts with empty skills" % id)
	if id != &"elaine":
		check(unit.current_weapon != null and unit.inventory.has(unit.current_weapon),
			"%s equips the instance from its starting inventory" % id)

func _chapter_two() -> void:
	var reyn: Unit = rules.unit("reyn")
	_check_mouth_overlay("艾莲", Vector2i(24, 48))
	_check_mouth_overlay("克洛伊", Vector2i(25, 30))
	check(reyn != null and reyn.team == 2 and reyn.hp < reyn.max_hp, "Reyn joins the protected ward as a wounded ally")
	check(rules.unit("elaine").inventory.is_empty() and bm.dance_mgr.can_dance_or_play(rules.unit("elaine")), "Elaine is an unarmed dancer")
	check(level.get_talk_dialogue(rules.unit("elaine"), rules.unit("chloe")).get("recruit", false), "Elaine can recruit Chloe")
	var elaine: Unit = rules.unit("elaine")
	var vera: Unit = rules.unit("vera")
	var original_cell := elaine.cell
	_move_fixture(elaine, vera.cell + Vector2i.UP)
	bm.selected_unit = elaine
	await bm.interaction.do_talk()
	check(rules.progress.get("ward_talk", false) and level.get_talk_dialogue(elaine, vera).is_empty(),
		"Elaine and Vera can speak in the ward once")
	_move_fixture(elaine, original_cell)
	await rules.end_round(5)
	check(rules.outcome() == 0, "defense still running after round five")
	await rules.end_round(6)
	check(rules.outcome() == 1, "defense completes after round six")
	bm.remove_unit(reyn)
	check(rules.outcome() == -1, "ward death takes precedence over the defense timer")

func _check_mouth_overlay(speaker: String, origin: Vector2i) -> void:
	var portrait := level.story.portrait(speaker) as AtlasTexture
	var has_mouth := (
		portrait != null and portrait.get_size() == Vector2(96, 80)
		and portrait.has_meta("story_mouth_frames")
	)
	check(has_mouth, "%s has a 96×80 portrait with mouth frames" % speaker)
	if not has_mouth:
		return
	var frames: Array[Texture2D] = portrait.get_meta("story_mouth_frames")
	check(frames.size() == 2, "%s has both mouth frames" % speaker)
	if frames.size() != 2:
		return
	var sheet := portrait.atlas.get_image()
	var face := sheet.get_region(Rect2i(0, 0, 96, 80))
	var mouth_region := Rect2i(origin, Vector2i(32, 16))
	var closed_mouth := Rect2i(64, 80, 32, 16)
	check(_same_visible_pixels(face.get_region(mouth_region), sheet.get_region(closed_mouth)),
		"%s closed-mouth tile matches the portrait at the runtime origin" % speaker)
	for i in frames.size():
		var expected := face.duplicate() as Image
		expected.blit_rect(sheet, Rect2i(32 - i * 32, 80, 32, 16), origin)
		check(_same_visible_pixels(frames[i].get_image(), expected),
			"%s mouth frame %d matches the atlas at the correct origin" % [speaker, i])

func _same_visible_pixels(first: Image, second: Image) -> bool:
	if first.get_size() != second.get_size():
		return false
	# 纹理导入会填充透明边缘的 RGB，只比较实际可见的像素与透明度。
	for y in first.get_height():
		for x in first.get_width():
			var color := first.get_pixel(x, y)
			var other := second.get_pixel(x, y)
			if color.a != other.a or (color.a > 0.0 and color != other):
				return false
	return true

func _chapter_three() -> void:
	var te: Unit = rules.unit("te")
	var entry := Vector2i(5, 7)
	check(_can_reach(te, entry) and _can_reach(te, Vector2i(13, 3)), "party can reach the annex and stone gate")
	await _command(te, entry, "接应")
	await _command(te, Vector2i(4, 9), "搭梯")
	# Free the ladder's approach so the escaping workers do not stand on a player.
	_move_fixture(te, Vector2i(6, 9))
	for turn in range(1, 6):
		await rules.end_round(turn)
	check(rules.progress.get("escaped_mason_a", false) and rules.progress.get("escaped_mason_b", false), "both workers traverse the repaired route and evacuate")
	await _command(te, Vector2i(5, 6), "接替")
	await _command(te, Vector2i(13, 3), "落闸")
	check(rules.outcome() == 0, "secured gate still requires clearing monsters")
	_remove_enemies()
	check(rules.outcome() == 1, "escort completed, gate closed, and surviving enemies cleared")
	check(not _ending_has("克洛伊", "先回花亭"), "Chloe does not appear without the story-only following flag")
	level.story_flags["chloe_following"] = true
	await level._prepare_chapter_clear()
	check(_ending_has("克洛伊", "先回花亭"), "a surviving unrecruited Chloe says farewell")
	check(_ending_has("雷恩", "亲眼看见"), "Reyn confirms the workers escaped when present")
	bm.remove_unit(rules.unit("reyn"))
	check(_ending_has("忒", "亲眼看见"), "Te confirms the workers escaped when Reyn is absent")

func _ending_has(speaker: String, text: String) -> bool:
	var ending: Dictionary = level.get_ending_dialogue()
	return ending.lines.any(func(line): return line.speaker == speaker and text in line.text)

func _chapter_four() -> void:
	var te: Unit = rules.unit("te")
	var rohan: Unit = rules.unit("rohan")
	check(_can_reach(te, Vector2i(16, 3)), "main street reaches gatehouse with the side door closed")
	check(level.get_talk_dialogue(te, rohan).get("recruit", false), "Te can recruit Rohan")
	rohan.team = 0
	await _command(rohan, Vector2i(13, 7), "开门")
	check(Pathfinder.get_terrain_cost(bm.tile_map, Vector2i(14, 7), rohan.move_table) == 1, "side door opens the optional route")
	var snapshot := SNAPSHOT.capture(level)
	check(snapshot.chapter_progress.get("side_door", false), "chapter progress is included in a battle save")
	bm.remove_unit(rules.unit("chief"))
	await _command(te, Vector2i(16, 3), "落闸")
	check(rules.outcome() == 1, "closing the north gate wins while the garrison handles remaining monsters")
	_test_enemy_instances()

func _test_enemy_instances() -> void:
	var guard := ROSTER.spawn(level, "fixture_guard", Vector2i(1, 1), 1, {
		"enemy_scene": BRIGAND, "hp": 30, "ai_mode": Unit.AIMode.HOLD,
		"items": ["iron_axe", "hand_axe", "vulnerary"],
	})
	var scout := ROSTER.spawn(level, "fixture_scout", Vector2i(2, 1), 1, {
		"hp": 18, "ai_mode": Unit.AIMode.ALERT, "ai_alert_range": 2,
		"items": ["iron_axe"],
	})
	check(guard.scene_file_path == scout.scene_file_path and guard.hp != scout.hp and guard.ai_mode != scout.ai_mode,
		"one enemy template supports independent stats and AI modes")
	check(guard.inventory.size() == 3 and guard.inventory.has(guard.current_weapon),
		"an enemy can carry multiple weapons and a consumable")
	var scout_uses := scout.current_weapon.durability
	guard.consume_weapon_durability()
	check(scout.current_weapon.durability == scout_uses, "enemy weapons own separate durability")

	bm.add_unit(scout)
	scout.ai_alerted = true
	var snapshot := SNAPSHOT.capture(level)
	for record in snapshot.units:
		if record.id == "fixture_scout":
			record.scene = "res://scene/character/units/level_0/brigand.tscn"
	scout.queue_free()
	SNAPSHOT.restore(level, snapshot)
	var restored: Unit = rules.unit("fixture_scout")
	check(restored.scene_file_path == BRIGAND.resource_path and restored.ai_alert_range == 2 and restored.ai_alerted,
		"a dynamic enemy in an old save restores from the moved template with its alert state")

func _chapter_five() -> void:
	var te: Unit = rules.unit("te")
	var flyer: Unit = rules.unit("adaella")
	var river := Vector2i(10, 12)
	check(Pathfinder.get_terrain_cost(bm.tile_map, river, flyer.move_table) == 1
		and Pathfinder.get_terrain_cost(bm.tile_map, river, te.move_table) < 0, "only Adaella can cross the river outside the bridges")
	var torch: Unit = rules.unit("torch")
	check(_can_reach(torch, Vector2i(10, 11)), "torchbearer has a route to the ship")
	var spawn_cell := torch.cell
	for turn in range(10):
		await rules.handle_ai(torch)
		if rules.progress.get("burnt", false):
			break
	check(rules.outcome() == -1 and torch.cell == Vector2i(10, 11), "the torchbearer actually reaches and ignites the ferry")
	rules.progress.erase("burnt")
	_move_fixture(torch, spawn_cell)
	await _command(te, Vector2i(6, 5), "调查")
	check(rules.progress.get("oar", false), "boathouse interaction records the optional oar")
	bm.remove_unit(torch)
	bm.remove_unit(rules.unit("chief"))
	await _command(te, Vector2i(11, 11), "夺取")
	check(rules.outcome() == 1, "the pier can be seized after both targets fall")
	rules.progress["burnt"] = true
	check(rules.outcome() == -1, "losing the ferry takes precedence over seizing the pier")

func _chapter_six() -> void:
	var exit := Vector2i(19, 14)
	var cade: Unit = rules.unit("cade")
	var te: Unit = rules.unit("te")
	check(_can_reach(cade, exit), "Cade can walk from the storehouse to the mountain exit")
	_move_fixture(te, exit)
	check(rules.command_at(te).is_empty(), "Te cannot escape before the bell or the other party members")
	_move_fixture(te, Vector2i(4, 7))
	await _command(cade, exit, "撤离")
	check(rules.outcome() == 0 and not bm.units.has(cade), "Cade is safe but the party must still escape")
	var saved := SNAPSHOT.capture(level)
	for record in saved.units:
		if record.id == "cade":
			check(record.scene == cade.scene_file_path, "Cade's save records his character scene")
			record.scene = "res://scene/character/unit.tscn"
	level.queue_free()
	await get_tree().process_frame
	SaveManager.activate_game_data(saved)
	_load_chapter(6)
	check(rules.progress.get("escaped_cade", false) and rules.unit("cade") == null, "a battle save preserves Cade's evacuation")
	var restored_cade: Unit = level.units_node.get_node("Cade")
	_check_story_unit_scene(restored_cade)
	te = rules.unit("te")
	for actor in bm.units.duplicate():
		if actor.team == 0 and actor != te:
			await _command(actor, exit, "撤离")
	await _command(te, exit, "撤离")
	check(rules.outcome() == 1 and not bm.units.has(te), "Te leaves last and wins without routing the enemy")
	await level._prepare_chapter_clear()
	var data := SNAPSHOT.next_chapter(level)
	check(data.story_flags.get("second_bell_secured", false) and data.story_flags.get("fort_orders_pending", false),
		"the second bell and delivery of orders remain in the ending save")
	check(data.party.any(func(record): return record.id == "cade"), "the evacuated Cade remains in the party save")
	check(data.get("protagonist_name", "") == te.unit_name, "the escaped protagonist remains in ending save metadata")

func _test_chapter_one() -> void:
	level = load(SNAPSHOT.CHAPTERS.level_1.scene).instantiate()
	level.set_script(OLD_LEVELS.QuietChapter)
	add_child(level)
	bm = level.battle_manager
	var reyn: Unit = level.get_node("Units/Reyn")
	reyn.hp = 0
	bm.remove_unit(reyn)
	check(not reyn.visible and not bm.units.has(reyn) and "reyn" not in SaveManager.fallen_units, "Reyn withdraws instead of permanently dying in chapter one")
	await level._prepare_chapter_clear()
	check(reyn.team == 0 and bm.units.has(reyn) and level.get_next_chapter_path() == SNAPSHOT.CHAPTERS.level_2.scene, "unrecruited and withdrawn allies join before chapter two")
	level.free()

func _remove_enemies() -> void:
	for actor in bm.units.duplicate():
		if actor.team == 1:
			bm.remove_unit(actor)

func _command(actor: Unit, cell: Vector2i, command: String) -> void:
	_move_fixture(actor, cell)
	bm.selected_unit = actor
	bm.state = BattleManager.State.ACTION_MENU
	check(rules.command_at(actor) == command, "%s is available at the chapter landmark" % command)
	await rules.perform_command(actor, command)

func _move_fixture(actor: Unit, cell: Vector2i) -> void:
	actor.cell = cell
	actor.position = Vector2(cell) * Global.TILE_SIZE

func _can_reach(actor: Unit, cell: Vector2i) -> bool:
	return not Pathfinder.find_path(bm.tile_map, actor.cell, cell, actor.move_table, []).is_empty()

func check(value: bool, message: String) -> void:
	if not value:
		failures += 1
		push_error(message)
