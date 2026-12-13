extends SceneTree

## 独立核对治疗法杖特效的帧数、纹理和循环设置。

func _init() -> void:
	print("--- Running Test: Heal Magic Frames ---")
	var frames: SpriteFrames = load("res://data/battle_animation_tres/Magic_frames.tres")
	if frames == null:
		push_error("FAILED: Could not load Magic_frames.tres")
		quit(1)
		return
	
	if not frames.has_animation(&"heal"):
		push_error("FAILED: heal animation not found in Magic_frames.tres")
		quit(1)
		return
	
	var frame_count := frames.get_frame_count(&"heal")
	print("heal animation frame count: ", frame_count)
	if frame_count != 44:
		push_error("FAILED: Expected 44 frames, got %d" % frame_count)
		quit(1)
		return
	
	for i in range(frame_count):
		var tex := frames.get_frame_texture(&"heal", i)
		if tex == null:
			push_error("FAILED: Frame %d texture is null" % i)
			quit(1)
			return
		var size := tex.get_size()
		if size != Vector2(240, 160):
			push_error("FAILED: Frame %d size is %s, expected (240, 160)" % [i, str(size)])
			quit(1)
			return

	var is_loop := frames.get_animation_loop(&"heal")
	var speed := frames.get_animation_speed(&"heal")
	print("heal loop: ", is_loop, ", speed: ", speed)
	if is_loop != false or speed != 60.0:
		push_error("FAILED: Invalid loop or speed properties")
		quit(1)
		return

	print("--- Test Passed: Heal Magic Frames are valid and verified! ---")
	quit(0)
