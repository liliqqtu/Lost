class_name ChapterTitle
extends CanvasLayer

const UI := preload("res://scene/ui/skin/pixel_ui.gd")

## GBA 火焰纹章风格章节标题开场演出（原生 240x160）：
## 0.0~1.48s 双色光球螺旋聚拢 -> 1.48~1.98s 像素化冲击波光爆揭示 -> 视差石碑/符文/云雾/标题定格 -> 6.3~7.5s 淡出。

signal finished

const SNAPSHOT := preload("res://scripts/campaign_snapshot.gd")
const ORB_MEET_TIME := 1.48
const REVEAL_TIME := 0.50
const HOLD_END_TIME := 6.30
const TOTAL_TIME := 7.50

@export var chapter_text := "序章"
@export var title_text := "一寸之遥的呼吸"
@export var auto_play_on_ready := true
@export var allow_skip := true

@onready var _root: Control = $Root
@onready var _content: Control = $Root/Content
@onready var _mural_a: TextureRect = $Root/Content/MuralA
@onready var _mural_b: TextureRect = $Root/Content/MuralB
@onready var _top_rune_a: TextureRect = $Root/Content/TopRuneA
@onready var _top_rune_b: TextureRect = $Root/Content/TopRuneB
@onready var _bottom_rune_a: TextureRect = $Root/Content/BottomRuneA
@onready var _bottom_rune_b: TextureRect = $Root/Content/BottomRuneB
@onready var _cloud_overlay: ColorRect = $Root/Content/CloudOverlay
@onready var _sparkles: Node2D = $Root/Content/Sparkles
@onready var _banner_group: Control = $Root/Content/BannerGroup
@onready var _banner_ornament: TextureRect = $Root/Content/BannerGroup/BannerOrnament
@onready var _chapter_label: Label = $Root/Content/BannerGroup/ChapterLabel
@onready var _title_label: Label = $Root/Content/BannerGroup/TitleLabel
@onready var _shockwave_mask: ColorRect = $Root/ShockwaveMask
@onready var _orb_layer: Node2D = $Root/OrbLayer
@onready var _cyan_orb: Sprite2D = $Root/OrbLayer/CyanOrb
@onready var _magenta_orb: Sprite2D = $Root/OrbLayer/MagentaOrb
@onready var _fade_out: ColorRect = $Root/FadeOut

var _elapsed := 0.0
var _playing := false
var _completed := false
var _bgm_scope := 0
var _skipping := false
var _sparkle_items: Array[Dictionary] = []
var _cyan_trails: Array[Sprite2D] = []
var _magenta_trails: Array[Sprite2D] = []
var _trail_history: Array[Dictionary] = []
var _mural_scroll := 0.0
var _top_rune_scroll := 0.0
var _bottom_rune_scroll := 0.0
var _replay_hint: Label


func _ready() -> void:
	UI.PACK.apply_art(self)
	if UI.PACK.id != "classic":
		var lettering := _chapter_label.material.duplicate() as ShaderMaterial
		lettering.set_shader_parameter("main_color", UI.PAPER)
		lettering.set_shader_parameter("shadow_color", UI.INK)
		_chapter_label.material = lettering
		_title_label.material = lettering
	_setup_trails()
	_setup_sparkles()
	_apply_labels()
	if auto_play_on_ready:
		play(chapter_text, title_text)


static func info_for_chapter(chapter_index: int) -> Dictionary:
	var full_title: String = str(SNAPSHOT.CHAPTERS.get("level_%d" % chapter_index, {}).get("title", ""))
	if full_title.is_empty():
		return {}
	var parts := full_title.split(" ", false, 1)
	if parts.size() >= 2:
		return {"chapter": parts[0], "title": parts[1]}
	return {"chapter": "", "title": full_title}


func play(chapter_str: String = "", subtitle_str: String = "") -> void:
	if not chapter_str.is_empty():
		chapter_text = chapter_str
	if not subtitle_str.is_empty():
		title_text = subtitle_str
	_apply_labels()
	_reset_state()
	_playing = true
	_completed = false
	_skipping = false
	visible = true
	set_process(true)
	if AudioManager != null:
		_bgm_scope = AudioManager.push_scoped_bgm(self, AudioCatalog.BGM_CHAPTER_OPENING, 0.05)


