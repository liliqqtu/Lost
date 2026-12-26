class_name BattleAnimationFX
extends RefCounted

const Actions = preload("res://scripts/battle_animation_actions.gd")
const MAP_FX := preload("res://scripts/map_combat_fx.gd")
const COMBAT_AUDIO := preload("res://scripts/combat_audio.gd")
const ACTION_AUDIO := preload("res://scene/ui/battle_action_audio.gd")


## 战斗画面附加特效与辅助特写（自 battle_animation.gd 分包，严格保持单文件 500 行以内）：
## 负责受击特效、Boss 击破、战后经验与升级、法杖治愈与跳舞再动特写。

const EXP_BOX_SCENE := preload("res://scene/ui/exp_box.tscn")
const GRADE_UP_SCENE := preload("res://scene/ui/grade_up.tscn")

const EXP_FILL_PER_POINT := 0.04
const EXP_FILL_MIN := 0.3
const EXP_FILL_MAX := 1.2
const EXP_STAY := 0.3
const HIT_SHAKE_STEP := 0.025
const HIT_SHAKE_OFFSETS := [Vector2(2, 0), Vector2(-2, 1), Vector2(1, 0), Vector2(-1, 0), Vector2.ZERO]
const HIT_SPARK_DURATION := 0.18
const CRITICAL_SPARK_DURATION := 0.26
const HIT_SPARK_HOLD := 0.025
const HIT_SPARK_FLIGHTS := [
	Vector2(-37, -28), Vector2(34, -31),
	Vector2(-52, -3), Vector2(49, 2),
	Vector2(-39, 25), Vector2(40, 27),
]
const HIT_SPARK_SHAPE := [
	Vector2(-5, 0), Vector2(-3, -1), Vector2(2, -1),
	Vector2(4, 0), Vector2(2, 1), Vector2(-3, 1),
]
const CRITICAL_SPARK_SHAPE := [
	Vector2(-9, 0), Vector2(-5, -3), Vector2(3, -3), Vector2(8, -1),
	Vector2(8, 1), Vector2(3, 3), Vector2(-5, 3),
]

var _exp_box: Control = null
var _grade_up: Control = null
var _hit_shake_tween: Tween
var _hit_sparks: Node2D


## 使用整数像素移动交战区域，末帧回到场景原点。
func play_hit_shake(battlefield: Node2D) -> void:
	reset_hit_shake(battlefield)
	battlefield.position = HIT_SHAKE_OFFSETS[0]
	_hit_shake_tween = battlefield.create_tween()
	for i in range(1, HIT_SHAKE_OFFSETS.size()):
		_hit_shake_tween.tween_interval(HIT_SHAKE_STEP)
		_hit_shake_tween.tween_callback(battlefield.set_position.bind(HIT_SHAKE_OFFSETS[i]))


func reset_hit_shake(battlefield: Node2D) -> void:
	if _hit_shake_tween != null and _hit_shake_tween.is_valid():
		_hit_shake_tween.kill()
	_hit_shake_tween = null
	battlefield.position = Vector2.ZERO


## 白芒从受击点飞出。锚点缩放应用到每道白芒的形状，轨迹以战斗画面像素计算。
func play_hit_sparks(anchor: Marker2D, critical := false) -> void:
	clear_hit_sparks()
	_hit_sparks = Node2D.new()
	_hit_sparks.name = "HitSparks"
	_hit_sparks.position = anchor.position
	_hit_sparks.rotation = anchor.rotation
	anchor.get_parent().add_child(_hit_sparks)

	var duration := CRITICAL_SPARK_DURATION if critical else HIT_SPARK_DURATION
	var shape := PackedVector2Array(CRITICAL_SPARK_SHAPE if critical else HIT_SPARK_SHAPE)
	var tween := _hit_sparks.create_tween().set_parallel()
	for end_position: Vector2 in HIT_SPARK_FLIGHTS:
		var spark := Polygon2D.new()
		spark.polygon = shape
		spark.color = Color.WHITE
		spark.scale = anchor.scale.abs()
		spark.rotation = end_position.angle()
		_hit_sparks.add_child(spark)
		tween.tween_property(spark, "position", end_position, duration) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)

	tween.tween_property(_hit_sparks, "modulate:a", 0.0, duration - HIT_SPARK_HOLD) \
		.set_delay(HIT_SPARK_HOLD)
	tween.chain().tween_callback(_hit_sparks.queue_free)


func clear_hit_sparks() -> void:
	if is_instance_valid(_hit_sparks):
		_hit_sparks.hide()
		_hit_sparks.queue_free()
	_hit_sparks = null


