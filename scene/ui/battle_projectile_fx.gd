extends RefCounted

## 弓箭、飞斧和标枪的战斗特写演出。BattleAnimationPlayback 在人物出手时调用本脚本。
## ba 是战斗场景。player_attacks 为 true 时，画面右侧出手，投射物向左飞。

const Actions := preload("res://scripts/battle_animation_actions.gd")
const RELEASES := preload("res://scene/ui/battle_projectile_releases.gd")

# 镜头层相对画面中心左右偏移 24 像素。背景和 HUD 在镜头层之外。
const PAN_POSITION := 24.0
# 右侧额外拉开的距离。左侧距离由战斗场景检查器的 Ranged Target Offset 控制。
const SIDE_SPREAD := 42.0
# 镜头提前找出手方时，滑动所用的秒数。
const FOCUS_TIME := 0.18
# 缺少专用出手动作时，通过全局 AudioManager 播放对应武器的释放音效。
const RELEASE_SOUNDS := {
	&"arrow": &"res://assets/audio/se/combat/310_ballista_arrow.wav",
	&"hand_axe": &"res://assets/audio/se/combat/234_axe_falling.wav",
	&"javelin": &"res://assets/audio/se/combat/610_play_sword_whooshing_sfe_done_by_nomads_sounds_l.wav",
}

# 投射物的显示和飞行参数。距离单位是像素，时间单位是秒。
# scale 是显示倍率。lead 是从出手方锚点朝目标方向的偏移，height 是垂直偏移，负值向上。
# arc 控制去程中点抬高多少，flight 是从出手到抵达目标的时间。
# exit 是箭矢和标枪到达后的位移。exit_time 是掠过目标的时间，飞斧则用来控制回程。
# tilt 是抵达目标时的旋转角度，单位为度。
# trail_spacing 是两道残影至少相隔的距离。想让飞斧残影更稀，就调大 hand_axe 的这个值。
const PROFILES := {
	&"arrow": {"scale": 0.55, "lead": 26.0, "height": -7.0, "arc": 0.0, "flight": 0.14,
		"exit": Vector2(8, 1), "exit_time": 0.04, "tilt": 2.0, "trail_spacing": 12.0},
	&"hand_axe": {"scale": 1.0, "lead": 22.0, "height": -18.0, "arc": 10.0, "flight": 0.20,
		"exit": Vector2.ZERO, "exit_time": 0.15, "tilt": 0.0, "trail_spacing": 128.0},
	&"javelin": {"scale": 0.7, "lead": 36.0, "height": -15.0, "arc": 4.0, "flight": 0.18,
		"exit": Vector2(26, 12), "exit_time": 0.09, "tilt": 5.0, "trail_spacing": 12.0},
}

var _standing_positions: Dictionary[Node2D, Vector2]
var _active := false
var _opening_on_right := false


## 把武器类别换成投射物动画名，用来从 Magic_frames.tres 选动画。
static func kind_for(weapon: Weapon) -> StringName:
	if weapon == null:
		return &""
	match weapon.weapon_type:
		Weapon.WeaponType.BOW:
			return &"arrow"
		Weapon.WeaponType.AXE:
			return &"hand_axe"
		Weapon.WeaponType.LANCE:
			return &"javelin"
	return &""


## 记下场景里原本的站位，退场或切回近战时按这些坐标复位。
func setup(ba: Node2D) -> void:
	for node: Node2D in [ba.player_terrain, ba.player_anim, ba.player_hit_anchor,
			ba.enemy_terrain, ba.enemy_anim, ba.enemy_hit_anchor]:
		_standing_positions[node] = node.position


## 首次进入远程构图时，把角色、脚下地形和受击锚点一起向外移，再让镜头对准出手方。
func open(ba: Node2D, player_attacks: bool) -> void:
	if _active:
		return
	_active = true
	_opening_on_right = player_attacks
	for node: Node2D in [ba.player_terrain, ba.player_anim, ba.player_hit_anchor]:
		node.position = _standing_positions[node] + Vector2(SIDE_SPREAD, 0)
	for node: Node2D in [ba.enemy_terrain, ba.enemy_anim, ba.enemy_hit_anchor]:
		node.position = _standing_positions[node] - Vector2(ba.ranged_target_offset, 0)
	ba.battle_camera.position.x = -PAN_POSITION if player_attacks else PAN_POSITION


