extends Node
class_name ActionMenu

##行动菜单（阶段四）：单位移动后弹出 物品 / 待机 / 运输队
##阶段五 5E：动态附加项（访问/开启/对话）追加在固定项之上
##阶段五 5A 升级：攻击也归入动态附加项（仅在攻击范围内有敌人时显示），
##实际菜单顺序 = 攻击 / 访问 / 开启 / 对话 / 救援 / 放下 / 交接 / 物品 / 待机 / 运输队 / 保存 / 主菜单
##背景和手光标随可见命令数量调整。
##绑定模式与 BattleForecast 一致：按名称绑定面板子节点，节点可由代码或编辑器创建

##手光标场景（与运输队面板同一实现模式）
const CURSOR_HAND_SCENE := preload("res://scene/ui/cursorhand.tscn")
const PANEL_WIDTH := 58
var _style := preload("res://scene/ui/skin/command_style.gd").new()

##换位时与屏幕左右边缘保留的间距（同战斗预览面板）
const PANEL_MARGIN := 2.0
##菜单纵向位置（屏幕固定高度）
const MENU_Y := 24.0

##菜单面板根节点（itemsbox 九宫格）
var _panel: Control
##固定菜单项 Label 列表（顺序即选项顺序：物品 / 待机 / 运输队）——注意攻击已不在这里
var _labels: Array[Label] = []
##动态附加项 Label 缓存（攻击 / 访问 / 开启 / 对话 / 救援 / 放下 / 交接），按需创建重复利用
var _extra_labels: Array[Label] = []
##当前选中项索引
var _selected := 0
##攻击项是否可用（决定"攻击"是否加入动态项）
var _attack_enabled := true
##运输队项是否可用（只有特定单位，如忒）
var _convoy_enabled := false
##手光标实例（挂在面板下，绘制在 VBox 之上）
var _hand: Control = null


##由外部传入面板根节点（itemsbox 九宫格，含 "VBox" 子节点），收集其下的 Label 作为菜单项
func setup(panel: Control) -> void:
	_panel = panel
	_panel.visible = false
	_style.setup(_panel, PANEL_WIDTH)
	##高度按选项数动态调整
	##手光标放在 VBox 之后添加，保证绘制在最上层
	_hand = CURSOR_HAND_SCENE.instantiate()
	_panel.add_child(_hand)
	for child in panel.get_node("VBox").get_children():
		if child is Label:
			_labels.append(child)


##打开菜单：attack_enabled 为攻击范围内是否有敌方单位；convoy_enabled 决定是否显示"运输队"
##extra_items 为动态附加项文本（5E：访问/开启/对话；5F：救援/放下/交接），排在固定项之上
##注意："攻击"由 attack_enabled 单独控制，extra_items 里不应再包含"攻击"
func open(attack_enabled: bool, convoy_enabled: bool = false, extra_items: Array[String] = []) -> void:
	_attack_enabled = attack_enabled
	_convoy_enabled = convoy_enabled
	_selected = 0
	## 隐藏或显示"运输队"选项（固定项索引 2：物品=0 待机=1 运输队=2）
	for i in _labels.size():
		_labels[i].visible = i != 2 or convoy_enabled
	## 组装完整动态项：攻击（若可用） + 附加项，索引 0 起
	var full_extras: Array[String] = []
	if attack_enabled:
		full_extras.append("攻击")
	for item in extra_items:
		full_extras.append(item)
	_show_items(full_extras, PANEL_WIDTH)


## 二级选择菜单只显示候选人。复用手光标和选中条，不暴露物品、待机等指令。
func open_targets(names: Array[String]) -> void:
	_selected = 0
	for label in _labels:
		label.hide()
	_show_items(names, 84)


func _show_items(full_extras: Array[String], width: int) -> void:
	## 附加项 Label：不足则创建，多余则隐藏
	var vbox: VBoxContainer = _panel.get_node("VBox")
	while _extra_labels.size() < full_extras.size():
		var label := Label.new()
		vbox.add_child(label)
		_extra_labels.append(label)
	for i in _extra_labels.size():
		_extra_labels[i].visible = i < full_extras.size()
		if i < full_extras.size():
			_extra_labels[i].text = full_extras[i]
			_extra_labels[i].clip_text = width != PANEL_WIDTH
			_extra_labels[i].text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS if width != PANEL_WIDTH else TextServer.OVERRUN_NO_TRIMMING
	## 动态项排到固定项之上：按顺序插到 VBox 顶部
	for i in full_extras.size():
		vbox.move_child(_extra_labels[i], i)
	_style.layout(_panel, _visible_labels(), width)
	vbox.reset_size()
	_panel.position.y = minf(MENU_Y, 158 - _panel.size.y)
	_refresh()
	_panel.visible = true


##关闭菜单
func close() -> void:
	_panel.visible = false


##移动选中项，dir 为 -1（上）或 1（下）；边界=最后一个可见项（运输队可隐藏、附加项可变）
func move_selection(dir: int) -> void:
	var next := clampi(_selected + dir, 0, _max_visible_index())
	if next != _selected:
		AudioManager.play_se(AudioCatalog.UI_MOVE)
	_selected = next
	_refresh()


##按显示顺序返回当前可见的菜单项 Label（动态项在前、固定项在后）
func _visible_labels() -> Array[Label]:
	var out: Array[Label] = []
	for label in _extra_labels:
		if label.visible:
			out.append(label)
	for label in _labels:
		if label.visible:
			out.append(label)
	return out


##最后一个可见菜单项的索引（= 可见项数 - 1）
func _max_visible_index() -> int:
	return _visible_labels().size() - 1


##当前选中项文本
func get_selected_text() -> String:
	var labels := _visible_labels()
	if _selected >= 0 and _selected < labels.size():
		return labels[_selected].text
	return ""


##当前选中项索引
func get_selected() -> int:
	var labels := _visible_labels()
	if _selected < 0 or _selected >= labels.size():
		return -1
	var selected := labels[_selected]
	if _labels.has(selected):
		var extras_count := 0
		for label in _extra_labels:
			if label.visible:
				extras_count += 1
		return extras_count + _labels.find(selected)
	return _extra_labels.find(selected)


##左右换位：单位在屏幕左半边时菜单放右侧，右半边时放左侧，避免遮挡单位
##逻辑与 BattleForecast.update_side 一致
func update_side(unit: Unit, camera: Camera2D) -> void:
	var view_width: float = _panel.get_viewport().get_visible_rect().size.x
	var screen_x: float = unit.global_position.x - camera.get_screen_center_position().x + view_width * 0.5
	if screen_x < view_width * 0.5:
		_panel.position.x = view_width - _panel.size.x - PANEL_MARGIN
	else:
		_panel.position.x = PANEL_MARGIN


##刷新菜单项高亮与手光标位置
func _refresh() -> void:
	_style.select(_visible_labels(), _selected, _hand)
