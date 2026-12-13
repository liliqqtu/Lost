extends Control
## 星星沿阿基米德螺线生成，生成阶段用时约为 count × spawn_interval。
## 升级系统：改为受控播放——grade_up 场景调用 play() 触发，不再 _ready 自动播放

## Arrowt 每帧停留的秒数。当前共有 6 帧，播完后显示 +1 并播放加点音效。
@export_range(0.01, 1.0, 0.01, "or_greater", "suffix:s") var arrow_frame_interval := 0.2

const STAR_SCENE := preload("res://scene/ui/star.tscn")
## 角度
var theta := 0.0
## 变化的角度
var theta_change := TAU / 15
var spawn_timer := 0.0

## 下一个星星的时间
var spawn_interval := 0.08
var a := 2
var b := 2
## 一共出现的星星数量
var count := 15

var _delta := 1
var _delta_label: Label = null
var _time_scale := 1.0

func _ready() -> void:
	$"1".visible = false
	$"+".visible = false
	$Arrowt.visible = false


## 依序生成星星、逐帧播放箭头，再显示 +N（常规升级为 +1，转职兼容 +2/+3 等）。
func play(delta: int = 1, time_scale: float = 1.0) -> void:
	_delta = maxi(1, delta)
	_time_scale = maxf(time_scale, 0.01)
	count = 15
	theta = 0.0
	$"1".visible = false
	$"+".visible = false
	if _delta_label != null:
		_delta_label.visible = false
	play_star()
	await get_tree().create_timer((spawn_interval * count - arrow_frame_interval * 6) / _time_scale).timeout
	if not is_inside_tree():
		return
	$Arrowt.visible = true
	await play_arrowt()

func play_arrowt() -> void:
	var arrow: Sprite2D = $Arrowt
	for frame in range(arrow.hframes * arrow.vframes):
		if not is_inside_tree():
			return
		arrow.frame = frame
		await get_tree().create_timer(arrow_frame_interval / _time_scale).timeout
	if not is_inside_tree():
		return
	# AudioManager 触发一次加点音效，无需等待音效播完即可显示 +N。
	AudioManager.play_se(AudioCatalog.SE_STAT_UP)
	$"+".visible = true
	if _delta == 1:
		$"1".visible = true
	else:
		if _delta_label == null:
			_delta_label = Label.new()
			_delta_label.position = Vector2(2, -1)
			var ls := preload("res://assets/graphics/UI/label_settings.tres").duplicate() as LabelSettings
			ls.font_size = 9
			ls.font_color = Color(1.0, 0.96, 0.72, 1.0)
			ls.outline_size = 2
			ls.outline_color = Color(0.18, 0.12, 0.05, 1.0)
			_delta_label.label_settings = ls
			add_child(_delta_label)
		_delta_label.text = str(_delta)
		_delta_label.visible = true


func play_star():
	while count:
		if not is_inside_tree():
			return
		count = count - 1
		theta += theta_change
		spawn_star()
		await get_tree().create_timer(spawn_interval / _time_scale).timeout


func spiral_position() -> Vector2:
	var r = a + b * theta

	return Vector2(
		cos(theta) * r,
		sin(theta) * r
	)

func spawn_star():
	var star = STAR_SCENE.instantiate()

	star.position = spiral_position()
	star.frame = 2
	add_child(star)

	theta += theta_change
