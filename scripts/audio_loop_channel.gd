extends Node

var current: AudioStreamPlayer
var _outgoing: AudioStreamPlayer
var _fade: Tween
var _start_sec := 0.0


func configure(bus: StringName) -> void:
	current = _add_player(bus)
	_outgoing = _add_player(bus)


func playback_sec() -> float:
	# Godot reports zero before the audio thread processes a queued seek.
	var elapsed := current.get_playback_position()
	return elapsed if elapsed > 0.0 else _start_sec


func change(stream: AudioStream, start_sec: float, fade_sec: float) -> void:
	if _fade != null and _fade.is_valid():
		_fade.kill()
	_outgoing.stop()
	var previous := current
	current = _outgoing
	_outgoing = previous
	current.stream = stream
	_start_sec = start_sec
	if stream != null:
		current.volume_linear = 0.0 if fade_sec > 0.0 else 1.0
		current.play(start_sec)
	if fade_sec <= 0.0 or (stream == null and not _outgoing.playing):
		_outgoing.stop()
		return
	_fade = create_tween().set_parallel()
	if _outgoing.playing:
		_fade.tween_property(_outgoing, "volume_linear", 0.0, fade_sec)
	if stream != null:
		_fade.tween_property(current, "volume_linear", 1.0, fade_sec)
	_fade.chain().tween_callback(_outgoing.stop)


func _add_player(bus: StringName) -> AudioStreamPlayer:
	var player := AudioStreamPlayer.new()
	player.bus = bus
	add_child(player)
	return player
