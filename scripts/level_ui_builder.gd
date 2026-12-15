extends RefCounted

## 每个关卡保留一份装配器，供战斗特写按需加载。面板节点由关卡的 CanvasLayer 持有。
const FORECAST_SCENE := preload("res://scene/ui/battle_preview.tscn")
const ACTION_MENU_SCRIPT := preload("res://scripts/action_menu.gd")
const WEAPON_SELECT_MENU_SCRIPT := preload("res://scripts/weapon_select_menu.gd")
const ITEM_MENU_SCRIPT := preload("res://scripts/item_menu.gd")
const TRADE_MENU_SCRIPT := preload("res://scripts/trade_menu.gd")
const CONVOY_SCENE := preload("res://scene/ui/convoy.tscn")
const BATTLE_ANIMATION_SCENE_PATH := "res://scene/ui/battle_animation.tscn"
const UNIT_INFO_PANEL_SCENE := preload("res://scene/ui/unit_info_panel.tscn")
const TERRAIN_INFO_PANEL_SCENE := preload("res://scene/ui/terrain_info_panel.tscn")
##信息查看控制器（信息查看系统，代码构建）
const INFO_VIEWER_SCRIPT := preload("res://scripts/info_viewer.gd")
##九宫格背景（行动菜单/物品栏共用，5F/UI 升级）
const ITEMSBOX_SCENE := preload("res://scene/ui/itemsbox.tscn")
const PROMOTION_SELECT_SCENE := preload("res://scene/ui/promotion_select.tscn")
const PROMOTION_CEREMONY_SCENE := preload("res://scene/ui/promotion_ceremony.tscn")

var canvas: CanvasLayer
var battle_manager: BattleManager
var label_setting: LabelSettings
var _warming := false


## 固定显示层级。运输队填充和系统菜单沿用关卡钩子，信息查看器在目标面板之后创建。
func setup(layer: CanvasLayer, manager: BattleManager, labels: LabelSettings,
		seed_convoy: Callable, setup_system_ui: Callable) -> void:
	canvas = layer
	battle_manager = manager
	label_setting = labels
	var terrain_info := TERRAIN_INFO_PANEL_SCENE.instantiate()
	terrain_info.setup(battle_manager)
	canvas.add_child(terrain_info)
	_setup_battle_forecast()
	_setup_action_menu()
	_setup_weapon_select_menu()
	_setup_item_menu()
	_setup_trade()
	_setup_convoy(seed_convoy)
	setup_system_ui.call()
	_setup_battle_animation()
	_setup_unit_info_panel()
	_setup_info_viewer()
	_setup_promotion_ui()


##初始化战斗预览面板
func _setup_battle_forecast() -> void:
	var forecast := FORECAST_SCENE.instantiate()
	canvas.add_child(forecast)
	forecast.setup()
	battle_manager.set_forecast_panel(forecast)


##初始化行动菜单（面板节点代码创建，之后可移入 tscn 用编辑器布局）
func _setup_action_menu() -> void:
	var menu := ACTION_MENU_SCRIPT.new()
	canvas.add_child(menu)
	menu.setup(_build_action_menu_panel())
	battle_manager.set_action_menu(menu)


##初始化武器选择界面（攻击前选择武器与预览属性）
func _setup_weapon_select_menu() -> void:
	var menu := WEAPON_SELECT_MENU_SCRIPT.new()
	canvas.add_child(menu)
	battle_manager.set_weapon_select_menu(menu)


##初始化物品菜单（阶段五 5D）：面板代码构建，挂在 CanvasLayer 下
func _setup_item_menu() -> void:
	var menu := ITEM_MENU_SCRIPT.new()
	canvas.add_child(menu)
	battle_manager.set_item_menu(menu)


##初始化交换界面（5F）：面板代码构建，挂在 CanvasLayer 下
func _setup_trade() -> void:
	var trade := TRADE_MENU_SCRIPT.new()
	canvas.add_child(trade)
	battle_manager.set_trade_menu(trade)


##初始化运输队面板：挂在 CanvasLayer 下，初始物品由关卡 _seed_convoy 提供
func _setup_convoy(seed_convoy: Callable) -> void:
	var convoy := CONVOY_SCENE.instantiate()
	canvas.add_child(convoy)
	convoy.visible = false
	battle_manager.set_convoy_panel(convoy)
	seed_convoy.call()
	convoy.current_items.text = str(ConvoyStore.get_current_items())