func _unhandled_input(event: InputEvent) -> void:
	if not visible or not event.is_pressed() or event.is_echo():
		return
	var is_action := event.is_action_pressed("yes") or event.is_action_pressed("no") \
		or event.is_action_pressed("start") or event.is_action_pressed("ui_accept")
	if _playing and get_tree() != null and get_tree().current_scene != self:
		# 播放章节标题期间屏蔽底部地图与系统输入，仅保留确认键快进
		get_viewport().set_input_as_handled()
	if not is_action:
		return
	get_viewport().set_input_as_handled()
	if _completed and get_tree().current_scene == self:
		play(chapter_text, title_text)
	elif _playing and allow_skip and not _skipping and _elapsed > 0.25:
		_trigger_skip()


func _process(delta: float) -> void:
	if not _playing:
		return
	_elapsed += delta
	_update_scroll(delta)
	_update_sparkles(delta)
	_update_cloud_shader()
	_update_timeline()


func _apply_labels() -> void:
	if _chapter_label != null:
		_chapter_label.text = chapter_text
	if _title_label != null:
		_title_label.text = title_text


func _reset_state() -> void:
	_elapsed = 0.0
	_mural_scroll = 0.0
	_top_rune_scroll = 0.0
	_bottom_rune_scroll = 0.0
	_trail_history.clear()
	_fade_out.color.a = 0.0
	if _replay_hint != null:
		_replay_hint.visible = false
	_content.modulate = Color.WHITE
	_banner_ornament.modulate.a = 0.0
	_banner_group.modulate = Color.WHITE
	_orb_layer.visible = true
	_cyan_orb.visible = true
	_magenta_orb.visible = true
	for s in _cyan_trails:
		s.visible = false
	for s in _magenta_trails:
		s.visible = false
	var mat := _shockwave_mask.material as ShaderMaterial
	if mat != null:
		mat.set_shader_parameter("progress", 0.0)
		mat.set_shader_parameter("center_flash", 0.0)
	_update_orbs(0.0)


func _update_scroll(delta: float) -> void:
	_mural_scroll = fmod(_mural_scroll + delta * 5.0, 240.0)
	_top_rune_scroll = fmod(_top_rune_scroll + delta * 18.0, 240.0)
	_bottom_rune_scroll = fmod(_bottom_rune_scroll + delta * 14.0, 240.0)
	_mural_a.position.x = -floorf(_mural_scroll)
	_mural_b.position.x = _mural_a.position.x + 240.0
	_top_rune_a.position.x = -floorf(_top_rune_scroll)
	_top_rune_b.position.x = _top_rune_a.position.x + 240.0
	_bottom_rune_a.position.x = -floorf(_bottom_rune_scroll)
	_bottom_rune_b.position.x = _bottom_rune_a.position.x + 240.0


func _update_cloud_shader() -> void:
	var mat := _cloud_overlay.material as ShaderMaterial
	if mat != null:
		mat.set_shader_parameter("custom_time", _elapsed)


func _update_timeline() -> void:
	if _skipping:
		return
	if _elapsed < ORB_MEET_TIME:
		var t := clampf(_elapsed / ORB_MEET_TIME, 0.0, 1.0)
		_update_orbs(t)
		return

	_orb_layer.visible = false
	var since_meet := _elapsed - ORB_MEET_TIME
	var mat := _shockwave_mask.material as ShaderMaterial
	if mat != null:
		var rev_t := clampf(since_meet / REVEAL_TIME, 0.0, 1.0)
		var eased := 1.0 - pow(1.0 - rev_t, 2.2)
		mat.set_shader_parameter("progress", eased * 1.15)
		var flash := maxf(0.0, 1.0 - since_meet / 0.65)
		mat.set_shader_parameter("center_flash", flash * flash * 1.45)

	# 光爆瞬间标题条轻微白闪后恢复，随后显露对称蔓藤花纹边框
	var white_boost := maxf(0.0, 1.0 - since_meet / 0.35) * 0.55
	_banner_group.modulate = Color(1.0 + white_boost, 1.0 + white_boost * 0.85, 1.0 + white_boost, 1.0)
	var ornament_t := clampf((since_meet - 0.25) / 0.55, 0.0, 1.0)
	_banner_ornament.modulate.a = ornament_t

	if _elapsed >= HOLD_END_TIME:
		var fade_t := clampf((_elapsed - HOLD_END_TIME) / (TOTAL_TIME - HOLD_END_TIME), 0.0, 1.0)
		_fade_out.color.a = fade_t
		if _elapsed >= TOTAL_TIME:
			_finish_sequence()


