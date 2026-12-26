extends Control
##"""对话场景（阶段五 5E 重构）：talk.tscn 的控制脚本，加载进关卡的 CanvasLayer 下
##节点结构（编辑器搭建）：
##  BG            背景CG（关卡内对话为空；剧情演绎时传指定图片）
##  Dialogue      九宫格对话框（MarginContainer/Label 正文 + DialogueArrow 箭头）
##  Left1/Left2/Right1/Right2  肖像槽（子节点 Bubble 气泡，说话者显示）
##用法：open(lines, portraits, bg) 播放，closed 信号通知播完
##  lines 每项 {"speaker": 名字, "text": 台词, "side": "left1"/"left2"/"right1"/"right2"}
##  系统提示（如"获得了伤药！"）省略 side，不显示肖像与气泡
##  portraits：{说话人名: Texture2D}，所有源图在导入 Godot 前统一面向左侧；仅在左侧槽（left1/left2）显示时水平翻转以朝向对话中心
##逐字显示：yes/no 补齐当前文字，再滚动一行或进入下一句；"start"=跳过全部
##输入由 BattleManager 在 DIALOGUE 状态转发到 handle_input"""

signal closed

@onready var bg: TextureRect = $BG
@onready var dialogue: TextBox = $Dialogue
@onready var arrow: TextureRect = $Dialogue/DialogueArrow
@onready var text_label: Label = $Dialogue/MarginContainer/Label
@onready var _dialogue_bounds := dialogue.get_rect()
@onready var _autowrap_mode := text_label.autowrap_mode

##四个肖像槽：槽位名 -> TextureRect
@onready var slots: Dictionary = {
	"left1": $Left1,
	"left2": $Left2,
	"right1": $Right1,
	"right2": $Right2,
}

##逐字速度（秒/字）
const UI := preload("res://scene/ui/skin/pixel_ui.gd")
var _speaker_plate: NinePatchRect
var _speaker_name: Label
const CHAR_DELAY := 0.04
const MAX_VISIBLE_ROWS := 3

var _lines: Array = []
var _portraits: Dictionary = {}
var _index := 0
var _rows := PackedStringArray()
var _first_row := 0
var _active := false
var _typing := false
var _type_tween: Tween
##说话人名 -> 首次登场时登记的槽位名
var _speaker_sides: Dictionary = {}
var _mouth_slot: TextureRect
var _mouth_base: Texture2D
var _mouth_elapsed := 0.0
## 战场地图说话光标回调（由 BattleMapInteraction 注入；未注入时零延迟跳过）
var speaker_gate: Callable = Callable()
var speaker_sync: Callable = Callable()
var speaker_presenter: Callable = Callable()
var _waiting_speaker := false
var _play_session := 0


## 商店使用独立的窄行排版。剧情三行高 51px，含上下内边距后仍能留出姓名签。
func _ready() -> void:
	UI.frame(dialogue, UI.PANEL, UI.BRASS)
	# 尾尖与框底重叠三像素，左右肖像沿用各自的翻转方向。
	var tip := Image.create(12, 9, false, Image.FORMAT_RGBA8)
	for y in 9:
		var start := maxi(0, y - 2)
		var end := 7 + y / 2
		for x in range(start, end + 1):
			var edge := x == start or x == end or y == 8
			tip.set_pixel(x, y, UI.BRASS if edge else UI.PANEL)
	var tail := ImageTexture.create_from_image(tip)
	for slot in slots.values():
		slot.get_node("Bubble").texture = tail
	var prompt := Image.create(16, 16, false, Image.FORMAT_RGBA8)
	for y in 5:
		prompt.fill_rect(Rect2i(4 + y, 5 + y, 9 - y * 2, 1), UI.LIGHT if y < 3 else UI.BRASS)
	arrow.texture = ImageTexture.create_from_image(prompt)
	UI.type_label(text_label, 12)
	UI.line_height(text_label, 17)
	text_label.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	text_label.size_flags_horizontal = Control.SIZE_FILL
	_speaker_plate = UI.panel(dialogue, Rect2i(0, -15, 60, 17), UI.PACK.colors.header, UI.BRASS)
	_speaker_name = UI.caption(_speaker_plate, "", Rect2i(4, 1, 52, 14), 10, UI.LIGHT, HORIZONTAL_ALIGNMENT_CENTER)
	_speaker_plate.hide()
	visible = false
	set_process(false)
	##箭头上下浮动：动画锚点偏移（不捕获 position，Dialogue 改尺寸后不会漂移）
	var tween := create_tween()
	tween.set_loops()
	tween.tween_property(arrow, "offset_top", -14.0, 0.6)
	tween.parallel().tween_property(arrow, "offset_bottom", 2.0, 0.6)
	tween.tween_property(arrow, "offset_top", -16.0, 0.6)
	tween.parallel().tween_property(arrow, "offset_bottom", 0.0, 0.6)


