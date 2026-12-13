class_name PrepScreen
extends CanvasLayer

## 战前准备系统主控制器（场景预布局于 prep_screen.tscn）。
## 管理主菜单、人物选择、物品整理、支援关系、进入地图与通用弹窗。

signal battle_started

enum Screen { MAIN, UNIT_SELECT, ITEM_HUB, SUPPORTS, MAP_SUB }
enum Overlay { NONE, UNIT_INFO, TRADE, CONVOY, SHOP, TALK, PROMO_SELECT, PROMO_CEREMONY, START_CONFIRM }

const MENU_ITEMS := [
	{"label": "人物选择", "info": "决定本关出击的同伴\n并查看人员状态"},
	{"label": "物品整理", "info": "整理人物所持物品、交换\n存取运输队或购买基础装备"},
	{"label": "支援关系", "info": "查看同伴间的支援等级\n与回顾已解锁的支援对话"},
	{"label": "进入地图", "info": "查看地图与敌军信息\n调整我方出击位置或保存"},
	{"label": "记录", "info": "保存当前战前整备进度\n下次读取将直接进入战前准备"},
]

var capture_input := true

var _level: Level
var _roster_service: PrepRosterService
var _screen := Screen.MAIN
var _overlay := Overlay.NONE
var _main_index := 0
var _confirm_choice := 0
var _bgm_scope := 0
var _pending_promo_unit: Unit
var _pending_promo_item: Item
var _main_labels: Array[Label] = []

@onready var _backdrop: Control = $Root/Backdrop
@onready var _backdrop_strip: Control = $Root/Backdrop/Strip
@onready var _main_panel: Control = $Root/MainMenu
@onready var _main_chapter_no: Label = $Root/MainMenu/ChapterNoTag/ChapterNoLabel
@onready var _main_chapter_sub: Label = $Root/MainMenu/BannerTab/ChapterSubLabel
@onready var _main_highlight: TextureRect = $Root/MainMenu/MenuPanel/Highlight
@onready var _main_items_box: Control = $Root/MainMenu/MenuPanel/MenuItems
@onready var _main_info_label: Label = $Root/MainMenu/InfoPanel/InfoLabel
@onready var _main_cursor: Control = $Root/MainMenu/MenuPanel/Cursor

@onready var _unit_select: PrepUnitSelect = $Root/UnitSelect
@onready var _item_hub: PrepItemHub = $Root/ItemHub
@onready var _supports: PrepSupports = $Root/Supports
@onready var _map_ctrl: PrepMapController = $Root/MapController

@onready var _info_viewer: InfoViewer = $Root/InfoViewer
@onready var _unit_info: UnitInfoPanel = $Root/UnitInfoPanel
@onready var _trade_menu: TradeMenu = $Root/TradeMenu
@onready var _convoy_panel: ConvoyPanel = $Root/ConvoyPanel
@onready var _shop_panel: ShopPanel = $Root/ShopPanel
@onready var _talk_panel: Control = $Root/TalkPanel
@onready var _promo_select: PromotionSelectPanel = $Root/PromoSelectPanel
@onready var _promo_ceremony: PromotionCeremony = $Root/PromoCeremony

@onready var _confirm_box: NinePatchRect = $Root/ConfirmBox
@onready var _confirm_yes: Label = $Root/ConfirmBox/ConfirmYes
@onready var _confirm_no: Label = $Root/ConfirmBox/ConfirmNo
@onready var _confirm_cursor: Control = $Root/ConfirmBox/ConfirmCursor
@onready var _toast_box: NinePatchRect = $Root/ToastBox
@onready var _toast_label: Label = $Root/ToastBox/ToastLabel
var _toast_tween: Tween


func _init() -> void:
	name = "PrepScreen"
	layer = 60


