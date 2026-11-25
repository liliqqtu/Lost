extends "res://scene/character/units/unit.gd"

## 山贼模板可在高山通行。
func _init() -> void:
	move_table["高山"] = 3