##打开对话：lines 空直接结束；portraits 说话人->肖像贴图；bg 背景CG（null=关卡内对话不显示）
func open(lines: Array, portraits: Dictionary = {}, bg_texture: Texture2D = null) -> void:
	if lines.is_empty():
		closed.emit()
		return
	_lines = lines.duplicate(true)
	_portraits = portraits
	_index = 0
	_active = true
	_waiting_speaker = false
	_play_session += 1
	_clear_all_slots()
	_speaker_sides.clear()
	##背景：关卡内对话为空
	if bg_texture == null:
		bg.visible = false
	else:
		bg.texture = bg_texture
		bg.visible = true
	_present_and_show_current_line()


## 根据当前句是否为新加入的地图说话单位，决定先隐藏对话框并等待光标到位，或直接显示。
func _present_and_show_current_line() -> void:
	var line: Dictionary = _lines[_index]
	if speaker_gate.is_valid() and speaker_gate.call(line):
		_waiting_speaker = true
		_stop_mouth()
		if _type_tween != null and _type_tween.is_valid():
			_type_tween.kill()
		_typing = false
		visible = false
		var my_session := _play_session
		if speaker_presenter.is_valid():
			await speaker_presenter.call(line)
		if not _active or my_session != _play_session or not is_inside_tree():
			return
		_waiting_speaker = false
		visible = true
		_show_line(_index)
		return
	if speaker_sync.is_valid():
		speaker_sync.call(line)
	visible = true
	_show_line(_index)


##外部输入入口（由 BattleManager 在 DIALOGUE 状态转发）
func handle_input(event: InputEvent) -> void:
	if not _active or not event.is_pressed() or event.is_echo():
		return
	if _waiting_speaker:
		if event.is_action_pressed("start"):
			AudioManager.play_se(AudioCatalog.UI_CONFIRM)
			_finish()
		return
	if event.is_action_pressed("yes") or event.is_action_pressed("no"):
		AudioManager.play_se(AudioCatalog.UI_CONFIRM)
		if _typing:
			_complete_line()
		elif _first_row + MAX_VISIBLE_ROWS < _rows.size():
			_show_line(_index, _first_row + 1)
		else:
			_index += 1
			if _index >= _lines.size():
				_finish()
			else:
				_present_and_show_current_line()
	elif event.is_action_pressed("start"):
		AudioManager.play_se(AudioCatalog.UI_CONFIRM)
		_finish()


## 清理全部槽位与气泡
func _clear_all_slots() -> void:
	_stop_mouth()
	for side_name in slots:
		var slot: TextureRect = slots[side_name]
		slot.visible = false
		slot.texture = null
		var bubble := slot.get_node_or_null("Bubble") as TextureRect
		if bubble != null:
			bubble.visible = false


