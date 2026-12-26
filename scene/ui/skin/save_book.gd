extends RefCounted
## 存档卡和弹窗只负责呈现，沿用原有槽位读写、翻页和确认状态机。
const UI := preload("res://scene/ui/skin/pixel_ui.gd")
const SKY := preload("res://scene/ui/skin/skyline.gd")
const SHADER := preload("res://data/shader/save_slot_card.gdshader")
const STAGES := {"new_game": "旅程开始", "chapter_start": "章节开始", "prep": "战前准备", "cleared": "已通关"}
var _hints: Control


## 接入画面并保留失败提示层，弹窗打开时压暗下层记录。
func setup(menu: Control, chapter_save: bool) -> void:
	menu.get_node("BG").texture = SKY.texture()
	if UI.PACK.id != "classic":
		var scroll: ScrollBar = menu.get_node("SlotScrollBar")
		for key in ["scroll", "scroll_focus", "grabber", "grabber_highlight", "grabber_pressed"]:
			var style := scroll.get_theme_stylebox(key).duplicate() as StyleBoxFlat
			style.bg_color = UI.LIGHT if key.begins_with("grabber") else UI.INK
			style.border_color = UI.RIM
			scroll.add_theme_stylebox_override(key, style)
	UI.type_label(menu.get_node("HeaderBar/HeaderLabel"), 12, UI.LIGHT)
	UI.type_label(menu.get_node("SlotPosition"), 10)
	UI.type_label(menu.get_node("PlayTimePanel/LblPlayTimeTitle"), 10, UI.MUTED)
	UI.type_label(menu.get_node("PlayTimePanel/LblPlayTimeValue"), 10, UI.LIGHT)
	UI.type_label(menu.get_node("BottomHint"), 10, UI.RED)
	_hints = Control.new()
	menu.get_node("BottomHint").add_child(_hints)
	var touch := MobileControls.touch_layout_enabled()
	UI.key_hint(_hints, 0, 3, "A" if touch else "Z", "保存" if chapter_save else "确定")
	UI.key_hint(_hints, 48, 3, "B" if touch else "X", "跳过" if chapter_save else "返回")
	for card in menu.get_node("Cards").get_children():
		var frame := UI.panel(card, Rect2i(0, 0, 194, 30))
		frame.name = "Frame"
		frame.use_parent_material = true
		card.move_child(frame, 0)
		UI.fill(card, Rect2i(26, 5, 1, 20), UI.RIM)
		UI.caption(card, "", Rect2i(3, 0, 23, 30), 12, UI.MUTED, HORIZONTAL_ALIGNMENT_CENTER).name = "Index"
		UI.caption(card, "", Rect2i(32, 16, 123, 11), 8, UI.MUTED).name = "Stage"
		UI.caption(card, "", Rect2i(156, 3, 33, 24), 10, UI.ICE, HORIZONTAL_ALIGNMENT_CENTER).name = "LblDifficulty"
		var title: Label = card.get_node("LblChapter")
		UI.type_label(title)
		title.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		UI.place(title, 32, 3, 123, 13)
	var shade := UI.fill(menu, Rect2i(0, 0, 240, 160), UI.PACK.colors.save_shade)
	shade.hide()
	menu.move_child(shade, menu.get_node("ActionPanel").get_index())
	for path in ["ActionPanel", "ConfirmDialog", "DifficultyPanel"]:
		var popup: NinePatchRect = menu.get_node(path)
		UI.frame(popup, UI.PANEL, UI.BRASS)
		for label in popup.find_children("*", "Label", true, false):
			UI.type_label(label)
			label.custom_minimum_size.y = 12
		popup.visibility_changed.connect(_sync_shade.bind(menu, shade))
	menu.get_node("DifficultyPanel").get_child(0).label_settings.font_color = UI.LIGHT


## 写入错误占用按键提示的位置，避免盖字。
func show_error() -> void:
	_hints.hide()


## 多层确认框共用一层遮罩。
func _sync_shade(menu: Control, shade: ColorRect) -> void:
	shade.visible = menu.get_node("ActionPanel").visible or menu.get_node("ConfirmDialog").visible or menu.get_node("DifficultyPanel").visible


## 同一张卡片可能滚到空槽，必须清空前一条记录的难度和进度。
func populate(card: TextureRect, slot: int, meta: Dictionary) -> void:
	var title: Label = card.get_node("LblChapter")
	var badge: Label = card.get_node("LblDifficulty")
	var stage: Label = card.get_node("Stage")
	var empty: bool = meta.get("is_empty", true)
	card.get_node("Index").text = "%02d" % slot
	title.position.y = 8 if empty else 3
	title.label_settings.font_color = UI.MUTED if empty else UI.PAPER
	badge.visible = not empty
	stage.visible = not empty
	if empty:
		card.material = null
		title.text = "空白档案"
		return
	title.text = meta.get("chapter_name", "序章 一寸之遥的呼吸")
	badge.text = SaveManagerClass.normalize_difficulty(meta.get("difficulty", SaveManagerClass.DIFFICULTY_NORMAL))
	var hard := badge.text == SaveManagerClass.DIFFICULTY_HARD
	badge.label_settings.font_color = UI.RED if hard else UI.ICE
	var mat := ShaderMaterial.new()
	mat.shader = SHADER
	mat.set_shader_parameter("is_hard", hard)
	mat.set_shader_parameter("classic_tint", UI.PACK.id == "classic")
	card.material = mat
	var kind: String = meta.get("save_kind", "chapter_start")
	stage.text = "第 %d 回合" % int(meta.get("turn_count", 1)) if kind == "battle" else STAGES.get(kind, "章节开始")
	if meta.get("chapter_id") == "cleared":
		stage.text = "已通关"
	stage.text += "    " + SaveManager.format_play_time(int(meta.get("play_time_seconds", 0)))


## 当前项使用金色边线和槽号，困难色仅作用于底板。
func mark(cards: Array[TextureRect], current: int) -> void:
	for i in cards.size():
		var active := i == current
		var card := cards[i]
		var base := UI.PANEL if card.material else UI.PACK.colors.empty
		if UI.PACK.id != "classic" and card.material and card.material.get_shader_parameter("is_hard"):
			base = UI.PACK.colors.hard
		UI.frame(card.get_node("Frame"), base.lightened(0.06) if active else base, UI.LIGHT if active else UI.RIM)
		card.get_node("Index").label_settings.font_color = UI.LIGHT if active else UI.MUTED
