extends "res://tests/test_case.gd"

## 验证音频资源、循环和播放栈，并检查标题、商店、地图、战斗和升级所触发的音效。

const SHOP_SCENE := preload("res://scene/ui/shop.tscn")
const TITLE_SCENE := preload("res://scene/ui/title_screen.tscn")
const TALK_SCENE := preload("res://scene/ui/talk.tscn")

const LEVEL_AUDIO := preload("res://scripts/level_audio_bridge.gd")
const MAP_STEPS := preload("res://scripts/map_movement_audio.gd")
const MAP_AUDIO_ACTION := preload("res://scripts/action_map_audio.gd")
const COMBAT_AUDIO := preload("res://scripts/combat_audio.gd")

var _failures := 0

func _ready() -> void:
	_check_resources()
	_check_playback()
	_check_sfx()
	await _check_ui()
	_check_map_audio()
	_check_combat_audio()
	await _check_level_up_animation()
	AudioManager.stop_bgm(0.0)
	for voice in AudioManager._sfx:
		voice.stop()
	print("AUDIO_MANAGER: %d failures" % _failures)
	quit(0 if _failures == 0 else 1)


func _check_resources() -> void:
	for bus in [&"Master", &"BGM", &"ENV", &"SFX"]:
		_check(AudioServer.get_bus_index(bus) >= 0, "Missing audio bus %s" % bus)
	for key in AudioCatalog.PATHS:
		var path := AudioCatalog.path_for(key)
		_check(ResourceLoader.exists(path) and ResourceLoader.load(path) is AudioStream,
			"Audio catalog entry must load: %s" % path)
	var count := 0
	for folder in ["res://assets/audio/bgm/", "res://assets/audio/env/"]:
		var files := DirAccess.get_files_at(folder)
		_check(not files.is_empty(), "Audio directory missing: %s" % folder)
		for file in files:
			if file.get_extension() == "ogg":
				var stream := ResourceLoader.load(folder + file) as AudioStreamOggVorbis
				_check(stream != null and stream.loop, "OGG must loop after import: %s" % file)
				count += 1
	_check(count > 0, "Found imported BGM and ambience")
	print("Audio catalog: %d paths, %d looping OGGs" % [AudioCatalog.PATHS.size(), count])


## 覆盖同曲保持播放进度、临时音乐嵌套和退回原曲的时序。
func _check_playback() -> void:
	AudioManager.play_bgm(AudioCatalog.BGM_TITLE, 0.0)
	var title: AudioStream = AudioManager._bgm.current.stream
	_check(title != null and _is_bgm(AudioCatalog.BGM_TITLE), "Title plays by semantic key")
	if title == null:
		return
	AudioManager._bgm.change(title, 3.0, 0.0)
	var resume_sec: float = AudioManager._bgm.playback_sec()
	_check(AudioManager.push_bgm(AudioCatalog.BGM_ARMORY, 0.0), "Armory BGM pushed")
	_check(_is_bgm(AudioCatalog.BGM_ARMORY), "Armory replaces title for the duration of the override")
	_check(AudioManager.push_bgm(AudioCatalog.path_for(AudioCatalog.BGM_ATTACK), 0.0), "Nested BGM accepts a path")
	_check(not AudioManager.push_bgm(&"missing_audio_key", 0.0), "Invalid BGM leaves the stack alone")
	AudioManager.pop_bgm(0.0)
	_check(_is_bgm(AudioCatalog.BGM_ARMORY), "Nested pop restores armory")
	AudioManager.pop_bgm(0.0)
	_check(_is_bgm(AudioCatalog.BGM_TITLE), "Pop restores the original BGM")
	_check(absf(AudioManager._bgm.playback_sec() - resume_sec) < 0.1, "Pop resumes the original playback position")
	AudioManager.play_env(AudioCatalog.ENV_WIND, 0.0)
	_check(AudioManager._env.current.stream != null and AudioManager._env.current.bus == &"ENV",
		"Environment has its own playback bus")
	_check(_is_bgm(AudioCatalog.BGM_TITLE), "Environment does not replace BGM")
	AudioManager.stop_env(0.0)
	AudioManager.stop_bgm(0.0)
	_check(AudioManager._env.current.stream == null and AudioManager._bgm.current.stream == null, "The loop channels stop")


