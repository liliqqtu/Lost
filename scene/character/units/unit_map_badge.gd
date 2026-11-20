extends Sprite2D
## 同一个角落显示救援与 Boss 标记。有两种状态时交替出现。

const RESCUE_ICON := preload("res://assets/graphics/UI/rescue_icon_blue.png")
const BOSS_ICON := preload("res://assets/graphics/UI/boss_shield_icon.png")
const BLINK_INTERVAL := 0.35

var _unit
var _was_carrying := false
var _elapsed := 0.0

func _ready() -> void:
	_unit = get_parent()
	name = "MapBadge"
	position = Vector2(8, 6)
	centered = false
	z_index = 2
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_process(0.0)

func _process(delta: float) -> void:
	var carrying := is_instance_valid(_unit.carried_unit)
	if carrying != _was_carrying:
		_elapsed = 0.0
		_was_carrying = carrying
	elif carrying:
		_elapsed = fmod(_elapsed + delta, BLINK_INTERVAL * 2.0)
	var show_rescue := carrying and _elapsed < BLINK_INTERVAL
	texture = RESCUE_ICON if show_rescue else BOSS_ICON
	visible = _unit.carried_by == null and (show_rescue or _unit.is_boss)