## 保留特写在 CanvasLayer 中的绘制位置。地图模式不加载特写，切换模式时仍可按需创建。
func _setup_battle_animation() -> void:
	battle_manager.set_battle_scene_factory(_create_battle_animation.bind(canvas.get_child_count()))
	battle_manager.turn_started.connect(_warm_battle)


## 在回合开始时异步读取场景，主线程装配仍走原工厂，避免与首次确认争用同一个实例。
func _warm_battle(_team: int) -> void:
	if _warming or Global.map_battle_enabled or battle_manager.combat.battle_scene != null:
		return
	if DisplayServer.get_name() == "headless":
		return
	_warming = true
	# 先在主线程解析特写脚本和类依赖，工作线程只读取场景及动画资源。
	var entry_script := load("res://scene/ui/battle_animation.gd") as GDScript
	if entry_script != null and ResourceLoader.load_threaded_request(BATTLE_ANIMATION_SCENE_PATH,"PackedScene") == OK:
		var tree := canvas.get_tree()
		while ResourceLoader.load_threaded_get_status(BATTLE_ANIMATION_SCENE_PATH) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			await tree.process_frame
		var packed := ResourceLoader.load_threaded_get(BATTLE_ANIMATION_SCENE_PATH) as PackedScene
		if packed != null and is_instance_valid(battle_manager) and battle_manager.is_inside_tree():
			battle_manager.combat.get_full_scene()
	_warming = false


## 仅在首次特写时实例化，按装配时记录的索引插入面板下方。
func _create_battle_animation(overlay_index: int) -> Node:
	var scene := load(BATTLE_ANIMATION_SCENE_PATH) as PackedScene
	if scene == null:
		return null
	var battle_anim := scene.instantiate() as Node2D
	battle_anim.hide()
	canvas.add_child(battle_anim)
	canvas.move_child(battle_anim, overlay_index)
	if battle_manager.weather_source is Node and battle_manager.camera != null:
		var director := load("res://scene/battle/battle_presentation.gd") as GDScript
		if director != null and director.can_instantiate():
			var presentation: Node2D = director.new()
			presentation.name = "BattlePresentation"
			canvas.add_child(presentation)
			canvas.move_child(presentation,overlay_index)
			presentation.setup(battle_anim,battle_manager)
			battle_anim.presentation = presentation
	return battle_anim


##初始化人物信息面板（阶段五 5B）：挂在 CanvasLayer 下覆盖地图
func _setup_unit_info_panel() -> void:
	var info_panel := UNIT_INFO_PANEL_SCENE.instantiate()
	canvas.add_child(info_panel)
	info_panel.visible = false
	battle_manager.set_unit_info_panel(info_panel)


##初始化信息查看器（信息查看系统）：挂 CanvasLayer（文字框最上层），
##经 BattleManager 分发给物品菜单/运输队/人物面板（须在各面板创建之后调用）
func _setup_info_viewer() -> void:
	var viewer := INFO_VIEWER_SCRIPT.new()
	viewer.name = "InfoViewer"
	canvas.add_child(viewer)
	battle_manager.set_info_viewer(viewer)


##初始化转职选择框与转职仪式舞台（挂 CanvasLayer 最上层覆盖面板）
func _setup_promotion_ui() -> void:
	var select := PROMOTION_SELECT_SCENE.instantiate()
	var ceremony := PROMOTION_CEREMONY_SCENE.instantiate()
	canvas.add_child(select)
	canvas.add_child(ceremony)
	battle_manager.set_promotion_ui(select, ceremony)


##构建行动菜单面板（5F/UI 升级）：itemsbox 九宫格背景（宽 48，高度随选项数动态调整）
##+ VBox（内容区从九宫格上/左边距起）+ 固定项 Label（物品/待机/运输队）
func _build_action_menu_panel() -> Control:
	var panel: NinePatchRect = ITEMSBOX_SCENE.instantiate()
	panel.name = "Action Menu"
	panel.visible = false
	var vbox := VBoxContainer.new()
	vbox.name = "VBox"
	vbox.position = Vector2(13, 13)
	vbox.add_theme_constant_override("separation", 0)
	panel.add_child(vbox)
	for text in ["物品", "待机", "运输队", "保存", "主菜单"]:
		var label := Label.new()
		label.text = text
		label.custom_minimum_size = Vector2(28, 10)
		label.label_settings = label_setting
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		vbox.add_child(label)
	canvas.add_child(panel)
	return panel