func _check_sfx() -> void:
	var start_count: int = AudioManager._sfx.size()
	_check(start_count == AudioManager.SFX_POOL_SIZE, "SFX uses a fixed pool")
	var path := AudioCatalog.path_for(AudioCatalog.UI_MAP_MOVE)
	AudioManager.play_se(AudioCatalog.UI_MAP_MOVE, 0.03, 0.5)
	var timestamp: float = AudioManager._last_se_sec.get(path, -1.0)
	_check(timestamp >= 0.0, "First map cursor sound reaches the pool")
	var next_voice: int = AudioManager._next_voice
	AudioManager.play_se(path, 0.0, 0.5)
	_check(AudioManager._last_se_sec.get(path) == timestamp and AudioManager._next_voice == next_voice,
		"Cooldown also applies to the raw path for the same sound")
	AudioManager.play_se(&"res://missing.wav")
	_check(AudioManager._next_voice == next_voice, "Missing SFX does not acquire a voice")
	var menu_path := AudioCatalog.path_for(AudioCatalog.UI_MOVE)
	AudioManager.play_se(AudioCatalog.UI_MOVE)
	var menu_timestamp: float = AudioManager._last_se_sec.get(menu_path, -1.0)
	AudioManager.play_se(menu_path)
	_check(menu_timestamp >= 0.0 and AudioManager._last_se_sec.get(menu_path) == menu_timestamp,
		"Menu cursor sounds are debounced by default")
	next_voice = AudioManager._next_voice
	for i in range(start_count + 3):
		AudioManager.play_se(AudioCatalog.SE_CRIT)
	_check(AudioManager._sfx.size() == start_count and AudioManager._next_voice != next_voice,
		"Playback beyond pool capacity reuses voices")


func _check_ui() -> void:
	var title := TITLE_SCENE.instantiate()
	add_child(title)
	_check(_is_bgm(AudioCatalog.BGM_TITLE), "Title scene starts its BGM")
	title.free()
	var shop := SHOP_SCENE.instantiate() as ShopPanel
	add_child(shop)
	shop.open(null, [], ShopPanel.ShopType.ARMORY)
	_check(_is_bgm(AudioCatalog.BGM_ARMORY), "Opening the armory plays its track")
	shop.close()
	_check(_is_bgm(AudioCatalog.BGM_TITLE), "Closing the armory restores the previous track")
	shop.open(null, [], ShopPanel.ShopType.VENDOR)
	shop.open(null, [], ShopPanel.ShopType.SECRET)
	_check(_is_bgm(AudioCatalog.BGM_SHOP) and AudioManager._bgm_stack.size() == 1,
		"Vendor and secret shop use the shop theme without adding a second override")
	shop.free()
	_check(_is_bgm(AudioCatalog.BGM_TITLE) and AudioManager._bgm_stack.is_empty(), "Removing an open shop releases its BGM override")
	var talk := TALK_SCENE.instantiate()
	add_child(talk)
	var tick_path := AudioCatalog.path_for(AudioCatalog.UI_TALK_TICK)
	AudioManager._last_se_sec.erase(tick_path)
	talk.open([{"text": "测试逐字音效。"}])
	await talk._type_tween.finished
	_check(AudioManager._last_se_sec.has(tick_path), "Visible typing plays the speech cue")
	var item_path := AudioCatalog.path_for(AudioCatalog.UI_ITEM_GET)
	AudioManager._last_se_sec.erase(item_path)
	talk.open([{"text": "获得物品", "cue": AudioCatalog.UI_ITEM_GET}])
	_check(AudioManager._last_se_sec.has(item_path), "Reward dialogue plays its cue on opening")
	talk.free()


