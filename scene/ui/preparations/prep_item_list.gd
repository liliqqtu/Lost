class_name PrepItemList
extends Control

const UI := preload("res://scene/ui/skin/pixel_ui.gd")

## 战前准备 —— 全局物品列表（场景预布局于 prep_item_list.tscn）。

signal closed
signal trade_requested(actor: Unit, owner: Unit, slot_index: int)

const VISIBLE_ROWS := 7
const ROW_H := 14.0
const CAT_ORDER := [
	-1,
	ConvoyStore.Category.SWORD, ConvoyStore.Category.LANCE, ConvoyStore.Category.AXE,
	ConvoyStore.Category.BOW, ConvoyStore.Category.STAFF, ConvoyStore.Category.ANIMA,
	ConvoyStore.Category.LIGHT, ConvoyStore.Category.DARK, ConvoyStore.Category.ITEM,
]

var _actor: Unit
var _roster: Array[Unit] = []
var _info_viewer: InfoViewer
var _entries: Array[Dictionary] = []
var _cat_cursor := 0
var _row_index := 0
var _scroll_top := 0
var _swapping_bag := false
var _swap_slot := 0
var _pending_convoy_item: Item = null
var _cat_nodes: Array[Control] = []
var _list_rows: Array[Dictionary] = []
var _swap_rows: Array[ItemRow] = []

@onready var _title_label: Label = $Header/TitleLabel
@onready var _cat_box: Control = $Header/CatBox
@onready var _rows_container: Control = $Body/Rows
@onready var _list_cursor: Control = $Body/Cursor
@onready var _swap_panel: NinePatchRect = $SwapPanel
@onready var _swap_rows_container: Control = $SwapPanel/SwapRows
@onready var _swap_cursor: Control = $SwapPanel/SwapCursor
@onready var _msg_label: Label = $Body/MsgLabel
@onready var _msg_timer: Timer = $MsgTimer


func _ready() -> void:
	visible = false
	for child in _cat_box.get_children():
		if child is Control:
			_cat_nodes.append(child as Control)
	for row_wrap in _rows_container.get_children():
		var item_row := row_wrap.get_node_or_null("ItemRow") as ItemRow
		var owner_lbl := row_wrap.get_node_or_null("OwnerLabel") as Label
		if item_row != null and owner_lbl != null:
			PrepUIStyle.setup_item_row(item_row, 72.0, 9)
			PrepUIStyle.ensure_unique_label_settings(owner_lbl)
			_list_rows.append({"row": item_row, "owner": owner_lbl})
	for srow_node in _swap_rows_container.get_children():
		var srow := srow_node as ItemRow
		if srow != null:
			PrepUIStyle.setup_item_row(srow, 64.0, 9)
			_swap_rows.append(srow)
	_msg_timer.timeout.connect(func() -> void: _msg_label.visible = false)


func set_info_viewer(viewer: InfoViewer) -> void:
	_info_viewer = viewer


func open(actor: Unit, roster: Array[Unit]) -> void:
	_actor = actor
	_roster = roster
	_cat_cursor = 0
	_row_index = 0
	_scroll_top = 0
	_swapping_bag = false
	_pending_convoy_item = null
	_swap_panel.visible = false
	visible = true
	refresh()


func close() -> void:
	if _info_viewer != null and _info_viewer.active:
		_info_viewer.close()
	_swapping_bag = false
	_pending_convoy_item = null
	_swap_panel.visible = false
	visible = false


func refresh() -> void:
	var filter: int = CAT_ORDER[_cat_cursor]
	_entries = PrepItemService.build_global_list(_roster, filter)
	_title_label.text = "%s · 物品总览 (%d)" % [_actor.unit_name if _actor != null else "", _entries.size()]
	for i in _cat_nodes.size():
		_cat_nodes[i].modulate = UI.PACK.colors.category if i == _cat_cursor else UI.PACK.colors.category_dim

	_row_index = clampi(_row_index, 0, maxi(_entries.size() - 1, 0))
	_scroll_top = clampi(_scroll_top, maxi(0, _row_index - VISIBLE_ROWS + 1), _row_index)
	_scroll_top = clampi(_scroll_top, 0, maxi(0, _entries.size() - VISIBLE_ROWS))

	for i in _list_rows.size():
		var idx := _scroll_top + i
		var row_dict := _list_rows[i]
		var item_row: ItemRow = row_dict["row"]
		var owner_lbl: Label = row_dict["owner"]
		if idx >= _entries.size():
			item_row.set_item(null)
			owner_lbl.text = ""
			continue
		var entry: Dictionary = _entries[idx]
		item_row.set_item(entry.item)
		owner_lbl.text = str(entry.owner_name)
		var is_self: bool = entry.owner_kind == &"unit" and entry.owner_unit == _actor
		var col: Color = PrepUIStyle.COLOR_DIM if is_self else (PrepUIStyle.COLOR_GOLD if entry.owner_kind == &"convoy" else PrepUIStyle.COLOR_TEXT)
		item_row.modulate = UI.PACK.colors.owned if is_self else Color.WHITE
		PrepUIStyle.set_label_color(owner_lbl, col)

	_list_cursor.visible = (not _swapping_bag) and (not _entries.is_empty())
	if _list_cursor.visible:
		_list_cursor.position = Vector2(4, 8 + (_row_index - _scroll_top) * ROW_H)