## 退场或切回近战时，还原两侧站位并将镜头层居中。
func reset(ba: Node2D) -> void:
	if not _active:
		return
	_active = false
	for node in _standing_positions:
		node.position = _standing_positions[node]
	ba.battle_camera.position.x = 0.0


## 每次出手前都可以调用。轮到对方反击时，用同一套规则找到另一侧。
func focus_attacker(ba: Node2D, player_attacks: bool) -> void:
	open(ba, player_attacks)
	var destination := -PAN_POSITION if player_attacks else PAN_POSITION
	if not is_equal_approx(ba.battle_camera.position.x, destination):
		var pan: Tween = ba.battle_camera.create_tween()
		_pan(pan, ba.battle_camera, destination, FOCUS_TIME)
		await pan.finished


## 淡出前先把镜头滑回开场一侧，随后由 reset 恢复场景坐标。
func return_to_opening(ba: Node2D) -> void:
	if _active:
		await focus_attacker(ba, _opening_on_right)


## 优先用该职业的远程动作，必杀先找远程必杀。旧弓兵也可用 bow_crit 和 bow。
static func attack_clip(frames: SpriteFrames, kind: StringName, critical: bool) -> StringName:
	var family := "bow"
	if kind == &"hand_axe":
		family = "axe"
	elif kind == &"javelin":
		family = "lance"
	var candidates: Array[String] = []
	if critical:
		candidates.append(family + "_ranged_crit")
	candidates.append(family + "_ranged")
	if kind == &"arrow":
		if critical:
			candidates.append("bow_crit")
		candidates.append("bow")
	# 单帧、循环和整段同图都是占位动作，跳过后可以走站姿投掷。
	for name in candidates:
		var action := Actions.resolve(frames, name)
		if action == &"" or frames.get_animation_loop(action) or frames.get_frame_count(action) < 2:
			continue
		var first := frames.get_frame_texture(action, 0)
		for i in range(1, frames.get_frame_count(action)):
			if frames.get_frame_texture(action, i) != first:
				return action
	return &""


## 从 battle_projectile_releases.gd 读取出手帧，帧号从 0 开始。未登记的动作取中间帧。
static func release_frame(frames: SpriteFrames, action: StringName) -> int:
	var library := frames.resource_path.get_file().trim_suffix(".tres").trim_suffix("_frames")
	var authored: Dictionary = RELEASES.FRAMES.get(library, {})
	var count := frames.get_frame_count(action)
	return clampi(int(authored.get(String(action), floori(count * 0.5))), 0, count - 1)


## 缺少专用动作时，让角色用持武器站姿先小幅后撤，再向前移并出手，飞行结束后恢复站位。
func throw_from_stance(ba: Node2D, actor: AnimatedSprite2D, kind: StringName, player_attacks: bool) -> void:
	var attacker: Unit = ba._strike_attacker
	Actions.restore_idle(actor, attacker, true)
	var start_position := actor.position
	var direction := -1.0 if player_attacks else 1.0
	var windup := actor.create_tween().set_trans(Tween.TRANS_QUAD)
	windup.tween_property(actor, "position:x", start_position.x - direction * 5.0, 0.11)
	windup.tween_property(actor, "position:x", start_position.x + direction * 6.0, 0.07)
	await windup.finished
	AudioManager.play_se(RELEASE_SOUNDS[kind], 0.0, 0.0, -8.0)
	await fly(ba, kind, player_attacks)
	var recover := actor.create_tween()
	recover.tween_property(actor, "position", start_position, 0.13)
	await recover.finished


