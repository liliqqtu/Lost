class_name Level
extends Node2D

##"""基础关卡类（P3）：关卡场景的通用骨架（模板方法 _ready）
##关卡 tscn 节点名约定（必须提供，level_0.tscn 即此结构）：
##  TileMapLayer / HighLightMapLayer / Cursor / Camera / Units / CanvasLayer
##  CanvasLayer/Phase Switch（回合横幅）CanvasLayer/Battle Preview（战斗预览）
##具体关卡 extends Level，只提供本关数据（全部可选 override）：
##  - _setup_units()：本关玩家与敌人摆放（默认空）
##  - _seed_convoy()：运输队初始物品（默认空）
##  - get_talk_dialogue(unit, target)：本关对话数据（默认无对话）
##  - _setup_map_events()：本关事件定义（默认空）
##  - _on_level_ready()：本关收尾处理，如隐藏预摆增援（默认空）
##  - get_village_reward(cell)：村庄门奖励物品（默认伤药）
##负责启动顺序、回合横幅与地图交互，通用面板由 level_ui_builder 装配。"""

##单位场景与各 UI 剧本/场景（通用装配）
const UNIT_SCENE := preload("res://scene/character/unit.tscn")
const UI_BUILDER := preload("res://scripts/level_ui_builder.gd")
const TALK_SCENE := preload("res://scene/ui/talk.tscn")
const MAP_TILE_OBJECTS := preload("res://scripts/map_tile_objects.gd")
const CHAPTER_TITLE_SCENE_PATH := "res://scene/ui/chapter_title.tscn"
const CHAPTER_SAVE_SCENE_PATH := "res://scene/ui/save_slot_menu.tscn"
const PREP_SCREEN_SCENE_PATH := "res://scene/ui/preparations/prep_screen.tscn"
const CHAPTER_LAYOUTS := preload("res://scene/level/chapter_layouts.gd")
const LEVEL_SYSTEM_UI_SCRIPT := preload("res://scripts/level_system_ui.gd")
const LEVEL_AUDIO_BRIDGE := preload("res://scripts/level_audio_bridge.gd")


##通用物品模板与武器图标（武器工厂用）
const POTION_TRES := preload("res://data/items/consumable_potion.tres")
const IRON_AXE_ICON := preload("res://assets/graphics/Item Icons/Axes/铁斧.png")
const IRON_SWORD_ICON := preload("res://assets/graphics/Item Icons/Swords/铁剑.png")

##回合横幅图（阶段四）
const PLAYER_PHASE_TEXTURE := preload("res://assets/graphics/UI/{Lukiroh} Player Phase.png")
const ENEMY_PHASE_TEXTURE := preload("res://assets/graphics/UI/{Lukiroh} Enemy Phase.png")
const ALLY_PHASE_TEXTURE := preload("res://assets/graphics/UI/{Lukiroh} Other Phase.png")

##字体资源
const LABEL_SETTING_TRES := preload("res://assets/graphics/UI/label_settings.tres")
##字体副本，可自由修改
var label_setting = LABEL_SETTING_TRES.duplicate()

##战斗管理器：由本类 _ready 创建与装配（setup/add_unit/begin_battle 流程不变）
var battle_manager: BattleManager
var _ui_builder := UI_BUILDER.new()
const WEATHER := preload("res://scripts/weather/map_weather.gd")
var weather: WEATHER
@export_enum("原图", "日光", "月夜", "阵雨", "山雾", "落雪", "雨雾", "动态循环") var chapter_weather := 0
var talk_scene: Control
var level_audio: LEVEL_AUDIO_BRIDGE
var _playing_chapter_title := false
var _in_preparations := false

@export_group("关卡演出")
@export var play_chapter_title_on_start := true
@export var skip_preparations := false

@export_group("关卡音频")
@export var phase_bgm_overrides: Dictionary[int, StringName] = {}
@export var chapter_env: StringName = &""

@onready var tile_map: TileMapLayer = $TileMapLayer
@onready var high_light_layer: TileMapLayer = $HighLightMapLayer
@onready var cursor_node: Node2D = $Cursor
@onready var camera: Camera2D = $Camera
@onready var units_node: Node2D = $Units
@onready var phase_switch: TextureRect = $"CanvasLayer/Phase Switch"


##==================== 启动模板（顺序与原 level_0._ready 一致） ====================

