extends "res://tests/test_case.gd"

const PREVIEW := preload("res://tests/brigand_battle_preview.tscn")
const TIMEOUT_MS := 6000
const TARGET_OFFSET := 38.0
const EXPECTED_HP := 24
const CASES := [
	{"key": KEY_5, "weapon": &"physic", "actions": [&"staff"], "initial_hp": 18},
	{"key": KEY_6, "weapon": &"iron_bow", "actions": [&"bow_ranged", &"bow"], "initial_hp": 30,
		"projectile": &"arrow", "scale": 0.55},
	{"key": KEY_7, "weapon": &"hand_axe", "actions": [&"axe_ranged"], "initial_hp": 30,
		"projectile": &"hand_axe", "scale": 1.0},
	{"key": KEY_8, "weapon": &"javelin", "actions": [&"lance_ranged"], "initial_hp": 30,
		"projectile": &"javelin", "scale": 0.7},
	{"key": KEY_9, "weapon": &"hand_axe", "actions": [&"axe_ranged_crit"], "initial_hp": 30,
		"projectile": &"hand_axe", "scale": 1.0, "expected_hp": 12},
]

var _failures := 0


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	var preview = PREVIEW.instantiate()
	preview.ranged_target_offset = TARGET_OFFSET
	add_child(preview)
	var deadline := Time.get_ticks_msec() + TIMEOUT_MS
	while preview._busy and Time.get_ticks_msec() < deadline:
		await get_tree().process_frame
	if preview._busy:
		_check(false, "Battle preview did not start")
		quit(1)
		return

	var battle = preview._battle
	var pan: Node2D = battle.battle_camera
	if pan == null:
		_check(false, "Preview camera pivot is missing")
		quit(1)
		return

	for entry: Dictionary in CASES:
		await _check_ranged_action(preview, battle, pan, entry)
	quit(0 if _failures == 0 else 1)


func _check_ranged_action(preview, battle, pan: Node2D, entry: Dictionary) -> void:
	var label := String(entry.weapon)
	var expected_hp: int = entry.get("expected_hp", EXPECTED_HP)
	var is_heal: bool = entry.initial_hp < expected_hp
	var background_position: Vector2 = battle.back_ground.global_position
	var hud_position: Vector2 = battle.battle_screen.global_position
	var hp_updates: Array[float] = []
	var resolve_pan: Array[float] = []
	var counter_pan: Array[float] = []
	var track_hp := func(hp: float):
		hp_updates.append(hp)
		if is_equal_approx(hp, float(expected_hp)):
			resolve_pan.append(pan.position.x)
	battle.enemy_health_bar.value_changed.connect(track_hp)
	var track_counter := func(hp: float):
		if is_equal_approx(hp, float(EXPECTED_HP)):
			counter_pan.append(pan.position.x)
	battle.player_health_bar.value_changed.connect(track_counter)

	var event := InputEventKey.new()
	event.keycode = entry.key
	event.pressed = true
	preview._unhandled_key_input(event)
	_check(preview._busy, label + " key did not start its preview")
	var start_pan := -24.0
	var furthest_pan := start_pan
	var saw_action := false
	var saw_heal := false
	var projectile_sides: Dictionary[bool, bool]
	var projectile_scale_ok := true
	var peak_axe_trails := 0
	var overlays_stayed_fixed := true
	var deadline := Time.get_ticks_msec() + TIMEOUT_MS
	while preview._busy and Time.get_ticks_msec() < deadline:
		await get_tree().process_frame
		furthest_pan = maxf(furthest_pan, pan.position.x)
		saw_action = saw_action or battle.player_anim.animation in entry.actions
		saw_heal = saw_heal or (battle.magic_anim.visible and battle.magic_anim.animation == &"heal")
		var shot: AnimatedSprite2D = battle.battlefield.get_node_or_null("ProjectileFlight/RangedProjectile")
		if shot != null and shot.visible:
			projectile_sides[shot.flip_h] = true
			projectile_scale_ok = projectile_scale_ok and shot.animation == entry.projectile \
				and shot.scale.is_equal_approx(Vector2.ONE * float(entry.scale))
			if shot.animation == &"hand_axe":
				peak_axe_trails = maxi(peak_axe_trails, shot.get_parent().get_child_count() - 1)
		overlays_stayed_fixed = overlays_stayed_fixed \
			and battle.back_ground.global_position.is_equal_approx(background_position) \
			and battle.battle_screen.global_position.is_equal_approx(hud_position)
	battle.enemy_health_bar.value_changed.disconnect(track_hp)
	battle.player_health_bar.value_changed.disconnect(track_counter)

	var current_weapon: Weapon = battle.player_unit.current_weapon
	var difference: Vector2i = battle.player_unit.cell - battle.enemy_unit.cell
	_check(not preview._busy, label + " preview did not end")
	_check(current_weapon != null and current_weapon.item_id == entry.weapon, label + " selected the wrong weapon")
	_check(absi(difference.x) + absi(difference.y) == 2, label + " did not use two-grid spacing")
	_check(saw_action, label + " did not play its ranged actor animation")
	_check(saw_heal == is_heal and not battle.magic_anim.visible, label + " heal effect was incorrect")
	if is_heal:
		_check(projectile_sides.is_empty(), label + " spawned a physical projectile")
	else:
		_check(projectile_sides.size() == 2 and projectile_scale_ok, label + " did not use the correct mirrored projectile")
		_check(counter_pan.size() == 1 and counter_pan[0] < 0.0 and battle.player_display_hp == EXPECTED_HP,
			label + " did not resolve its counter on the player side")
		if entry.projectile == &"hand_axe":
			_check(peak_axe_trails > 0 and peak_axe_trails <= 3,
				"Expected one to three simultaneous hand axe afterimages, saw %d" % peak_axe_trails)
			print("Hand axe afterimages at peak: ", peak_axe_trails)
	_check(overlays_stayed_fixed, label + " moved the background or HUD")
	_check(is_equal_approx(battle.enemy_terrain.position.x, -40.0 - TARGET_OFFSET)
		and is_equal_approx(battle.player_terrain.position.x, 82.0), label + " applied target offset to the wrong side")
	_check(battle.enemy_unit.hp == entry.initial_hp and battle.enemy_display_hp == expected_hp
		and resolve_pan.size() == 1 and hp_updates.back() == float(expected_hp),
		label + " did not resolve one displayed HP change")
	_check(start_pan < 0.0 and furthest_pan > 0.0 and resolve_pan.size() == 1 and resolve_pan[0] > 0.0,
		label + " did not frame the recipient for resolution")
	_check(is_equal_approx(pan.position.x, start_pan), label + " did not return to the caster")
	print("%s two-grid preview: pan %.1f to %.1f, returned %.1f, display HP %d" %
		[label, start_pan, furthest_pan, pan.position.x, battle.enemy_display_hp])


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		push_error(message)
