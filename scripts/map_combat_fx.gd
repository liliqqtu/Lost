extends RefCounted
## 地图演出只移动精灵，不改单位坐标、武器或战斗结果。

static func strike(host: Node2D, attacker: Unit, target_position: Vector2, target: Unit, hit: bool, damage: int, critical: bool) -> void:
	var sprite := attacker.get_node_or_null("MapSprite2D") as Node2D
	var direction := attacker.global_position.direction_to(target_position)
	if sprite != null:
		var origin := sprite.position
		var windup := sprite.create_tween().set_trans(Tween.TRANS_QUAD)
		windup.tween_property(sprite, "position", origin + direction * (9.0 if critical else 6.0), 0.1)
		await windup.finished
		sprite.create_tween().tween_property(sprite, "position", origin, 0.16)
	var color := Color("#f6efdc")
	var caption := "MISS"
	if hit:
		caption = str(damage) + ("!" if critical else "")
		color = Color("#ffa55c") if critical else Color("#ffdf83")
		if target != null:
			var target_sprite := target.get_node_or_null("MapSprite2D") as Node2D
			if target_sprite != null:
				var base_color := target_sprite.modulate
				target_sprite.modulate = Color(1.5, 0.7, 0.55, base_color.a)
				target_sprite.create_tween().tween_property(target_sprite, "modulate", base_color, 0.16)
		else:
			_debris(host, target_position, false)
	var impact_position := target_position + Vector2(8, 0) if target != null else target_position
	await float_text(host, impact_position, caption, color)

static func float_text(host: Node2D, position: Vector2, text: String, color: Color) -> void:
	var label := Label.new()
	label.text = text
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", 10)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_outline_color", Color("#211528"))
	label.add_theme_constant_override("outline_size", 3)
	label.z_index = 20
	host.add_child(label)
	label.global_position = (position - Vector2(label.get_minimum_size().x * 0.5, 12)).round()
	var tween := label.create_tween()
	tween.tween_property(label, "position:y", label.position.y - 9.0, 0.24)
	tween.tween_interval(0.1)
	tween.tween_property(label, "modulate:a", 0.0, 0.13)
	await tween.finished
	label.queue_free()

static func collapse(host: Node2D, position: Vector2) -> void:
	_debris(host, position, true)
	await float_text(host, position, "墙壁崩塌", Color("#f6ce91"))

static func _debris(host: Node2D, position: Vector2, collapse_wall: bool) -> void:
	var fragments := [Vector2(-8, -5), Vector2(6, -9), Vector2(11, -3), Vector2(-5, 5), Vector2(8, 5), Vector2(-12, 1)]
	var count := fragments.size() if collapse_wall else 3
	for i in count:
		var chip := Polygon2D.new()
		chip.polygon = PackedVector2Array([Vector2(-2, 0), Vector2(0, -2), Vector2(2, -1), Vector2(1, 2)])
		chip.color = Color("#d4b088") if i % 2 == 0 else Color("#806956")
		chip.z_index = 19
		host.add_child(chip)
		chip.global_position = position
		var tween := chip.create_tween().set_parallel().set_trans(Tween.TRANS_QUAD)
		tween.tween_property(chip, "global_position", position + fragments[i], 0.22)
		tween.tween_property(chip, "modulate:a", 0.0, 0.32)
		tween.chain().tween_callback(chip.queue_free)