func _update_orbs(t: float) -> void:
	var center := Vector2(120.0, 80.0)
	# 从外围沿双臂螺旋急速收缩至屏幕中心
	var eased := pow(t, 0.85)
	var rx := lerpf(118.0, 0.0, eased)
	var ry := lerpf(78.0, 0.0, eased)
	var angle := -0.45 + t * TAU * 1.35
	var pos_c := center + Vector2(cos(angle) * rx, sin(angle) * ry)
	var pos_m := center + Vector2(cos(angle + PI) * rx, sin(angle + PI) * ry)
	_cyan_orb.position = pos_c.round()
	_magenta_orb.position = pos_m.round()
	var pulse := 0.85 + 0.25 * sin(t * 18.0)
	_cyan_orb.scale = Vector2(pulse, pulse)
	_magenta_orb.scale = Vector2(pulse, pulse)

	_trail_history.push_front({"c": pos_c, "m": pos_m})
	if _trail_history.size() > 8:
		_trail_history.resize(8)
	for i in _cyan_trails.size():
		var idx := mini((i + 1) * 2, _trail_history.size() - 1)
		if idx >= 0 and idx < _trail_history.size():
			_cyan_trails[i].visible = true
			_magenta_trails[i].visible = true
			_cyan_trails[i].position = _trail_history[idx]["c"].round()
			_magenta_trails[i].position = _trail_history[idx]["m"].round()
			var alpha := 0.42 - float(i) * 0.11
			_cyan_trails[i].modulate.a = maxf(alpha, 0.08)
			_magenta_trails[i].modulate.a = maxf(alpha, 0.08)


func _setup_trails() -> void:
	for i in 3:
		var c := Sprite2D.new()
		c.texture = _cyan_orb.texture
		c.material = _cyan_orb.material
		c.scale = Vector2.ONE * (0.8 - float(i) * 0.15)
		_orb_layer.add_child(c)
		_orb_layer.move_child(c, 0)
		_cyan_trails.append(c)

		var m := Sprite2D.new()
		m.texture = _magenta_orb.texture
		m.material = _magenta_orb.material
		m.scale = Vector2.ONE * (0.8 - float(i) * 0.15)
		_orb_layer.add_child(m)
		_orb_layer.move_child(m, 0)
		_magenta_trails.append(m)


func _setup_sparkles() -> void:
	var sparkle_tex := preload("res://assets/graphics/UI/chapter_title/chapter_title_sparkle.png")
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261208
	for i in 12:
		var sp := Sprite2D.new()
		sp.texture = sparkle_tex
		var pos := Vector2(rng.randf_range(8.0, 232.0), rng.randf_range(14.0, 146.0))
		sp.position = pos
		_sparkles.add_child(sp)
		_sparkle_items.append({
			"node": sp,
			"base_pos": pos,
			"phase": rng.randf_range(0.0, TAU),
			"speed": rng.randf_range(1.6, 3.2),
			"drift": Vector2(rng.randf_range(-4.0, 4.0), rng.randf_range(-6.0, -2.0)),
		})


func _update_sparkles(delta: float) -> void:
	for item in _sparkle_items:
		var sp: Sprite2D = item["node"]
		var drift: Vector2 = item["drift"]
		sp.position.x = wrapf(sp.position.x + drift.x * delta, 0.0, 240.0)
		sp.position.y = wrapf(sp.position.y + drift.y * delta, 10.0, 150.0)
		var pulse := 0.25 + 0.75 * maxf(0.0, sin(_elapsed * float(item["speed"]) + float(item["phase"])))
		sp.modulate.a = pulse


func _trigger_skip() -> void:
	_skipping = true
	var tween := create_tween()
	tween.tween_property(_fade_out, "color:a", 1.0, 0.30)
	tween.tween_callback(_finish_sequence)


func _finish_sequence() -> void:
	if _completed:
		return
	_playing = false
	_completed = true
	_fade_out.color.a = 1.0
	if AudioManager != null and _bgm_scope != 0:
		AudioManager.pop_scoped_bgm(_bgm_scope)
		_bgm_scope = 0
	if get_tree() != null and get_tree().current_scene == self:
		_show_replay_hint()
	finished.emit()


func _show_replay_hint() -> void:
	if _replay_hint == null:
		_replay_hint = Label.new()
		_replay_hint.text = "按 Z / Enter / 空格 重播"
		_replay_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_replay_hint.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		_replay_hint.set_anchors_preset(Control.PRESET_FULL_RECT)
		_replay_hint.add_theme_font_size_override("font_size", 9)
		_replay_hint.add_theme_color_override("font_color", UI.PACK.colors.hint)
		_root.add_child(_replay_hint)
	_replay_hint.visible = true
