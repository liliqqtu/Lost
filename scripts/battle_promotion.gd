class_name BattlePromotion
extends RefCounted

## 战中与剧情分支转职调度器（控制选职面板、转职仪式演出与强制整备换装）。

signal _choice_done(route_id: String)
signal _equip_done

var bm: BattleManager
var promotion_select: PromotionSelectPanel = null
var promotion_ceremony: PromotionCeremony = null


func set_ui(select_panel: PromotionSelectPanel, ceremony_panel: PromotionCeremony) -> void:
	promotion_select = select_panel
	promotion_ceremony = ceremony_panel


func handle_input(event: InputEvent) -> void:
	if promotion_select != null and promotion_select.is_active():
		promotion_select.handle_input(event)


func run_branch_promotion(unit: Unit, branches: Array[Dictionary], story_flags: Dictionary = {}, options: Dictionary = {}) -> Dictionary:
	if unit == null or not is_instance_valid(unit) or branches.is_empty():
		return {"ok": false}
	var prev_state := bm.state
	var prev_cursor := bm.cursor != null and bm.cursor.is_processing()
	var prev_selected := bm.selected_unit

	bm.selected_unit = null
	bm.move_range.clear()
	bm.attack_range.clear()
	if bm.range_drawer != null and bm.high_light_layer != null:
		bm.range_drawer.clear_all(bm.high_light_layer)

	bm.state = BattleManager.State.PROMOTION
	if bm.cursor != null:
		bm.cursor.set_process(false)
		bm.cursor.visible = false
	bm.cutscene_focus = unit

	var route_id := str(options.get("forced_route_id", ""))
	var allow_cancel := bool(options.get("allow_cancel", false))
	if route_id.is_empty():
		if promotion_select == null:
			route_id = str(branches[0].get("route_id", ""))
		else:
			promotion_select.open(unit, branches, allow_cancel)
			route_id = await _await_select_choice()
			if route_id.is_empty():
				bm.cutscene_focus = null
				bm.selected_unit = prev_selected
				bm.state = prev_state
				if bm.cursor != null:
					bm.cursor.visible = true
					bm.cursor.set_process(prev_cursor)
				return {"ok": false, "cancelled": true}

	var result := UnitPromotion.promote(
		unit,
		route_id,
		story_flags,
		bool(options.get("deliver_convoy", true))
	)
	if not result.get("ok", false):
		bm.cutscene_focus = null
		bm.state = prev_state
		if bm.cursor != null:
			bm.cursor.visible = true
			bm.cursor.set_process(true)
		return result

	var time_scale := float(options.get("time_scale", 1.0))
	if promotion_ceremony != null and not bool(options.get("skip_ceremony", false)):
		await promotion_ceremony.play_ceremony(unit, result, time_scale)

	if bool(options.get("open_equip_menu", true)) and bm.commands != null \
			and bm.commands.item_menu != null and not unit.inventory.is_empty():
		await _open_post_promotion_equip(unit)

	# 清空残留移动与再移动状态，单次刷新该单位本回合行动权
	bm.move_range.clear()
	bm.attack_range.clear()
	unit.canto_remaining = 0
	unit.has_acted = false
	unit.remove_grayscale()
	unit.play_idle_animation()

	bm.cutscene_focus = null
	bm.state = BattleManager.State.CURSOR
	if bm.cursor != null:
		if bm.cursor.has_method("set_cell"):
			bm.cursor.set_cell(unit.cell)
		bm.cursor.visible = true
		bm.cursor.set_process(true)
	return result


func _await_select_choice() -> String:
	var on_confirm := func(rid: String): _choice_done.emit(rid)
	var on_cancel := func(): _choice_done.emit("")
	promotion_select.confirmed.connect(on_confirm, CONNECT_ONE_SHOT)
	promotion_select.cancelled.connect(on_cancel, CONNECT_ONE_SHOT)
	var picked: String = await _choice_done
	if promotion_select.confirmed.is_connected(on_confirm):
		promotion_select.confirmed.disconnect(on_confirm)
	if promotion_select.cancelled.is_connected(on_cancel):
		promotion_select.cancelled.disconnect(on_cancel)
	return picked


func _open_post_promotion_equip(unit: Unit) -> void:
	var menu := bm.commands.item_menu
	bm.state = BattleManager.State.ITEM_MENU
	menu.open(unit)
	if bm.camera != null and menu.has_method("update_side"):
		menu.update_side(unit, bm.camera)
	var finish := func(): _equip_done.emit()
	if menu.has_signal("closed"):
		menu.closed.connect(finish, CONNECT_ONE_SHOT)
	if menu.has_signal("item_used"):
		menu.item_used.connect(finish, CONNECT_ONE_SHOT)
	await _equip_done
	if menu.has_signal("closed") and menu.closed.is_connected(finish):
		menu.closed.disconnect(finish)
	if menu.has_signal("item_used") and menu.item_used.is_connected(finish):
		menu.item_used.disconnect(finish)
	if menu.has_method("close"):
		menu.close()
