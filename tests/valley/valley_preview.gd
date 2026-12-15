extends "res://tests/weather/battle_weather_preview.gd"

## 山谷试验场。沿用战斗预览的单位构造与六种演出，只替换布景。
const OUTPUT := "res://tests/.runtime_saves/valley"
const Stage := preload("res://scene/battle/valley/valley_stage.gd")
@onready var valley: Stage = $Valley
var _started := false


## 原图预设关闭天气叠层，便于单独检查立体布景的光照。
func _ready() -> void:
	preset = 0
	_show_valley(true)
	await super()
	_started = true
	var args := OS.get_cmdline_user_args()
	if "--valley-capture" in args or "--valley-film" in args or "--valley-check" in args:
		_started = false
		_hud.hide()
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUTPUT))
		if "--valley-capture" in args:
			await _stills()
		elif "--valley-check" in args:
			await _check_actions()
		else:
			await _film()
		get_tree().quit()


## 原背景与地形台保持在树中，以便同一演出随时对照。
func _show_valley(enabled: bool) -> void:
	valley.visible = enabled
	valley.world.render_target_update_mode = SubViewport.UPDATE_ALWAYS if enabled else SubViewport.UPDATE_DISABLED
	_battle.back_ground.visible = not enabled
	_battle.player_terrain.visible = not enabled
	_battle.enemy_terrain.visible = not enabled


## 同步远程镜头与调试提示计时。
func _process(delta: float) -> void:
	super(delta)
	valley.pan = _battle.battle_camera.position.x


## 展示当前动作及主要控制键，随后自动隐藏。
func _show_hint(_index: int) -> void:
	var mode := "山谷 %d×%d" % [valley.world.size.x, valley.world.size.y] if valley.visible else "原背景"
	_badge.text = "%s  |  %s  |  ←→ 切换  Z 演出" % [mode, ACTIONS[action_index]]
	_guide.text = "A/D 转镜  R 精度  L 光照  B 空景  空格 对照"
	_badge.reset_size()
	_guide.reset_size()
	_hide_after = 3.5
	_badge.show()
	_guide.show()


## 仅开放布景试验与动作选择，避免在这里编辑玩家天气设置。
func _unhandled_input(event: InputEvent) -> void:
	if not _started or not event is InputEventKey or not event.pressed or event.echo:
		return
	match event.keycode:
		KEY_SPACE:
			if not _battle.visible:
				_hud.show()
			_battle.show()
			_show_valley(not valley.visible)
		KEY_B:
			if _busy:
				return
			_show_valley(true)
			_battle.visible = not _battle.visible
			_hud.visible = _battle.visible
			return
		KEY_R:
			valley.toggle_resolution()
		KEY_L:
			valley.sunset = not valley.sunset
			valley.paused = false
			return
		KEY_P:
			valley.paused = not valley.paused
			return
		KEY_H:
			_hud.visible = not _hud.visible
		KEY_LEFT, KEY_RIGHT, KEY_Z:
			if _battle.visible and not _busy:
				super(event)
			return
		_:
			return
	_show_hint(0)


## 等待分辨率及材质更新后保存实机画面。
func _snapshot(label: String) -> void:
	for i in 5:
		await RenderingServer.frame_post_draw
	var frame := get_viewport().get_texture().get_image()
	var error := frame.save_png(OUTPUT.path_join(label + ".png"))
	assert(error == OK)
	print("VALLEY ", label, " ", frame.get_size())


## 锁定相同时间比较背景精度和原图，另存空景及暖光样片。
func _stills() -> void:
	valley.paused = true
	await _snapshot("day")
	valley.toggle_resolution()
	await _snapshot("detail")
	valley.toggle_resolution()
	_battle.hide()
	await _snapshot("landscape")
	_battle.show()
	_show_valley(false)
	await _snapshot("original")
	_show_valley(true)
	valley.yaw = -0.22
	valley.amber = 1.0
	await _snapshot("sunset")
	valley.amber = 0.0
	valley.yaw = 0.0
	action_index = 3
	await _open_stage()
	await _snapshot("ranged")


## 验证重新开场、远程复位和法杖演出后，背景及平台没有被重新显示。
func _check_actions() -> void:
	for i in ACTIONS.size():
		action_index = i
		await _play_action()
		assert(not _busy and _battle.visible and valley.visible)
		assert(not _battle.back_ground.visible)
		assert(not _battle.player_terrain.visible and not _battle.enemy_terrain.visible)
		# 投斧预览收尾会重新打开远程构图，下一次近战或魔法才回到中央。
		var expected := -preload("res://scene/ui/battle_projectile_fx.gd").PAN_POSITION if i == 3 else 0.0
		assert(is_equal_approx(_battle.battle_camera.position.x, expected))
		print("VALLEY PASS ", ACTIONS[i])


## 录制近战、投斧与施法，演示转镜与光照过渡。
func _film() -> void:
	await get_tree().create_timer(0.85).timeout
	await _play_action()
	await get_tree().create_timer(0.6).timeout
	action_index = 3
	await _play_action()
	await get_tree().create_timer(0.4).timeout
	valley.sunset = true
	var orbit := create_tween().set_trans(Tween.TRANS_SINE)
	orbit.tween_property(valley, "yaw", -0.22, 2.5).set_ease(Tween.EASE_IN_OUT)
	await orbit.finished
	action_index = 4
	await _play_action()
	await get_tree().create_timer(1.2).timeout
