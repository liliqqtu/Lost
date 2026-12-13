extends Node

## 交互预览近战与远程战斗特写（含镜像远程反击），M 切换战斗音乐。

const COMBAT_AUDIO := preload("res://scripts/combat_audio.gd")
const TARGET_FRAMES := preload("res://data/battle_animation_tres/Mercenary_M_frames.tres")
const TARGET_WEAPON := preload("res://data/items/fe8/iron_sword.tres")
const ISAR_FRAMES := preload("res://data/battle_animation_tres/Isar.tres")
const FIRE := preload("res://data/items/weapon_fire.tres")
const PRIEST_FRAMES := preload("res://data/battle_animation_tres/Priest_M_frames.tres")
const PHYSIC := preload("res://data/items/fe8/physic.tres")
const RANGED_ATTACKS := {
	KEY_6: {
		"name": "弓箭手",
		"frames": preload("res://data/battle_animation_tres/Archer_M_frames.tres"),
		"weapon": preload("res://data/items/fe8/iron_bow.tres"),
		"speed": 0.6,
	},
	KEY_7: {
		"name": "山贼",
		"frames": preload("res://data/battle_animation_tres/Brigand_M_frames.tres"),
		"weapon": preload("res://data/items/fe8/hand_axe.tres"),
		"speed": 1.0,
	},
	KEY_8: {
		"name": "士兵",
		"frames": preload("res://data/battle_animation_tres/Soldier_M_frames.tres"),
		"weapon": preload("res://data/items/fe8/javelin.tres"),
		"speed": 1.0,
	},
}
const DAMAGE := 6
const FAR_ATTACKER_OFFSET := 42.0
const FAR_PAN_OFFSET := 24.0
const FIRE_PAN_START_FRAME := 6.0
const FIRE_PAN_END_FRAME := 13.0
const STAFF_PAN_TIME := 0.24
const CAMERA_RETURN_TIME := 0.28

@export var attacker_name := "山贼"
@export var attacker_frames: SpriteFrames = preload("res://data/battle_animation_tres/Brigand_M_frames.tres")
@export var attacker_weapon: Weapon = preload("res://data/items/fe8/iron_axe.tres")

## 远程预览中左侧单位向外移出的距离。
@export_range(0.0, 70.0, 1.0, "suffix:px") var ranged_target_offset := FAR_ATTACKER_OFFSET

var _attacker: Unit
var _target: Unit
var _isar: Unit
var _isar_mirror: Unit
var _spell_target: Unit
var _staff_caster: Unit
var _staff_target: Unit
var _ranged_attackers: Dictionary[int, Unit]
var _ranged_mirrors: Dictionary[int, Unit]
var _busy := true
var _music_scope := 0
var _camera_pan: Node2D
var _pan_tween: Tween
var _right_side: Array[Node2D]
var _left_side: Array[Node2D]
var _standing_positions: Dictionary[Node2D, Vector2]
var _magic_position: Vector2
var _fire_reverse := false

@onready var _battle: Node2D = $BattleAnimation
@onready var _hint: Label = $Hint

func _ready() -> void:
	_attacker = _make_unit(attacker_name, 1, Vector2i(4, 3), attacker_frames, attacker_weapon)
	_target = _make_unit("佣兵", 0, Vector2i(3, 3), TARGET_FRAMES, TARGET_WEAPON)
	_isar = _make_unit("伊萨尔", 0, Vector2i(3, 3), ISAR_FRAMES, FIRE)
	_isar_mirror = _make_unit("伊萨尔(镜像)", 1, Vector2i(5, 3), ISAR_FRAMES, FIRE)
	_spell_target = _make_unit("佣兵", 1, Vector2i(4, 3), TARGET_FRAMES, TARGET_WEAPON)
	_staff_caster = _make_unit("神官", 0, Vector2i(3, 3), PRIEST_FRAMES, PHYSIC)
	_staff_caster.current_weapon.max_range = 2
	_staff_target = _make_unit("佣兵", 0, Vector2i(5, 3), TARGET_FRAMES, TARGET_WEAPON)
	_staff_target.hp = 18
	for key: int in RANGED_ATTACKS:
		var sample: Dictionary = RANGED_ATTACKS[key]
		_ranged_attackers[key] = _make_unit(sample.name, 0, Vector2i(3, 3), sample.frames, sample.weapon)
		_ranged_mirrors[key] = _make_unit(sample.name + "(镜像)", 1, Vector2i(5, 3), sample.frames, sample.weapon)
	_setup_camera_pan()
	_update_hint()
	await _show_fight(_attacker, _target)
	_busy = false

