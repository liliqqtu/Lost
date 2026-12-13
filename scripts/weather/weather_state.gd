extends RefCounted
class_name WeatherState

## 地图与战斗共用的天气状态真源。维护模式、剧情交叉渐变、昼夜进度与地表干湿积雪，提供只读渲染快照。

const SETTINGS := preload("res://scripts/weather/weather_settings.gd")
const CYCLE_SECONDS := 120.0
const STAGES := [4, 1, 3, 6, 2, 5]

var settings := SETTINGS.new()
var settings_path := SETTINGS.FILE
var paused := false
var chapter_mode := 0
var mode := 0
var phase := 0.0
var wetness := 0.0
var snow_cover := 0.0
var cycle_speed := 1.0
var clock := 3.6

var _levels: Array = SETTINGS.DEFAULTS.duplicate()
var _old := 0
var _duration := 0.0
var _elapsed := 0.0
var _backup := []


## 初始化章节默认天气并读取玩家本地偏好。
func setup(initial: int) -> void:
	settings.read(settings_path)
	chapter_mode = clampi(initial, 0, SETTINGS.CYCLE)
	choose(settings, settings.mode, true)


## 应用指定配置和模式；settled 为真时按稳态初始化积水与积雪。
func choose(profile: SETTINGS, choice: int, settled: bool) -> void:
	_levels = profile.levels.duplicate()
	mode = chapter_mode if choice == SETTINGS.FOLLOW else clampi(choice, 0, SETTINGS.CYCLE)
	_duration = 0.0
	_elapsed = 0.0
	if settled:
		wetness = 0.9 if mode in [3, 6] else 0.0
		snow_cover = 1.0 if mode == 5 else 0.0


## 试验场或外部控制器直接切换天气入口。
func select(choice: int, settled := false) -> void:
	choose(settings, choice, settled)


## 剧情指令改变章节默认天气，仅在玩家设为随章节且未预览时触发交叉淡化。
func change_chapter(next: int, seconds := 4.0) -> bool:
	if next < 0 or next > SETTINGS.CYCLE:
		return false
	chapter_mode = next
	if settings.mode != SETTINGS.FOLLOW or not _backup.is_empty():
		return false
	_old = mode
	choose(settings, next, false)
	if next != SETTINGS.CYCLE and _old != SETTINGS.CYCLE and _old != next:
		_duration = maxf(0.0, seconds)
		_elapsed = 0.0
	return true


## 打开天气面板预览时备份当前天气、渐变和地表积水积雪进度。
func preview(profile: SETTINGS, choice: int) -> void:
	if _backup.is_empty():
		_backup = [mode, wetness, snow_cover, phase, _duration, _elapsed, _old]
	choose(profile, choice, true)


## 退出天气面板时恢复或保存配置，并保持原有时间与地表连贯性。
func end_preview(saved: bool) -> void:
	if _backup.is_empty():
		return
	var old_mode: int = _backup[0]
	phase = _backup[3]
	choose(settings, settings.mode if saved else old_mode, false)
	wetness = _backup[1]
	snow_cover = _backup[2]
	if not saved or old_mode == mode:
		_duration = _backup[4]
		_elapsed = _backup[5]
		_old = _backup[6]
	_backup.clear()


## 导出当前战中天气快照（不含本机偏好配置）。
func snapshot() -> Dictionary:
	return {"chapter": chapter_mode, "phase": phase, "wet": wetness, "snow": snow_cover}


## 从战中快照恢复章节天气目标、昼夜进度和地表湿润/积雪状态。
func restore(data: Variant) -> bool:
	if not data is Dictionary:
		return false
	for key in ["chapter", "phase", "wet", "snow"]:
		if typeof(data.get(key)) not in [TYPE_FLOAT, TYPE_INT] or not is_finite(data[key]):
			return false
	chapter_mode = clampi(int(data.chapter), 0, SETTINGS.CYCLE)
	phase = clampf(data.phase, 0.0, 1.0)
	wetness = clampf(data.wet, 0.0, 1.0)
	snow_cover = clampf(data.snow, 0.0, 1.0)
	choose(settings, settings.mode, false)
	return true


