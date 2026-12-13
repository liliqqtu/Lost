extends "res://tests/test_case.gd"

const ENEMY_DIR := "res://scene/character/units/enemy/"

const CLASS_KEYS: Array[String] = [
	"archer_f", "archer_m", "assassin_f", "assassin_m", "bard_m",
	"berserker_f", "berserker_m", "bishop_f", "bishop_m", "brigand_m",
	"cavalier_f", "cavalier_m", "cleric_f", "dancer_f", "druid_f",
	"druid_m", "falcon_knight_f", "fighter_f", "fighter_m", "general_f",
	"general_m", "great_knight_f", "great_knight_m", "hero_f", "hero_m",
	"knight_f", "knight_m", "mage_f", "mage_m", "mage_knight_f",
	"mage_knight_m", "manakete_f", "mercenary_m", "monk_f", "monk_m",
	"myrmidon_f", "myrmidon_m", "nomad_f", "nomad_trooper_f", "paladin_f",
	"paladin_m", "pegasus_knight_f", "pirate_f", "pirate_m", "priest_m",
	"ranger_f", "ranger_m", "rogue_f", "rogue_m", "sage_f",
	"sage_m", "shaman_f", "shaman_m", "sniper_f", "sniper_m",
	"soldier_f", "soldier_m", "summoner_m", "swordmaster_f", "swordmaster_m",
	"thief_f", "thief_m", "troubadour_f", "valkyrie_f", "warrior_f",
	"warrior_m", "wyvern_knight_m", "wyvern_lord_f", "wyvern_lord_m", "wyvern_rider_f",
	"wyvern_rider_m",
	"revenant", "entombed", "bonewalker", "wight", "bael", "elder_bael",
	"mauthe_doog", "gwyllgi", "tarvos", "maelduin", "gargoyle", "deathgoyle",
	"mogall", "arch_mogall", "cyclops", "gorgon", "gorgon_egg",
	"dracozombie", "demon_king", "phantom"
]

func _ready() -> void:
	print("--- Running Test: All Class Scenes Verification ---")
	var verified_count := 0
	var failed_count := 0

	for key in CLASS_KEYS:
		var scene_path := ENEMY_DIR + key + ".tscn"
		var scene := load(scene_path) as PackedScene
		if scene == null:
			push_error("FAILED: Could not load scene: %s" % scene_path)
			failed_count += 1
			continue

		var actor := scene.instantiate() as Unit
		if actor == null:
			push_error("FAILED: Could not instantiate Unit from: %s" % scene_path)
			failed_count += 1
			continue

		# 1. 校验 ClassData 与 Class Card
		if actor.class_data == null:
			push_error("FAILED: Missing class_data in %s" % scene_path)
			failed_count += 1
		elif actor.class_data.class_card == null:
			push_error("FAILED: Missing class_card in class_data of %s" % scene_path)
			failed_count += 1

		# 2. 校验战斗动画 SpriteFrames
		if actor.battle_frames == null:
			push_error("FAILED: Missing battle_frames in %s" % scene_path)
			failed_count += 1

		# 3. 校验地图精灵 MapSprite2D 与动画帧
		var map_sprite := actor.get_node_or_null("MapSprite2D") as AnimatedSprite2D
		if map_sprite == null:
			push_error("FAILED: Missing MapSprite2D node in %s" % scene_path)
			failed_count += 1
		elif map_sprite.sprite_frames == null:
			push_error("FAILED: Missing sprite_frames on MapSprite2D in %s" % scene_path)
			failed_count += 1
		else:
			var frames := map_sprite.sprite_frames
			for anim in [&"idle", &"idle_selected", &"move_down", &"move_left", &"move_up"]:
				if not frames.has_animation(anim):
					push_error("FAILED: MapSprite2D missing '%s' anim in %s" % [String(anim), scene_path])
					failed_count += 1

		# 4. 校验 HP 条节点
		var hp_node := actor.get_node_or_null("hp")
		if hp_node == null or not (hp_node is ProgressBar):
			push_error("FAILED: Missing ProgressBar hp node in %s" % scene_path)
			failed_count += 1

		actor.free()
		verified_count += 1

	# Also verify ungendered shortcuts exist
	var ungendered_checks := ["archer", "cavalier", "fighter", "knight", "mage", "myrmidon", "paladin", "soldier", "thief"]
	for ukey in ungendered_checks:
		var upath: String = ENEMY_DIR + ukey + ".tscn"
		if not FileAccess.file_exists(upath):
			push_error("FAILED: Missing shortcut scene: %s" % upath)
			failed_count += 1

	print("Summary: %d class scenes verified, %d failed." % [verified_count, failed_count])
	if failed_count > 0:
		push_error("TEST FAILED with %d errors" % failed_count)
		quit(1)
	else:
		print("--- Test Passed: All %d class scenes, class data, class cards, and map sprites verified successfully! ---" % verified_count)
		quit(0)
