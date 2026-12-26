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
var _operation_busy := false
var _smoke_frames := 0
var _scan_thread: Thread
var _native_scan_count := 0
var _level_input_before_check := false
var _cursor_before_check := false


func _ready() -> void:
	_menu_canvas = CanvasLayer.new()
	_menu_canvas.layer = 20
	add_child(_menu_canvas)
	_show_menu("正在加载", "正在校验原生玩法依赖，请稍候…", [])
	if not await _load_campaign():
		if is_queued_for_deletion() or not is_inside_tree():
			return
		push_error("无效的编译战役：" + last_error)
		get_tree().quit(2)
		return
	# Engine combat/convoy/support state remains native but is isolated in
	# this separate entry process. Guard against accidental legacy slot use.
	SaveManagerClass.storage_directory = storage_root.path_join(pack_id).path_join("legacy_disabled")
	SaveManager.activate_game_data({})
	show_title()
	print("CONTENT CAMPAIGN TITLE: ", pack_id)
	# Count smoke frames after the asynchronous title verification, not
	# while the worker is still hashing a slower disk.
	if _smoke_frames > 0:
		for i in _smoke_frames:
			await get_tree().process_frame
		get_tree().quit(0)


func _load_campaign() -> bool:
	var args := OS.get_cmdline_user_args()
	if not args.is_empty():
		if args.size() not in [1, 2] or not args[0].begins_with("--content-pack="):
			last_error = "只允许内容包 ID 和可选的无界面测试帧数。"
			return false
		pack_id = args[0].trim_prefix("--content-pack=")
		if args.size() == 2:
			var frames := args[1].trim_prefix("--content-smoke-frames=")
			if DisplayServer.get_name() != "headless" or not args[1].begins_with("--content-smoke-frames=") or not frames.is_valid_int() or int(frames) < 1 or int(frames) > 10000:
				last_error = "无界面测试帧数无效。"
				return false
			_smoke_frames = int(frames)
	else:
		pack_id = str(ProjectSettings.get_setting("content/default_pack", pack_id))
	# Reuse the content reader, not a second path/hash validator. This probe
	# is never added to the tree and cannot initialize combat or global state.
	var reader := BASE.new()
	reader.campaign_mode = true
	reader.pack_id = pack_id
	if not reader._select_generated_pack():
		last_error = "内容包 ID 或构建路径无效。"
		reader.free()
		return false
	var marker_path: String = reader.build_marker_path()
	reader.free()
	var identity := FileAccess.get_sha256(marker_path)
	# The detached native-identity probe has no SceneTree to yield to;
	# real title assembly always uses the worker path.
	var current := false
	if identity.length() == 64:
		if is_inside_tree():
			current = await _scan_native_dependencies(marker_path, identity)
		else:
			current = BASE.native_dependencies_current(marker_path, identity)
	if not current:
		last_error = "内容包 ID、构建清单或原生依赖校验失败。"
		return false
	reader = BASE.new()
	reader.campaign_mode = true
	reader.pack_id = pack_id
	reader._verified_native_identity = identity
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
	campaign_identity = identity
	reader.free()
	if not _marker_matches():
		last_error = "无法确定构建版本。"
		return false
	store = STORE.new(pack_id, campaign_identity, chapter_ids, storage_root)
	return true


func _marker_matches() -> bool:
	return not _pinned_marker_path.is_empty() and FileAccess.file_exists(_pinned_marker_path) and FileAccess.get_sha256(_pinned_marker_path) == campaign_identity


func _marker_is_current() -> bool:
	if not _marker_matches():
		last_error = "战役构建已变化或缺失；请退出并重新启动。旧存档保留。"
		return false
	return true


func _build_is_current() -> bool:
	# Synchronous diagnostic/probe only. Gameplay uses _verify_build().
	if not _marker_is_current():
		return false
	if not BASE.native_dependencies_current(_pinned_marker_path, campaign_identity):
		last_error = "原生玩法依赖已变化；请退出重新编译并启动。旧存档保留。"
		return false
	return true


func _scan_native_dependencies(marker_path: String, identity: String) -> bool:
	# One full scan per operation, no result cache. The worker only sees
	# immutable paths and hashes; it never touches this node or the save.
	if _scan_thread != null or not is_inside_tree() or is_queued_for_deletion():
		return false
	_scan_thread = Thread.new()
	if _scan_thread.start(BASE.native_dependencies_current.bind(marker_path, identity)) != OK:
		_scan_thread = null
		return false
	_native_scan_count += 1
	while _scan_thread.is_alive():
		await get_tree().process_frame
		if is_queued_for_deletion() or not is_inside_tree() or _scan_thread == null:
			return false
	var current: bool = _scan_thread.wait_to_finish()
	_scan_thread = null
	return current and not is_queued_for_deletion()


