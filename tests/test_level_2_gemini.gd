extends "res://tests/test_case.gd"

const CAMPAIGN := preload("res://tests/test_story_campaign.gd")
var failures := 0

func _ready() -> void:
	print("=== Running Comprehensive test_level_2_gemini ===")
	var scene := load("res://scene/level/level_2_gemini/level_2_gemini.tscn") as PackedScene
	check(scene != null, "Failed to load level_2_gemini.tscn")
	if scene == null:
		quit(1)
		return

	var level = scene.instantiate()
	level.set_script(CAMPAIGN.QuietChapter)
	level.chapter = 2
	add_child(level)
	await get_tree().process_frame

	var bm: BattleManager = level.battle_manager
	var rules = bm.chapter_rules
	bm.interaction.talk_scene = null
	var map: TileMapLayer = level.tile_map
	check(map != null, "TileMapLayer not found")
	var used_cells := map.get_used_cells()
	check(used_cells.size() == 18 * 16, "Map size mismatch: expected 288, got %d" % used_cells.size())

	# 1. Verify all cells have valid non-empty terrain
	var images := {}
	for cell in used_cells:
		var data := map.get_cell_tile_data(cell)
		check(data != null, "Null tile data at %s" % cell)
		if data != null:
			var tname: String = data.get_custom_data("Name")
			check(tname != "", "Empty terrain Name at %s" % cell)

		var source_id := map.get_cell_source_id(cell)
		var source := map.tile_set.get_source(source_id) as TileSetAtlasSource
		if not images.has(source):
			images[source] = source.texture.get_image()
		var img: Image = images[source]
		var atlas_cell := map.get_cell_atlas_coords(cell)
		var visible := false
		for y in range(16):
			for x in range(16):
				var color := img.get_pixel(atlas_cell.x * 16 + x, atlas_cell.y * 16 + y)
				if color.a > 0.1 and maxf(color.r, maxf(color.g, color.b)) > 0.08:
					visible = true
					break
			if visible:
				break
		check(visible, "Blank tile at %s" % cell)

	# 2. Verify units spawned properly
	var te: Unit = rules.unit("te")
	check(te != null, "Player unit Te not found")
	if te != null:
		check(te.cell == Vector2i(7, 9), "Te wrong cell: %s" % te.cell)

	var isar: Unit = rules.unit("isar")
	check(isar != null, "Player unit Isar not found")

	var chloe: Unit = rules.unit("chloe")
	check(chloe != null, "Ally Chloe not found")
	if chloe != null:
		check(chloe.team == 2, "Chloe should be ally team 2")
		check(chloe.talk == "艾莲", "Chloe talk partner should be Elaine")

	var reyn: Unit = rules.unit("reyn")
	check(reyn != null, "Protected Reyn not found")
	if reyn != null:
		check(reyn.team == 2 and reyn.hp < reyn.max_hp, "Reyn should be ally team 2 (wounded)")

	var captain: Unit = rules.unit("captain")
	check(captain != null, "Boss Captain not found")
	if captain != null:
		check(captain.team == 1, "Captain should be enemy team 1")

	# 3. Check ward defend cell (8, 11)
	var ward_tile := map.get_cell_tile_data(Vector2i(8, 11))
	check(ward_tile != null, "Ward defend tile missing")
	if ward_tile != null:
		check(ward_tile.get_custom_data("地面规则") == "正常", "Ward marker cell must be passable")

	# 4. Check recruit dialogue & ward talk
	var elaine: Unit = rules.unit("elaine")
	check(elaine != null and elaine.inventory.is_empty() and bm.dance_mgr.can_dance_or_play(elaine), "Elaine is an unarmed dancer")
	check(level.get_talk_dialogue(elaine, chloe).get("recruit", false), "Elaine can recruit Chloe")

	var vera: Unit = rules.unit("vera")
	var orig_elaine_cell := elaine.cell
	elaine.cell = vera.cell + Vector2i.UP
	bm.selected_unit = elaine
	await bm.interaction.do_talk()
	check(rules.progress.get("ward_talk", false) and level.get_talk_dialogue(elaine, vera).is_empty(),
		"Elaine and Vera can speak in the ward once")
	elaine.cell = orig_elaine_cell

	# 5. Check round flow & outcome
	await rules.end_round(5)
	check(rules.outcome() == 0, "Defense still running at round 5")
	await rules.end_round(6)
	check(rules.outcome() == 1, "Defense completes after round 6")

	bm.remove_unit(reyn)
	check(rules.outcome() == -1, "Ward death takes precedence over timer")

	print("Comprehensive Level 2 Gemini Test Completed: %d failures" % failures)
	level.queue_free()
	await get_tree().process_frame
	quit(1 if failures else 0)

func check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		push_error(message)