func _ready() -> void:
	battle_manager = BattleManager.new()
	battle_manager.setup(tile_map, high_light_layer, cursor_node, camera)
	_setup_camera_and_cursor_bounds()
	_setup_units()
	weather = WEATHER.new()
	weather.name = "MapWeather"
	add_child(weather)
	move_child(weather, cursor_node.get_index())
	weather.setup(tile_map, battle_manager.units, chapter_weather)
	battle_manager.set_weather_source(weather)
	_ui_builder.setup($CanvasLayer, battle_manager, label_setting, _seed_convoy, _setup_system_ui)
	_setup_talk()
	_setup_interactables()
	_setup_map_events()
	level_audio = LEVEL_AUDIO_BRIDGE.new()
	level_audio.name = "LevelAudio"
	add_child(level_audio)
	level_audio.setup(battle_manager, phase_bgm_overrides, chapter_env)
	_on_level_ready()
	battle_manager.turn_started.connect(_on_turn_started)
	battle_manager.victory_achieved.connect(_on_battle_victory)
	battle_manager.defeat_occurred.connect(system_ui.prompt_defeat)
	add_child(battle_manager)
	var resumed := _restore_level()
	if resumed:
		level_audio.play_phase_music(battle_manager.phase)
	else:
		if SaveManager.last_restore_kind != "prep":
			_prepare_chapter_start()
		_start_level_flow()


## 默认沿用 Lost 战役存档；独立内容战役可在单位和事件装配后接入自己的恢复器。
func _restore_level() -> bool:
	return SaveManager.restore_level(self)


## 剧情或回合事件可请求天气渐变。玩家选择固定模式或关闭时优先保留其偏好。
func set_weather(preset: int, seconds := 4.0) -> void:
	weather.change_chapter(preset, seconds)


func _start_level_flow() -> void:
	var prep_resumed := SaveManager.last_restore_kind == "prep"
	if not prep_resumed:
		await play_chapter_title()
		if not is_inside_tree() or is_queued_for_deletion():
			return
		await play_chapter_dialogue(get_opening_dialogue())
		if not is_inside_tree() or is_queued_for_deletion():
			return
	if has_preparations():
		await run_preparations()
		if not is_inside_tree() or is_queued_for_deletion():
			return
	battle_manager.begin_battle()


func has_preparations() -> bool:
	if skip_preparations or not ("chapter" in self):
		return false
	return bool(CHAPTER_LAYOUTS.get_prep_config(int(get("chapter"))).get("enabled", false))


func run_preparations() -> void:
	var scene := load(PREP_SCREEN_SCENE_PATH) as PackedScene
	if scene == null:
		return
	_in_preparations = true
	battle_manager.state = BattleManager.State.PREPARATIONS
	if cursor_node != null:
		cursor_node.set_process(false)
	var prep_meta: Dictionary = SaveManager.last_prep_meta if SaveManager.last_restore_kind == "prep" else {}
	var prep := scene.instantiate() as PrepScreen
	add_child(prep)
	await prep.run(self, prep_meta)
	_in_preparations = false
	if is_instance_valid(prep):
		prep.queue_free()


func get_chapter_title_info() -> Dictionary:
	if not play_chapter_title_on_start:
		return {}
	var ch: Variant = get("chapter")
	if ch == null:
		return {}
	return ChapterTitle.info_for_chapter(int(ch))


func play_chapter_title() -> void:
	var info := get_chapter_title_info()
	if info.is_empty():
		return
	var scene := load(CHAPTER_TITLE_SCENE_PATH) as PackedScene
	if scene == null:
		return
	_playing_chapter_title = true
	battle_manager.state = BattleManager.State.EVENT
	if cursor_node != null:
		cursor_node.set_process(false)
	if AudioManager != null:
		AudioManager.stop_bgm(0.1, true)
	var title := scene.instantiate() as ChapterTitle
	title.auto_play_on_ready = false
	add_child(title)
	title.play(str(info.get("chapter", "")), str(info.get("title", "")))
	await title.finished
	if not is_inside_tree() or is_queued_for_deletion():
		if is_instance_valid(title):
			title.queue_free()
		_playing_chapter_title = false
		return
	var transition := get_node_or_null("/root/SceneTransition")
	if transition != null:
		transition.snap_to_black()
	title.queue_free()
	_playing_chapter_title = false
	if transition != null:
		transition.fade_from_black(0.35)


func _on_battle_victory() -> void:
	print("--- Level Victory Triggered! ---")
	await get_tree().create_timer(0.6).timeout
	await _prepare_chapter_clear()
	await play_chapter_dialogue(get_ending_dialogue())
	await _after_ending_dialogue()
	_open_chapter_save_menu()


func _open_chapter_save_menu() -> void:
	SaveManager.prepare_chapter_save(self)
	SceneTransition.change_scene(CHAPTER_SAVE_SCENE_PATH, 0.5, 0.25)

func play_chapter_dialogue(data: Dictionary) -> void:
	if data.has("clips"):
		level_audio.apply_cue(data.get("audio", {}))
	for clip in data.get("clips", [data]):
		level_audio.apply_cue(clip.get("audio", {}))
		var lines: Array = clip.get("lines", [])
		if not lines.is_empty():
			await battle_manager.play_dialogue(lines, clip.get("portraits", {}), clip.get("bg"))

