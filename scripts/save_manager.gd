class_name SaveManagerClass
extends Node

const SNAPSHOT = preload("res://scripts/campaign_snapshot.gd")
const CODEC = preload("res://scripts/save_codec.gd")

##"""存档管理器（SaveManager）
##负责存档槽位的读写、元数据读取、删除与新游戏初始化。
##物理文件存储于 user://save_slot_1.json 至 user://save_slot_10.json。
##作为 Autoload 单例运行。"""

signal slot_updated(slot_id: int)

const MAX_SLOTS := 10
const STARTING_GOLD := 5000
const SAVE_PATH_TEMPLATE := "user://save_slot_%d.json"
const DIFFICULTY_NORMAL := "正常"
const DIFFICULTY_HARD := "困难"

##当前会话使用的槽位
var current_slot: int = 1
##当前游戏难度（"正常" / "困难"）
var difficulty: String = DIFFICULTY_NORMAL
##当前加载的存档数据缓存
var active_game_data: Dictionary = {}
var pending_restore: Dictionary = {}
var last_restore_kind: String = ""
var last_prep_meta: Dictionary = {}
var fallen_units: Array = []
## 全军共用资金；商店可持有此字典，测试可注入独立钱包。
var party_funds: Dictionary = {"gold": STARTING_GOLD}
var _play_base := 0
var _play_started := Time.get_ticks_msec()
## 战后从关卡移交到存档界面的待处理进度。
var _chapter_save: Dictionary = {}
## 测试必须显式覆盖存储目录，避免读写玩家槽位。
static var storage_directory := "user://"


##获取存档物理路径
static func get_slot_path(slot_id: int) -> String:
	return storage_directory.path_join("save_slot_%d.json" % slot_id)


##检测指定槽位是否存在有效存档
static func has_save(slot_id: int) -> bool:
	return not get_slot_meta(slot_id).get("is_empty", true)


## 主文件损坏时尝试上一份完整备份，不接受任意 JSON 字典。
static func get_slot_meta(slot_id: int) -> Dictionary:
	if slot_id < 1 or slot_id > MAX_SLOTS:
		return {"slot_id": slot_id, "is_empty": true, "error": "无效槽位"}
	var path := get_slot_path(slot_id)
	for candidate in [path, path + ".bak"]:
		if not FileAccess.file_exists(candidate):
			continue
		var file := FileAccess.open(candidate, FileAccess.READ)
		if file == null:
			continue
		var json := JSON.new()
		var error := json.parse(file.get_as_text())
		file.close()
		if error != OK or not json.data is Dictionary or not _valid_data(json.data):
			continue
		var data: Dictionary = json.data
		SNAPSHOT.resume_legacy_campaign(data)
		if not data.has("chapter_scene"):
			data["chapter_scene"] = SNAPSHOT.CHAPTERS.get(data.chapter_id, {}).get("scene", "")
		data["is_empty"] = false
		data["slot_id"] = slot_id
		return data
	return {"slot_id": slot_id, "is_empty": true}


## 主档读取与备份轮换使用同一份结构校验，保留第一版按章节恢复的存档。
static func _valid_data(data: Dictionary) -> bool:
	var version: Variant = data.get("version")
	if not (version is int or version is float) or (version != 1 and version != 2) or not data.get("chapter_id") is String:
		return false
	if int(data.version) == 1:
		return data.chapter_id == "cleared" or SNAPSHOT.CHAPTERS.has(data.chapter_id)
	if data.get("save_kind") not in ["new_game", "chapter_start", "battle", "prep", "cleared"]:
		return false
	if not data.get("convoy", []) is Array or not data.get("support", {}) is Dictionary:
		return false
	if data.save_kind == "prep":
		if not data.get("prep_deployed_ids", []) is Array or not data.get("prep_deploy_cells", {}) is Dictionary:
			return false
		for cell in data.get("prep_deploy_cells", {}).values():
			if not CODEC.is_encoded_cell(cell):
				return false
	return data.save_kind not in ["battle", "prep"] or _valid_snapshot(data)