func _exit_tree() -> void:
	# Never leave an active worker behind when a controller is disposed.
	if _scan_thread != null:
		_scan_thread.wait_to_finish()
		_scan_thread = null


func _verify_build() -> bool:
	if not _marker_is_current():
		return false
	var current := await _scan_native_dependencies(_pinned_marker_path, campaign_identity)
	if not _marker_is_current():
		return false
	if not current:
		last_error = "原生玩法依赖已变化；请退出重新编译并启动。旧存档保留。"
		return false
	return true


func _begin_operation(body: String) -> bool:
	if _operation_busy or not is_inside_tree() or is_queued_for_deletion():
		return false
	if is_instance_valid(current_level) and (not is_instance_valid(current_level.battle_manager) or not is_instance_valid(current_level.battle_manager.cursor)):
		return false
	_operation_busy = true
	if is_instance_valid(current_level):
		_level_input_before_check = current_level.is_processing_unhandled_input()
		_cursor_before_check = current_level.battle_manager.cursor.is_processing()
	_show_menu("正在校验", body, [])
	return true


func _end_operation(restore_level_input := false) -> void:
	_operation_busy = false
	_clear_menu()
	if restore_level_input and is_instance_valid(current_level) and is_instance_valid(current_level.battle_manager) and is_instance_valid(current_level.battle_manager.cursor) and not current_level.battle_manager.battle_over:
		current_level.set_process_unhandled_input(_level_input_before_check)
		current_level.battle_manager.cursor.set_process(_cursor_before_check)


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
	if _operation_busy:
		return
	_remove_level()
	_pending_clear = {}
	state = "title"
	var body := message if not message.is_empty() else "独立战役　共 %d 章\n使用方向键、Z 确认。" % chapter_ids.size()
	_show_menu(campaign_name, body, [
		{"text": "新游戏", "action": func(): start_new_game()},
		{"text": "继续", "action": continue_game, "enabled": store.has_slot(SLOT)},
		{"text": "退出", "action": func(): get_tree().quit()},
	])


func _slot_error() -> String:
	if store.slot_conflict:
		return "存档已在其他会话更新。请返回标题并继续读取最新进度。现有存档未修改。"
	return str(store.last_error)


func start_new_game(force := false) -> bool:
	if _operation_busy or store == null or state not in ["title", "confirm_new"]:
		return false
	# Observe before displaying the confirmation (and before waiting for IO).
	# The slot must still match these exact bytes when we commit New.
	if not force:
		if not store.observe_slot(SLOT):
			show_title("无法检查存档。" + _slot_error())
			return false
		if store.observed_occupied:
			state = "confirm_new"
			_show_menu("新游戏", "已有此战役的存档。旧存档将归档保留，再开始新战役。", [
				{"text": "确认新游戏", "action": func(): start_new_game(true)},
				{"text": "返回", "action": show_title},
			])
			return false
	elif state != "confirm_new":
		return false
	var envelope: Dictionary = SNAPSHOT.new_game({
		"pack_id": pack_id,
		"campaign_identity": campaign_identity,
		"chapter_id": chapter_ids[0],
		"schema_version": 1,
	})
	if envelope.is_empty() or not _begin_operation("校验战役并创建新进度，请稍候…"):
		return false
	var current := await _verify_build()
	_end_operation()
	if is_queued_for_deletion() or not is_inside_tree():
		return false
	if not current:
		show_title(last_error)
		return false
	if not store.replace_slot(SLOT, envelope):
		show_title("新战役保存失败。" + _slot_error())
		return false
	return _load_verified_envelope(envelope)


func continue_game() -> bool:
	if _operation_busy or store == null or state != "title":
		return false
	var envelope: Dictionary = store.load_slot(SLOT)
	if envelope.is_empty():
		show_title("无法继续：" + str(store.last_error))
		return false
	return await _offer_recovered_checkpoint(envelope)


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
	return await _resume_checkpoint(envelope)


func _resume_checkpoint(envelope: Dictionary) -> bool:
	if not _begin_operation("校验战役并读取进度，请稍候…"):
		return false
	var current := await _verify_build()
	_end_operation()
	if is_queued_for_deletion() or not is_inside_tree():
		return false
	if not current:
		show_title(last_error)
		return false
	if not store.verify_loaded_slot(SLOT):
		show_title("读取存档失败。" + _slot_error())
		return false
	if envelope.get("state") == "cleared":
		current_envelope = envelope
		state = "cleared"
		_show_menu("战役已完成", campaign_name + "\n已保存通关记录。", [{"text": "返回标题", "action": show_title}])
		return true
	return _load_verified_envelope(envelope)


