class_name PrepUIStyle
extends RefCounted

## 战前准备界面共用着色与数据填充辅助类。

const UNIT_SHADER := preload("res://data/shader/UnitShader.gdshader")
const CHAPTER_DIALOGUE := preload("res://scripts/chapter_dialogue.gd")

const UI := preload("res://scene/ui/skin/pixel_ui.gd")
static var COLOR_TEXT := UI.PAPER
static var COLOR_FORCED := UI.GREEN
static var COLOR_BENCHED := UI.MUTED
static var COLOR_GOLD := UI.LIGHT
static var COLOR_DIM := UI.MUTED
const SKY := preload("res://scene/ui/skin/skyline.gd")
const PREVIEW_COUNT := 6
var _deployed: Label
var _funds: Label
var _others: Label
var _members: Array[AnimatedSprite2D] = []


## 只处理整备自己的页面，交易、剧情与人物页各有独立生命周期。
func setup(root: Control) -> void:
	UI.PACK.apply_art(root)
	root.get_node("Backdrop/BG1").texture = SKY.texture()
	for path in ["MainMenu", "UnitSelect", "ItemHub", "Supports", "MapController", "ConfirmBox", "ToastBox"]:
		var page := root.get_node(path)
		if page is NinePatchRect:
			UI.frame(page, UI.PANEL, UI.BRASS)
		for box in page.find_children("*", "NinePatchRect", true, false):
			if not box.name.begins_with("Scroll"):
				UI.frame(box)
		for label in page.find_children("*", "Label", true, false):
			if label.get_parent() is ItemRow:
				continue
			var color := UI.PAPER
			match String(label.name):
				"LvTag", "ExpTag", "HintLabel", "RHintLabel", "FundsTitle", "BagNameLabel", "SwapTitle", "TitleLabel", "CompletionValue", "PartnerTitle", "ToastLabel":
					color = UI.LIGHT
				"RemainLabel":
					color = UI.GREEN
				"PartnerEmpty", "RankA", "RankB", "RankC":
					color = UI.MUTED
			UI.type_label(label, 10, color)
		for strip in page.find_children("*Highlight", "TextureRect", true, false):
			UI.highlight(strip)
	var main := root.get_node("MainMenu")
	_header(main)
	_overview(main)
	UI.key_hint(main, 10, 145, "A" if MobileControls.touch_layout_enabled() else "Z", "决定")
	UI.key_hint(main, 149, 145, "START", "开始战斗")
	var roster := root.get_node("UnitSelect")
	roster.get_node("RightBot/ControlsHint2").hide()
	roster.get_node("RightBot/ControlsHint").text = "A  出击切换" if MobileControls.touch_layout_enabled() else "Z  出击切换"
	roster.get_node("LeftBot/HintLabel").text = "R  人物信息"
	UI.place(roster.get_node("LeftBot/ChapterLabel"), 6, 4, 84, 12)
	roster.get_node("LeftTop/LvTag").text = "Lv"
	var hub := root.get_node("ItemHub")
	hub.get_node("FundsBox/FundsTitle").text = "资金"
	UI.place(hub.get_node("FundsBox/FundsTitle"), 7, 7, 22, 14)
	UI.place(hub.get_node("FundsBox/FundsLabel"), 27, 7, 46, 14)
	hub.get_node("RHintLabel").text = "R 详情"
	hub.get_node("RHintLabel").position.x = 119


## 章节编号与标题共用一行，长标题只裁切显示，原文仍传给人物选择页。
func _header(main: Control) -> void:
	UI.type_label(main.get_node("TitleLabel"), 12, UI.LIGHT)
	var number: Label = main.get_node("ChapterNoTag/ChapterNoLabel")
	var chapter: Label = main.get_node("BannerTab/ChapterSubLabel")
	chapter.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	number.label_settings.font_color = UI.ICE
	if UI.PACK.id != "classic":
		for label in [number, chapter]:
			label.label_settings.outline_size = 2
			label.label_settings.outline_color = UI.INK


## 左侧菜单，右侧阵容摘要与当前指令说明。
func _overview(main: Control) -> void:
	var info := main.get_node("InfoPanel")
	_deployed = info.get_node("InfoHeader")
	_deployed.label_settings.font_color = UI.ICE
	_funds = UI.caption(info, "", Rect2i(87, 6, 52, 14), 10, UI.LIGHT, HORIZONTAL_ALIGNMENT_RIGHT)
	UI.fill(info, Rect2i(8, 22, 133, 30), UI.INK)
	UI.fill(info, Rect2i(8, 51, 133, 1), UI.BRASS)
	for i in PREVIEW_COUNT:
		var sprite := AnimatedSprite2D.new()
		sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		info.add_child(sprite)
		_members.append(sprite)
	_others = UI.caption(info, "", Rect2i(117, 30, 21, 14), 10, UI.ICE)


