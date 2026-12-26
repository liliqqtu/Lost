class_name PromotionCeremony
extends Control

const UI := preload("res://scene/ui/skin/pixel_ui.gd")

## 转职仪式演出界面（240×160 原生 GBA 演出舞台）
## 播放旧职业待机 -> 光柱蜕变闪白 -> 新职业战斗动画亮相 -> GradeUp 能力提升面板 -> 额外提示收尾。

const BG_TEX := preload("res://assets/graphics/UI/promotion_ceremony_bg.png")
const BATTLE_SHADER := preload("res://data/shader/battle_animation.gdshader")
const TeamPalettes := preload("res://scripts/battle_team_palettes.gd")
const GRADE_UP_SCENE := preload("res://scene/ui/grade_up.tscn")
const LABEL_SETTING_TRES := preload("res://assets/graphics/UI/label_settings.tres")
const Actions := preload("res://scripts/battle_animation_actions.gd")

var _title_label: Label
var _banner_label: Label
var _sub_label: Label
var _sprite: AnimatedSprite2D
var _flash_rect: ColorRect
var _grade_up: Control


func _init() -> void:
	name = "PromotionCeremony"
	visible = false
	custom_minimum_size = Vector2(240, 160)
	_build_ui()


func _make_label(pos: Vector2, sz: Vector2, font_size: int, color: Color) -> Label:
	var lbl := Label.new()
	lbl.position = pos
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	if UI.PACK.id != "classic":
		UI.type_label(lbl, 10 if font_size >= 9 else 8, color)
		# 初次测量前先应用字阶，避免继承默认字体的最小行高。
		lbl.custom_minimum_size = sz
		lbl.reset_size.call_deferred()
		return lbl
	lbl.size = sz
	var ls := LABEL_SETTING_TRES.duplicate() as LabelSettings
	ls.font_size = font_size
	ls.font_color = color
	ls.outline_size = 3
	ls.outline_color = Color(0.05, 0.06, 0.14, 1.0)
	lbl.label_settings = ls
	return lbl


func _build_ui() -> void:
	var bg := TextureRect.new()
	bg.texture = UI.PACK.artwork(BG_TEX)
	bg.size = Vector2(240, 160)
	bg.stretch_mode = TextureRect.STRETCH_SCALE
	add_child(bg)
	if UI.PACK.id != "classic" and bg.texture == BG_TEX:
		bg.texture = preload("res://scene/ui/skin/skyline.gd").texture()
		UI.panel(bg, Rect2i(16, 0, 208, 18))
		UI.panel(bg, Rect2i(8, 112, 224, 45), UI.PANEL, UI.BRASS)

	_title_label = _make_label(Vector2(20, 2), Vector2(200, 14), 8, UI.PACK.colors.promote_text)
	add_child(_title_label)

	# 248×160 GBA 战斗帧有效角色立绘重心位于 x=187.5, y=104，居中石台 (120, 106)
	_sprite = AnimatedSprite2D.new()
	_sprite.position = Vector2(56, 82)
	var mat := ShaderMaterial.new()
	mat.shader = BATTLE_SHADER
	mat.set_shader_parameter("team", 0)
	mat.set_shader_parameter("enemy_palette", false)
	mat.set_shader_parameter("ally_palette", false)
	mat.set_shader_parameter("flash_amount", 0.0)
	mat.set_shader_parameter("remove_background", true)
	_sprite.material = mat
	add_child(_sprite)

	_banner_label = _make_label(Vector2(18, 138), Vector2(204, 14), 9, UI.PACK.colors.promote_title)
	add_child(_banner_label)

	_sub_label = _make_label(Vector2(16, 118), Vector2(208, 12), 7, UI.PACK.colors.promote_stat)
	add_child(_sub_label)

	_flash_rect = ColorRect.new()
	_flash_rect.size = Vector2(240, 160)
	_flash_rect.color = Color(1.0, 0.98, 0.9, 1.0)
	_flash_rect.modulate.a = 0.0
	_flash_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_flash_rect)