##显示第 i 句。超出三行时保留两行，只逐字显示新进入的末行。
func _show_line(i: int, first_row: int = 0) -> void:
	_stop_mouth()
	var line: Dictionary = _lines[i]
	var cue: StringName = line.get("cue", &"")
	var speaker: String = line.get("speaker", "")
	var side: String = line.get("side", _speaker_sides.get(speaker, ""))
	if first_row == 0:
		var text: String = line.get("text", "")
		var scroll: bool = line.get("paginate", true)
		_rows = dialogue.get_wrapped_lines(text) if scroll else PackedStringArray([text])
		text_label.autowrap_mode = TextServer.AUTOWRAP_OFF if scroll else _autowrap_mode
		if not cue.is_empty():
			AudioManager.play_se(cue)
	_first_row = first_row

	# 动态引入角色：角色第一次说话或变更槽位时，显示肖像并设置朝向
	if speaker != "" and side != "" and slots.has(side):
		_speaker_sides[speaker] = side
		var slot: TextureRect = slots[side]
		slot.visible = true
		move_child(slot, get_child_count() - 1)
		if _portraits.has(speaker):
			slot.texture = _portraits[speaker]
			if slot.texture.has_meta("story_mouth_frames"):
				_mouth_slot = slot
				_mouth_base = slot.texture
				_mouth_elapsed = 0.0
				set_process(true)
		slot.flip_h = side.begins_with("left")

	_update_bubbles(speaker)
	var visible_rows := _rows.slice(first_row, first_row + MAX_VISIBLE_ROWS)
	var text := "\n".join(visible_rows)
	text_label.text = text
	if first_row == 0:
		dialogue.resize_to_text(text)
		if _rows.size() > MAX_VISIBLE_ROWS:
			dialogue.size.x = dialogue.custom_maximum_size.x
		_position_dialogue(_speaker_sides.get(speaker, ""))
		_speaker_plate.visible = not speaker.is_empty() and _speaker_sides.has(speaker)
		if _speaker_plate.visible:
			var width := clampi(speaker.length() * 10 + 16, 44, 90)
			_speaker_plate.size.x = width
			_speaker_plate.position.x = dialogue.size.x - width if side.begins_with("right") else 0.0
			_speaker_name.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			_speaker_name.size.x = width - 8
			_speaker_name.text = speaker
	arrow.visible = false
	var revealed := 0 if first_row == 0 else text.length() - visible_rows[-1].length()
	_start_typing(revealed, text.length(), cue.is_empty())


##固定底边，三行时向上长一行；右侧说话时固定右边。
func _position_dialogue(side: String) -> void:
	var x := _dialogue_bounds.position.x
	if side.begins_with("right"):
		x = _dialogue_bounds.end.x - dialogue.size.x
	dialogue.position = Vector2(x, _dialogue_bounds.end.y - dialogue.size.y)


##说话者的槽位显示气泡，其余隐藏；系统提示（无槽位）全部隐藏
func _update_bubbles(speaker: String) -> void:
	for side_name in slots:
		var slot: TextureRect = slots[side_name]
		(slot.get_node("Bubble") as TextureRect).visible = false
	if speaker != "" and _speaker_sides.has(speaker):
		(slots[_speaker_sides[speaker]].get_node("Bubble") as TextureRect).visible = true


##逐字显示当前句
func _start_typing(revealed: int, total: int, audible: bool) -> void:
	text_label.visible_characters = revealed
	if revealed >= total:
		_complete_line()
		return
	_typing = true
	if _type_tween != null and _type_tween.is_valid():
		_type_tween.kill()
	_type_tween = create_tween()
	_type_tween.tween_method(_reveal_characters.bind(audible), revealed, total, (total - revealed) * CHAR_DELAY)
	_type_tween.finished.connect(_on_typing_done)


func _reveal_characters(count: int, audible: bool) -> void:
	if audible and count > text_label.visible_characters and is_visible_in_tree():
		AudioManager.play_se(AudioCatalog.UI_TALK_TICK, 0.02, 0.12, -12.0)
	text_label.visible_characters = count


##打字自然结束
func _on_typing_done() -> void:
	_typing = false
	_stop_mouth()
	arrow.visible = true


##立即显示完整句（yes 打断打字时）
func _complete_line() -> void:
	if _type_tween != null and _type_tween.is_valid():
		_type_tween.kill()
	text_label.visible_characters = -1
	_typing = false
	_stop_mouth()
	arrow.visible = true


##结束：隐藏整个对话场景、广播
func _finish() -> void:
	_active = false
	_waiting_speaker = false
	_play_session += 1
	_typing = false
	if _type_tween != null and _type_tween.is_valid():
		_type_tween.kill()
	_clear_all_slots()
	_speaker_sides.clear()
	visible = false
	closed.emit()

func _process(delta: float) -> void:
	if _typing and _mouth_base != null:
		_mouth_elapsed += delta
		var frames: Array = _mouth_base.get_meta("story_mouth_frames")
		var frame := int(_mouth_elapsed / 0.11) % 4
		_mouth_slot.texture = [_mouth_base, frames[0], frames[1], frames[0]][frame]

func _stop_mouth() -> void:
	if _mouth_slot != null:
		_mouth_slot.texture = _mouth_base
	_mouth_slot = null
	_mouth_base = null
	set_process(false)
