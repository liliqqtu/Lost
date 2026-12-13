extends RefCounted

## Normalize shared audio keys to the duration of the actual actor clip.
## A class can instead supply its own <resource>/<action>_sfx track in seconds.
static func play(player: AnimationPlayer, sprite: AnimatedSprite2D, class_data: ClassData = null) -> bool:
	var frames := sprite.sprite_frames
	if frames == null or not frames.has_animation(sprite.animation):
		return false
	var action := sprite.animation
	var library := frames.resource_path.get_file().trim_suffix(".tres").trim_suffix("_frames")
	var custom_track := StringName("%s/%s_sfx" % [library, action])
	if player.has_animation(custom_track):
		player.play(custom_track, -1.0, sprite.get_playing_speed())
		return true

	var track := shared_track(action)
	if track == &"":
		return false
	if class_data != null and class_data.has_trait(&"flier"):
		var flight_track := StringName(str(track) + "_air")
		if player.has_animation(flight_track):
			track = flight_track
	var frame_count := frames.get_frame_count(action)
	# Static attack placeholders have no motion to attach audio to.
	if frame_count < 2:
		return false
	var ticks := 0.0
	for frame in frame_count:
		ticks += frames.get_frame_duration(action, frame)
	var duration := ticks / frames.get_animation_speed(action)
	player.play(track, -1.0, sprite.get_playing_speed() / duration)
	return true


static func shared_track(action: StringName) -> StringName:
	var name := String(action)
	if name.contains("_idle") or name.contains("_dodge") \
			or name.begins_with("magic_loop") or name.begins_with("magic_end"):
		return &""
	var family := name.get_slice("_", 0)
	var critical := name.ends_with("_crit") or name.ends_with("_critical")
	match family:
		"sword", "lance", "axe":
			if name.contains("_ranged"):
				family += "_ranged"
		"monster":
			family = "sword_ranged" if name.contains("_ranged") else "sword"
		"bow", "magic", "dragonstone":
			pass
		"staff":
			return &"Shared/staff"
		"refresh", "dance", "play":
			return &"Shared/refresh"
		_:
			return &""
	return StringName("Shared/" + family + ("_crit" if critical else ""))
