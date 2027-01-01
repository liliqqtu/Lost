extends NinePatchRect

## Authored campaigns reuse team sprites. Identify the visible unit under
## the map cursor without entering the full status screen or taking input.
const UI := preload("res://scene/ui/skin/pixel_ui.gd")
const WIDTH := 94
const MARGIN := Vector2(4, 4)

var _bm: BattleManager
var _talk_hint: Callable
var _shown: Unit
var _name_label: Label
var _team: Label
var _hp: Label
var _health: ColorRect
var _hint: Label


func setup(manager: BattleManager, talk_hint: Callable) -> void:
	_bm = manager
	_talk_hint = talk_hint
	name = "ContentUnitCard"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	UI.frame(self)
	_name_label = UI.caption(self, "", Rect2i(6, 4, 60, 12), 10, UI.LIGHT)
	_team = UI.caption(self, "", Rect2i(66, 4, 22, 12), 10, UI.ICE, HORIZONTAL_ALIGNMENT_RIGHT)
	_hp = UI.caption(self, "", Rect2i(6, 16, 46, 11), 8)
	UI.fill(self, Rect2i(52, 19, 36, 4), UI.INK)
	_health = UI.fill(self, Rect2i(52, 19, 36, 4), UI.GREEN)
	_hint = UI.caption(self, "", Rect2i(6, 28, 82, 11), 10, UI.LIGHT)
	for label in [_name_label, _hint]:
		label.clip_text = true
		label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	hide()


func _cursor_unit() -> Unit:
	if not is_instance_valid(_bm) or _bm.phase != 0 or _bm.battle_over:
		return null
	if _bm.state not in [BattleManager.State.CURSOR, BattleManager.State.UNIT_SELECTED, BattleManager.State.CANTO_MOVING]:
		return null
	var cursor := _bm.cursor
	if not is_instance_valid(cursor) or not cursor.is_processing() or not cursor.is_visible_in_tree():
		return null
	var unit := _bm.get_unit_at(cursor.cell)
	if not is_instance_valid(unit) or not unit.is_visible_in_tree() or unit.hp <= 0 or unit.carried_by != null:
		return null
	return unit if _bm.fog.is_unit_visible(unit) else null


func _process(_delta: float) -> void:
	var unit := _cursor_unit()
	if unit == null:
		_shown = null
		hide()
		return
	# Menu, dialogue and phase transitions invalidate the cached query. Avoid
	# simulating event rewards on every frame while the cursor is stationary.
	if unit != _shown:
		_shown = unit
		_name_label.text = unit.unit_name.replace("\n", " ").replace("\r", " ")
		_team.text = ["我军", "敌军", "友军"][unit.team]
		_team.label_settings.font_color = [UI.ICE, UI.RED, UI.GREEN][unit.team]
		_hint.text = str(_talk_hint.call(unit)).replace("\n", " ").replace("\r", " ")
		_hint.visible = not _hint.text.is_empty()
		size = Vector2(WIDTH, 43 if _hint.visible else 31)
		_hp.text = "HP %d/%d" % [unit.hp, unit.max_hp]
		_health.size.x = maxf(1.0, roundf(36.0 * unit.hp / maxi(1, unit.max_hp)))
		_health.color = UI.RED if unit.hp * 4 <= unit.max_hp else UI.GREEN
	# Terrain occupies the right edge. Switch left corners to clear the cursor.
	var transform_to_ui := get_canvas_transform().affine_inverse() * _bm.cursor.get_global_transform_with_canvas()
	var cell_rect := transform_to_ui * Rect2(Vector2.ZERO, Vector2.ONE * Global.TILE_SIZE)
	position = MARGIN
	if Rect2(position, size).grow(3.0).intersects(cell_rect):
		position.y = get_viewport_rect().end.y - size.y - MARGIN.y
	show()
