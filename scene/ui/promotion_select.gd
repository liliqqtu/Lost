class_name PromotionSelectPanel
extends Control

const UI := preload("res://scene/ui/skin/pixel_ui.gd")

## 分支转职选择界面（240×160 原生 GBA 布局）
## 支持左右切换分支、实时预览职业卡/地图精灵/武器/属性加成/技能变化，并带二次确认弹窗。

signal confirmed(route_id: String)
signal cancelled

const BG_TEX := preload("res://assets/graphics/UI/promotion_select_bg.png")
const ITEMSBOX_SCENE := preload("res://scene/ui/itemsbox.tscn")
const CURSOR_HAND_SCENE := preload("res://scene/ui/cursorhand.tscn")
const UNIT_SHADER := preload("res://data/shader/UnitShader.gdshader")
const LABEL_SETTING_TRES := preload("res://assets/graphics/UI/label_settings.tres")

const WEAPON_ICONS := {
	Weapon.WeaponType.SWORD: preload("res://assets/graphics/UI/ItemIconClass/sword.png"),
	Weapon.WeaponType.LANCE: preload("res://assets/graphics/UI/ItemIconClass/lance.png"),
	Weapon.WeaponType.AXE: preload("res://assets/graphics/UI/ItemIconClass/axe.png"),
	Weapon.WeaponType.BOW: preload("res://assets/graphics/UI/ItemIconClass/bow.png"),
	Weapon.WeaponType.STAFF: preload("res://assets/graphics/UI/ItemIconClass/staff.png"),
	Weapon.WeaponType.ANIMA: preload("res://assets/graphics/UI/ItemIconClass/anima.png"),
	Weapon.WeaponType.LIGHT: preload("res://assets/graphics/UI/ItemIconClass/light.png"),
	Weapon.WeaponType.DARK: preload("res://assets/graphics/UI/ItemIconClass/dark.png"),
}

const STAT_LABELS := [
	["hp", "HP"], ["str", "力"], ["mag", "魔"], ["skl", "技"],
	["spd", "速"], ["luk", "幸"], ["def_h", "防"], ["res", "抗"],
	["con", "体"], ["move", "移"],
]

var _branches: Array[Dictionary] = []
var _unit: Unit = null
var _selected := 0
var _window_start := 0
var _allow_cancel := false
var _confirming := false
var _confirm_idx := 1  ## 默认停在"取消"防止误按确认
var _active := false

var _frames: Array[NinePatchRect] = []
var _title_label: Label
var _card_slots: Array[Dictionary] = []
var _card_cursor: Control
var _weapons_row: Label
var _stats_row: Label
var _skill_row: Label
var _confirm_box: NinePatchRect
var _confirm_text: Label
var _confirm_yes: Label
var _confirm_no: Label
var _confirm_cursor: Control


func _init() -> void:
	name = "PromotionSelectPanel"
	visible = false
	custom_minimum_size = Vector2(240, 160)
	_build_ui()


