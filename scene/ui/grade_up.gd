extends Control
##"""升级场景（升级系统）：人物升级后由战斗动画加载，显示职业/等级/八项能力与加点动画
##Add 下 8 个 add_up 子节点按 HP 力量 魔力 技术 速度 幸运 防御 魔防 排列，
##对应能力加点时显示并播放；多个加点依次播放（前一个快播完时开始下一个）
##人物转职后也调用此场景显示能力变化
##数据全部实时读取 Unit，播完自动隐藏，无需输入"""

##加点能力键（与 Add 子节点顺序一致，也与 BattleCalculator.LEVEL_STAT_KEYS 一致）
const STAT_KEYS := ["hp", "str", "mag", "skl", "spd", "luk", "def_h", "res"]

##前一个加点动画快播完时开始下一个（add_up 全程约 1.2s）
const NEXT_DELAY := 0.9
##全部播完后停留时长
const FINISH_STAY := 5.0

@onready var _class_name_label: Label = $ClassName
@onready var _level_label: Label = $level
@onready var _card: TextureRect = $Card
@onready var _stats: Control = $AbilityStats
@onready var _add: Control = $Add

const UI := preload("res://scene/ui/skin/pixel_ui.gd")
const TITLES := ["HP", "力量", "魔力", "技巧", "速度", "幸运", "防守", "魔防"]
var _name_label: Label


## 采用固定格位，让未成长的属性留在原位。星光与加点数字始终对齐对应行。
func _ready() -> void:
	$BG.hide()
	$MG.hide()
	var paper := UI.panel(self, Rect2i(3, 48, 234, 109), UI.PANEL, UI.BRASS)
	move_child(paper, 0)
	UI.fill(paper, Rect2i(4, 4, 226, 18), UI.PACK.colors.header)
	UI.fill(paper, Rect2i(4, 22, 226, 1), UI.BRASS)
	UI.caption(paper, "能力提升", Rect2i(10, 4, 60, 18), 12, UI.LIGHT)
	_name_label = UI.caption(paper, "", Rect2i(133, 4, 91, 18), 12, UI.PAPER, HORIZONTAL_ALIGNMENT_CENTER)
	UI.type_label(_class_name_label, 10, UI.ICE)
	UI.place(_class_name_label, 60, 52, 54, 18)
	UI.caption(paper, "Lv", Rect2i(108, 4, 13, 18), 10, UI.LIGHT)
	UI.type_label(_level_label)
	UI.place(_level_label, 123, 52, 15, 18)
	_card.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_card.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	UI.place(_card, 138, 73, 96, 80)
	UI.place(_stats, 0, 0, 136, 160)
	UI.place(_add, 0, 0, 136, 160)
	move_child(_add, -1)
	for i in STAT_KEYS.size():
		var x := 10 + (i / 4) * 64
		var y := 76 + i % 4 * 19
		if i % 2 == 0:
			UI.fill(paper, Rect2i(x - 5, y - 48, 63, 18), UI.PACK.colors.stripe)
		UI.caption(paper, TITLES[i], Rect2i(x - 2, y - 48, 22, 18), 10, UI.ICE)
		var value: Label = _stats.get_node(STAT_KEYS[i])
		UI.type_label(value)
		UI.place(value, x + 22, y, 17, 18)
		_add.get_child(i).position = Vector2(x + 47, y + 5)


##"""播放升级演出：填充职业/等级/卡片/八项能力（升级后的当前值），
##按 gains（BattleCalculator.roll_level_up 结果）依次播放加点动画，await 到播完"""
func play_for(unit: Unit, gains: Dictionary, time_scale: float = 1.0) -> void:
	var scale := maxf(time_scale, 0.01)
	_name_label.text = unit.unit_name
	var cd: ClassData = unit.class_data
	_class_name_label.text = cd.job_name if cd else ""
	_card.texture = cd.class_card if cd else null
	_level_label.text = str(unit.lv)

	##八项能力：HP 用最大生命，其余直接读字段
	for key in STAT_KEYS:
		var value := str(unit.max_hp) if key == "hp" else str(unit.get(key))
		var label: Label = _stats.get_node(key)
		label.text = value
		label.label_settings.font_color = UI.PAPER

	##加点动画：默认全部隐藏，仅加点的项依次播放
	for child in _add.get_children():
		child.visible = false
	visible = true
	var music := AudioManager.push_scoped_bgm(self, AudioCatalog.SE_LEVEL_UP)
	for i in STAT_KEYS.size():
		var delta: int = int(gains.get(STAT_KEYS[i], 0))
		if delta > 0:
			var anim = _add.get_child(i)
			_stats.get_node(STAT_KEYS[i]).label_settings.font_color = UI.GREEN
			anim.visible = true
			anim.play(delta, scale)
			await get_tree().create_timer(NEXT_DELAY / scale).timeout

	await get_tree().create_timer(FINISH_STAY / scale).timeout
	visible = false
	AudioManager.pop_scoped_bgm(music)