func handle_input(event: InputEvent) -> void:
	if not visible or not event.is_pressed() or event.is_echo():
		return
	if _info_viewer != null and _info_viewer.active:
		_info_viewer.handle_input(event)
		return
	if _swapping_bag:
		_handle_swap_input(event)
		return
	if event.is_action_pressed("no"):
		AudioManager.play_se(AudioCatalog.UI_CANCEL)
		close()
		closed.emit()
	elif event.is_action_pressed("ui_left"):
		_cat_cursor = posmod(_cat_cursor - 1, CAT_ORDER.size())
		_row_index = 0
		_scroll_top = 0
		AudioManager.play_se(AudioCatalog.UI_MOVE)
		refresh()
	elif event.is_action_pressed("ui_right"):
		_cat_cursor = posmod(_cat_cursor + 1, CAT_ORDER.size())
		_row_index = 0
		_scroll_top = 0
		AudioManager.play_se(AudioCatalog.UI_MOVE)
		refresh()
	elif event.is_action_pressed("ui_up") and not _entries.is_empty():
		_row_index = posmod(_row_index - 1, _entries.size())
		AudioManager.play_se(AudioCatalog.UI_MOVE)
		refresh()
	elif event.is_action_pressed("ui_down") and not _entries.is_empty():
		_row_index = posmod(_row_index + 1, _entries.size())
		AudioManager.play_se(AudioCatalog.UI_MOVE)
		refresh()
	elif event.is_action_pressed("R") and not _entries.is_empty() and _info_viewer != null:
		_info_viewer.open(_list_rows[_row_index - _scroll_top]["row"], _nav_info)
	elif event.is_action_pressed("yes"):
		_activate_entry()


func _nav_info(dir: Vector2i) -> ItemRow:
	if dir.y != 0 and not _entries.is_empty():
		_row_index = posmod(_row_index + dir.y, _entries.size())
		AudioManager.play_se(AudioCatalog.UI_MOVE)
		refresh()
		return _list_rows[_row_index - _scroll_top]["row"]
	return null


func _activate_entry() -> void:
	if _entries.is_empty() or _actor == null:
		AudioManager.play_se(AudioCatalog.UI_INVALID)
		return
	var entry: Dictionary = _entries[_row_index]
	if entry.owner_kind == &"unit":
		if entry.owner_unit == _actor:
			AudioManager.play_se(AudioCatalog.UI_INVALID)
			_flash_msg("该物品已在当前人物背包中")
			return
		AudioManager.play_se(AudioCatalog.UI_CONFIRM)
		trade_requested.emit(_actor, entry.owner_unit, int(entry.slot_index))
		return
	if _actor.inventory.size() < Unit.BAG_LIMIT:
		var res := PrepItemService.take_from_convoy(_actor, entry.item)
		if res.ok:
			AudioManager.play_se(AudioCatalog.UI_CONFIRM)
			_flash_msg("已取出 %s" % entry.item.display_name)
			refresh()
		else:
			AudioManager.play_se(AudioCatalog.UI_INVALID)
			_flash_msg(str(res.reason))
		return
	_pending_convoy_item = entry.item
	_swapping_bag = true
	_swap_slot = 0
	_refresh_swap_panel()


func _refresh_swap_panel() -> void:
	_msg_label.visible = false
	_swap_panel.visible = true
	_list_cursor.visible = false
	for i in Unit.BAG_LIMIT:
		_swap_rows[i].set_item(_actor.inventory[i] if i < _actor.inventory.size() else null)
	_swap_cursor.position = Vector2(4, 22 + _swap_slot * 14.0)


func _handle_swap_input(event: InputEvent) -> void:
	if event.is_action_pressed("no"):
		AudioManager.play_se(AudioCatalog.UI_CANCEL)
		_swapping_bag = false
		_pending_convoy_item = null
		_swap_panel.visible = false
		refresh()
	elif event.is_action_pressed("ui_up"):
		_swap_slot = posmod(_swap_slot - 1, _actor.inventory.size())
		AudioManager.play_se(AudioCatalog.UI_MOVE)
		_refresh_swap_panel()
	elif event.is_action_pressed("ui_down"):
		_swap_slot = posmod(_swap_slot + 1, _actor.inventory.size())
		AudioManager.play_se(AudioCatalog.UI_MOVE)
		_refresh_swap_panel()
	elif event.is_action_pressed("yes"):
		var res := PrepItemService.swap_convoy_with_slot(_actor, _swap_slot, _pending_convoy_item)
		_swapping_bag = false
		_pending_convoy_item = null
		_swap_panel.visible = false
		if res.ok:
			AudioManager.play_se(AudioCatalog.UI_CONFIRM)
			_flash_msg("已完成运输队互换")
		else:
			AudioManager.play_se(AudioCatalog.UI_INVALID)
			_flash_msg(str(res.reason))
		refresh()


func _flash_msg(text: String) -> void:
	_msg_label.text = text
	_msg_label.visible = true
	_msg_timer.start(1.4)
