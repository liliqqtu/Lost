class_name TextBox
extends NinePatchRect
##"""通用文字框（信息查看系统）：textbox.tscn 的控制脚本
##textbox.tscn 是从 talk.tscn 的 Dialogue 分离出来的独立场景，两处共用一个文字框实现：
##  - 对话系统（talk.tscn 实例它作正文框，控制逐字显示和翻页）
##  - 信息查看系统（InfoViewer 实例它显示描述）
##show_text(text)：按完整文字测量并自适应尺寸，立即显示信息说明。
##hide_box()：隐藏。
##注意：不在 _ready 里隐藏自身——talk.tscn 也实例本场景，可见性由 talk 根节点控制"""

##文字框下边界（屏幕固定，位置随内容高度上移；GBA 240×160，底部留 4px 边距）
const BOX_BOTTOM := 156.0
##文字框左边缘固定
const BOX_X := 8.0

@onready var arrow: TextureRect = $DialogueArrow
@onready var margin: MarginContainer = $MarginContainer
@onready var text_label: Label = $MarginContainer/Label


func _ready() -> void:
	##信息查看不翻页，箭头常隐藏（对话模式下箭头仍由 talk.gd 控制）
	arrow.visible = false


##显示一段文字：测量整段内容并自适应尺寸，立即完整显示
func show_text(text: String) -> void:
	text_label.text = text
	text_label.visible_characters = -1
	resize_to_text(text)
	position = Vector2(BOX_X, BOX_BOTTOM - size.y)
	visible = true

#改变位置
func set_pos(pos: Vector2) -> void:
	position = pos

##隐藏文字框
func hide_box() -> void:
	visible = false


##按 Label 的换行方式测量文字，位置由使用方决定。
func resize_to_text(text: String) -> void:
	var padding := _get_padding()
	var available := (custom_maximum_size - padding).min(text_label.custom_maximum_size)
	var paragraph := _layout_text(text, available.x)
	var content := paragraph.get_size()
	content.y += maxi(0, paragraph.get_line_count() - 1) * _get_line_spacing()
	size = (content.ceil().min(available) + padding).clamp(custom_minimum_size, custom_maximum_size)


func get_text_pages(text: String) -> PackedStringArray:
	var available := (custom_maximum_size - _get_padding()).min(text_label.custom_maximum_size)
	var paragraph := _layout_text(text, available.x)
	var spacing := _get_line_spacing()
	var pages := PackedStringArray()
	var page_start := 0
	var page_height := 0.0
	for line_index in paragraph.get_line_count():
		var line_height := paragraph.get_line_size(line_index).y
		if page_height > 0.0 and ceilf(page_height + spacing + line_height) > available.y:
			var next_page_start := paragraph.get_line_range(line_index).x
			pages.append(text.substr(page_start, next_page_start - page_start).trim_suffix("\n"))
			page_start = next_page_start
			page_height = 0.0
		page_height += line_height + (spacing if page_height > 0.0 else 0.0)
	pages.append(text.substr(page_start))
	return pages


##先折行，再交给对话场景逐行推进。行内字符和手动换行的空行均保留。
func get_wrapped_lines(text: String) -> PackedStringArray:
	if text.is_empty():
		return PackedStringArray([""])
	var width := minf(custom_maximum_size.x - _get_padding().x, text_label.custom_maximum_size.x)
	var paragraph := _layout_text(text, width)
	var lines := PackedStringArray()
	for index in paragraph.get_line_count():
		var span := paragraph.get_line_range(index)
		lines.append(text.substr(span.x, span.y - span.x).trim_suffix("\n").trim_suffix("\r"))
	return lines


func _get_padding() -> Vector2:
	return Vector2(
		margin.get_theme_constant("margin_left") + margin.get_theme_constant("margin_right"),
		margin.get_theme_constant("margin_top") + margin.get_theme_constant("margin_bottom"))


func _get_line_spacing() -> float:
	var settings := text_label.label_settings
	return settings.line_spacing if settings != null else text_label.get_theme_constant("line_spacing")


func _layout_text(text: String, width: float) -> TextParagraph:
	var settings := text_label.label_settings
	var font := settings.font if settings != null and settings.font != null else text_label.get_theme_font("font")
	var font_size := settings.font_size if settings != null else text_label.get_theme_font_size("font_size")
	var paragraph := TextParagraph.new()
	paragraph.break_flags = TextServer.BREAK_MANDATORY | TextServer.BREAK_WORD_BOUND | TextServer.BREAK_ADAPTIVE | text_label.autowrap_trim_flags
	paragraph.width = width
	paragraph.add_string(text, font, font_size, text_label.language)
	return paragraph
