extends "res://tests/test_case.gd"

const PREVIEW := preload("res://tests/brigand_battle_preview.tscn")
const TIMEOUT_MS := 12000


## 等预览进树后再模拟按键。
func _ready() -> void:
	_run.call_deferred()


## 两个方向各播一次，再慢放重播佣兵闪避。
func _run() -> void:
	var preview = PREVIEW.instantiate()
	add_child(preview)
	if not await _wait_until_ready(preview):
		push_error("山贼预览未完成开场")
		quit(1)
		return
	var battle: Node2D = preview._battle
	var mercenary: AnimatedSprite2D = battle.player_anim
	var brigand: AnimatedSprite2D = battle.enemy_anim
	var mercenary_ok := await _check_dodge(preview, mercenary, KEY_Q, &"sword_dodge", &"sword_idle", "Sword_082.png")
	var brigand_ok := await _check_dodge(preview, brigand, KEY_W, &"axe_dodge", &"axe_idle", "Axe_028.png")
	var replay_ok := await _check_dodge(preview, mercenary, KEY_Q, &"sword_dodge", &"sword_idle", "Sword_082.png", true)
	quit(0 if mercenary_ok and brigand_ok and replay_ok else 1)


## 从完成信号读取最后一帧，核对出场角色、素材、速度和回待机。
func _check_dodge(preview: Node, sprite: AnimatedSprite2D, key: int, action: StringName,
		idle: StringName, last_frame: String, slow_motion := false) -> bool:
	var result := [false]
	var expected_speed := 0.25 if slow_motion else 1.0
	var previous_speed := sprite.speed_scale
	var capture_tail := func():
		if sprite.animation == action:
			var texture := sprite.sprite_frames.get_frame_texture(action, sprite.frame)
			result[0] = texture.resource_path.get_file() == last_frame \
				and sprite.frame == 4 \
				and is_equal_approx(sprite.sprite_frames.get_frame_duration(action, sprite.frame), 1.0) \
				and is_equal_approx(sprite.speed_scale, expected_speed)
	sprite.animation_finished.connect(capture_tail)
	var event := InputEventKey.new()
	event.keycode = key
	event.pressed = true
	event.shift_pressed = slow_motion
	preview._unhandled_key_input(event)
	var started: bool = preview._busy
	var done := await _wait_until_ready(preview)
	sprite.animation_finished.disconnect(capture_tail)
	var battle: Node2D = preview._battle
	var passed: bool = started and done and result[0] and sprite.animation == idle \
		and is_equal_approx(sprite.speed_scale, previous_speed) \
		and battle.player_display_hp == 30 and battle.enemy_display_hp == 30
	var message := "%s → %s（%s 倍速）" % [action, last_frame, expected_speed]
	if passed:
		print(message)
	else:
		push_error("闪避预览失败 " + message)
	return passed


## 等待这一场播放完成，保留超时以便暴露播放卡住的问题。
func _wait_until_ready(preview: Node) -> bool:
	var deadline := Time.get_ticks_msec() + TIMEOUT_MS
	while preview._busy and Time.get_ticks_msec() < deadline:
		await get_tree().process_frame
	return not preview._busy
