extends Node

const DEFAULT_PHASE_MUSIC := {
	0: AudioCatalog.BGM_PLAYER_PHASE,
	1: AudioCatalog.BGM_ENEMY_PHASE,
	2: AudioCatalog.BGM_ALLY_PHASE,
}

var _phase_music: Dictionary[int, StringName]
var _has_started_bgm := false
var _has_started_env := false


func setup(manager: BattleManager, overrides: Dictionary[int, StringName], ambient_track: StringName) -> void:
	_phase_music = overrides.duplicate()
	manager.turn_started.connect(_on_turn_started)
	manager.victory_achieved.connect(_on_victory)
	manager.defeat_occurred.connect(_on_defeat)
	if not ambient_track.is_empty():
		apply_cue({"env": ambient_track})


## 读档时同步曲目，横幅音只在实际进入新回合时播放。
func play_phase_music(team: int) -> void:
	if DEFAULT_PHASE_MUSIC.has(team):
		var track: StringName = _phase_music.get(team, DEFAULT_PHASE_MUSIC[team])
		apply_cue({"bgm": track})


## 缺省字段保留现状，空 BGM/ENV 值淡出该总线。SE 只播放一次。
func apply_cue(cue: Dictionary) -> void:
	if cue.has("bgm"):
		var track := StringName(cue["bgm"])
		if track.is_empty():
			AudioManager.stop_bgm()
		else:
			AudioManager.play_bgm(track)
			_has_started_bgm = true
	if cue.has("env"):
		var track := StringName(cue["env"])
		if track.is_empty():
			AudioManager.stop_env()
		else:
			AudioManager.play_env(track)
			_has_started_env = true
	if cue.has("se"):
		AudioManager.play_se(StringName(cue["se"]))


func _on_turn_started(team: int) -> void:
	play_phase_music(team)
	AudioManager.play_se(AudioCatalog.SE_PHASE_BANNER)


func _on_victory() -> void:
	apply_cue({"bgm": AudioCatalog.BGM_VICTORY, "env": &""})


func _on_defeat() -> void:
	apply_cue({"bgm": AudioCatalog.BGM_DEFEAT, "env": &""})


func _exit_tree() -> void:
	if not is_instance_valid(AudioManager) or not AudioManager.is_inside_tree():
		return
	if _has_started_bgm:
		AudioManager.stop_bgm(AudioManager.MUSIC_FADE_SEC, true)
	if _has_started_env:
		AudioManager.stop_env()