## 显示当前编队而非候选名单，超过预览容量时留一格给剩余人数。
func refresh(roster: PrepRosterService) -> void:
	var units := roster.get_deployed_units()
	_deployed.text = "出击  %d / %d" % [units.size(), roster.get_max_deploy()]
	_funds.text = "%d G" % int(SaveManager.party_funds.get("gold", 0))
	var count := units.size() if units.size() <= PREVIEW_COUNT else PREVIEW_COUNT - 1
	_others.text = "+%d" % (units.size() - count) if count < units.size() else ""
	var pitch := mini(30, 132 / maxi(1, count))
	for i in _members.size():
		var sprite := _members[i]
		sprite.visible = i < count
		if sprite.visible:
			sprite.position = Vector2(74 + (i * 2 - count + 1) * pitch / 2 - (10 if count < units.size() else 0), 29)
			apply_unit_sprite(sprite, units[i])


## 允许使用同一资源的多个标签分别选中。
static func ensure_unique_label_settings(lbl: Label) -> void:
	if lbl != null and lbl.label_settings != null and not lbl.has_meta("_prep_unique_ls"):
		lbl.label_settings = lbl.label_settings.duplicate()
		lbl.set_meta("_prep_unique_ls", true)


static func set_label_color(lbl: Label, col: Color) -> void:
	if lbl == null:
		return
	ensure_unique_label_settings(lbl)
	if lbl.label_settings != null:
		lbl.label_settings.font_color = col


static func setup_item_row(row: ItemRow, name_width: float, _font_size: int) -> void:
	if row == null:
		return
	var name_lbl := row.get_node_or_null("ItemName") as Label
	if name_lbl != null:
		name_lbl.custom_minimum_size = Vector2(name_width, 0)
		name_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		UI.type_label(name_lbl)
		name_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	var dur_lbl := row.get_node_or_null("ItemDurability") as Label
	if dur_lbl != null:
		UI.type_label(dur_lbl, 8, UI.ICE)


static func collect_unit_slots(container: Node) -> Array[Dictionary]:
	var slots: Array[Dictionary] = []
	if container == null:
		return slots
	for child in container.get_children():
		var sprite := child.get_node_or_null("Sprite") as AnimatedSprite2D
		var lbl := child.get_node_or_null("NameLabel") as Label
		if sprite != null and lbl != null:
			if sprite.material != null:
				sprite.material = sprite.material.duplicate()
			ensure_unique_label_settings(lbl)
			# 名单统一使用站立帧，脚底对齐文字，预留光标位置。
			sprite.position = Vector2(10, 2)
			lbl.position.x = 20
			slots.append({"root": child, "sprite": sprite, "label": lbl})
	return slots


static func apply_unit_sprite(sprite: AnimatedSprite2D, unit: Unit, grayscale: bool = false, active: bool = false) -> void:
	if sprite == null:
		return
	if unit == null or not is_instance_valid(unit):
		sprite.visible = false
		return
	var map_sprite := unit.get_node_or_null("MapSprite2D") as AnimatedSprite2D
	if map_sprite == null or map_sprite.sprite_frames == null:
		sprite.visible = false
		return
	sprite.visible = true
	if sprite.sprite_frames != map_sprite.sprite_frames:
		sprite.sprite_frames = map_sprite.sprite_frames
	if not (sprite.material is ShaderMaterial):
		var mat := ShaderMaterial.new()
		mat.shader = UNIT_SHADER
		mat.set_shader_parameter("red_tint", false)
		mat.set_shader_parameter("remove_background", true)
		sprite.material = mat
	var shader_mat := sprite.material as ShaderMaterial
	shader_mat.set_shader_parameter("team", unit.team)
	shader_mat.set_shader_parameter("grayscale", grayscale)
	sprite.speed_scale = 1.5 if active else 1.0
	var anim := &"idle"
	if sprite.sprite_frames.has_animation(anim):
		sprite.play(anim)


static func get_unit_portrait(unit: Unit) -> Texture2D:
	if unit == null or not is_instance_valid(unit):
		return null
	var fallback: Texture2D = unit.class_data.class_card if unit.class_data != null else null
	return CHAPTER_DIALOGUE.load_portrait_texture(unit.unit_name, fallback)