## 在创建场景前拒绝无法恢复的坐标、回合、重复 ID 和技能关系。
static func _valid_snapshot(data: Dictionary) -> bool:
	if not data.get("units") is Array or not CODEC.is_encoded_cell(data.get("cursor")):
		return false
	var turn: Variant = data.get("turn_count")
	if not (turn is int or turn is float) or not is_finite(turn) or turn < 1 or turn != floorf(turn):
		return false
	var ids := {}
	for record in data.units:
		if not record is Dictionary or not record.get("id") is String or record.id.is_empty() or ids.has(record.id):
			return false
		ids[record.id] = true
		if not record.get("fields") is Dictionary or not CODEC.is_encoded_cell(record.get("cell")):
			return false
		if not record.get("visible") is bool or not record.get("registered") is bool:
			return false
		for field in ["hold_string_cell", "hold_pass_cell", "prep_start_cell"]:
			if record.has(field) and not CODEC.is_encoded_cell(record[field]):
				return false
	var selection: Variant = data.get("selection", {})
	if not selection is Dictionary or (selection.get("unit", "") != "" and not CODEC.is_encoded_cell(selection.get("pre_move"))):
		return false
	var tactical: Variant = data.get("tactical", {})
	if not tactical is Dictionary or not tactical.get("guards", []) is Array or not tactical.get("used", []) is Array:
		return false
	for entry in tactical.get("guards", []):
		if not entry is Dictionary or not entry.get("guard") is String or not entry.get("ward") is String or not CODEC.is_encoded_cell(entry.get("anchor")):
			return false
	return true


##全量保存至指定槽位
func save_to_slot(slot_id: int, data: Dictionary) -> bool:
	if slot_id < 1 or slot_id > MAX_SLOTS:
		push_error("SaveManager: 无效槽位 ID %d" % slot_id)
		return false

	var path := get_slot_path(slot_id)
	DirAccess.make_dir_recursive_absolute(storage_directory)
	var file := FileAccess.open(path + ".tmp", FileAccess.WRITE)
	if not file:
		push_error("SaveManager: 无法写入存档文件: %s" % path)
		return false

	data["slot_id"] = slot_id
	data["timestamp"] = Time.get_datetime_string_from_system()

	var json_str := JSON.stringify(data, "  ")
	file.store_string(json_str)
	file.flush()
	var write_error := file.get_error()
	file.close()
	if write_error != OK:
		return false
	if FileAccess.file_exists(path):
		var previous := FileAccess.open(path, FileAccess.READ)
		var previous_json := JSON.new()
		var valid_previous := previous != null and previous_json.parse(previous.get_as_text()) == OK and previous_json.data is Dictionary and _valid_data(previous_json.data)
		if previous != null:
			previous.close()
		if valid_previous and DirAccess.copy_absolute(path, path + ".bak") != OK:
			return false
	if DirAccess.rename_absolute(path + ".tmp", path) != OK:
		return false

	current_slot = slot_id
	active_game_data = data.duplicate(true)
	slot_updated.emit(slot_id)
	return true


##从指定槽位读取全量数据
func load_from_slot(slot_id: int) -> Dictionary:
	var meta := get_slot_meta(slot_id)
	if meta.get("is_empty", true):
		return {}

	current_slot = slot_id
	active_game_data = meta.duplicate(true)
	activate_game_data(active_game_data)
	return active_game_data.duplicate(true)

func activate_game_data(data: Dictionary) -> void:
	pending_restore = data.duplicate(true)
	difficulty = normalize_difficulty(data.get("difficulty", DIFFICULTY_NORMAL))
	party_funds = {"gold": maxi(0, int(data.get("gold", STARTING_GOLD)))}
	fallen_units = data.get("fallen", []).duplicate()
	ConvoyStore.reset_state(CODEC.decode(data.get("convoy", [])))
	SupportStore.reset_state(data.get("support", {}))
	_play_base = int(data.get("play_time_seconds", 0))
	_play_started = Time.get_ticks_msec()


static func normalize_difficulty(value: Variant) -> String:
	var text := str(value).strip_edges()
	if text == DIFFICULTY_HARD or text.to_lower() == "hard":
		return DIFFICULTY_HARD
	return DIFFICULTY_NORMAL


func is_hard_difficulty() -> bool:
	return difficulty == DIFFICULTY_HARD

func play_time_seconds() -> int:
	return _play_base + int((Time.get_ticks_msec() - _play_started) / 1000)