## 判断当前是否处于完全关闭且无残留渐变的状态。
func is_idle_off() -> bool:
	return paused or (mode == 0 and _elapsed >= _duration)


## 推进一帧天气时钟、昼夜循环与地表干湿积雪状态（仅应由唯一时间源调用）。
func advance(delta: float) -> void:
	if is_idle_off():
		return
	clock += delta
	_elapsed = minf(_duration, _elapsed + delta)
	if mode == SETTINGS.CYCLE:
		phase = fposmod(phase + delta * cycle_speed / CYCLE_SECONDS, 1.0)
	var state := get_render_state()
	if state.active:
		step_surface(delta, state.sky.z + state.front.y, state.front.x)


## 按当前降雨与降雪权重逐步更新地表积水蒸发和融雪径流。
func step_surface(delta: float, rain: float, snow: float) -> void:
	if delta <= 0.0:
		return
	var previous := snow_cover
	snow_cover = move_toward(snow_cover, minf(1.0, snow), delta * (0.22 if snow > 0.1 else 0.09))
	var runoff := maxf(0.0, previous - snow_cover) * 0.8
	wetness = minf(1.0, move_toward(wetness, minf(1.0, rain), delta * (0.17 if rain > 0.1 else 0.055)) + runoff)


## 计算当前帧的只读渲染状态，供地图与战斗画面共享，绝不推进时间。
func get_render_state() -> Dictionary:
	var a := mode
	var b := 0
	var t := 0.0
	var sun := 0.25
	if mode == SETTINGS.CYCLE:
		sun = phase
		var stage := fposmod(phase, 1.0) * STAGES.size()
		a = STAGES[int(stage)]
		b = STAGES[(int(stage) + 1) % STAGES.size()]
		t = smoothstep(0.60, 1.0, fposmod(stage, 1.0))
	elif _elapsed < _duration:
		a = _old
		b = mode
		t = smoothstep(0.0, _duration, _elapsed)
	var weights := [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0]
	weights[a] += float(_levels[a]) * (1.0 - t) * 0.01
	weights[b] += float(_levels[b]) * t * 0.01
	var sky := Vector4(weights[1], weights[2], weights[3], weights[4])
	var front := Vector2(weights[5], weights[6])
	var active := sky.length_squared() + front.length_squared() > 0.000001
	var effective_sun := sun if mode == SETTINGS.CYCLE else -1.0
	var arc := effective_sun * TAU
	var sun_dir := Vector2(-0.8 if effective_sun < 0.0 else -cos(arc), -0.64).normalized()
	var elevation := 0.86 if effective_sun < 0.0 else 0.36 + absf(sin(arc)) * 0.68
	var evening := 0.0 if effective_sun < 0.0 else pow(absf(cos(arc)), 5.0)
	var dawn_mix := 0.0 if effective_sun < 0.0 else _smoothstep(-0.2, 0.2, cos(arc))
	var night := 0.0 if effective_sun < 0.0 else _smoothstep(-0.1, 0.73, -sin(arc))
	return {
		"active": active,
		"mode": mode,
		"chapter_mode": chapter_mode,
		"settings_mode": settings.mode,
		"a": a,
		"b": b,
		"t": t,
		"weights": weights,
		"levels": _levels.duplicate(),
		"sky": sky,
		"front": front,
		"sun": effective_sun,
		"clock": clock,
		"phase": phase,
		"wetness": wetness,
		"snow_cover": snow_cover,
		"paused": paused,
		"cycle_speed": cycle_speed,
		"sun_direction": sun_dir,
		"elevation": elevation,
		"evening": evening,
		"dawn_mix": dawn_mix,
		"night": night,
	}


## 本地标量 smoothstep，避免版本差异并确保与 GLSL 一致。
static func _smoothstep(edge0: float, edge1: float, x: float) -> float:
	var u := clampf((x - edge0) / (edge1 - edge0), 0.0, 1.0)
	return u * u * (3.0 - 2.0 * u)