func _ready() -> void:
	visible = false
	PrepUIStyle.play_backdrop_scroll(self, _backdrop_strip)
	for child in _main_items_box.get_children():
		var lbl := child as Label
		if lbl != null:
			PrepUIStyle.ensure_unique_label_settings(lbl)
			_main_labels.append(lbl)
	PrepUIStyle.ensure_unique_label_settings(_confirm_yes)
	PrepUIStyle.ensure_unique_label_settings(_confirm_no)

	_unit_select.closed.connect(_on_subscreen_closed)
	_unit_select.inspect_requested.connect(_open_unit_info)
	_unit_select.start_battle_requested.connect(_open_start_confirm)

	_item_hub.set_info_viewer(_info_viewer)
	_item_hub.closed.connect(_on_subscreen_closed)
	_item_hub.inspect_requested.connect(_open_unit_info)
	_item_hub.open_trade_requested.connect(_open_trade)
	_item_hub.open_convoy_requested.connect(_open_convoy)
	_item_hub.open_shop_requested.connect(_open_shop)
	_item_hub.open_promotion_requested.connect(_open_promotion)

	_supports.closed.connect(_on_subscreen_closed)
	_supports.inspect_requested.connect(_open_unit_info)
	_supports.replay_dialogue_requested.connect(_open_talk)

	_map_ctrl.back_to_prep_requested.connect(_on_subscreen_closed)
	_map_ctrl.save_requested.connect(_save_preparations)
	_map_ctrl.inspect_requested.connect(_open_unit_info)
	_map_ctrl.start_battle_requested.connect(_open_start_confirm)

	_trade_menu.closed.connect(_on_overlay_closed)
	_convoy_panel.set_info_viewer(_info_viewer)
	_convoy_panel.closed.connect(_on_overlay_closed)
	_shop_panel.closed.connect(_on_overlay_closed)
	_unit_info.set_info_viewer(_info_viewer)
	_talk_panel.closed.connect(_on_overlay_closed)
	_promo_select.confirmed.connect(_on_promo_confirmed)
	_promo_select.cancelled.connect(_on_overlay_closed)


func open_for_level(level: Level, prep_meta: Dictionary = {}) -> void:
	_level = level
	_roster_service = PrepRosterService.new()
	_roster_service.setup_for_level(
		level,
		prep_meta.get("deployed_ids", []),
		prep_meta.get("deploy_cells", {})
	)
	_screen = Screen.MAIN
	_overlay = Overlay.NONE
	_main_index = 0
	visible = true
	_backdrop.visible = true
	_refresh_chapter_header()
	_enter_screen(Screen.MAIN)
	if AudioManager != null:
		AudioManager.stop_bgm(0.1, true)
		_bgm_scope = AudioManager.push_scoped_bgm(self, AudioCatalog.BGM_PREPARATIONS, 0.15)


func run(level: Level, prep_meta: Dictionary = {}) -> void:
	open_for_level(level, prep_meta)
	await battle_started


func _refresh_chapter_header() -> void:
	var ch := int(_level.get("chapter")) if _level != null and "chapter" in _level else 2
	var info := ChapterTitle.info_for_chapter(ch)
	_main_chapter_no.text = str(info.get("chapter", "第%d章" % ch))
	_main_chapter_sub.text = str(info.get("title", ""))


func _enter_screen(target: int) -> void:
	_screen = target
	_main_panel.visible = target == Screen.MAIN
	_backdrop.visible = target != Screen.MAP_SUB
	_unit_select.close()
	_item_hub.close()
	_supports.close()
	_map_ctrl.close()
	match target:
		Screen.MAIN:
			_refresh_main()
		Screen.UNIT_SELECT:
			_unit_select.open(_roster_service, _main_chapter_sub.text)
		Screen.ITEM_HUB:
			_item_hub.open(_roster_service)
		Screen.SUPPORTS:
			_supports.open(_roster_service)
		Screen.MAP_SUB:
			_map_ctrl.open(_level, _roster_service)


func _refresh_main() -> void:
	for i in _main_labels.size():
		PrepUIStyle.set_label_color(_main_labels[i], PrepUIStyle.COLOR_GOLD if i == _main_index else PrepUIStyle.COLOR_TEXT)
	_main_highlight.position = Vector2(14, 12 + _main_index * 15)
	_main_cursor.position = Vector2(2, 10 + _main_index * 15)
	_main_info_label.text = MENU_ITEMS[_main_index]["info"]


func _unhandled_input(event: InputEvent) -> void:
	if not capture_input or not visible or not event.is_pressed() or event.is_echo():
		return
	handle_input(event)
	get_viewport().set_input_as_handled()