## 播放一发投射物。角色动作和飞斧旋转分别使用各自的 SpriteFrames。
func fly(ba: Node2D, kind: StringName, player_attacks: bool) -> void:
	var profile: Dictionary = PROFILES[kind]
	# 出手点和落点分别以双方的受击锚点为基准。反击时交换锚点并镜像方向。
	var direction := -1.0 if player_attacks else 1.0
	var source: Marker2D = ba.player_hit_anchor if player_attacks else ba.enemy_hit_anchor
	var target: Marker2D = ba.enemy_hit_anchor if player_attacks else ba.player_hit_anchor
	var start_position := source.position + Vector2(direction * float(profile.lead), profile.height)
	var hit_position := target.position + Vector2(-direction * 6.0, -2.0)
	var hit_rotation := deg_to_rad(profile.tilt) * direction
	# 主投射物和残影都放进临时节点，让它们一起跟随战场镜头。
	var effects := Node2D.new()
	effects.name = "ProjectileFlight"
	ba.battlefield.add_child(effects)
	var projectile := AnimatedSprite2D.new()
	projectile.name = "RangedProjectile"
	projectile.sprite_frames = ba.magic_anim.sprite_frames
	projectile.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	projectile.flip_h = not player_attacks
	projectile.position = start_position
	projectile.scale = Vector2.ONE * float(profile.scale)
	effects.add_child(projectile)
	projectile.play(kind)

	# 镜头和投射物同时移动，到达目标后由 on_impact 播放已算好的受击或回避结果。
	var flight := projectile.create_tween().set_parallel()
	var flight_time: float = profile.flight
	var trail_spacing: float = profile.trail_spacing
	_move(flight, projectile, start_position, hit_position, hit_rotation, profile.arc, flight_time, trail_spacing)
	_pan(flight, ba.battle_camera, PAN_POSITION if player_attacks else -PAN_POSITION, flight_time)
	await flight.finished
	ba.on_impact()

	# 飞斧沿第二段弧线回到出手点，箭矢和标枪则继续掠过目标。
	var follow_through := projectile.create_tween()
	if kind == &"hand_axe":
		_move(follow_through, projectile, hit_position, start_position, 0.0, 12.0, profile.exit_time, trail_spacing)
	else:
		var exit_offset: Vector2 = profile.exit
		exit_offset.x *= direction
		_move(follow_through, projectile, hit_position, hit_position + exit_offset,
			hit_rotation * 2.0, 0.0, profile.exit_time, trail_spacing)
	await follow_through.finished
	projectile.hide()
	# 先隐藏主投射物，留一点时间给最后几道残影淡出，再清理整组节点。
	var cleanup := effects.create_tween()
	cleanup.tween_interval(0.12)
	cleanup.tween_callback(effects.queue_free)


## 用 Tween 把进度从 0 推到 1，每次回调刷新精灵位置和角度。
func _move(tween: Tween, projectile: AnimatedSprite2D, from_position: Vector2, to_position: Vector2,
		to_rotation: float, arc: float, duration: float, trail_spacing: float) -> void:
	var from_rotation := projectile.rotation
	# 用数组保存上次留影的位置，方便下面的回调更新它。
	var last_trail := [from_position]
	var step := func(progress: float):
		var position := from_position.lerp(to_position, progress)
		# 先找直线上的位置，再在中途向上抬高，起点和终点保留各自的高度。
		position.y -= sin(PI * progress) * arc
		projectile.position = position
		projectile.rotation = lerpf(from_rotation, to_rotation, progress)
		if position.distance_to(last_trail[0]) >= trail_spacing:
			last_trail[0] = position
			_add_trail(projectile)
	tween.tween_method(step, 0.0, 1.0, duration).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)


## 把飞行精灵此刻的纹理留在原地。残影排在主精灵后面，0.10 秒内淡出并销毁。
func _add_trail(projectile: AnimatedSprite2D) -> void:
	var trail := Sprite2D.new()
	trail.texture = projectile.sprite_frames.get_frame_texture(projectile.animation, projectile.frame)
	trail.flip_h = projectile.flip_h
	trail.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	# 颜色最后一项 0.62 是残影的初始不透明度，调小会更淡。
	trail.modulate = Color(0.75, 0.92, 1.0, 0.62)
	var effects := projectile.get_parent()
	effects.add_child(trail)
	effects.move_child(trail, projectile.get_index())
	trail.transform = projectile.transform
	var fade := trail.create_tween()
	fade.tween_property(trail, "modulate:a", 0.0, 0.10)
	fade.tween_callback(trail.queue_free)


## 只平滑改变镜头层的横坐标。调用方决定方向和用时。
func _pan(tween: Tween, camera: Node2D, destination: float, duration: float) -> void:
	tween.tween_property(camera, "position:x", destination, duration) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
