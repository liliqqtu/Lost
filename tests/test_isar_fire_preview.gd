extends "res://tests/test_case.gd"

const PREVIEW := preload("res://tests/brigand_battle_preview.tscn")
const START_HP := 30
const FIRE_DAMAGE := 6
const TIMEOUT_MS := 6000

var _failures := 0


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	var preview = PREVIEW.instantiate()
	add_child(preview)
	if not await _wait_until_ready(preview):
		_check(false, "Battle preview did not start")
		quit(1)
		return

	var battle = preview._battle
	var pan: Node2D = battle.battle_camera
	if pan == null:
		_check(false, "Preview camera pivot is missing")
		quit(1)
		return

	await _check_fire(preview, battle, pan, false)
	await _check_fire(preview, battle, pan, true)
	_press(preview, KEY_1)
	_check(preview._busy, "Key 1 must still launch the Brigand attack")
	_check(await _wait_until_ready(preview), "Brigand attack did not end")
	_check(battle.enemy_unit == preview._attacker and battle.player_display_hp == START_HP - FIRE_DAMAGE,
		"Brigand mode did not return after the Fire previews")
	_check(pan.position.is_zero_approx() and is_equal_approx(battle.player_terrain.position.x, 40.0)
		and is_equal_approx(battle.enemy_terrain.position.x, -40.0), "Brigand mode retained the ranged camera layout")
	quit(0 if _failures == 0 else 1)


func _check_fire(preview, battle, pan: Node2D, ranged: bool) -> void:
	var background_position: Vector2 = battle.back_ground.global_position
	var hud_position: Vector2 = battle.battle_screen.global_position
	var hit_pan: Array[float] = []
	var damage_sample := func(hp: float):
		if is_equal_approx(hp, float(START_HP - FIRE_DAMAGE)):
			hit_pan.append(pan.position.x)
	battle.enemy_health_bar.value_changed.connect(damage_sample)

	_press(preview, KEY_4 if ranged else KEY_3)
	_check(preview._busy, "Fire key did not launch the preview")
	var first_pan := pan.position.x
	var nearest_pan := first_pan
	var furthest_pan := first_pan
	var caster_framed_before_fire := false
	var saw_fire := false
	var background_and_hud_fixed := true
	var deadline := Time.get_ticks_msec() + TIMEOUT_MS
	while preview._busy and Time.get_ticks_msec() < deadline:
		await get_tree().process_frame
		nearest_pan = minf(nearest_pan, pan.position.x)
		furthest_pan = maxf(furthest_pan, pan.position.x)
		caster_framed_before_fire = caster_framed_before_fire or (not saw_fire and pan.position.x < 0.0)
		saw_fire = saw_fire or (battle.magic_anim.visible and battle.magic_anim.animation == &"fire")
		background_and_hud_fixed = background_and_hud_fixed \
			and battle.back_ground.global_position.is_equal_approx(background_position) \
			and battle.battle_screen.global_position.is_equal_approx(hud_position)
	battle.enemy_health_bar.value_changed.disconnect(damage_sample)

	var label := "Two-tile Fire" if ranged else "One-tile Fire"
	var difference: Vector2i = battle.player_unit.cell - battle.enemy_unit.cell
	_check(not preview._busy, label + " did not end")
	_check(battle.player_unit == preview._isar and absi(difference.x) + absi(difference.y) == (2 if ranged else 1),
		label + " did not use the correct caster and range")
	_check(saw_fire and not battle.magic_anim.visible, label + " did not play and clear the Fire effect")
	_check(background_and_hud_fixed, label + " moved the background or HUD")
	_check(hit_pan.size() == 1 and battle.enemy_display_hp == START_HP - FIRE_DAMAGE
		and battle.enemy_unit.hp == START_HP, label + " did not apply exactly one visible hit")
	if ranged:
		_check(caster_framed_before_fire and first_pan < 0.0 and furthest_pan > 0.0,
			label + " did not move from caster to target")
		_check(hit_pan.size() == 1 and hit_pan[0] > 0.0, label + " applied damage before the target was in view")
		_check(is_equal_approx(pan.position.x, first_pan), label + " did not return to the caster")
		_check(battle.player_terrain.position.x > 40.0 and battle.enemy_terrain.position.x < -40.0,
			label + " did not spread the two sides apart")
	else:
		_check(is_zero_approx(nearest_pan) and is_zero_approx(furthest_pan) and pan.position.is_zero_approx(),
			label + " moved the camera")
		_check(is_equal_approx(battle.player_terrain.position.x, 40.0)
			and is_equal_approx(battle.enemy_terrain.position.x, -40.0), label + " moved the terrain")
	print("%s preview: pan %.1f to %.1f, returned to %.1f, display HP %d" %
		[label, nearest_pan, furthest_pan, pan.position.x, battle.enemy_display_hp])


func _press(preview, key: int) -> void:
	var event := InputEventKey.new()
	event.keycode = key
	event.pressed = true
	preview._unhandled_key_input(event)


func _wait_until_ready(preview) -> bool:
	var deadline := Time.get_ticks_msec() + TIMEOUT_MS
	while preview._busy and Time.get_ticks_msec() < deadline:
		await get_tree().process_frame
	return not preview._busy


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		push_error(message)
