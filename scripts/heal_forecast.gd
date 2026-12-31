extends NinePatchRect

## 杖的预览只读取结算给出的实际回复量，切换目标时不修改单位或装备。
const UI := preload("res://scene/ui/skin/pixel_ui.gd")
const BAR_WIDTH := 68
var _icon: TextureRect
var _caster: Label
var _staff: Label
var _uses: Label
var _recipient: Label
var _index: Label
var _before: Label
var _gain: Label
var _after: Label
var _current_bar: ColorRect
var _result_bar: ColorRect


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	UI.frame(self, UI.PANEL, UI.BRASS)
	size = Vector2(84, 94)
	UI.fill(self, Rect2i(4, 4, 76, 31), UI.PACK.colors.ally)
	_icon = TextureRect.new()
	_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	add_child(_icon)
	UI.place(_icon, 6, 5, 16, 16)
	_caster = UI.caption(self, "", Rect2i(25, 6, 52, 14), 10, UI.ICE)
	_staff = UI.caption(self, "", Rect2i(7, 21, 48, 13))
	_uses = UI.caption(self, "", Rect2i(55, 21, 22, 13), 10, UI.PAPER, HORIZONTAL_ALIGNMENT_RIGHT)
	_recipient = UI.caption(self, "", Rect2i(7, 37, 46, 13), 10, UI.LIGHT)
	_index = UI.caption(self, "", Rect2i(53, 37, 24, 13), 8, UI.MUTED, HORIZONTAL_ALIGNMENT_RIGHT)
	_before = UI.caption(self, "", Rect2i(7, 51, 44, 13))
	_gain = UI.caption(self, "", Rect2i(51, 51, 26, 13), 10, UI.GREEN, HORIZONTAL_ALIGNMENT_RIGHT)
	UI.fill(self, Rect2i(7, 65, BAR_WIDTH + 2, 6), UI.INK)
	_result_bar = UI.fill(self, Rect2i(8, 66, BAR_WIDTH, 4), UI.GREEN)
	_current_bar = UI.fill(self, Rect2i(8, 66, BAR_WIDTH, 4), UI.ICE)
	UI.caption(self, "治疗后", Rect2i(7, 73, 32, 14))
	_after = UI.caption(self, "", Rect2i(39, 73, 38, 14), 10, UI.GREEN, HORIZONTAL_ALIGNMENT_RIGHT)
	for label in [_caster, _staff, _recipient]:
		label.clip_text = true
		label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS


func refresh(caster: Unit, staff: Weapon, target: Unit, amount: int, index: int, count: int) -> void:
	_icon.texture = staff.icon
	_caster.text = caster.unit_name
	_staff.text = staff.display_name
	_uses.text = str(staff.durability)
	_uses.label_settings.font_color = UI.RED if staff.durability == 1 else UI.PAPER
	_recipient.text = target.unit_name
	_index.text = "%d/%d" % [index + 1, count] if count > 1 else ""
	_before.text = "HP  %d" % target.hp
	_gain.text = "+%d" % amount
	_after.text = "%d/%d" % [target.hp + amount, target.max_hp]
	_current_bar.size.x = roundf(float(BAR_WIDTH) * target.hp / target.max_hp)
	_result_bar.size.x = roundf(float(BAR_WIDTH) * (target.hp + amount) / target.max_hp)