func _check_map_audio() -> void:
	var manager := BattleManager.new()
	var bridge := LEVEL_AUDIO.new()
	add_child(bridge)
	bridge.setup(manager, {0: AudioCatalog.BGM_ATTACK}, AudioCatalog.ENV_RIVER)
	var river: AudioStream = AudioManager._env.current.stream
	_check(river != null and river.resource_path == AudioCatalog.path_for(AudioCatalog.ENV_RIVER),
		"Chapter ambience starts on its independent channel")
	var banner := AudioCatalog.path_for(AudioCatalog.SE_PHASE_BANNER)
	AudioManager._last_se_sec.erase(banner)
	bridge.play_phase_music(0)
	_check(_is_bgm(AudioCatalog.BGM_ATTACK) and not AudioManager._last_se_sec.has(banner),
		"Restoring a game uses the chapter override without replaying the phase banner")
	manager.turn_started.emit(1)
	_check(_is_bgm(AudioCatalog.BGM_ENEMY_PHASE) and AudioManager._last_se_sec.has(banner),
		"Enemy phase switches music and plays the banner")
	manager.turn_started.emit(2)
	_check(_is_bgm(AudioCatalog.BGM_ALLY_PHASE), "Ally phase switches music")
	var event_audio := MAP_AUDIO_ACTION.new()
	event_audio.cue = {&"bgm": AudioCatalog.BGM_PLAYER_PHASE, &"env": &"", &"se": AudioCatalog.SE_MAP_WARP}
	event_audio.execute({"level_audio": bridge})
	_check(_is_bgm(AudioCatalog.BGM_PLAYER_PHASE) and AudioManager._env.current.stream == null,
		"An authored map cue can switch BGM and fade ambience out")
	_check(AudioManager._last_se_sec.has(AudioCatalog.path_for(AudioCatalog.SE_MAP_WARP)),
		"A map cue plays the warp sound")
	manager.victory_achieved.emit()
	_check(_is_bgm(AudioCatalog.BGM_VICTORY), "Victory switches music")
	manager.defeat_occurred.emit()
	_check(_is_bgm(AudioCatalog.BGM_DEFEAT), "Defeat switches music")
	bridge.free()
	manager.free()
	_check(AudioManager._bgm.current.stream == null, "Leaving the level releases its music")

	var job := ClassData.new()
	_check(MAP_STEPS.sounds_for(job) == MAP_STEPS.FOOT, "Foot uses footsteps")
	job.mount_type = ClassData.MountType.MOUNTED_FEMALE
	_check(MAP_STEPS.sounds_for(job) == MAP_STEPS.HORSE, "Mounted uses hoofbeats")
	job.class_traits = [&"armor"]
	_check(MAP_STEPS.sounds_for(job) == MAP_STEPS.ARMOR, "Armor uses heavy footsteps")
	job.class_traits = [&"flier"]
	_check(MAP_STEPS.sounds_for(job) == MAP_STEPS.FLIER, "Fliers use wingbeats")
	for voices in [MAP_STEPS.FOOT, MAP_STEPS.HORSE, MAP_STEPS.ARMOR, MAP_STEPS.FLIER]:
		for path in voices:
			_check(ResourceLoader.load(path) is AudioStream, "Movement clip must load: %s" % path)
	MAP_STEPS.play_step(job, 1)
	_check(AudioManager._last_se_sec.has(String(MAP_STEPS.FLIER[1])), "The movement cue plays the selected variant")


