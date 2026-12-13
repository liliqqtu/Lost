class_name BattleAnimationPlayback
extends RefCounted

const Actions = preload("res://scripts/battle_animation_actions.gd")
const COMBAT_AUDIO := preload("res://scripts/combat_audio.gd")
const ACTION_AUDIO := preload("res://scene/ui/battle_action_audio.gd")
const PROJECTILE_FX := preload("res://scene/ui/battle_projectile_fx.gd")


## Synchronizes actor clips, spell effects and per-resource impact markers.
## The scene retains its public methods and owns the strike result/context.
static func magic_strike(ba: Node2D, sprite: AnimatedSprite2D, critical: bool) -> void:
	var frames := sprite.sprite_frames
	var suffix := "_crit" if critical else ""
	var start := Actions.resolve(frames, "magic_start" + suffix)
	if start == &"":
		start = &"magic_start"
	sprite.play(start)
	sprite.set_frame_and_progress(0, 0.0)
	play_action_audio(ba, sprite)
	await sprite.animation_finished
	var loop := Actions.resolve(frames, "magic_loop" + suffix)
	if loop == &"":
		loop = &"magic_loop"
	sprite.play(loop)
	sprite.set_frame_and_progress(0, 0.0)
	COMBAT_AUDIO.play_cast(ba._strike_attacker.current_weapon)
	var effect: StringName = ba._magic_effect_name()
	if ba.magic_anim.sprite_frames != null and ba.magic_anim.sprite_frames.has_animation(effect):
		ba.magic_anim.stop()
		ba.magic_anim.flip_h = sprite.flip_h
		ba.magic_anim.speed_scale = sprite.speed_scale
		ba.magic_anim.visible = true
		ba.magic_anim.play(effect)
		magic_timeline(ba, effect)
		await ba.magic_anim.animation_finished
		ba.magic_anim.visible = false
	var end := Actions.resolve(frames, "magic_end" + suffix)
	if end == &"":
		end = &"magic_end"
	sprite.play(end)
	sprite.set_frame_and_progress(0, 0.0)
	await sprite.animation_finished

static func schedule_impact(ba: Node2D, seconds: float, speed: float) -> void:
	var serial: int = ba._strike_serial
	ba.get_tree().create_timer(maxf(seconds / maxf(absf(speed), 0.001), 0.001)).timeout.connect(func():
		if is_instance_valid(ba) and serial == ba._strike_serial and not ba._impact_done:
			ba.on_impact())

static func magic_timeline(ba: Node2D, effect: StringName) -> void:
	var name := "Magic/%s" % effect
	if ba.anim_player != null and ba.anim_player.has_animation(name):
		ba.anim_player.speed_scale = ba.magic_anim.speed_scale
		ba.anim_player.play(name)
		return
	var timings: Dictionary = ba.SPELL_IMPACT_TIMINGS
	schedule_impact(ba, float(timings.get(str(effect), 0.45)), ba.magic_anim.speed_scale)

static func physical_strike(ba: Node2D, sprite: AnimatedSprite2D, action: StringName) -> void:
	sprite.stop()
	sprite.play(action)
	var frames := sprite.sprite_frames
	var markers: Dictionary = frames.get_meta("battle_animation_impact_frames", {})
	var contact_frame: int = markers.get(str(action), -1)
	if contact_frame < 0 or contact_frame >= frames.get_frame_count(action):
		play_action_audio(ba, sprite)
		impact_timeline(ba, sprite)
		await sprite.animation_finished
		return

	var serial: int = ba._strike_serial
	var at_contact := func():
		if serial == ba._strike_serial and not ba._impact_done \
				and sprite.animation == action and sprite.frame >= contact_frame:
			ba.on_impact()
	sprite.frame_changed.connect(at_contact)
	if not _play_actor_timeline(ba, sprite, str(action) + "_sfx"):
		play_action_audio(ba, sprite)
	at_contact.call()
	await sprite.animation_finished
	sprite.frame_changed.disconnect(at_contact)

static func projectile_strike(ba: Node2D, sprite: AnimatedSprite2D, kind: StringName, critical: bool) -> void:
	var on_right: bool = sprite == ba.player_anim
	var fx = ba.projectile_fx
	await fx.focus_attacker(ba, on_right)
	var action := PROJECTILE_FX.attack_clip(sprite.sprite_frames, kind, critical)
	if action == &"":
		await fx.throw_from_stance(ba, sprite, kind, on_right)
		return

	sprite.stop()
	sprite.play(action)
	play_action_audio(ba, sprite)
	var release := PROJECTILE_FX.release_frame(sprite.sprite_frames, action)
	while sprite.is_playing() and sprite.frame < release:
		await ba.get_tree().process_frame
	var audio: AnimationPlayer = ba.action_audio_player
	var resume_audio := audio.is_playing()
	sprite.pause()
	# A short release pose can be skipped by the sprite on a slow render frame.
	sprite.set_frame_and_progress(release, 0.0)
	if resume_audio:
		audio.pause()
	# Projectile arrival is the contact event for this strike.
	await fx.fly(ba, kind, on_right)
	if resume_audio:
		audio.play()
	sprite.play()
	await sprite.animation_finished

static func play_action_audio(ba: Node2D, sprite: AnimatedSprite2D) -> bool:
	return ACTION_AUDIO.play(ba.action_audio_player, sprite, ba._strike_attacker.class_data)

static func impact_timeline(ba: Node2D, sprite: AnimatedSprite2D) -> void:
	var frames := sprite.sprite_frames
	if frames == null:
		return
	var impacts: Dictionary = frames.get_meta("battle_animation_impacts", {})
	if impacts.has(str(sprite.animation)):
		schedule_impact(ba, float(impacts[str(sprite.animation)]), sprite.speed_scale)
		return
	_play_actor_timeline(ba, sprite, str(sprite.animation))

static func _play_actor_timeline(ba: Node2D, sprite: AnimatedSprite2D, action: String) -> bool:
	# Hand-authored timelines are matched to this resource's own library only.
	# Borrowing another class's same-named track gives incorrect impact timing.
	var name := "%s/%s" % [ba._frames_library_name(sprite.sprite_frames), action]
	if ba.anim_player != null and ba.anim_player.has_animation(name):
		ba.anim_player.speed_scale = sprite.speed_scale
		ba.anim_player.play(name)
		return true
	return false

static func finish_reaction(ba: Node2D) -> void:
	var sprite: AnimatedSprite2D = ba._strike_def_sprite
	if sprite == null or ba._strike_def_unit == null:
		return
	if str(sprite.animation).contains("_dodge") and sprite.is_playing():
		await sprite.animation_finished
	Actions.restore_idle(sprite, ba._strike_def_unit,
		Actions.distance_is_ranged(ba.player_unit, ba.enemy_unit))