func _prepare_chapter_start() -> void:
	pass

func _prepare_chapter_clear() -> void:
	pass


func _after_ending_dialogue() -> void:
	pass

var story_flags: Dictionary = {}


##虚钩子：本关单位摆放（默认空关卡）
func _setup_units() -> void:
	pass


##虚钩子：本关收尾处理（默认无）
func _on_level_ready() -> void:
	pass


##虚钩子：本关地图事件定义（默认无事件）
func _setup_map_events() -> void:
	pass


##==================== 系统 UI 装配 ====================

##虚钩子：运输队初始物品（默认空；塞物品用 _create_iron_sword 等工厂，注意给独立实例）
func _seed_convoy() -> void:
	pass


##==================== 对话系统 ====================

##初始化对话系统（通用）：talk.tscn 挂 CanvasLayer，注入 BattleManager 与对话数据提供者
##对话内容由具体关卡 override get_talk_dialogue 提供
func _setup_talk() -> void:
	var talk := TALK_SCENE.instantiate()
	$CanvasLayer.add_child(talk)
	talk_scene = talk
	battle_manager.set_talk_scene(talk)
	battle_manager.set_talk_provider(get_talk_dialogue)
	battle_manager.interaction.village_dialogue_provider = get_village_dialogue
	battle_manager.set_boss_dialogue_provider(get_boss_battle_dialogue, get_boss_defeat_dialogue)


##人物对话数据提供者（虚方法）：按对话双方单位匹配，返回空字典表示无对话
##返回格式 {"lines": [{"speaker","text","side"}...], "portraits": {说话人名: Texture2D}}
##具体关卡 override 此方法返回本关对话；默认无对话
func get_talk_dialogue(_unit: Unit, _target: Unit) -> Dictionary:
	return {}


##开场剧情数据提供者（虚方法）：返回 {"lines": [...], "portraits": {...}, "bg": Texture2D}，默认空
func get_opening_dialogue() -> Dictionary:
	return {}


##终局剧情数据提供者（虚方法）：返回 {"lines": [...], "portraits": {...}, "bg": Texture2D}，默认空
func get_ending_dialogue() -> Dictionary:
	return {}


##Boss 首次交战台词数据提供者（虚方法）：返回 {"lines": [...], "portraits": {...}}，默认空
func get_boss_battle_dialogue(_attacker: Unit, _defender: Unit) -> Dictionary:
	return {}


##Boss 阵亡遗言数据提供者（虚方法）：返回 {"lines": [...], "portraits": {...}}，默认空
func get_boss_defeat_dialogue(_boss: Unit, _killer: Unit) -> Dictionary:
	return {}


##下一关卡场景路径（虚方法）：默认空字符串
func get_next_chapter_path() -> String:
	return ""


##下一关卡展示名（虚方法）：用于存档记录更新
func get_next_chapter_title() -> String:
	return ""


##==================== 可交互物 ====================

func _setup_interactables() -> void:
	MAP_TILE_OBJECTS.setup(self, get_tile_objects())

## 关卡按格子配置宝箱奖励、墙壁耐久与替换图块、商店类型与货单。
func get_tile_objects() -> Dictionary:
	return {}

##村庄门奖励（虚方法）：默认伤药；关卡可按格子返回不同奖励，null = 无奖励
func get_village_reward(_cell: Vector2i) -> Item:
	return POTION_TRES


##村庄访问对话数据提供者（虚方法）：按格子与访问单位返回对话字典，空字典 = 无对话
func get_village_dialogue(_cell: Vector2i, _unit: Unit) -> Dictionary:
	return {}


##==================== 地图事件执行器 ====================

##事件执行器（通用）：顺序 await 每个动作（对话/增援/给物品都可能是协程）
##关卡把此方法作为 runner 传给 battle_manager.set_map_events(events, run_map_event)
func run_map_event(event: MapEvent) -> void:
	for action in event.actions:
		await action.execute(self)


##==================== 单位与武器工厂 ====================

## 创建敌人 cell_pos: 瓦片坐标, unit_name: 敌人名称, weapon: 武器实例, hp_val: 血量, str_val: 力量, skl_val: 技巧, spd_val: 速度, def_val: 防御
## 武器通过 Unit 接口入包+装备（P0-2 不变量），属性全部可按需覆盖
func _create_enemy(cell_pos: Vector2i, unit_name: String, weapon: Weapon, hp_val: int, str_val: int, skl_val: int, spd_val: int, def_val: int) -> void:
	var enemy: Unit = UNIT_SCENE.instantiate()
	enemy.unit_name = unit_name
	enemy.team = 1
	enemy.cell = cell_pos
	enemy.global_position = Vector2(cell_pos) * Global.TILE_SIZE
	if weapon != null:
		enemy.add_item(weapon)
		enemy.equip_item(weapon)
	enemy.max_hp = hp_val
	enemy.hp = hp_val
	enemy.str = str_val
	enemy.skl = skl_val
	enemy.spd = spd_val
	enemy.def_h = def_val
	units_node.add_child(enemy)
	battle_manager.add_unit(enemy)


