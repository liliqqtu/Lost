extends Control

const UI := preload("res://scene/ui/skin/pixel_ui.gd")


## 战斗结算仍更新原来的经验条和数字，外框仅负责排版。
func _ready() -> void:
	UI.PACK.apply_art(self)
	$BG.hide()
	var frame := UI.panel(self, Rect2i(32, 132, 176, 24), UI.PANEL, UI.BRASS)
	move_child(frame, 0)
	UI.caption(frame, "经验", Rect2i(9, 4, 24, 16), 10, UI.LIGHT)
	UI.place($ExpBar, 68, 141, 100, 7)
	UI.type_label($Exp, 10, UI.ICE)
	UI.place($Exp, 174, 136, 25, 16)
