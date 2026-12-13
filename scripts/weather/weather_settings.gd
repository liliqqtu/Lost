extends RefCounted

## 全局画面偏好。模式 -1 跟随剧情，0 原图，1..6 固定天气，7 昼夜循环。
const NAMES := ["关闭", "日光", "月夜", "阵雨", "山雾", "落雪", "雨雾", "动态循环"]
const DEFAULTS := [0, 85, 100, 150, 120, 150, 150]
const FOLLOW := -1
const CYCLE := 7
const FILE := "user://map_weather.cfg"
var mode := FOLLOW
var levels := DEFAULTS.duplicate()


## 读取旧配置时逐项校验，单项损坏不会重置其他天气。
func read(path := FILE) -> void:
	var cfg := ConfigFile.new()
	if cfg.load(path) != OK:
		return
	var choice: Variant = cfg.get_value("map", "mode", FOLLOW)
	if choice is int and choice >= FOLLOW and choice <= CYCLE:
		mode = choice
	for i in range(1, 7):
		var value: Variant = cfg.get_value("strength", str(i), DEFAULTS[i])
		if value is int and value >= 0 and value <= 150:
			levels[i] = value


## 仅确认时落盘，不占用战役存档槽位。
func write(path := FILE) -> Error:
	var cfg := ConfigFile.new()
	cfg.set_value("map", "mode", mode)
	for i in range(1, 7):
		cfg.set_value("strength", str(i), levels[i])
	return cfg.save(path)


## 新建临时副本，取消预览时无需回写玩家设置。
func copy():
	var result = get_script().new()
	result.mode = mode
	result.levels = levels.duplicate()
	return result