func show_skill_caption(parent: Node2D, sprite: Node2D, caption: String, color: Color) -> void:
	var position := sprite.global_position - Vector2(0, 24)
	await MAP_FX.float_text(parent, position, caption, color)


## 挂载全屏 UI 覆盖层到 CanvasLayer
func attach_overlay(parent: Node2D, node: Control) -> void:
	if parent.get_parent() != null:
		parent.get_parent().add_child(node)
	else:
		parent.add_child(node)


## 战后经验条演出：经验从 old_exp 填到 new_exp（按 mod 100 显示）
func show_exp(parent: Node2D, old_exp: int, new_exp: int) -> void:
	if _exp_box == null:
		_exp_box = EXP_BOX_SCENE.instantiate()
		attach_overlay(parent, _exp_box)
	_exp_box.visible = true
	var bar: TextureProgressBar = _exp_box.get_node("ExpBar")
	var label: Label = _exp_box.get_node("Exp")
	var old_v := old_exp % 100
	var new_v := new_exp % 100
	if new_exp >= 100 or new_v < old_v:
		new_v = 100
	bar.max_value = 100
	bar.value = old_v
	label.text = str(old_v)
	var fill_time := clampf((new_v - old_v) * EXP_FILL_PER_POINT, EXP_FILL_MIN, EXP_FILL_MAX)
	var tween := parent.create_tween()
	tween.tween_method(func(val: float):
		if _exp_box != null:
			var displayed := str(int(val))
			if label.text != displayed:
				AudioManager.play_se(AudioCatalog.SE_EXP_TICK, 0.0, 0.09, -12.0)
			bar.value = val
			label.text = displayed, float(old_v), float(new_v), fill_time)
	await tween.finished
	await parent.get_tree().create_timer(EXP_STAY).timeout
	_exp_box.visible = false


## 升级演出：加载 grade_up 场景显示加点动画
func show_level_up(parent: Node2D, unit: Unit, gains: Dictionary) -> void:
	if _grade_up == null:
		_grade_up = GRADE_UP_SCENE.instantiate()
		attach_overlay(parent, _grade_up)
	await _grade_up.play_for(unit, gains)


## Boss 专属消灭/击破动画演出：剧烈震颤、持续明灭白光、红白交替、最后化为光芒消散
func play_boss_defeat_fx(parent: Node2D, sprite: AnimatedSprite2D) -> void:
	if sprite == null:
		return
	var orig_pos := sprite.position
	var mat := sprite.material as ShaderMaterial

	for i in range(14):
		sprite.position = orig_pos + Vector2(randf_range(-3.0, 3.0), randf_range(-1.5, 1.5))
		if mat != null:
			mat.set_shader_parameter("flash_amount", 1.0 if (i % 2 == 0) else 0.0)
		await parent.get_tree().create_timer(0.04).timeout

	sprite.position = orig_pos
	if mat != null:
		mat.set_shader_parameter("flash_amount", 0.0)

	var tween := parent.create_tween()
	tween.set_parallel(true)
	tween.tween_property(sprite, "modulate:a", 0.0, 0.7)
	tween.tween_property(sprite, "scale", sprite.scale * Vector2(1.15, 0.85), 0.7)
	await tween.finished
	sprite.visible = false
	sprite.scale = Vector2.ONE
	await parent.get_tree().create_timer(0.3).timeout


