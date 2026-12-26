extends Node

## Dedicated authored-campaign entry. The old Lost title, main scene and
## SaveManager slot APIs are never called by this controller.
const BASE := preload("res://scripts/content/content_level_base.gd")
const STORE := preload("res://scripts/content/content_campaign_store.gd")
const SNAPSHOT := preload("res://scripts/content/content_campaign_snapshot.gd")
const LEVEL_SCENE := preload("res://scene/content/content_campaign_level.tscn")
const UI := preload("res://scene/ui/skin/pixel_ui.gd")
const SLOT := 1

@export var pack_id := "nameless_banner"
@export var storage_root := "user://lost_content"
var automated_test := false
var chapter_ids: Array = []
var campaign_name := ""
var campaign_identity := ""
var _pinned_marker_path := ""
var store: RefCounted
var current_level: Node
var current_envelope: Dictionary = {}
var state := "loading"
var last_error := ""
var _menu_canvas: CanvasLayer
var _menu: Control
var _cursor_was_processing := false
var _pending_clear: Dictionary = {}


func _ready() -> void:
	if not _load_campaign():
		push_error("无效的编译战役：" + last_error)
		get_tree().quit(2)
		return
	# Engine combat/convoy/support state remains native but is isolated in
	# this separate entry process. Guard against accidental legacy slot use.
	SaveManagerClass.storage_directory = storage_root.path_join(pack_id).path_join("legacy_disabled")
	SaveManager.activate_game_data({})
	_menu_canvas = CanvasLayer.new()
	_menu_canvas.layer = 20
	add_child(_menu_canvas)
	show_title()
	print("CONTENT CAMPAIGN TITLE: ", pack_id)


func _load_campaign() -> bool:
	var args := OS.get_cmdline_user_args()
	if not args.is_empty():
		if args.size() != 1 or not args[0].begins_with("--content-pack="):
			last_error = "只允许单个内容包 ID 参数。"
			return false
		pack_id = args[0].trim_prefix("--content-pack=")
	else:
		pack_id = str(ProjectSettings.get_setting("content/default_pack", pack_id))
	# Reuse the content reader, not a second path/hash validator. This probe
	# is never added to the tree and cannot initialize combat or global state.
	var reader := BASE.new()
	reader.campaign_mode = true
	reader.pack_id = pack_id
	if not reader._select_generated_pack() or not reader._load_build_marker():
		last_error = "内容包 ID、构建清单或生成文件校验失败。"
		reader.free()
		return false
	var descriptor: String = reader._verified_generated_path("campaign.json")
	if descriptor.is_empty():
		last_error = "缺少已编译的 campaign.json。"
		reader.free()
		return false
	var record: Variant = JSON.parse_string(FileAccess.get_file_as_string(descriptor))
	if not record is Dictionary or record.size() != 3 or record.get("id") != pack_id or not record.get("name") is String or record.name.strip_edges().is_empty() or not record.get("chapters") is Array or record.chapters.is_empty():
		last_error = "战役描述格式无效。"
		reader.free()
		return false
	var ids := {}
	for ident in record.chapters:
		if not reader._valid_preview_id(ident) or ids.has(ident) or reader._verified_generated_path("chapters/" + ident + ".json").is_empty():
			last_error = "战役章节 ID、顺序或引用无效。"
			reader.free()
			return false
		ids[ident] = true
	campaign_name = record.name
	chapter_ids = record.chapters.duplicate()
	_pinned_marker_path = reader.build_marker_path()
	campaign_identity = FileAccess.get_sha256(_pinned_marker_path)
	reader.free()
	if campaign_identity.length() != 64:
		last_error = "无法确定构建版本。"
		return false
	store = STORE.new(pack_id, campaign_identity, chapter_ids, storage_root)
	return true


func _build_is_current() -> bool:
	# Never mutate a checkpoint when its compiled campaign has changed since
	# title assembly. Reopen the launcher instead of remapping old state.
	if _pinned_marker_path.is_empty() or not FileAccess.file_exists(_pinned_marker_path) or FileAccess.get_sha256(_pinned_marker_path) != campaign_identity:
		last_error = "战役构建已变化或缺失；请退出并重新启动。旧存档保留。"
		return false
	if not BASE.native_dependencies_current(_pinned_marker_path):
		last_error = "原生玩法依赖已变化；请退出重新编译并启动。旧存档保留。"
		return false
	return true


func chapter_number(id: String) -> int:
	return chapter_ids.find(id) + 1


func _context(id: String) -> Dictionary:
	return {
		"pack_id": pack_id,
		"campaign_identity": campaign_identity,
		"chapter_id": id,
		"schema_version": 1,
		"roster": current_envelope.get("roster", {}).duplicate(true),
		"recruited": current_envelope.get("recruited", []).duplicate(),
	}


