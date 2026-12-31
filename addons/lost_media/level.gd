extends "res://scripts/content/content_campaign_level.gd"

## Presentation only. Use placement -> character bindings, never infer an
## identity by comparing display names or localized dialogue text.
var _faces: Dictionary = {}
var _sides: Dictionary = {}
var _labels: Dictionary = {}
var _backdrop: Texture2D


func _on_level_ready() -> void:
	super._on_level_ready()
	_backdrop = controller.pictures.get("backdrop." + chapter_id)
	for placement in chapter_data.units:
		var portrait: Texture2D = controller.pictures.get("portrait." + str(placement.character))
		if portrait == null:
			continue
		var caption := str(speaker_names.get(placement.id, placement.id))
		if _faces.has(caption) and _faces[caption] != portrait:
			caption += " · " + str(placement.id)
		_labels[placement.id] = caption
		_faces[caption] = portrait
		_sides[placement.id] = "right1" if placement.team == 1 else "left1"
	var replacement: Texture2D = controller.atlases.get(chapter_data.tileset)
	if replacement != null:
		# Duplicate only the atlas source; never mutate the cached native tile
		# resource shared by other chapters. Keep all gameplay metadata.
		var original := tile_map.tile_set
		var local := original.duplicate(true) as TileSet
		var id := original.get_source_id(0)
		var atlas := original.get_source(id).duplicate(true) as TileSetAtlasSource
		if atlas == null or atlas.texture.get_size() != replacement.get_size():
			push_error("资源包图集尺寸不匹配。")
			return
		atlas.texture = replacement
		local.remove_source(id)
		local.add_source(atlas, id)
		tile_map.tile_set = local


func _dialogue_lines(ident: String) -> Array:
	var result := super._dialogue_lines(ident)
	for i in result.size():
		var line: Dictionary = dialogue_records[ident][i]
		if _labels.has(line.speaker):
			result[i] = {"speaker": _labels[line.speaker], "side": _sides[line.speaker], "text": line.text}
	return result


func _decorate(data: Dictionary) -> Dictionary:
	if not data.is_empty():
		data.portraits = _faces
		data.bg = _backdrop
	return data


func get_opening_dialogue() -> Dictionary:
	return _decorate(super.get_opening_dialogue())


func get_ending_dialogue() -> Dictionary:
	return _decorate(super.get_ending_dialogue())


func get_talk_dialogue(actor: Unit, target: Unit) -> Dictionary:
	return _decorate(super.get_talk_dialogue(actor, target))


func _execute(op: Dictionary) -> bool:
	if op.type != "dialogue":
		return await super._execute(op)
	var lines := _dialogue_lines(op.dialogue)
	if lines.is_empty():
		return false
	await battle_manager.play_dialogue(lines, _faces, _backdrop)
	return is_inside_tree() and not is_queued_for_deletion() and not battle_manager.battle_over