## 核对武器与战斗结果对应的音效，以及 Boss 战的选曲优先级。
func _check_combat_audio() -> void:
	var actor := Unit.new()
	var opponent := Unit.new()
	opponent.team = 1
	_check(COMBAT_AUDIO.battle_theme(actor, opponent) == AudioCatalog.BGM_ATTACK, "Player attack theme")
	_check(COMBAT_AUDIO.battle_theme(opponent, actor) == AudioCatalog.BGM_DEFENSE, "Enemy initiation uses defense theme")
	opponent.is_boss = true
	_check(COMBAT_AUDIO.battle_theme(actor, opponent) == AudioCatalog.BGM_BOSS, "Boss theme takes priority")
	actor.free()
	opponent.free()

	var map_owner := Node.new()
	var level_up_owner := Node.new()
	add_child(map_owner)
	add_child(level_up_owner)
	AudioManager.play_bgm(AudioCatalog.BGM_PLAYER_PHASE, 0.0)
	var saved: AudioStream = AudioManager._bgm.current.stream
	AudioManager._bgm.change(saved, 3.0, 0.0)
	var resume_sec: float = AudioManager._bgm.playback_sec()
	var battle := AudioManager.push_scoped_bgm(map_owner, AudioCatalog.BGM_ATTACK, 0.0)
	var level_up := AudioManager.push_scoped_bgm(level_up_owner, AudioCatalog.SE_LEVEL_UP, 0.0)
	_check(battle > 0 and level_up > battle and _is_bgm(AudioCatalog.SE_LEVEL_UP), "Level-up theme nests inside combat")
	AudioManager.pop_scoped_bgm(level_up)
	_check(_is_bgm(AudioCatalog.BGM_ATTACK), "Level-up returns to the attack theme")
	AudioManager.push_scoped_bgm(level_up_owner, AudioCatalog.SE_LEVEL_UP)
	map_owner.free()
	_check(_is_bgm(AudioCatalog.SE_LEVEL_UP) and AudioManager._bgm_stack.size() == 1,
		"Exiting the outer owner leaves the nested theme in place")
	level_up_owner.free()
	_check(AudioManager._bgm_stack.is_empty() and _is_bgm(AudioCatalog.BGM_PLAYER_PHASE)
		and absf(AudioManager._bgm.playback_sec() - resume_sec) < 0.1,
		"Exiting the nested owner restores the map theme and position")
	var outgoing_panel := Node.new()
	add_child(outgoing_panel)
	AudioManager.push_scoped_bgm(outgoing_panel, AudioCatalog.SE_LEVEL_UP)
	AudioManager.stop_bgm(0.0, true)
	outgoing_panel.free()
	_check(AudioManager._bgm_stack.is_empty() and AudioManager._bgm.current.stream == null,
		"Leaving a level prevents a late panel cleanup from reviving map music")

	for pair in COMBAT_AUDIO.SPELL_CUES.values():
		for cue in pair:
			if not cue.is_empty():
				_check(ResourceLoader.load(cue) is AudioStream, "Spell cue must load: %s" % cue)
	for cue in COMBAT_AUDIO.STAFF_CUES.values():
		_check(ResourceLoader.load(AudioCatalog.path_for(cue)) is AudioStream, "Staff cue must load: %s" % cue)
	var weapon := Weapon.new()
	weapon.weapon_type = Weapon.WeaponType.LIGHT
	weapon.item_id = &"shine"
	var cues := COMBAT_AUDIO.spell_cues(weapon)
	_check(str(cues[1]).contains("700_shine_attack"), "Shine has its own impact cue")
	COMBAT_AUDIO.play_cast(weapon)
	COMBAT_AUDIO.play_impact(weapon, true, false, 5)
	_check(AudioManager._last_se_sec.has(String(cues[0])) and AudioManager._last_se_sec.has(String(cues[1])),
		"Spell casting and impact use separate cues")
	weapon.item_id = &"mend"
	COMBAT_AUDIO.play_staff(weapon)
	_check(AudioManager._last_se_sec.has(AudioCatalog.path_for(AudioCatalog.SE_STAFF_MEND)), "Mend uses the Relive cue")
	weapon.item_id = &"silence"
	_check(COMBAT_AUDIO.staff_theme(weapon) == AudioCatalog.BGM_CURING, "Status staff uses the support theme")


func _check_level_up_animation() -> void:
	var panel := preload("res://scene/ui/grade_up.tscn").instantiate()
	var actor := Unit.new()
	add_child(panel)
	AudioManager.play_bgm(AudioCatalog.BGM_ATTACK, 0.0)
	var stat_path := AudioCatalog.path_for(AudioCatalog.SE_STAT_UP)
	AudioManager._last_se_sec.erase(stat_path)
	var rate := Engine.time_scale
	Engine.time_scale = 16.0
	get_tree().process_frame.connect(func():
		_check(_is_bgm(AudioCatalog.SE_LEVEL_UP), "The level-up panel starts the jingle"),
		CONNECT_ONE_SHOT)
	await panel.play_for(actor, {"hp": 1})
	Engine.time_scale = rate
	_check(AudioManager._last_se_sec.has(stat_path), "The visible stat increase plays its sound")
	_check(_is_bgm(AudioCatalog.BGM_ATTACK), "The finished level-up panel resumes combat music")
	panel.free()
	actor.free()


func _is_bgm(key: StringName) -> bool:
	var stream: AudioStream = AudioManager._bgm.current.stream
	return stream != null and stream.resource_path == AudioCatalog.path_for(key)


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		push_error(message)