func show_title(message := "") -> void:
	_remove_level()
	_pending_clear = {}
	state = "title"
	var body := message if not message.is_empty() else "独立战役　共 %d 章\n使用方向键、Z 确认。" % chapter_ids.size()
	_show_menu(campaign_name, body, [
		{"text": "新游戏", "action": func(): start_new_game()},
		{"text": "继续", "action": continue_game, "enabled": store.has_slot(SLOT)},
		{"text": "退出", "action": func(): get_tree().quit()},
	])


func start_new_game(force := false) -> bool:
	if store == null or state not in ["title", "confirm_new"]:
		return false
	if not _build_is_current():
		show_title(last_error)
		return false
	if store.has_slot(SLOT):
		if not force:
			state = "confirm_new"
			_show_menu("新游戏", "已有此战役的存档。旧存档将归档保留，再开始新战役。", [
				{"text": "确认新游戏", "action": func(): start_new_game(true)},
				{"text": "返回", "action": show_title},
			])
			return false
		if not store.archive_slot(SLOT):
			show_title("归档失败：旧存档未覆盖。")
			return false
	current_envelope = {}
	var envelope: Dictionary = SNAPSHOT.new_game(_context(chapter_ids[0]))
	if not _build_is_current():
		show_title(last_error)
		return false
	if envelope.is_empty() or not store.save_slot(SLOT, envelope):
		show_title("新战役保存失败。" + str(store.last_error))
		return false
	return _load_envelope(envelope)


func continue_game() -> bool:
	if store == null or state != "title":
		return false
	if not _build_is_current():
		show_title(last_error)
		return false
	var envelope: Dictionary = store.load_slot(SLOT)
	if envelope.is_empty():
		show_title("无法继续：" + str(store.last_error))
		return false
	return _offer_recovered_checkpoint(envelope)


func _offer_recovered_checkpoint(envelope: Dictionary) -> bool:
	# Loading is read-only. Tell the player if Continue or Retry used a
	# fallback before entering the level. The next successful checkpoint
	# write archives malformed/interrupted files and leaves the backup.
	if store.recovered_backup or store.recovered_interrupted:
		state = "confirm_recovery"
		var notice := "主存档损坏或缺失，已读取有效备份。" if store.recovered_backup else "发现可恢复的中断存档，已读取完整临时进度。"
		_show_menu("恢复存档", notice + "\n再次保存时将保留旧档。", [
			{"text": "继续恢复", "action": func(): _resume_checkpoint(envelope)},
			{"text": "返回标题", "action": show_title},
		])
		return true
	return _resume_checkpoint(envelope)


func _resume_checkpoint(envelope: Dictionary) -> bool:
	if not _build_is_current():
		show_title(last_error)
		return false
	if envelope.get("state") == "cleared":
		current_envelope = envelope
		state = "cleared"
		_show_menu("战役已完成", campaign_name + "\n已保存通关记录。", [{"text": "返回标题", "action": show_title}])
		return true
	return _load_envelope(envelope)


func _load_envelope(envelope: Dictionary) -> bool:
	if not _build_is_current():
		show_title(last_error)
		return false
	var id: Variant = envelope.get("chapter_id")
	if not id is String or id not in chapter_ids or envelope.get("state") not in ["chapter_start", "battle"]:
		return false
	state = "loading"
	current_envelope = envelope.duplicate(true)
	call_deferred("_replace_level", current_envelope.duplicate(true))
	return true


func _replace_level(envelope: Dictionary) -> void:
	_remove_level()
	_clear_menu()
	await get_tree().process_frame
	if state != "loading":
		return
	var level = LEVEL_SCENE.instantiate()
	current_level = level
	level.configure(self, pack_id, str(envelope.chapter_id), envelope, automated_test)
	add_child(level)
	if state == "loading":
		state = "playing"


func _remove_level() -> void:
	if is_instance_valid(current_level):
		current_level.set_process_unhandled_input(false)
		current_level.queue_free()
	current_level = null


func save_level(level: Node) -> bool:
	last_error = ""
	if state != "playing" or level != current_level or not _build_is_current():
		return false
	var envelope: Dictionary = SNAPSHOT.capture(level, _context(level.chapter_id))
	if not _build_is_current():
		return false
	if envelope.is_empty() or not store.save_slot(SLOT, envelope):
		last_error = str(store.last_error)
		return false
	current_envelope = envelope
	return true


func chapter_completed(level: Node) -> void:
	if state != "playing" or level != current_level:
		return
	var next_index := chapter_ids.find(level.chapter_id) + 1
	var next_id := str(chapter_ids[next_index]) if next_index < chapter_ids.size() else ""
	_pending_clear = SNAPSHOT.next_chapter(level, _context(level.chapter_id), next_id)
	_persist_clear()