func handle_input(event: InputEvent) -> void:
	if not visible or not event.is_pressed() or event.is_echo():
		return
	if _overlay != Overlay.NONE:
		_handle_overlay_input(event)
		return
	match _screen:
		Screen.MAIN:
			_handle_main_input(event)
		Screen.UNIT_SELECT:
			_unit_select.handle_input(event)
		Screen.ITEM_HUB:
			_item_hub.handle_input(event)
		Screen.SUPPORTS:
			_supports.handle_input(event)
		Screen.MAP_SUB:
			_map_ctrl.handle_input(event)


func _handle_main_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_up"):
		_main_index = posmod(_main_index - 1, MENU_ITEMS.size())
		AudioManager.play_se(AudioCatalog.UI_MOVE)
		_refresh_main()
	elif event.is_action_pressed("ui_down"):
		_main_index = posmod(_main_index + 1, MENU_ITEMS.size())
		AudioManager.play_se(AudioCatalog.UI_MOVE)
		_refresh_main()
	elif event.is_action_pressed("start"):
		AudioManager.play_se(AudioCatalog.UI_CONFIRM)
		_open_start_confirm()
	elif event.is_action_pressed("yes"):
		AudioManager.play_se(AudioCatalog.UI_CONFIRM)
		match _main_index:
			0: _enter_screen(Screen.UNIT_SELECT)
			1: _enter_screen(Screen.ITEM_HUB)
			2: _enter_screen(Screen.SUPPORTS)
			3: _enter_screen(Screen.MAP_SUB)
			4: _save_preparations()


func _handle_overlay_input(event: InputEvent) -> void:
	match _overlay:
		Overlay.UNIT_INFO:
			if _unit_info.handle_info_input(event):
				return
			if event.is_action_pressed("R") or event.is_action_pressed("no"):
				AudioManager.play_se(AudioCatalog.UI_INFO_CLOSE)
				_unit_info.hide_panel()
				_on_overlay_closed()
			elif event.is_action_pressed("ui_left"):
				AudioManager.play_se(AudioCatalog.UI_MOVE)
				_unit_info.cycle_page(-1)
			elif event.is_action_pressed("ui_right"):
				AudioManager.play_se(AudioCatalog.UI_MOVE)
				_unit_info.cycle_page(1)
			elif event.is_action_pressed("ui_up") or event.is_action_pressed("ui_down"):
				_cycle_info_unit(1 if event.is_action_pressed("ui_down") else -1)
		Overlay.TRADE:
			_trade_menu.handle_input(event)
		Overlay.CONVOY:
			_convoy_panel.handle_input(event)
		Overlay.SHOP:
			_shop_panel.handle_input(event)
		Overlay.TALK:
			_talk_panel.handle_input(event)
		Overlay.PROMO_SELECT:
			_promo_select.handle_input(event)
		Overlay.START_CONFIRM:
			_handle_confirm_input(event)


func _cycle_info_unit(dir: int) -> void:
	var units: Array = _unit_info.all_units
	if units.size() <= 1:
		return
	var idx := units.find(_unit_info.current_unit)
	var next_unit: Unit = units[wrapi(idx + dir, 0, units.size())]
	AudioManager.play_se(AudioCatalog.UI_MOVE)
	_unit_info.show_panel(next_unit, true, units)


func _handle_confirm_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_left") or event.is_action_pressed("ui_right"):
		_confirm_choice = 1 - _confirm_choice
		AudioManager.play_se(AudioCatalog.UI_MOVE)
		_refresh_confirm_box()
	elif event.is_action_pressed("no"):
		AudioManager.play_se(AudioCatalog.UI_CANCEL)
		_confirm_box.visible = false
		_on_overlay_closed()
	elif event.is_action_pressed("yes"):
		_confirm_box.visible = false
		if _confirm_choice == 0:
			AudioManager.play_se(AudioCatalog.UI_CONFIRM)
			_finish_to_battle()
		else:
			AudioManager.play_se(AudioCatalog.UI_CANCEL)
			_on_overlay_closed()


func _open_start_confirm() -> void:
	_overlay = Overlay.START_CONFIRM
	_confirm_choice = 0
	_toast_box.visible = false
	_confirm_box.visible = true
	if _screen == Screen.MAP_SUB and _level != null and _level.cursor_node != null:
		_level.cursor_node.set_process(false)
	_refresh_confirm_box()


