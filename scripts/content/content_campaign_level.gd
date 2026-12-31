extends "res://scripts/content/content_event_level.gd"

## Production authored chapter. It uses the same generated content runner as
## the previews but lifecycle/save navigation belongs to its own campaign.
const SNAPSHOT := preload("res://scripts/content/content_campaign_snapshot.gd")
const RULES := preload("res://scripts/content/content_chapter_rules.gd")

var controller: Node
var campaign_identity := ""
var pending_envelope: Dictionary
var restore_failed := false


func configure(owner: Node, selected_pack: String, selected_chapter: String, envelope: Dictionary, for_test := false, verified_identity := "") -> void:
	controller = owner
	campaign_identity = str(owner.campaign_identity)
	_verified_native_identity = verified_identity
	campaign_mode = true
	pack_id = selected_pack
	chapter_id = selected_chapter
	pending_envelope = envelope.duplicate(true)
	campaign_recruited_ids = pending_envelope.get("recruited", []).duplicate()
	automated_test = for_test


func _load_build_marker() -> bool:
	# Reject recompilation while a campaign is active; a save/next chapter
	# must never silently mix a new build with an old-version session.
	return super._load_build_marker() and FileAccess.get_sha256(build_marker_path()) == campaign_identity


func _setup_units() -> void:
	super._setup_units()
	battle_manager.chapter_rules = RULES.new(self, chapter_data.objectives)


func _on_level_ready() -> void:
	super._on_level_ready()
	if chapter_data.objectives.victory == "seize":
		var cell: Array = chapter_data.objectives.cell
		var marker := Polygon2D.new()
		marker.name = "ContentSeizeMarker"
		marker.color = Color(1.0, 0.8, 0.25, 0.75)
		marker.polygon = PackedVector2Array([Vector2(0, -4), Vector2(4, 0), Vector2(0, 4), Vector2(-4, 0)])
		marker.position = Vector2(float(cell[0]), float(cell[1])) * Global.TILE_SIZE + Vector2(8, 8)
		marker.z_index = 2
		tile_map.add_child(marker)


func chapter_objectives() -> Array[String]:
	var lines: Array[String] = []
	var objective: Dictionary = chapter_data.objectives
	match objective.victory:
		"rout":
			lines.append("胜利：消灭在场红军。")
		"survive":
			lines.append("胜利：坚守 %d 个完整回合。" % int(objective.rounds))
		"seize":
			lines.append("胜利：蓝军抵达标记格并选择「占领」。")
			lines.append("目标格：(%d,%d)。" % [int(objective.cell[0]), int(objective.cell[1])])
	lines.append("败北：蓝军全灭。")
	return lines


func get_chapter_title_info() -> Dictionary:
	if not play_chapter_title_on_start or automated_test:
		return {}
	return {"chapter": "第%d章" % controller.chapter_number(chapter_id), "title": chapter_data.name}


func _restore_level() -> bool:
	# Called by Level after native units, events, objectives and UI exist, but
	# before player phase/opening. Never enter legacy SaveManager slot restore.
	if pending_envelope.is_empty() or not SNAPSHOT.restore(self, pending_envelope):
		restore_failed = true
		set_process(false)
		set_process_unhandled_input(false)
		call_deferred("_on_content_load_failed", "战役恢复失败。未修改现有存档。")
		return false
	return pending_envelope.get("state") == "battle"


func _content_assembled() -> bool:
	return not restore_failed


func _start_level_flow() -> void:
	if restore_failed:
		return
	# Preserve native title/dialogue/turn orchestration. P6 does not use the
	# preview disclaimer or legacy campaign preparation menu.
	await play_chapter_title()
	if not is_inside_tree() or is_queued_for_deletion():
		return
	await play_chapter_dialogue(get_opening_dialogue())
	if not is_inside_tree() or is_queued_for_deletion():
		return
	battle_manager.begin_battle()


## Describe a possible conversation before the player moves. Do not reveal
## hidden actors, event outcomes or dialogue, or relax the menu's range check.
func _talk_hint(unit: Unit) -> String:
	if _dispatching:
		return ""
	for ident in chapter_data["events"]:
		var record: Dictionary = event_records[ident]
		if record.trigger.type != "talk" or event_status.get(ident) != "unattempted":
			continue
		var actor := _live_actor(record.trigger.actor)
		var target := _live_actor(record.trigger.target)
		if unit != actor and unit != target:
			continue
		if not _talk_participants_valid(record, actor, target) or actor.has_acted:
			continue
		var partner := target if unit == actor else actor
		if not partner.is_visible_in_tree() or not battle_manager.fog.is_unit_visible(partner):
			continue
		if _conditions_pass(record.conditions) and _preflight(record.actions).is_empty():
			return "相邻对话 " + partner.unit_name
	return ""


func _setup_system_ui() -> void:
	super._setup_system_ui()
	var card := preload("res://scripts/content/content_unit_card.gd").new()
	card.setup(battle_manager, _talk_hint)
	$CanvasLayer.add_child(card)
	battle_manager.save_requested.disconnect(_save_not_supported)
	system_ui.map_menu.save_selected.disconnect(_save_not_supported)
	battle_manager.return_to_title_requested.disconnect(_exit_preview)
	system_ui.map_menu.return_to_title_selected.disconnect(_exit_preview)
	battle_manager.save_requested.connect(_campaign_save)
	system_ui.map_menu.save_selected.connect(_campaign_save)
	battle_manager.return_to_title_requested.connect(_campaign_return)
	system_ui.map_menu.return_to_title_selected.connect(_campaign_return)


func _campaign_save() -> void:
	var saved: bool = await controller.save_level(self)
	if not is_inside_tree() or is_queued_for_deletion():
		return
	var notice := "战役进度已保存。" if saved else "保存失败或当前不是可保存的状态。"
	if not saved and not str(controller.last_error).is_empty():
		notice = str(controller.last_error)
	await battle_manager.open_dialogue("", [notice] as Array[String])


func _weather_not_supported() -> void:
	await battle_manager.open_dialogue("", ["独立战役不会修改全局天气偏好。"] as Array[String])


func _campaign_return() -> void:
	controller.request_return_to_title(self)


func _on_battle_victory() -> void:
	result = 1
	call_deferred("_finish_victory")


func _finish_victory() -> void:
	# Defer until the native attack/action/phase finalizer returns. This
	# preserves the existing no-early-victory-during-combat invariant.
	await play_chapter_dialogue(get_ending_dialogue())
	if is_inside_tree() and not is_queued_for_deletion():
		controller.chapter_completed(self)


func _on_preview_defeat() -> void:
	result = -1
	call_deferred("_finish_defeat")


func _finish_defeat() -> void:
	if is_inside_tree() and not is_queued_for_deletion():
		controller.chapter_defeated(self)


func _on_content_load_failed(message: String) -> void:
	if is_instance_valid(controller):
		controller.call_deferred("chapter_load_failed", self, message)
	else:
		push_error(message)
		get_tree().quit(2)