## 播放法杖治愈特写（神职人员举杖施法 -> 治愈光环升腾 -> 同伴生命回复）
func play_staff_heal(ba: Node2D, caster: Unit, target: Unit, staff: Weapon, heal_amount: int,
		caster_terrain := "", target_terrain := "") -> void:
	ba.player_unit = caster
	ba.enemy_unit = target
	ba.player_display_hp = caster.hp
	ba.enemy_display_hp = target.hp
	ba.position = ba.get_viewport().get_visible_rect().size / 2.0
	ba.modulate = Color.WHITE
	ba.visible = true

	ba._fill_side(caster, [], true)
	ba._fill_side(target, [], false)
	ba._setup_palette(ba.player_anim, caster.team)
	ba._setup_palette(ba.enemy_anim, target.team)

	var bg_t := target_terrain if not target_terrain.is_empty() else caster_terrain
	var bg_cell := target.cell if not target_terrain.is_empty() else caster.cell
	var pres: Node = ba.get("presentation")
	var stage_template: String = pres.resolve_template(bg_t, bg_cell) if (is_instance_valid(pres) and pres.can_enter(bg_t, bg_cell)) else ""
	if ba.has_method("prepare_weather_stage"):
		ba.prepare_weather_stage(bg_t, caster_terrain, target_terrain, stage_template)
	else:
		ba.back_ground.texture = ba.DEFAULT_BG
		ba.player_terrain.texture = ba.DEFAULT_TERRAIN
		ba.enemy_terrain.texture = ba.DEFAULT_TERRAIN
	await ba.enter_stage(bg_t, bg_cell)

	# 1. 播放举杖动作及对应的准备音效。
	var action := Actions.resolve(ba.player_anim.sprite_frames, "staff")
	if action == &"":
		action = Actions.resolve(ba.player_anim.sprite_frames, "magic_start")
	if action != &"":
		ba.player_anim.play(action)
		ba.player_anim.set_frame_and_progress(0, 0.0)
		ACTION_AUDIO.play(ba.action_audio_player, ba.player_anim)

	COMBAT_AUDIO.play_staff(staff)
	# 2. 目标处播放治愈光效（目标在右侧，需水平翻转对齐目标同伴脚下）
	if ba.magic_anim.sprite_frames != null and ba.magic_anim.sprite_frames.has_animation(&"heal"):
		ba.magic_anim.animation = &"heal"
		ba.magic_anim.frame = 0
		ba.magic_anim.flip_h = true
		ba.magic_anim.visible = true
		ba.magic_anim.play()
		await ba.get_tree().create_timer(0.35).timeout

	# 3. 目标血量增长与受击闪白明灭
	if heal_amount > 0:
		AudioManager.play_se(AudioCatalog.SE_HP_RECOVERY)
	var new_hp := mini(target.hp + heal_amount, target.max_hp)
	ba._set_display_hp(target, new_hp)
	ba._flash_white(ba.enemy_anim, 2)

	if ba.magic_anim.visible and ba.magic_anim.is_playing():
		await ba.magic_anim.animation_finished
	ba.magic_anim.visible = false
	ba.magic_anim.flip_h = false

	if ba.player_anim.is_playing() and not ba.player_anim.sprite_frames.get_animation_loop(ba.player_anim.animation):
		await ba.player_anim.animation_finished
	Actions.restore_idle(ba.player_anim, caster)
	await ba.get_tree().create_timer(0.2).timeout


## 播放舞者/诗人跳舞再动特写（舞姿翩跹 -> 灵光微闪 -> 唤醒同伴再次行动）
func play_dance_refresh(ba: Node2D, dancer: Unit, target: Unit, _action_label: String,
		dancer_terrain := "", target_terrain := "") -> void:
	ba.player_unit = dancer
	ba.enemy_unit = target
	ba.player_display_hp = dancer.hp
	ba.enemy_display_hp = target.hp
	ba.position = ba.get_viewport().get_visible_rect().size / 2.0
	ba.modulate = Color.WHITE
	ba.visible = true

	ba._fill_side(dancer, [], true)
	ba._fill_side(target, [], false)
	ba._setup_palette(ba.player_anim, dancer.team)
	ba._setup_palette(ba.enemy_anim, target.team)

	var bg_t := target_terrain if not target_terrain.is_empty() else dancer_terrain
	var bg_cell := target.cell if not target_terrain.is_empty() else dancer.cell
	var pres: Node = ba.get("presentation")
	var stage_template: String = pres.resolve_template(bg_t, bg_cell) if (is_instance_valid(pres) and pres.can_enter(bg_t, bg_cell)) else ""
	if ba.has_method("prepare_weather_stage"):
		ba.prepare_weather_stage(bg_t, dancer_terrain, target_terrain, stage_template)
	else:
		ba.back_ground.texture = ba.DEFAULT_BG
		ba.player_terrain.texture = ba.DEFAULT_TERRAIN
		ba.enemy_terrain.texture = ba.DEFAULT_TERRAIN
	await ba.enter_stage(bg_t, bg_cell)

	var frames: SpriteFrames = ba.player_anim.sprite_frames
	var action := Actions.resolve(frames, "refresh")
	if action == &"":
		for legacy_name in ["dance", "play"]:
			action = Actions.resolve(frames, legacy_name)
			if action != &"":
				break
	if action != &"":
		ba.player_anim.play(action)
		ba.player_anim.set_frame_and_progress(0, 0.0)
	if action == &"" or not ACTION_AUDIO.play(ba.action_audio_player, ba.player_anim):
		AudioManager.play_se(AudioCatalog.SE_DANCE)

	ba._flash_white(ba.enemy_anim, 2)

	if ba.player_anim.is_playing() and not ba.player_anim.sprite_frames.get_animation_loop(ba.player_anim.animation):
		await ba.player_anim.animation_finished
	Actions.restore_idle(ba.player_anim, dancer)
	await ba.get_tree().create_timer(0.2).timeout
