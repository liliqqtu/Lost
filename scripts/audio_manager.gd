extends Node

const LOOP_CHANNEL := preload("res://scripts/audio_loop_channel.gd")
const SFX_POOL_SIZE := 10
const MUSIC_FADE_SEC := 0.2

var _bgm: LOOP_CHANNEL
var _env: LOOP_CHANNEL
var _bgm_stack: Array[Dictionary] = []
var _next_bgm_scope := 0
var _streams: Dictionary[String, AudioStream] = {}
var _sfx: Array[AudioStreamPlayer] = []
var _last_se_sec: Dictionary[String, float] = {}
var _next_voice := 0
var _pitch_rng := RandomNumberGenerator.new()


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_bgm = _add_channel(&"BGM")
	_env = _add_channel(&"ENV")
	for voice in range(SFX_POOL_SIZE):
		var player := AudioStreamPlayer.new()
		player.name = "SFX%d" % voice
		player.bus = &"SFX"
		add_child(player)
		_sfx.append(player)


func play_bgm(key_or_path: StringName, fade_sec := MUSIC_FADE_SEC) -> void:
	_play_loop(_bgm, key_or_path, fade_sec)


func stop_bgm(fade_sec := MUSIC_FADE_SEC, discard_overrides := false) -> void:
	if discard_overrides:
		for entry in _bgm_stack:
			_disconnect_bgm_cleanup(entry)
		_bgm_stack.clear()
	_bgm.change(null, 0.0, fade_sec)


func push_bgm(key_or_path: StringName, fade_sec := MUSIC_FADE_SEC) -> bool:
	var stream := _load_stream(AudioCatalog.path_for(key_or_path))
	if stream == null:
		return false
	_bgm_stack.append({"stream": _bgm.current.stream, "sec": _bgm.playback_sec()})
	if stream != _bgm.current.stream or not _bgm.current.playing:
		_bgm.change(stream, 0.0, fade_sec)
	return true


func pop_bgm(fade_sec := MUSIC_FADE_SEC) -> void:
	if not _bgm_stack.is_empty():
		_release_bgm_override(_bgm_stack.size() - 1, fade_sec)


func push_scoped_bgm(owner: Node, key_or_path: StringName, fade_sec := MUSIC_FADE_SEC) -> int:
	if not owner.is_inside_tree() or not push_bgm(key_or_path, fade_sec):
		return 0
	_next_bgm_scope += 1
	var entry: Dictionary = _bgm_stack.back()
	var cleanup := pop_scoped_bgm.bind(_next_bgm_scope)
	entry["scope"] = _next_bgm_scope
	entry["owner"] = owner
	entry["cleanup"] = cleanup
	owner.tree_exiting.connect(cleanup, CONNECT_ONE_SHOT)
	return _next_bgm_scope


func pop_scoped_bgm(scope: int) -> void:
	if scope == 0:
		return
	for index in range(_bgm_stack.size() - 1, -1, -1):
		if _bgm_stack[index].get("scope", 0) == scope:
			_release_bgm_override(index, MUSIC_FADE_SEC)
			return


func _release_bgm_override(index: int, fade_sec: float) -> void:
	var previous: Dictionary = _bgm_stack[index]
	_disconnect_bgm_cleanup(previous)
	_bgm_stack.remove_at(index)
	if index < _bgm_stack.size():
		# The next override now resumes this entry's predecessor.
		_bgm_stack[index]["stream"] = previous["stream"]
		_bgm_stack[index]["sec"] = previous["sec"]
	elif is_instance_valid(_bgm) and _bgm.is_inside_tree():
		_bgm.change(previous["stream"], previous["sec"], fade_sec)


func _disconnect_bgm_cleanup(entry: Dictionary) -> void:
	var owner: Node = entry.get("owner")
	if is_instance_valid(owner) and owner.tree_exiting.is_connected(entry["cleanup"]):
		owner.tree_exiting.disconnect(entry["cleanup"])


func play_env(key_or_path: StringName, fade_sec := 0.4) -> void:
	_play_loop(_env, key_or_path, fade_sec)


func stop_env(fade_sec := 0.4) -> void:
	_env.change(null, 0.0, fade_sec)


func play_se(key_or_path: StringName, pitch_variance := 0.0, cooldown_sec := 0.0, gain_db := 0.0) -> void:
	var path := AudioCatalog.path_for(key_or_path)
	if path == AudioCatalog.PATHS[AudioCatalog.UI_MOVE] or path == AudioCatalog.PATHS[AudioCatalog.UI_SAVE_MOVE]:
		cooldown_sec = maxf(cooldown_sec, 0.05)
	var now_sec := Time.get_ticks_usec() / 1000000.0
	if cooldown_sec > 0.0 and now_sec - _last_se_sec.get(path, -INF) < cooldown_sec:
		return
	var stream := _load_stream(path)
	if stream == null or _sfx.is_empty():
		return
	_last_se_sec[path] = now_sec
	var voice := _take_voice(stream if cooldown_sec > 0.0 else null)
	voice.stop()
	voice.stream = stream
	voice.pitch_scale = maxf(0.01, 1.0 + _pitch_rng.randf_range(-pitch_variance, pitch_variance)) if pitch_variance > 0.0 else 1.0
	voice.volume_db = gain_db
	voice.play()


func _play_loop(channel: LOOP_CHANNEL, key_or_path: StringName, fade_sec: float) -> void:
	var stream := _load_stream(AudioCatalog.path_for(key_or_path))
	if stream != null and (stream != channel.current.stream or not channel.current.playing):
		channel.change(stream, 0.0, fade_sec)


func _load_stream(path: String) -> AudioStream:
	if not _streams.has(path) and not path.is_empty() and ResourceLoader.exists(path, "AudioStream"):
		_streams[path] = ResourceLoader.load(path, "AudioStream") as AudioStream
	return _streams.get(path)


func _take_voice(reuse_stream: AudioStream) -> AudioStreamPlayer:
	if reuse_stream != null:
		for player in _sfx:
			if player.playing and player.stream == reuse_stream:
				return player
	var index := _next_voice
	for offset in range(_sfx.size()):
		var candidate := (_next_voice + offset) % _sfx.size()
		if not _sfx[candidate].playing:
			index = candidate
			break
	_next_voice = (index + 1) % _sfx.size()
	return _sfx[index]


func _add_channel(bus: StringName) -> LOOP_CHANNEL:
	var channel := LOOP_CHANNEL.new()
	channel.name = bus
	add_child(channel)
	channel.configure(bus)
	return channel