func _persist_clear() -> void:
	if not _build_is_current():
		state = "error"
		_show_menu("结算未保存", last_error, [{"text": "返回标题", "action": show_title}])
		return
	if _pending_clear.is_empty() or not store.save_slot(SLOT, _pending_clear):
		state = "error"
		_show_menu("结算未保存", "请重试保存，或返回标题读取旧进度。", [
			{"text": "重试保存", "action": _persist_clear, "enabled": not _pending_clear.is_empty()},
			{"text": "返回标题", "action": show_title},
		])
		return
	current_envelope = _pending_clear.duplicate(true)
	_pending_clear = {}
	if current_envelope.state == "cleared":
		state = "cleared"
		_show_menu("战役完成", campaign_name + "\n所有章节已通关。", [{"text": "返回标题", "action": show_title}])
	else:
		state = "chapter_complete"
		_show_menu("章节胜利", "进度已保存。可以继续下一章。", [
			{"text": "下一章", "action": advance_to_next_chapter},
			{"text": "返回标题", "action": show_title},
		])


func advance_to_next_chapter() -> bool:
	if state != "chapter_complete":
		return false
	return _load_envelope(current_envelope)


func chapter_defeated(level: Node) -> void:
	if state != "playing" or level != current_level:
		return
	state = "defeat"
	_show_menu("战斗败北", "重试将载入本战役最后保存的进度。", [
		{"text": "重试", "action": retry_level},
		{"text": "返回标题", "action": show_title},
	])


func retry_level() -> bool:
	if state != "defeat":
		return false
	if not _build_is_current():
		show_title(last_error)
		return false
	var saved: Dictionary = store.load_slot(SLOT)
	if saved.is_empty():
		show_title("无法重试：" + str(store.last_error))
		return false
	return _offer_recovered_checkpoint(saved)


func request_return_to_title(level: Node) -> void:
	if state != "playing" or level != current_level:
		return
	state = "confirm_return"
	_show_menu("返回标题？", "尚未保存的进度会丢失。", [
		{"text": "返回标题", "action": show_title},
		{"text": "取消", "action": cancel_return},
	])


func cancel_return() -> void:
	if state != "confirm_return" or not is_instance_valid(current_level):
		return
	_clear_menu()
	state = "playing"
	current_level.set_process_unhandled_input(true)
	current_level.battle_manager.cursor.set_process(_cursor_was_processing)


func chapter_load_failed(level: Node, message: String) -> void:
	if current_level != level:
		return
	_remove_level()
	state = "error"
	_show_menu("战役加载失败", message, [{"text": "返回标题", "action": show_title}])


func _clear_menu() -> void:
	if is_instance_valid(_menu):
		_menu.hide()
		_menu.queue_free()
	_menu = null


func _show_menu(title: String, body: String, options: Array) -> void:
	_clear_menu()
	if is_instance_valid(current_level):
		current_level.set_process_unhandled_input(false)
		if current_level.battle_manager != null:
			_cursor_was_processing = current_level.battle_manager.cursor.is_processing()
			current_level.battle_manager.cursor.set_process(false)
	_menu = Control.new()
	_menu.size = Vector2(240, 160)
	_menu_canvas.add_child(_menu)
	var bg := ColorRect.new()
	bg.color = Color("#111b2b")
	bg.size = Vector2(240, 160)
	_menu.add_child(bg)
	var heading := Label.new()
	heading.text = title
	heading.position = Vector2(12, 8)
	heading.size = Vector2(216, 24)
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	heading.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	UI.type_label(heading, 13, UI.LIGHT)
	_menu.add_child(heading)
	var detail := Label.new()
	detail.text = body
	detail.position = Vector2(12, 34)
	detail.size = Vector2(216, 45)
	detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	detail.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	UI.type_label(detail, 10, UI.PAPER)
	_menu.add_child(detail)
	var first: Button
	for index in options.size():
		var option: Dictionary = options[index]
		var button := Button.new()
		button.text = option.text
		button.position = Vector2(48, 83 + 23 * index)
		button.size = Vector2(144, 21)
		button.add_theme_font_override("font", UI.face(12))
		button.add_theme_font_size_override("font_size", 11)
		button.disabled = not option.get("enabled", true)
		button.pressed.connect(option.action)
		_menu.add_child(button)
		if first == null and not button.disabled:
			first = button
	if first != null:
		first.grab_focus()


func _unhandled_input(event: InputEvent) -> void:
	if not is_instance_valid(_menu) or not event.is_pressed() or event.is_echo():
		return
	if event.is_action_pressed("yes") or event.is_action_pressed("start"):
		var button := get_viewport().gui_get_focus_owner() as Button
		if button != null and _menu.is_ancestor_of(button) and not button.disabled:
			get_viewport().set_input_as_handled()
			button.pressed.emit()
