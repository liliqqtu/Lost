extends "res://tests/test_case.gd"

## 验证战役场景的节点骨架及困难模式的非增援预摆单位。

const LAYOUTS := preload("res://scene/level/chapter_layouts.gd")
const ROSTER := preload("res://scene/level/chapter_roster.gd")
const ARCHETYPES := preload("res://scene/level/enemy_archetypes.gd")

class QuietChapter extends "res://scene/level/level_1/level_1.gd":
	func _start_level_flow() -> void:
		pass

var failures := 0


func check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		push_error(message)


func _ready() -> void:
	for ch in LAYOUTS.CHAPTERS:
		_verify_chapter_scene(ch)
	_verify_runtime_positions()
	print("LEVEL_SCENES: %d failures" % failures)
	quit(1 if failures else 0)


func _verify_chapter_scene(ch: int) -> void:
	var path := "res://scene/level/level_%d/level_%d.tscn" % [ch, ch]
	var packed := load(path) as PackedScene
	check(packed != null, "can load %s" % path)
	if packed == null:
		return
	var level := packed.instantiate()
	for required in ["TileMapLayer", "HighLightMapLayer", "Camera", "Cursor", "Units", "Units/Enemy", "CanvasLayer", "CanvasLayer/Phase Switch"]:
		check(level.get_node_or_null(required) != null, "Ch%d missing required node %s" % [ch, required])

	var units_node := level.get_node_or_null("Units")
	var enemy_root := level.get_node_or_null("Units/Enemy")
	if units_node == null or enemy_root == null:
		level.free()
		return
	var scene_cells := ROSTER.read_scene_cells(units_node)

	var expected_enemies: Dictionary = {}
	var expected_allies: Dictionary = {}
	var wave_enemy_names: Array[String] = []
	for entry in LAYOUTS.get_layout(ch, true):
		var uid: String = entry[0]
		var team: int = entry[3]
		var opts: Dictionary = entry[4] if entry.size() > 4 else {}
		var wave := int(opts.get("wave", 0))
		var node_name := ROSTER.entry_node_name(entry)
		if team == 1:
			if wave > 0:
				wave_enemy_names.append(node_name)
			else:
				expected_enemies[node_name] = entry
		else:
			if opts.get("optional", false):
				continue
			if wave > 0 and not (ch == 0 and uid == "isar"):
				continue
			expected_allies[node_name] = entry

	var actual_enemy_nodes := enemy_root.get_children().filter(func(n): return n is Unit)
	check(actual_enemy_nodes.size() == expected_enemies.size(),
		"Ch%d Units/Enemy count expected=%d actual=%d" % [ch, expected_enemies.size(), actual_enemy_nodes.size()])

	for wave_name in wave_enemy_names:
		check(enemy_root.get_node_or_null(wave_name) == null,
			"Ch%d wave reinforcement %s must not be pre-placed in Units/Enemy" % [ch, wave_name])

	for node_name: String in expected_enemies.keys():
		var entry: Array = expected_enemies[node_name]
		var opts: Dictionary = entry[4] if entry.size() > 4 else {}
		var node := enemy_root.get_node_or_null(node_name) as Unit
		check(node != null, "Ch%d missing Units/Enemy/%s" % [ch, node_name])
		if node == null:
			continue
		check(node.unit_id == StringName(entry[0]) and scene_cells.has(entry[0]) and entry[1] == null,
			"Ch%d Enemy/%s must provide the scene position for %s" % [ch, node_name, entry[0]])
		check(node.team == 1, "Ch%d Enemy/%s team must be 1" % [ch, node_name])
		var is_boss := bool(opts.get("boss", false))
		check(node.is_boss == is_boss, "Ch%d Enemy/%s is_boss mismatch" % [ch, node_name])
		if is_boss and ROSTER.BOSS_CLASS_DATA.has(ch):
			check(node.class_data != null and node.class_data.resource_path == ROSTER.BOSS_CLASS_DATA[ch],
				"Ch%d Enemy/%s boss class_data mismatch" % [ch, node_name])
		var tkey := str(opts.get("type", ""))
		if ARCHETYPES.get_spec(tkey).get("monster", false):
			check(node.scene_file_path == "res://scene/character/units/enemy/story_beast.tscn",
				"Ch%d Enemy/%s monster uses story_beast.tscn" % [ch, node_name])
		var sprite := node.get_node_or_null("MapSprite2D") as AnimatedSprite2D
		var mat := sprite.material as ShaderMaterial if sprite != null else null
		check(mat != null and int(mat.get_shader_parameter("team")) == 1,
			"Ch%d Enemy/%s editor shader team parameter must be 1" % [ch, node_name])

	var actual_ally_nodes := units_node.get_children().filter(func(n): return n is Unit)
	check(actual_ally_nodes.size() == expected_allies.size(),
		"Ch%d Units ally count expected=%d actual=%d" % [ch, expected_allies.size(), actual_ally_nodes.size()])
	for node_name: String in expected_allies.keys():
		var entry: Array = expected_allies[node_name]
		var node := units_node.get_node_or_null(node_name) as Unit
		check(node != null, "Ch%d missing Units/%s" % [ch, node_name])
		if node == null:
			continue
		check(node.unit_id == StringName(entry[0]) and scene_cells.has(entry[0]) and entry[1] == null,
			"Ch%d Units/%s must provide the scene position for %s" % [ch, node_name, entry[0]])
		check(node.team == int(entry[3]), "Ch%d Units/%s team mismatch" % [ch, node_name])
		var opts: Dictionary = entry[4] if entry.size() > 4 else {}
		if opts.has("scene_path"):
			check(node.scene_file_path == opts["scene_path"], "Ch%d Units/%s scene mismatch" % [ch, node_name])
		if ch == 0 and entry[0] == "isar":
			check(not node.visible, "Ch0 pre-placed turn-2 reinforcement Isar starts hidden")

	level.free()


func _verify_runtime_positions() -> void:
	var packed := preload("res://scene/level/level_1/level_1.tscn")
	var previous_difficulty := SaveManager.difficulty
	var previous_restore := SaveManager.pending_restore
	SaveManager.pending_restore = {}
	for difficulty in [SaveManagerClass.DIFFICULTY_NORMAL, SaveManagerClass.DIFFICULTY_HARD]:
		SaveManager.difficulty = difficulty
		var level := packed.instantiate()
		level.set_script(QuietChapter)
		var reyn := level.get_node("Units/Reyn") as Unit
		var archer := level.get_node("Units/Enemy/ArcherB") as Unit
		reyn.position += Vector2.DOWN * Global.TILE_SIZE
		archer.position += Vector2.DOWN * Global.TILE_SIZE
		var cells := ROSTER.read_scene_cells(level.get_node("Units"))
		add_child(level)
		var rules: Variant = level.battle_manager.chapter_rules
		check(rules.unit("reyn").cell == cells["reyn"], "%s uses the moved Reyn scene position" % difficulty)
		var hard_archer: Unit = rules.unit("archer_b")
		if difficulty == SaveManagerClass.DIFFICULTY_HARD:
			check(hard_archer != null and hard_archer.cell == cells["archer_b"], "Hard uses the moved scene position for its extra archer")
		else:
			check(hard_archer == null, "Normal does not spawn the hard-only archer")
		level.free()
	SaveManager.pending_restore = previous_restore
	SaveManager.difficulty = previous_difficulty