func _refresh_confirm_box() -> void:
	PrepUIStyle.set_label_color(_confirm_yes, PrepUIStyle.COLOR_GOLD if _confirm_choice == 0 else PrepUIStyle.COLOR_TEXT)
	PrepUIStyle.set_label_color(_confirm_no, PrepUIStyle.COLOR_GOLD if _confirm_choice == 1 else PrepUIStyle.COLOR_TEXT)
	_confirm_cursor.position = Vector2(14 if _confirm_choice == 0 else 72, 29)


func _open_unit_info(unit: Unit, all_units: Array[Unit]) -> void:
	if unit == null:
		return
	AudioManager.play_se(AudioCatalog.UI_INFO_OPEN)
	_overlay = Overlay.UNIT_INFO
	if _screen == Screen.MAP_SUB and _level != null and _level.cursor_node != null:
		_level.cursor_node.set_process(false)
	_unit_info.show_panel(unit, false, all_units)


func _open_trade(unit_a: Unit, unit_b: Unit, start_side: int, start_index: int) -> void:
	_overlay = Overlay.TRADE
	_trade_menu.open_at(unit_a, unit_b, start_side, start_index)


func _open_convoy(unit: Unit) -> void:
	_overlay = Overlay.CONVOY
	_convoy_panel.show_panel(unit)


func _open_shop(unit: Unit) -> void:
	_overlay = Overlay.SHOP
	_shop_panel.open(unit, ShopCatalog.prep_stock(), ShopPanel.ShopType.ARMORY, {}, ConvoyStore, ShopCatalog.PREP_PRICE_MULTIPLIER)


func _open_talk(lines: Array, portraits: Dictionary) -> void:
	_overlay = Overlay.TALK
	_talk_panel.open(lines, portraits, null)


func _open_promotion(unit: Unit, item: Item) -> void:
	var branches := UnitPromotion.get_branches_for_item(unit, item)
	if branches.is_empty():
		return
	_pending_promo_unit = unit
	_pending_promo_item = item
	_overlay = Overlay.PROMO_SELECT
	_promo_select.open(unit, branches, true)


func _on_promo_confirmed(route_id: String) -> void:
	_overlay = Overlay.PROMO_CEREMONY
	var unit := _pending_promo_unit
	var item := _pending_promo_item
	_pending_promo_unit = null
	_pending_promo_item = null
	var res := UnitPromotion.promote_with_item(unit, item, route_id)
	if res.get("ok", false):
		await _promo_ceremony.play_ceremony(unit, res, 1.0)
	_overlay = Overlay.NONE
	_item_hub.refresh_after_subpanel()


func _on_overlay_closed() -> void:
	_overlay = Overlay.NONE
	if _screen == Screen.ITEM_HUB:
		_item_hub.refresh_after_subpanel()
	elif _screen == Screen.UNIT_SELECT:
		_unit_select.refresh()
	elif _screen == Screen.SUPPORTS:
		_supports.refresh()
	elif _screen == Screen.MAP_SUB and _level != null and _level.cursor_node != null:
		if _map_ctrl._mode in [PrepMapController.Mode.BROWSE, PrepMapController.Mode.SWAP_PICK, PrepMapController.Mode.SWAP_TARGET]:
			_level.cursor_node.set_process(true)


func _on_subscreen_closed() -> void:
	_enter_screen(Screen.MAIN)


func _save_preparations() -> void:
	var ok := SaveManager.save_prep(_level, _roster_service)
	AudioManager.play_se(AudioCatalog.UI_SAVE_WRITE if ok else AudioCatalog.UI_SAVE_INVALID)
	_show_toast("进度已保存！" if ok else "保存失败")


func _show_toast(msg: String) -> void:
	_toast_label.text = msg
	_toast_box.visible = true
	_toast_box.modulate.a = 1.0
	if _toast_tween != null and _toast_tween.is_valid():
		_toast_tween.kill()
	_toast_tween = create_tween()
	_toast_tween.tween_interval(0.9)
	_toast_tween.tween_property(_toast_box, "modulate:a", 0.0, 0.3)
	_toast_tween.tween_callback(func() -> void: _toast_box.visible = false)


func _finish_to_battle() -> void:
	_map_ctrl.close()
	_unit_select.close()
	_item_hub.close()
	_supports.close()
	if _roster_service != null and _level != null:
		_roster_service.finalize_deployment(_level)
	if AudioManager != null and _bgm_scope != 0:
		AudioManager.pop_scoped_bgm(_bgm_scope)
		_bgm_scope = 0
	visible = false
	battle_started.emit()