func play_ceremony(unit: Unit, result: Dictionary, time_scale: float = 1.0) -> void:
	var scale := maxf(time_scale, 0.01)
	var old_cls: String = result.get("old_class_name", "")
	var new_cls: String = result.get("new_class_name", "")
	var old_frames: SpriteFrames = result.get("old_battle_frames")
	var new_frames: SpriteFrames = result.get("new_battle_frames")
	var gains: Dictionary = result.get("gains", {})
	var granted: Array = result.get("granted_items", [])

	_title_label.text = "%s · 晋阶转职" % unit.unit_name
	_banner_label.text = "%s  ▶  %s" % [old_cls, new_cls]
	_sub_label.text = ""
	_flash_rect.modulate.a = 0.0

	var mat := _sprite.material as ShaderMaterial
	if mat != null:
		mat.set_shader_parameter("team", unit.team)
		mat.set_shader_parameter("enemy_palette", unit.team == 1)
		mat.set_shader_parameter("ally_palette", unit.team == 2)
		mat.set_shader_parameter("team_colors", TeamPalettes.shader_colors(old_frames if old_frames != null else new_frames))
		mat.set_shader_parameter("flash_amount", 0.0)

	if old_frames != null:
		_sprite.sprite_frames = old_frames
		_play_idle_or_first(old_frames)
	elif new_frames != null:
		_sprite.sprite_frames = new_frames
		_play_idle_or_first(new_frames)

	modulate.a = 1.0
	visible = true
	var music := AudioManager.push_scoped_bgm(self, AudioCatalog.BGM_PROMOTION)

	await get_tree().create_timer(0.45 / scale).timeout
	AudioManager.play_se(AudioCatalog.SE_MAP_WARP)

	# 闪白聚光蜕变
	if mat != null:
		var t_in := create_tween()
		t_in.tween_method(func(v: float): mat.set_shader_parameter("flash_amount", v), 0.0, 1.0, 0.35 / scale)
		t_in.parallel().tween_property(_flash_rect, "modulate:a", 0.88, 0.35 / scale)
		await t_in.finished

	if new_frames != null:
		_sprite.sprite_frames = new_frames
		if mat != null:
			mat.set_shader_parameter("team_colors", TeamPalettes.shader_colors(new_frames))
		var idle_anim := Actions.idle(new_frames, unit)
		if idle_anim != &"":
			_sprite.play(idle_anim)
		else:
			_play_idle_or_first(new_frames)

	if mat != null:
		var t_out := create_tween()
		t_out.tween_property(_flash_rect, "modulate:a", 0.0, 0.42 / scale)
		t_out.parallel().tween_method(func(v: float): mat.set_shader_parameter("flash_amount", v), 1.0, 0.0, 0.42 / scale)
		await t_out.finished

	AudioManager.play_se(AudioCatalog.SE_SKILL)
	if new_frames != null:
		var showcase := Actions.attack(new_frames, unit, false, true, false)
		if showcase != &"" and new_frames.has_animation(showcase):
			_sprite.speed_scale = scale
			_sprite.play(showcase)
			await _sprite.animation_finished
			_sprite.speed_scale = 1.0
			_play_idle_or_first(new_frames)

	if not granted.is_empty():
		_sub_label.text = "解锁装备：" + "、".join(granted)
	await get_tree().create_timer(0.55 / scale).timeout

	if _grade_up == null:
		_grade_up = GRADE_UP_SCENE.instantiate()
		add_child(_grade_up)
	await _grade_up.play_for(unit, gains, scale)

	AudioManager.pop_scoped_bgm(music)
	visible = false


func _play_idle_or_first(frames: SpriteFrames) -> void:
	for candidate in [&"bow_idle", &"sword_idle", &"idle"]:
		if frames.has_animation(candidate):
			_sprite.play(candidate)
			return
	var names := frames.get_animation_names()
	if not names.is_empty():
		_sprite.play(names[0])
