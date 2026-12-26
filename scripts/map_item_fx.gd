class_name MapItemFX
extends RefCounted

const UI := preload("res://scene/ui/skin/pixel_ui.gd")

## 地图道具/消耗品使用演出：负责伤药回血、能力成长道具与火把的光粒、血条平滑过渡、飘字与音效。

const MAP_COMBAT_FX := preload("res://scripts/map_combat_fx.gd")
const HP_BAR_UTIL := preload("res://scene/character/units/unit_hp_bar.gd")


static func play(host: Node2D, actor: Unit, effect: Dictionary) -> void:
	if host == null or actor == null or not host.is_inside_tree() or not actor.is_inside_tree():
		return
	var kind: StringName = effect.get("kind", &"")
	match kind:
		&"heal":
			await _play_heal(host, actor, int(effect.get("before_hp", actor.hp)),
				int(effect.get("after_hp", actor.hp)), int(effect.get("healed", 0)))
		&"stat_boost":
			await _play_buff(host, actor, String(effect.get("caption", "")),
				Color("#ffe57f"), Color("#fff7c2"), Color(1.45, 1.25, 0.65), AudioCatalog.SE_STAT_UP)
		&"torch":
			await _play_buff(host, actor, String(effect.get("caption", "视野扩大")),
				Color("#ff9b42"), Color("#ffd89b"), Color(1.45, 1.05, 0.65), AudioCatalog.SE_TORCH)


static func _play_heal(host: Node2D, actor: Unit, before_hp: int, after_hp: int, healed: int) -> void:
	var center := actor.global_position + Vector2(8, 8)
	var foot := actor.global_position + Vector2(8, 13)
	AudioManager.play_se(AudioCatalog.SE_MAP_HEAL)
	_spawn_ring(host, foot, Color("#6ef29c"))
	_spawn_particles(host, center, Color("#7cf59b"), Color("#d6ffe2"), 10)
	_pulse_sprite(actor, Color(0.85, 1.5, 0.95), -2.0)

	if healed > 0:
		await host.get_tree().create_timer(0.1).timeout
		if not is_instance_valid(actor) or not host.is_inside_tree():
			return
		AudioManager.play_se(AudioCatalog.SE_HP_RECOVERY)
		await _animate_hp_bar(host, actor, before_hp, after_hp)
	else:
		await host.get_tree().create_timer(0.18).timeout
		if not is_instance_valid(actor) or not host.is_inside_tree():
			return

	var caption := "+%d" % healed if healed > 0 else "HP已满"
	var text_color := UI.PACK.colors.item_heal if healed > 0 else UI.PACK.colors.item_text
	await MAP_COMBAT_FX.float_text(host, actor.global_position + Vector2(8, 0), caption, text_color)
	if is_instance_valid(actor):
		actor.update_hp_bar()


static func _play_buff(host: Node2D, actor: Unit, caption: String, primary: Color, highlight: Color,
		flash_color: Color, se_key: StringName) -> void:
	var center := actor.global_position + Vector2(8, 8)
	var foot := actor.global_position + Vector2(8, 13)
	AudioManager.play_se(se_key)
	_spawn_ring(host, foot, primary)
	_spawn_particles(host, center, primary, highlight, 10)
	_pulse_sprite(actor, flash_color, -2.0)
	await host.get_tree().create_timer(0.16).timeout
	if not is_instance_valid(actor) or not host.is_inside_tree():
		return
	if caption != "":
		await MAP_COMBAT_FX.float_text(host, actor.global_position + Vector2(8, 0), caption, highlight)
	if is_instance_valid(actor):
		actor.update_hp_bar()


static func _pulse_sprite(actor: Unit, tint: Color, lift_y: float) -> void:
	var sprite := actor.get_node_or_null("MapSprite2D") as Node2D
	if sprite == null:
		return
	var base_modulate := sprite.modulate
	var base_pos := sprite.position
	var tween := sprite.create_tween().set_parallel()
	tween.tween_property(sprite, "modulate", tint, 0.12)
	tween.tween_property(sprite, "position:y", base_pos.y + lift_y, 0.14).set_trans(Tween.TRANS_SINE)
	var recover := tween.chain().set_parallel()
	recover.tween_property(sprite, "modulate", base_modulate, 0.24)
	recover.tween_property(sprite, "position:y", base_pos.y, 0.2).set_trans(Tween.TRANS_SINE)


static func _animate_hp_bar(host: Node2D, actor: Unit, before_hp: int, after_hp: int) -> void:
	var bar := actor.hp_bar
	if bar == null or after_hp <= before_hp:
		return
	HP_BAR_UTIL.update(bar, before_hp, actor.max_hp)
	bar.visible = true
	var tween := host.create_tween()
	tween.tween_method(func(val: float) -> void:
		if is_instance_valid(actor) and is_instance_valid(bar):
			HP_BAR_UTIL.update(bar, roundi(val), actor.max_hp)
			bar.visible = true
	, float(before_hp), float(after_hp), 0.26).set_trans(Tween.TRANS_SINE)
	await tween.finished


static func _spawn_ring(host: Node2D, origin: Vector2, color: Color) -> void:
	var pts := PackedVector2Array()
	for i in 12:
		var angle := (TAU / 12.0) * float(i)
		pts.append(Vector2(cos(angle) * 6.0, sin(angle) * 3.0))
	var ring := Polygon2D.new()
	ring.polygon = pts
	ring.color = Color(color.r, color.g, color.b, 0.55)
	ring.z_index = 18
	host.add_child(ring)
	ring.global_position = origin
	var tween := ring.create_tween().set_parallel().set_trans(Tween.TRANS_QUAD)
	tween.tween_property(ring, "scale", Vector2(1.85, 1.85), 0.34)
	tween.tween_property(ring, "modulate:a", 0.0, 0.34)
	tween.chain().tween_callback(ring.queue_free)


static func _spawn_particles(host: Node2D, origin: Vector2, primary: Color, highlight: Color, count: int) -> void:
	var diamond := PackedVector2Array([Vector2(0, -1.6), Vector2(1.6, 0), Vector2(0, 1.6), Vector2(-1.6, 0)])
	for i in count:
		var particle := Polygon2D.new()
		particle.polygon = diamond
		particle.color = highlight if i % 2 == 0 else primary
		particle.z_index = 19
		host.add_child(particle)
		var angle := (TAU / float(count)) * float(i)
		var start_offset := Vector2(cos(angle) * 5.0, sin(angle) * 2.5 + 3.0)
		particle.global_position = origin + start_offset
		var rise := 13.0 + float(i % 3) * 3.5
		var delay := float(i % 4) * 0.045
		var tween := particle.create_tween()
		if delay > 0.0:
			particle.modulate.a = 0.0
			tween.tween_interval(delay)
			tween.tween_property(particle, "modulate:a", 1.0, 0.04)
		var anim := tween.set_parallel().set_trans(Tween.TRANS_SINE)
		anim.tween_property(particle, "global_position", origin + Vector2(start_offset.x * 1.15, start_offset.y - rise), 0.34)
		anim.tween_property(particle, "scale", Vector2(0.7, 0.7), 0.34)
		tween.chain().tween_property(particle, "modulate:a", 0.0, 0.12)
		tween.chain().tween_callback(particle.queue_free)
