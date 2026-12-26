extends "res://tests/test_case.gd"

## P2 integration check against generated native resources, not a second game engine.
## Run build.py on the first_pack example before launching this scene. No saves,
## player slots, or source assets are modified by this test.

const GENERATED := "res://tests/.runtime_saves/content_build/nameless_banner_demo/"
const LEGACY_SWORD := "res://data/items/weapon_iron_sword.tres"
const LEGACY_SKILL := "res://data/skills/lost.tres"
const SAVE_CODEC := preload("res://scripts/save_codec.gd")
var failures := 0

func _ready() -> void:
	# Run after the scene and all project autoloads are ready.
	_run.call_deferred()

func check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		push_error("CONTENT BUILD: " + message)
	else:
		print("PASS: ", message)

func _instantiate_unit(scene: PackedScene) -> Unit:
	var node := scene.instantiate()
	var unit := node as Unit
	if unit == null:
		node.free()
		return null
	add_child(unit)
	return unit

func _finish() -> void:
	if failures == 0:
		print("CONTENT BUILD ALL PASSED")
	else:
		print("CONTENT BUILD FAILED: ", failures)
	quit(0 if failures == 0 else 1)

func _run() -> void:
	var lin_path := GENERATED + "characters/lin.tscn"
	var guard_path := GENERATED + "characters/guard.tscn"
	check(ResourceLoader.exists(lin_path), "generated lin.tscn exists")
	check(ResourceLoader.exists(guard_path), "generated guard.tscn exists")
	if failures:
		_finish()
		return
	var lin_scene := load(lin_path) as PackedScene
	var guard_scene := load(guard_path) as PackedScene
	check(lin_scene != null and guard_scene != null, "Godot loads both generated PackedScenes")
	if failures:
		_finish()
		return
	var lin := _instantiate_unit(lin_scene)
	var guard := _instantiate_unit(guard_scene)
	var guard2 := _instantiate_unit(guard_scene)
	check(lin != null and guard != null and guard2 != null, "generated PackedScenes instantiate as existing Unit class")
	if failures:
		_finish()
		return

	check(lin.unit_id == &"lin" and lin.unit_name == "林", "Lin has authored stable ID and display name")
	check(guard.unit_id == &"guard" and guard.unit_name == "巡卫", "guard has authored stable ID and display name")
	check(guard2.unit_id == guard.unit_id, "repeat template instantiation preserves template unit ID")
	check(lin.lv == 1 and lin.exp == 0 and lin.max_hp == 20 and lin.hp == 20, "Lin begins at authored level and full HP")
	check(lin.str == 6 and lin.mag == 0 and lin.skl == 6 and lin.spd == 7 and lin.def_h == 4 and lin.res == 2 and lin.luk == 3 and lin.con == 6 and lin.move == 5, "Lin's authored stats reach Unit fields")
	check(guard.lv == 1 and guard.max_hp == 17 and guard.hp == 17 and guard.spd == 5 and guard.str == 6 and guard.def_h == 4, "guard's authored stats reach Unit fields")
	check(lin.get_weapon_rank(Weapon.WeaponType.SWORD) == Weapon.WeaponRank.A and guard.get_weapon_rank(Weapon.WeaponType.SWORD) == Weapon.WeaponRank.C, "sword rank caps are correctly mapped")
	check(lin.get_weapon_xp(Weapon.WeaponType.SWORD) == 1 and guard.get_weapon_xp(Weapon.WeaponType.SWORD) == 1, "starting weapon experience is integer-keyed and preserved")
	check(lin.get_weapon_ex(Weapon.WeaponType.SWORD) == Weapon.WeaponRank.E and guard.get_weapon_ex(Weapon.WeaponType.SWORD) == Weapon.WeaponRank.E, "actual weapon rank is E, capped by class/character rank")
	check(lin.class_data is ClassData and guard.class_data is ClassData, "generated Unit refers to real ClassData")
	if lin.class_data == null or guard.class_data == null:
		_finish()
		return
	var cd: ClassData = lin.class_data
	check(cd.resource_path.begins_with(GENERATED) and guard.class_data.resource_path == cd.resource_path, "both templates reference generated class resource")
	check(cd.job_name == "巡路者" and cd.job_info == "保护旅人的步行剑士。", "class name and description mapped")
	check(cd.cap_hp == 40 and cd.cap_str == 20 and cd.cap_mag == 20 and cd.cap_skl == 20 and cd.cap_spd == 20 and cd.cap_def_h == 20 and cd.cap_res == 20 and cd.cap_luk == 20 and cd.cap_con == 20 and cd.cap_move == 10, "all declared class caps preserved")
	check(cd.growths_hp == 75 and cd.growths_str == 40 and cd.growths_mag == 10 and cd.growths_skl == 45 and cd.growths_spd == 45 and cd.growths_def_h == 35 and cd.growths_res == 20 and cd.growths_luk == 40, "all declared class growth rates preserved")
	check(cd.mount_type == ClassData.MountType.FOOT and cd.has_trait(&"swordsman"), "class mount type and trait mapped")
	check(cd.skills.is_empty() and guard.personal_skills.is_empty(), "no undeclared skills injected")

	check(lin.personal_skills.size() == 1, "Lin has exactly one personal skill")
	var resolve: Skill = lin.personal_skills[0] if lin.personal_skills.size() == 1 else null
	check(resolve is Skill, "generated personal skill is native Skill resource")
	if resolve == null:
		_finish()
		return
	check(resolve.skill_id == &"resolve" and resolve.display_name == "坚意" and resolve.trigger == Skill.SkillTrigger.PASSIVE, "stable skill key, name, trigger mapped")
	check(resolve.resource_path.begins_with(GENERATED) and load(resolve.resource_path) == resolve, "generated Skill retains stable resource path and reload identity")
	var encoded_skill: Variant = SAVE_CODEC.encode(resolve)
	var encoded_class: Variant = SAVE_CODEC.encode(cd)
	check(SAVE_CODEC.decode(JSON.parse_string(JSON.stringify(encoded_skill))) == resolve, "native save codec reloads generated Skill from stable resource path")
	check(SAVE_CODEC.decode(JSON.parse_string(JSON.stringify(encoded_class))) == cd, "native save codec reloads generated ClassData from stable resource path")
	check(resolve.hp_threshold_percent == 50 and resolve.get_stat_bonus("def_h") == 2, "skill HP condition and defense bonus preserved")
	check(not lin.get_all_active_skills().has(resolve) and lin.get_effective_def() == 4, "skill inactive at full HP")
	lin.hp = 11
	check(not lin.get_all_active_skills().has(resolve) and lin.get_effective_def() == 4, "skill inactive just above 50% HP")
	lin.hp = 10
	check(lin.get_all_active_skills().has(resolve) and lin.get_effective_def() == 6, "skill active at exactly 50% HP")
	lin.hp = 9
	check(lin.get_all_active_skills().has(resolve) and lin.get_effective_def() == 6, "skill remains active below 50% HP")
	lin.hp = lin.max_hp
	check(not lin.get_all_active_skills().has(resolve), "skill deactivates again after HP recovery")

	var template := load(LEGACY_SWORD) as Weapon
	check(template != null, "legacy sword resource remains loadable")
	check(lin.inventory.size() == 2 and guard.inventory.size() == 1 and guard2.inventory.size() == 1, "inventory declarations and order retained")
	check(lin.current_weapon != null and guard.current_weapon != null and guard2.current_weapon != null, "Unit ready equips usable generated sword without separate rules")
	if template == null or lin.current_weapon == null or guard.current_weapon == null or guard2.current_weapon == null or lin.inventory.size() != 2 or guard.inventory.size() != 1 or guard2.inventory.size() != 1:
		_finish()
		return
	check(lin.inventory[0] == lin.current_weapon and guard.inventory[0] == guard.current_weapon and guard2.inventory[0] == guard2.current_weapon, "equipment reference is the same instance as its backpack entry")
	check(lin.current_weapon.item_id == &"iron_sword" and lin.inventory[1].item_id == &"vulnerary", "aliases resolve to existing native items with stable IDs")
	check(lin.can_equip(lin.current_weapon) and guard.can_equip(guard.current_weapon), "existing Unit equipment qualification works")
	check(guard.current_weapon != guard2.current_weapon and guard.current_weapon != lin.current_weapon and guard.current_weapon != template, "all weapon templates duplicated into distinct Unit inventories")
	var start_durability := template.durability
	check(start_durability == 46 and guard.current_weapon.durability == start_durability and guard2.current_weapon.durability == start_durability, "all swords begin with native template durability")
	guard.consume_weapon_durability()
	check(guard.current_weapon.durability == start_durability - 1 and guard2.current_weapon.durability == start_durability and lin.current_weapon.durability == start_durability and template.durability == start_durability, "real weapon-use path changes only one sword instance, not the other unit or template")

	lin.team = 0
	guard.team = 1
	lin.cell = Vector2i(1, 1)
	guard.cell = Vector2i(2, 1)
	check(BattleCalculator.can_attack_with(lin, lin.current_weapon) and BattleCalculator.can_attack(lin, guard), "native calculator accepts generated adjacent attacker, weapon, and hostile target")
	check(BattleCalculator.calculate_damage(lin, guard) == 7, "native BattleCalculator damage: STR 6 + iron sword 5 - DEF 4 = 7")
	check(BattleCalculator.calculate_damage(guard, lin) == 7, "full-HP Lin takes native baseline damage 7")
	lin.hp = 10
	check(BattleCalculator.calculate_damage(guard, lin) == 5, "at HP threshold native damage decreases by generated skill bonus to 5")
	lin.hp = lin.max_hp

	var legacy := load(LEGACY_SKILL) as Skill
	check(legacy != null and legacy.skill_id == &"lost" and legacy.min_range_delta == -1 and legacy.max_range_delta == -1, "original Lost skill still loads with historical ID/range effects")
	check(not FileAccess.file_exists("res://data/skills/resolve.tres"), "new skill is not emitted into legacy skill library")
	# Remove test-only nodes before engine shutdown. No runtime data is persisted.
	lin.queue_free()
	guard.queue_free()
	guard2.queue_free()
	await get_tree().process_frame
	_finish()