func _make_unit(unit_name: String, team: int, cell: Vector2i, frames: SpriteFrames, template: Weapon) -> Unit:
	var unit := Unit.new()
	unit.unit_name = unit_name
	unit.team = team
	unit.cell = cell
	unit.battle_frames = frames
	unit.max_hp = 30
	unit.hp = unit.max_hp
	add_child(unit)
	var weapon := template.duplicate() as Weapon
	unit.add_item(weapon)
	unit.equip_item(weapon)
	return unit

func _reset_hp(units: Array[Unit]) -> void:
	for u in units:
		u.hp = u.max_hp

## 用指定的预报命中率开场，固定落空的预览可以显示 0。
func _show_fight(attacker: Unit, target: Unit, critical := false, can_counter := false, hit_chance := 100) -> void:
	var forecast := [{"attacker": attacker, "hit": hit_chance, "damage": DAMAGE, "crit": 100 if critical else 0}]
	if can_counter:
		forecast.append({"attacker": target, "hit": 100, "damage": DAMAGE, "crit": 0})
	await _battle.play(attacker, target, forecast, "平原", "平原")

func _setup_camera_pan() -> void:
	_camera_pan = _battle.battle_camera
	_right_side = [_battle.player_terrain, _battle.player_anim, _battle.player_hit_anchor]
	_left_side = [_battle.enemy_terrain, _battle.enemy_anim, _battle.enemy_hit_anchor]
	for node in _right_side + _left_side:
		_standing_positions[node] = node.position
	_magic_position = _battle.magic_anim.position

func _set_preview_layout(ranged: bool) -> void:
	_battle.projectile_fx.reset(_battle)
	_battle.ranged_target_offset = ranged_target_offset
	var right_offset := FAR_ATTACKER_OFFSET if ranged else 0.0
	var left_offset := ranged_target_offset if ranged else 0.0
	for node in _right_side:
		node.position = _standing_positions[node] + Vector2(right_offset, 0)
	for node in _left_side:
		node.position = _standing_positions[node] - Vector2(left_offset, 0)
	_camera_pan.position.x = -FAR_PAN_OFFSET if ranged else 0.0
	_battle.magic_anim.position = _magic_position + Vector2(right_offset, 0)

## 数字键播放原有演示，Q/W 分别让佣兵和山贼闪避，Shift 用于慢放。
func _unhandled_key_input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	match event.keycode:
		KEY_1:
			_play_strike(false)
		KEY_2:
			_play_strike(true)
		KEY_3:
			_play_isar_fire(1)
		KEY_4:
			_play_isar_fire(2)
		KEY_5:
			_play_staff_preview()
		KEY_6, KEY_7, KEY_8:
			_play_ranged_attack(event.keycode)
		KEY_9:
			_play_ranged_attack(KEY_7, true)
		KEY_Q:
			_play_dodge_preview(_attacker, _target, event.shift_pressed)
		KEY_W:
			_play_dodge_preview(_target, _attacker, event.shift_pressed)
		KEY_M:
			_toggle_music()

## 每次重开同一场近战并强制攻击落空，结束后恢复双方的播放速度。
func _play_dodge_preview(attacker: Unit, defender: Unit, slow_motion: bool) -> void:
	if _busy:
		return
	_busy = true
	_reset_hp([attacker, defender])
	_set_preview_layout(false)
	var player_sprite: AnimatedSprite2D = _battle.player_anim
	var enemy_sprite: AnimatedSprite2D = _battle.enemy_anim
	var player_speed := player_sprite.speed_scale
	var enemy_speed := enemy_sprite.speed_scale
	var speed := 0.25 if slow_motion else 1.0
	player_sprite.speed_scale = speed
	enemy_sprite.speed_scale = speed
	await _show_fight(attacker, defender, false, false, 0)
	await _battle.play_strike(attacker, false, false, 0)
	player_sprite.speed_scale = player_speed
	enemy_sprite.speed_scale = enemy_speed
	_busy = false

func _play_strike(critical: bool) -> void:
	if _busy:
		return
	_busy = true
	_reset_hp([_attacker, _target])
	_set_preview_layout(false)
	await _show_fight(_attacker, _target, critical)
	await _battle.play_strike(_attacker, true, critical, DAMAGE * 3 if critical else DAMAGE)
	_busy = false