func _load_envelope(envelope: Dictionary) -> bool:
	if not _begin_operation("校验战役并加载章节，请稍候…"):
		return false
	var current := await _verify_build()
	_end_operation()
	if is_queued_for_deletion() or not is_inside_tree():
		return false
	if not current:
		show_title(last_error)
		return false
	if not store.verify_loaded_slot(SLOT):
		show_title("读取下一章失败。" + _slot_error())
		return false
	return _load_verified_envelope(envelope)


func _load_verified_envelope(envelope: Dictionary) -> bool:
	# Only called straight after a successful full scan for this operation.
	# The new level also rechecks the pinned marker before resource loading.
	if not _marker_is_current():
		show_title(last_error)
		return false
	var id: Variant = envelope.get("chapter_id")
	if not id is String or id not in chapter_ids or envelope.get("state") not in ["chapter_start", "battle"]:
		show_title("存档章节或状态无效。")
		return false
	state = "loading"
	current_envelope = envelope.duplicate(true)
	call_deferred("_replace_level", current_envelope.duplicate(true))
	return true


func _replace_level(envelope: Dictionary) -> void:
	_remove_level()
	_clear_menu()
	await get_tree().process_frame
	if state != "loading" or is_queued_for_deletion() or not is_inside_tree():
		return
	var level = LEVEL_SCENE.instantiate()
	current_level = level
	level.configure(self, pack_id, str(envelope.chapter_id), envelope, automated_test, campaign_identity)
	add_child(level)
	if state == "loading":
		state = "playing"


func _remove_level() -> void:
	if is_instance_valid(current_level):
		current_level.set_process_unhandled_input(false)
		current_level.queue_free()
	current_level = null


func save_level(level: Node) -> bool:
	if _operation_busy:
		return false
	last_error = ""
	if state != "playing" or level != current_level:
		return false
	# Capture the stable native state on the main thread before scanning.
	# No gameplay input can change it while the worker validates the files.
	var envelope: Dictionary = SNAPSHOT.capture(level, _context(level.chapter_id))
	if envelope.is_empty() or not _begin_operation("正在校验并保存进度，请稍候…"):
		return false
	var current := await _verify_build()
	var saved := false
	if current and is_inside_tree() and not is_queued_for_deletion() and level == current_level and state == "playing":
		saved = store.save_slot(SLOT, envelope)
		if saved:
			current_envelope = envelope
		else:
			last_error = _slot_error()
	_end_operation(true)
	return saved


func chapter_completed(level: Node) -> void:
	if _operation_busy or state != "playing" or level != current_level:
		return
	var next_index := chapter_ids.find(level.chapter_id) + 1
	var next_id := str(chapter_ids[next_index]) if next_index < chapter_ids.size() else ""
	_pending_clear = SNAPSHOT.next_chapter(level, _context(level.chapter_id), next_id)
	await _persist_clear()


func _persist_clear() -> void:
	if not _begin_operation("正在校验并保存结算，请稍候…"):
		return
	var current := await _verify_build()
	_end_operation()
	if is_queued_for_deletion() or not is_inside_tree():
		return
	if not current:
		state = "error"
		_show_menu("结算未保存", last_error, [{"text": "返回标题", "action": show_title}])
		return
	if _pending_clear.is_empty() or not store.save_slot(SLOT, _pending_clear):
		state = "error"
		var notice := _slot_error() if store.slot_conflict else "请重试保存，或返回标题读取旧进度。"
		_show_menu("结算未保存", notice, [
			{"text": "重试保存", "action": _persist_clear, "enabled": not _pending_clear.is_empty() and not store.slot_conflict},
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
	return await _load_envelope(current_envelope)


func chapter_defeated(level: Node) -> void:
	if _operation_busy or state != "playing" or level != current_level:
		return
	state = "defeat"
	_show_menu("战斗败北", "重试将载入本战役最后保存的进度。", [
		{"text": "重试", "action": retry_level},
		{"text": "返回标题", "action": show_title},
	])


func retry_level() -> bool:
	if _operation_busy or state != "defeat":
		return false
	var saved: Dictionary = store.load_slot(SLOT)
	if saved.is_empty():
		show_title("无法重试：" + str(store.last_error))
		return false
	return await _offer_recovered_checkpoint(saved)


func request_return_to_title(level: Node) -> void:
	if _operation_busy or state != "playing" or level != current_level:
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
