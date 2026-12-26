extends RefCounted

const UI := preload("res://scene/ui/skin/pixel_ui.gd")

## 配置地图单位的小血条，并按剩余 HP 比例更新颜色与显示状态。

static func setup(bar: ProgressBar) -> void:
	if bar == null:
		return
	bar.min_value = 0
	bar.show_percentage = false
	var background := StyleBoxFlat.new()
	background.bg_color = Color.BLACK
	bar.add_theme_stylebox_override("background", background)
	bar.add_theme_stylebox_override("fill", StyleBoxFlat.new())


static func update(bar: ProgressBar, hp: int, max_hp: int) -> void:
	if bar == null:
		return
	bar.max_value = max_hp
	bar.value = hp
	bar.visible = hp < max_hp
	if not bar.visible:
		return
	var fill := bar.get_theme_stylebox("fill") as StyleBoxFlat
	var ratio := float(hp) / float(max_hp)
	if ratio <= 0.25:
		fill.bg_color = UI.PACK.colors.hp_low
	elif ratio <= 0.5:
		fill.bg_color = UI.PACK.colors.hp_mid
	else:
		fill.bg_color = UI.PACK.colors.hp_high