func _play_isar_fire(separation: int) -> void:
	if _busy:
		return
	_busy = true
	var ranged := separation > 1
	var defender := _isar_mirror if ranged else _spell_target
	_reset_hp([_isar, defender])
	defender.cell = _isar.cell + Vector2i(separation, 0)
	_set_preview_layout(ranged)
	await _show_fight(_isar, defender, false, ranged)
	if ranged:
		_fire_reverse = false
		_battle.magic_anim.frame_changed.connect(_follow_fire)
	await _battle.play_strike(_isar, true, false, DAMAGE)
	if ranged:
		# 敌方镜像远程反击：镜头此时正对称停在敌方侧 (+FAR_PAN_OFFSET)，反击火球飞回我方时镜头切回。
		_fire_reverse = true
		await _battle.play_strike(defender, true, false, DAMAGE)
		_battle.magic_anim.frame_changed.disconnect(_follow_fire)
		if not is_equal_approx(_camera_pan.position.x, -FAR_PAN_OFFSET):
			await _pan_camera(-FAR_PAN_OFFSET, CAMERA_RETURN_TIME).finished
	_busy = false

func _follow_fire() -> void:
	var effect: AnimatedSprite2D = _battle.magic_anim
	if not effect.visible:
		return
	var progress := smoothstep(FIRE_PAN_START_FRAME, FIRE_PAN_END_FRAME, float(effect.frame))
	if _fire_reverse:
		_camera_pan.position.x = roundf(lerpf(FAR_PAN_OFFSET, -FAR_PAN_OFFSET, progress))
		effect.position.x = _magic_position.x + roundf(lerpf(-ranged_target_offset, FAR_ATTACKER_OFFSET, progress))
	else:
		_camera_pan.position.x = roundf(lerpf(-FAR_PAN_OFFSET, FAR_PAN_OFFSET, progress))
		# 火炎图片自身已有飞行轨迹，只补上双方新增的水平间距。
		effect.position.x = _magic_position.x + roundf(lerpf(FAR_ATTACKER_OFFSET, -ranged_target_offset, progress))

func _play_staff_preview() -> void:
	if _busy:
		return
	_busy = true
	_staff_target.hp = 18
	_set_preview_layout(true)
	var effect: AnimatedSprite2D = _battle.magic_anim
	effect.visibility_changed.connect(_follow_heal)
	await _battle.play_staff_heal(_staff_caster, _staff_target, _staff_caster.current_weapon, DAMAGE)
	effect.visibility_changed.disconnect(_follow_heal)
	await _pan_camera(-FAR_PAN_OFFSET, CAMERA_RETURN_TIME).finished
	_busy = false

func _follow_heal() -> void:
	var effect: AnimatedSprite2D = _battle.magic_anim
	if not effect.visible:
		return
	# 治疗光效的原图已在左侧，叠加目标新增的站位偏移。
	effect.flip_h = false
	effect.position = _magic_position - Vector2(ranged_target_offset, 0)
	_pan_camera(FAR_PAN_OFFSET, STAFF_PAN_TIME)

func _play_ranged_attack(key: int, critical := false) -> void:
	if _busy:
		return
	_busy = true
	var attacker := _ranged_attackers[key]
	var defender := _ranged_mirrors[key]
	var speed: float = RANGED_ATTACKS[key].speed
	_reset_hp([attacker, defender])
	defender.cell = attacker.cell + Vector2i(2, 0)
	_set_preview_layout(false)
	await _show_fight(attacker, defender, critical, true)

	await _play_preview_shot(attacker, _battle.player_anim, speed, critical)
	await _play_preview_shot(defender, _battle.enemy_anim, speed)
	_busy = false

func _play_preview_shot(unit: Unit, actor: AnimatedSprite2D, speed: float, critical := false) -> void:
	var normal_speed := actor.speed_scale
	actor.speed_scale = speed
	await _battle.play_strike(unit, true, critical, DAMAGE * 3 if critical else DAMAGE)
	actor.speed_scale = normal_speed

func _pan_camera(destination: float, duration: float) -> Tween:
	if _pan_tween != null and _pan_tween.is_running():
		_pan_tween.kill()
	_pan_tween = _camera_pan.create_tween()
	_pan_tween.tween_property(_camera_pan, "position:x", destination, duration) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	return _pan_tween

func _toggle_music() -> void:
	if _music_scope == 0:
		_music_scope = AudioManager.push_scoped_bgm(self, COMBAT_AUDIO.battle_theme(_attacker, _target))
	else:
		AudioManager.pop_scoped_bgm(_music_scope)
		_music_scope = 0
	_update_hint()

## 显示预览按键与战斗音乐状态。
func _update_hint() -> void:
	var music := "开" if _music_scope != 0 else "关"
	_hint.text = ("1 山贼普攻   2 山贼必杀   M 音乐%s\n3 火球 1 格   4 火球 2 格(反击)   5 远疗\n"
		+ "6 弓箭   7 山贼投斧   8 投枪   9 投斧必杀\nQ 佣兵闪避   W 山贼闪避   Shift 慢放") % music
