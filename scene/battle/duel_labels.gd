extends Node2D

const UI := preload("res://scene/ui/skin/pixel_ui.gd")


## 战斗转场姓名条：适配 240x160 复古战棋顶部两角
const BOX: Rect2 = Rect2(3.0, 3.0, 84.0, 27.0)
const FONT_SIZE: int = 8
static var C_INK: Color = UI.PACK.colors.duel_ink
static var C_GOLD: Color = UI.PACK.colors.duel_edge
var _bg: Array[Color] = [UI.PACK.colors.duel_ally, UI.PACK.colors.duel_enemy, UI.PACK.colors.duel_other]
var _names: Array[String] = ["", ""]
var _hp: Array[Vector2i] = [Vector2i(0, -1), Vector2i(0, -1)]
var _teams: Array[int] = [0, 0]
var _reveal: float = 0.0


## 初始化为隐藏状态
func _init() -> void:
	reveal(0.0)


## 每次战斗调用时更新双方单位快照并重绘，不保留 Unit 引用
func bind_units(left: Unit, right: Unit) -> void:
	var units: Array[Unit] = [left, right]
	for i: int in range(2):
		_hp[i] = Vector2i(maxi(0, int(units[i].hp)), maxi(0, int(units[i].max_hp))) if units[i] != null else Vector2i(0, -1)
		_names[i] = String(units[i].unit_name) if units[i] != null else ""
		_teams[i] = int(units[i].team) if units[i] != null else 0
	queue_redraw()


## 由外部驱动淡入与边缘小幅滑入（0 隐藏，1 可见）
func reveal(amount: float) -> void:
	_reveal = clampf(amount, 0.0, 1.0)
	visible = _reveal > 0.0
	modulate.a = _reveal
	queue_redraw()


## 在 240x160 屏幕顶部两角绘制姓名条，避免遮挡中央视野
func _draw() -> void:
	if _reveal <= 0.0:
		return
	var slide: float = (1.0 - _reveal) * 12.0
	_draw_card(0, roundf(BOX.position.x - slide))
	_draw_card(1, roundf(240.0 - BOX.position.x - BOX.size.x + slide))


## 绘制单侧复古战棋姓名条（像素金边、中文名、HP 与 1px 血条）
func _draw_card(idx: int, x: float) -> void:
	var font: Font = preload("res://assets/fonts/default_font.tres")
	var hp: Vector2i = _hp[idx]
	if hp.y < 0 or font == null:
		return
	var y: float = BOX.position.y
	var bg: Color = _bg[_teams[idx]] if _teams[idx] >= 0 and _teams[idx] < 3 else UI.PACK.colors.duel_neutral
	draw_rect(Rect2(x, y, BOX.size.x, BOX.size.y), C_INK)
	draw_rect(Rect2(x + 1.0, y + 1.0, BOX.size.x - 2.0, BOX.size.y - 2.0), C_GOLD)
	draw_rect(Rect2(x + 2.0, y + 2.0, BOX.size.x - 4.0, BOX.size.y - 4.0), bg)
	draw_rect(Rect2(x + 2.0, y + 14.0, BOX.size.x - 4.0, BOX.size.y - 16.0), bg.darkened(0.38))
	var ix: float = x + 4.0
	var iw: float = BOX.size.x - 8.0
	_draw_text(font, Vector2(ix, y + 11.0), _clip(font, _names[idx], iw), UI.PACK.colors.duel_text)
	var hp_str: String = "%d/%d" % [hp.x, hp.y]
	_draw_text(font, Vector2(ix, y + 20.0), "HP", C_GOLD)
	_draw_text(font, Vector2(roundf(ix + iw - font.get_string_size(hp_str, HORIZONTAL_ALIGNMENT_LEFT, -1.0, FONT_SIZE).x), y + 20.0), hp_str, UI.PACK.colors.duel_text)
	draw_rect(Rect2(ix, y + 23.0, iw, 1.0), C_INK)
	if hp.x > 0:
		var ratio: float = clampf(float(hp.x) / float(maxi(1, hp.y)), 0.0, 1.0)
		draw_rect(Rect2(ix, y + 23.0, maxf(1.0, roundf(iw * ratio)), 1.0), UI.PACK.colors.duel_low if ratio <= 0.25 else UI.PACK.colors.duel_hp)


## 绘制带 1px 深色阴影的像素文字
func _draw_text(font: Font, position: Vector2, text: String, color: Color) -> void:
	draw_string(font, position + Vector2(1.0, 1.0), text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, FONT_SIZE, C_INK)
	draw_string(font, position, text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, FONT_SIZE, color)


## 按像素宽度截断超长姓名
func _clip(font: Font, text: String, max_w: float) -> String:
	var s: String = text
	var suffix: String = ""
	while s.length() > 1 and font.get_string_size(s + suffix, HORIZONTAL_ALIGNMENT_LEFT, -1.0, FONT_SIZE).x > max_w:
		s = s.left(s.length() - 1)
		suffix = ".."
	return s + suffix