func restore_level(level: Node) -> bool:
	last_restore_kind = ""
	last_prep_meta = {}
	if pending_restore.is_empty() or pending_restore.get("chapter_scene") != level.scene_file_path:
		return false
	var data := pending_restore
	pending_restore = {}
	last_restore_kind = data.get("save_kind", "")
	if last_restore_kind == "prep":
		var deploy_cells := {}
		for id in data.get("prep_deploy_cells", {}):
			var encoded_cell: Variant = data.prep_deploy_cells[id]
			if CODEC.is_encoded_cell(encoded_cell):
				deploy_cells[id] = CODEC.decode(encoded_cell)
		last_prep_meta = {
			"deployed_ids": data.get("prep_deployed_ids", []).duplicate(),
			"deploy_cells": deploy_cells,
		}
	var resumed := SNAPSHOT.restore(level, data)
	# 场景装配可能添加默认仓库/支援；加载的数据必须覆盖它们。
	if data.get("version", 1) >= 2 and last_restore_kind not in ["new_game", "prep"]:
		ConvoyStore.reset_state(CODEC.decode(data.get("convoy", [])))
		SupportStore.reset_state(data.get("support", {}))
		if not resumed:
			for unit in level.battle_manager.units:
				if unit.team == 0:
					SupportStore.mark_deployed(unit.unit_name)
	return resumed

func save_level(level: Node) -> bool:
	if level.battle_manager.phase != 0 or level.battle_manager.battle_over:
		return false
	if level.battle_manager.state not in [BattleManager.State.CURSOR, BattleManager.State.ACTION_MENU]:
		return false
	return save_to_slot(current_slot, SNAPSHOT.capture(level))

func save_prep(level: Node, roster_service: PrepRosterService = null) -> bool:
	if not level is Level:
		return false
	return save_to_slot(current_slot, SNAPSHOT.capture_prep(level, roster_service))

func prepare_chapter_save(level: Node) -> void:
	_chapter_save = SNAPSHOT.next_chapter(level)


func take_chapter_save() -> Dictionary:
	var data := _chapter_save
	_chapter_save = {}
	return data


## 选定槽位后才写盘。槽位 0 表示跳过存档，队伍仍继承到下一章。
func complete_chapter_save(snapshot: Dictionary, slot_id: int) -> bool:
	if snapshot.is_empty():
		return false
	var data := snapshot.duplicate()
	data["play_time_seconds"] = play_time_seconds()
	if slot_id != 0 and not save_to_slot(slot_id, data):
		return false
	activate_game_data(data)
	return true


## 供直接推进章节的调用使用，传入槽位才保存。
func advance_chapter(level: Node, slot_id: int = 0) -> bool:
	return complete_chapter_save(SNAPSHOT.next_chapter(level), slot_id)


##删除指定槽位存档
func delete_slot(slot_id: int) -> bool:
	if slot_id < 1 or slot_id > MAX_SLOTS:
		return false
	var path := get_slot_path(slot_id)
	for candidate in [path, path + ".bak", path + ".tmp"]:
		if FileAccess.file_exists(candidate) and DirAccess.remove_absolute(candidate) != OK:
			return false
	if current_slot == slot_id:
		active_game_data.clear()
	slot_updated.emit(slot_id)
	return true


##开始新游戏并初始化指定槽位（默认正常难度，兼容旧调用）
func start_new_game(slot_id: int, p_difficulty: String = DIFFICULTY_NORMAL) -> Dictionary:
	if slot_id < 1 or slot_id > MAX_SLOTS:
		return {}
	var normalized := normalize_difficulty(p_difficulty)
	var initial_data: Dictionary = {
		"version": 2,
		"save_kind": "new_game",
		"slot_id": slot_id,
		"is_empty": false,
		"chapter_id": "level_0",
		"chapter_scene": "res://scene/level/level_0/level_0.tscn",
		"chapter_name": "序章 一寸之遥的呼吸",
		"protagonist_name": "忒",
		"protagonist_level": 1,
		"protagonist_class": "游牧民",
		"play_time_seconds": 0,
		"turn_count": 1,
		"difficulty": normalized,
		"party": [],
		"convoy": [],
		"gold": STARTING_GOLD
	}

	if not save_to_slot(slot_id, initial_data):
		return {}
	activate_game_data(initial_data)
	return initial_data


##游玩时间格式化 (00:00 或 H:MM.SS)
static func format_play_time(seconds: int) -> String:
	var hours := seconds / 3600
	var mins := (seconds % 3600) / 60
	var secs := seconds % 60
	if hours > 0:
		return "%d:%02d.%02d" % [hours, mins, secs]
	else:
		return "%02d:%02d" % [mins, secs]