##"""铁剑工厂（每次独立实例）：might 5 / hit 100 / weight 5 / 射程 1-1"""
func _create_iron_sword() -> Weapon:
	var sword := Weapon.new()
	sword.display_name = "铁剑"
	sword.weapon_type = Weapon.WeaponType.SWORD
	sword.might = 5
	sword.hit = 100
	sword.crit = 0
	sword.weight = 5
	sword.min_range = 1
	sword.max_range = 1
	sword.icon = IRON_SWORD_ICON
	return sword


##"""铁斧工厂（每次独立实例）：might 8 / hit 70 / weight 10 / 射程 1-1"""
func _create_iron_axe() -> Weapon:
	var axe := Weapon.new()
	axe.display_name = "铁斧"
	axe.weapon_type = Weapon.WeaponType.AXE
	axe.might = 8
	axe.hit = 70
	axe.crit = 0
	axe.weight = 10
	axe.min_range = 1
	axe.max_range = 1
	axe.icon = IRON_AXE_ICON
	return axe


##==================== 回合横幅 ====================

##回合开始：横幅从右外侧滑入中央停留，再滑到左外侧消失
##要调整速度/距离，改下面三个时间常量与 MARGIN 即可
const PHASE_SWITCH_DURATION_IN := 0.35
const PHASE_SWITCH_DURATION_STAY := 0.5
const PHASE_SWITCH_DURATION_OUT := 0.35
const PHASE_SWITCH_MARGIN := 32.0

func _on_turn_started(team: int) -> void:
	var texture: Texture2D = PLAYER_PHASE_TEXTURE if team == 0 else ENEMY_PHASE_TEXTURE
	if team == 2:
		texture = ALLY_PHASE_TEXTURE
	var view_size: Vector2 = get_viewport().get_visible_rect().size
	var tex_size: Vector2 = texture.get_size()

	phase_switch.texture = texture
	phase_switch.size = tex_size
	phase_switch.visible = true

	var center_x: float = (view_size.x - tex_size.x) * 0.5
	var start_x: float = view_size.x + PHASE_SWITCH_MARGIN
	var end_x: float = -tex_size.x - PHASE_SWITCH_MARGIN

	phase_switch.position = Vector2(start_x, (view_size.y - tex_size.y) * 0.5)

	var tween := create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)
	tween.tween_property(phase_switch, "position:x", center_x, PHASE_SWITCH_DURATION_IN)
	tween.tween_interval(PHASE_SWITCH_DURATION_STAY)
	tween.tween_property(phase_switch, "position:x", end_x, PHASE_SWITCH_DURATION_OUT)
	tween.tween_callback(func(): phase_switch.visible = false)


##==================== 相机与输入转发 ====================

func _setup_camera_and_cursor_bounds() -> void:
	if tile_map == null:
		return
	var map_rect: Rect2i = tile_map.get_used_rect()
	if not map_rect.has_area():
		return
	if cursor_node != null and "map_rect" in cursor_node:
		cursor_node.map_rect = map_rect
	if camera != null and camera.has_method("set_map_limits"):
		camera.set_map_limits(map_rect)


func _process(_delta: float) -> void:
	##敌方回合相机跟随当前行动的敌人，事件演出跟随 cutscene_focus，其余时间跟随光标
	var focus: Node2D = cursor_node
	if battle_manager.cutscene_focus != null and is_instance_valid(battle_manager.cutscene_focus):
		focus = battle_manager.cutscene_focus
	elif battle_manager.state == BattleManager.State.ENEMY_TURN \
			and battle_manager.current_ai_unit != null \
			and is_instance_valid(battle_manager.current_ai_unit):
		focus = battle_manager.current_ai_unit
	camera.target_position = focus.global_position


func _unhandled_input(event: InputEvent) -> void:
	if _playing_chapter_title or _in_preparations:
		return
	if system_ui != null and system_ui.handle_input(event):
		return
	battle_manager.handle_input(event)


##==================== 系统级 UI 委托 ====================

var system_ui: LevelSystemUI = null


func _setup_system_ui() -> void:
	system_ui = LEVEL_SYSTEM_UI_SCRIPT.new(self, battle_manager, $CanvasLayer, camera, cursor_node, label_setting)