func _make_label(pos: Vector2, sz: Vector2, font_size: int = 8, color: Color = UI.PAPER, align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var lbl := Label.new()
	lbl.position = pos
	lbl.horizontal_alignment = align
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
	ls.outline_color = Color(0.07, 0.09, 0.16, 1.0)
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
		UI.panel(bg, Rect2i(44, 2, 152, 20), UI.PANEL, UI.BRASS)
		for x in [3, 123]:
			_frames.append(UI.panel(bg, Rect2i(x, 27, 114, 75)))
			UI.fill(bg, Rect2i(x + 9, 36, 58, 54), UI.PACK.colors.portrait)
		UI.panel(bg, Rect2i(3, 106, 234, 52), UI.PANEL, UI.BRASS)

	_title_label = _make_label(Vector2(48, 5), Vector2(144, 14), 9, UI.PACK.colors.promote_title, HORIZONTAL_ALIGNMENT_CENTER)
	_title_label.text = "转职抉择"
	add_child(_title_label)

	for i in 2:
		var ox := 12.0 + i * 120.0
		var card := TextureRect.new()
		card.position = Vector2(ox + 2.0, 38.0)
		card.size = Vector2(54.0, 50.0)
		card.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		card.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		add_child(card)

		var job_lbl := _make_label(Vector2(ox + 52.0, 31.0), Vector2(44.0, 14), 8, UI.PACK.colors.promote_job, HORIZONTAL_ALIGNMENT_CENTER)
		add_child(job_lbl)

		var sprite := AnimatedSprite2D.new()
		sprite.position = Vector2(ox + 76.0, 62.0 if UI.PACK.id == "classic" else 57.0)
		var mat := ShaderMaterial.new()
		mat.shader = UNIT_SHADER
		mat.set_shader_parameter("team", 0)
		mat.set_shader_parameter("grayscale", false)
		mat.set_shader_parameter("red_tint", false)
		mat.set_shader_parameter("remove_background", true)
		sprite.material = mat
		add_child(sprite)

		var tag_color := UI.PACK.colors.promote_a if i == 0 else UI.PACK.colors.promote_b
		var tag_lbl := _make_label(Vector2(ox + 52.0, 68.0), Vector2(44.0, 12), 7, tag_color, HORIZONTAL_ALIGNMENT_CENTER)
		add_child(tag_lbl)

		var icon_row := HBoxContainer.new()
		icon_row.position = Vector2(ox + 58.0, 81.0)
		icon_row.size = Vector2(36.0, 12.0)
		icon_row.alignment = BoxContainer.ALIGNMENT_CENTER
		icon_row.add_theme_constant_override("separation", 2)
		add_child(icon_row)

		_card_slots.append({
			"card": card,
			"job": job_lbl,
			"sprite": sprite,
			"tag": tag_lbl,
			"icons": icon_row,
		})

	_card_cursor = CURSOR_HAND_SCENE.instantiate()
	add_child(_card_cursor)

	_weapons_row = _make_label(Vector2(14, 115), Vector2(212, 11), 7, UI.PACK.colors.promote_text)
	add_child(_weapons_row)
	_stats_row = _make_label(Vector2(14, 127), Vector2(212, 11), 7, UI.PACK.colors.promote_stat)
	add_child(_stats_row)
	_skill_row = _make_label(Vector2(14, 139), Vector2(212, 11), 7, UI.PACK.colors.promote_skill)
	add_child(_skill_row)

	_build_confirm_box()


func _build_confirm_box() -> void:
	_confirm_box = ITEMSBOX_SCENE.instantiate()
	UI.frame(_confirm_box, UI.PANEL, UI.BRASS)
	_confirm_box.size = Vector2(204, 66)
	_confirm_box.position = Vector2(18, 46)
	_confirm_box.visible = false

	_confirm_text = _make_label(Vector2(14, 10), Vector2(176, 30), 8, UI.PAPER, HORIZONTAL_ALIGNMENT_CENTER)
	_confirm_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_confirm_box.add_child(_confirm_text)

	_confirm_yes = _make_label(Vector2(54, 44), Vector2(32, 14), 8, UI.PACK.colors.promote_job, HORIZONTAL_ALIGNMENT_CENTER)
	_confirm_yes.text = "确定"
	_confirm_box.add_child(_confirm_yes)

	_confirm_no = _make_label(Vector2(126, 44), Vector2(32, 14), 8, UI.PAPER, HORIZONTAL_ALIGNMENT_CENTER)
	_confirm_no.text = "取消"
	_confirm_box.add_child(_confirm_no)

	_confirm_cursor = CURSOR_HAND_SCENE.instantiate()
	_confirm_box.add_child(_confirm_cursor)
	add_child(_confirm_box)


func open(unit: Unit, branches: Array[Dictionary], allow_cancel: bool = false) -> void:
	_unit = unit
	_branches = branches.duplicate(true)
	_allow_cancel = allow_cancel
	_selected = 0
	_window_start = 0
	_confirming = false
	_confirm_idx = 1
	_active = true
	_confirm_box.visible = false
	_title_label.text = "%s · 转职抉择" % (unit.unit_name if unit != null else "转职")
	_populate_cards()
	_refresh_selection()
	visible = true


func close() -> void:
	_active = false
	_confirming = false
	_confirm_box.visible = false
	visible = false


func is_active() -> bool:
	return _active


func _populate_cards() -> void:
	for slot_idx in 2:
		var branch_idx := _window_start + slot_idx
		var slot: Dictionary = _card_slots[slot_idx]
		var visible_slot := branch_idx < _branches.size()
		(slot["card"] as TextureRect).visible = visible_slot
		(slot["job"] as Label).visible = visible_slot
		(slot["tag"] as Label).visible = visible_slot
		(slot["sprite"] as AnimatedSprite2D).visible = visible_slot
		(slot["icons"] as HBoxContainer).visible = visible_slot
		if not visible_slot:
			continue
		var b: Dictionary = _branches[branch_idx]
		var cd: ClassData = b.get("class_data")
		(slot["card"] as TextureRect).texture = cd.class_card if cd != null else null
		(slot["job"] as Label).text = cd.job_name if cd != null else b.get("option_title", "")
		(slot["tag"] as Label).text = b.get("route_tag", "")
		var sprite: AnimatedSprite2D = slot["sprite"]
		var mf: SpriteFrames = b.get("map_frames")
		sprite.sprite_frames = mf
		if _unit != null and sprite.material is ShaderMaterial:
			(sprite.material as ShaderMaterial).set_shader_parameter("team", _unit.team)
		var icon_row: HBoxContainer = slot["icons"]
		for c in icon_row.get_children():
			c.queue_free()
		for wt in b.get("weapon_types", []):
			if WEAPON_ICONS.has(wt):
				var icon := TextureRect.new()
				icon.custom_minimum_size = Vector2(10, 10)
				icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
				icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
				icon.texture = UI.PACK.artwork(WEAPON_ICONS[wt])
				icon_row.add_child(icon)


func _refresh_selection() -> void:
	if _branches.is_empty():
		return
	var max_start := maxi(0, _branches.size() - 2)
	var new_start := clampi(_selected - 1, 0, max_start) if _selected > _window_start + 1 else (
		clampi(_selected, 0, max_start) if _selected < _window_start else _window_start
	)
	if new_start != _window_start:
		_window_start = new_start
	_populate_cards()
	for slot_idx in 2:
		var branch_idx := _window_start + slot_idx
		if branch_idx >= _branches.size():
			continue
		var sprite: AnimatedSprite2D = _card_slots[slot_idx]["sprite"]
		var is_sel := (branch_idx == _selected)
		if not _frames.is_empty():
			UI.frame(_frames[slot_idx], UI.PANEL, UI.LIGHT if is_sel else UI.RIM)
		if sprite.sprite_frames != null:
			var anim := &"idle_selected" if (is_sel and sprite.sprite_frames.has_animation(&"idle_selected")) else &"idle"
			if sprite.sprite_frames.has_animation(anim):
				sprite.play(anim)
		var job_lbl: Label = _card_slots[slot_idx]["job"]
		(job_lbl.label_settings as LabelSettings).font_color = UI.PACK.colors.category if is_sel else UI.PACK.colors.promote_dim
	var local_slot := _selected - _window_start
	_card_cursor.position = Vector2(3.0 + local_slot * 120.0, 42.0)

	var branch: Dictionary = _branches[_selected]
	_weapons_row.text = branch.get("weapons_summary", "")
	_stats_row.text = _format_stat_summary(branch)
	_skill_row.text = branch.get("skill_summary", "")


func _format_stat_summary(branch: Dictionary) -> String:
	var gains: Dictionary = UnitPromotion.preview_gains(_unit, branch) if _unit != null else branch.get("stat_deltas", {})
	var parts: Array[String] = []
	for pair in STAT_LABELS:
		var val: int = int(gains.get(pair[0], 0))
		if val > 0:
			parts.append("%s+%d" % [pair[1], val])
	return "能力提升  " + " ".join(parts)


func _open_confirm() -> void:
	_confirming = true
	_confirm_idx = 1
	var branch: Dictionary = _branches[_selected]
	_confirm_text.text = branch.get("confirm_text", "确定转职为当前选择职业？")
	_confirm_box.visible = true
	_refresh_confirm_cursor()


func _refresh_confirm_cursor() -> void:
	_confirm_cursor.position = Vector2(38.0 if _confirm_idx == 0 else 110.0, 44.0)
	(_confirm_yes.label_settings as LabelSettings).font_color = UI.PACK.colors.category if _confirm_idx == 0 else UI.PAPER
	(_confirm_no.label_settings as LabelSettings).font_color = UI.PACK.colors.category if _confirm_idx == 1 else UI.PAPER


func handle_input(event: InputEvent) -> void:
	if not _active or not event.is_pressed() or event.is_echo():
		return
	if _confirming:
		_handle_confirm_input(event)
		return
	if event.is_action_pressed("ui_left") or event.is_action_pressed("ui_up"):
		if _branches.size() > 1:
			_selected = posmod(_selected - 1, _branches.size())
			AudioManager.play_se(AudioCatalog.UI_MOVE)
			_refresh_selection()
	elif event.is_action_pressed("ui_right") or event.is_action_pressed("ui_down"):
		if _branches.size() > 1:
			_selected = posmod(_selected + 1, _branches.size())
			AudioManager.play_se(AudioCatalog.UI_MOVE)
			_refresh_selection()
	elif event.is_action_pressed("yes"):
		AudioManager.play_se(AudioCatalog.UI_CONFIRM)
		_open_confirm()
	elif event.is_action_pressed("no"):
		if _allow_cancel:
			AudioManager.play_se(AudioCatalog.UI_CANCEL)
			close()
			cancelled.emit()
		else:
			AudioManager.play_se(AudioCatalog.UI_INVALID)


func _handle_confirm_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_left") or event.is_action_pressed("ui_right"):
		_confirm_idx = 1 - _confirm_idx
		AudioManager.play_se(AudioCatalog.UI_MOVE)
		_refresh_confirm_cursor()
	elif event.is_action_pressed("no"):
		AudioManager.play_se(AudioCatalog.UI_CANCEL)
		_confirming = false
		_confirm_box.visible = false
	elif event.is_action_pressed("yes"):
		if _confirm_idx == 0:
			var chosen: String = _branches[_selected]["route_id"]
			AudioManager.play_se(AudioCatalog.UI_CONFIRM)
			close()
			confirmed.emit(chosen)
		else:
			AudioManager.play_se(AudioCatalog.UI_CANCEL)
			_confirming = false
			_confirm_box.visible = false
