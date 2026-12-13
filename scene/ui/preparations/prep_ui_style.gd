class_name PrepUIStyle
extends RefCounted

## 战前准备界面共用着色与数据填充辅助类（布局均已移入各 .tscn 场景）。

const UNIT_SHADER := preload("res://data/shader/UnitShader.gdshader")
const CHAPTER_DIALOGUE := preload("res://scripts/chapter_dialogue.gd")

const COLOR_TEXT := Color(0.98, 0.98, 0.96, 1.0)
const COLOR_FORCED := Color(0.55, 0.98, 0.55, 1.0)
const COLOR_BENCHED := Color(0.65, 0.68, 0.74, 1.0)
const COLOR_GOLD := Color(1.0, 0.94, 0.45, 1.0)
const COLOR_DIM := Color(0.62, 0.64, 0.70, 1.0)


static func play_backdrop_scroll(host: Node, strip: Control) -> void:
	if host == null or strip == null:
		return
	var tween := host.create_tween()
	tween.set_loops()
	tween.tween_property(strip, "position:x", -240.0, 14.0)
	tween.tween_callback(func() -> void: strip.position.x = 0.0)


static func ensure_unique_label_settings(lbl: Label) -> void:
	if lbl != null and lbl.label_settings != null and not lbl.has_meta("_prep_unique_ls"):
		lbl.label_settings = lbl.label_settings.duplicate()
		lbl.set_meta("_prep_unique_ls", true)


static func set_label_color(lbl: Label, col: Color) -> void:
	if lbl == null:
		return
	ensure_unique_label_settings(lbl)
	if lbl.label_settings != null:
		lbl.label_settings.font_color = col


static func setup_item_row(row: ItemRow, name_width: float, font_size: int) -> void:
	if row == null:
		return
	var name_lbl := row.get_node_or_null("ItemName") as Label
	if name_lbl != null:
		name_lbl.custom_minimum_size = Vector2(name_width, 0)
		name_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		name_lbl.add_theme_font_size_override("font_size", font_size)
	var dur_lbl := row.get_node_or_null("ItemDurability") as Label
	if dur_lbl != null:
		dur_lbl.add_theme_font_size_override("font_size", font_size)


static func collect_unit_slots(container: Node) -> Array[Dictionary]:
	var slots: Array[Dictionary] = []
	if container == null:
		return slots
	for child in container.get_children():
		var sprite := child.get_node_or_null("Sprite") as AnimatedSprite2D
		var lbl := child.get_node_or_null("NameLabel") as Label
		if sprite != null and lbl != null:
			if sprite.material != null:
				sprite.material = sprite.material.duplicate()
			ensure_unique_label_settings(lbl)
			slots.append({"root": child, "sprite": sprite, "label": lbl})
	return slots


static func apply_unit_sprite(sprite: AnimatedSprite2D, unit: Unit, grayscale: bool = false, active: bool = false) -> void:
	if sprite == null:
		return
	if unit == null or not is_instance_valid(unit):
		sprite.visible = false
		return
	var map_sprite := unit.get_node_or_null("MapSprite2D") as AnimatedSprite2D
	if map_sprite == null or map_sprite.sprite_frames == null:
		sprite.visible = false
		return
	sprite.visible = true
	if sprite.sprite_frames != map_sprite.sprite_frames:
		sprite.sprite_frames = map_sprite.sprite_frames
	if not (sprite.material is ShaderMaterial):
		var mat := ShaderMaterial.new()
		mat.shader = UNIT_SHADER
		mat.set_shader_parameter("red_tint", false)
		mat.set_shader_parameter("remove_background", true)
		sprite.material = mat
	var shader_mat := sprite.material as ShaderMaterial
	shader_mat.set_shader_parameter("team", unit.team)
	shader_mat.set_shader_parameter("grayscale", grayscale)
	var anim := &"idle_selected" if (active and sprite.sprite_frames.has_animation(&"idle_selected")) else &"idle"
	if sprite.sprite_frames.has_animation(anim):
		sprite.play(anim)


static func get_unit_portrait(unit: Unit) -> Texture2D:
	if unit == null or not is_instance_valid(unit):
		return null
	var fallback: Texture2D = unit.class_data.class_card if unit.class_data != null else null
	return CHAPTER_DIALOGUE.load_portrait_texture(unit.unit_name, fallback)
