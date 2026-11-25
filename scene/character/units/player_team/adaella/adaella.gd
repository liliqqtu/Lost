extends Unit

func _init() -> void:
	# 天马跨越河面与山地，墙壁通行仍取决于关卡地形。
	move_table.merge({"河流": 1, "河": 1, "湖": 1, "高山": 1, "山地": 1, "森林": 1}, true)
