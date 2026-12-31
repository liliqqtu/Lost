extends RefCounted
## 地图和单位的指令共用焦点反馈，命令顺序与输入仍由各自的菜单维护。
const UI := preload("res://scene/ui/skin/pixel_ui.gd")
const MARGIN := 7
var _strip: TextureRect
var _stride := 14


## 光标在文字左侧留出一整格，选中条绘制于文字下层。
func setup(panel: Control, width: int) -> void:
	if panel is NinePatchRect:
		UI.frame(panel)
	_strip = TextureRect.new()
	UI.highlight(_strip)
	panel.add_child(_strip)
	panel.move_child(_strip, 0)
	_strip.size.x = width - 18
	var box: VBoxContainer = panel.get_node("VBox")
	box.position = Vector2(18, MARGIN)
	box.add_theme_constant_override("separation", 0)


## 特殊格上可同时出现很多动作，收紧行距并上移窗口以容纳最末一项。
func layout(panel: Control, labels: Array[Label], width: int) -> void:
	_stride = mini(14, (156 - 2 * MARGIN) / maxi(1, labels.size()))
	for label in labels:
		UI.type_label(label)
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		label.custom_minimum_size = Vector2(width - 22, _stride)
	panel.size = Vector2(width, MARGIN * 2 + _stride * labels.size())
	_strip.size = Vector2(width - 18, _stride)


## 文字颜色、底纹和手光标共用同一个索引，保证首帧和移项后对齐。
func select(labels: Array[Label], index: int, hand: Control) -> void:
	for i in labels.size():
		labels[i].label_settings.font_color = UI.LIGHT if i == index else UI.PAPER
	_strip.position = Vector2(13, MARGIN + index * _stride)
	hand.position = Vector2(-3, _strip.position.y + floorf((_stride - 16) / 2.0))
	hand.show()
