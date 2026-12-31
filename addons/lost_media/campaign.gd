extends "res://scripts/content/content_campaign.gd"

## Optional presentation entry. The normal controller still owns campaign
## validation, saves, turn progression and navigation. No project imports.
const MEDIA_LEVEL := preload("res://addons/lost_media/level.tscn")
const CUES := {
	"player_music": AudioCatalog.BGM_PLAYER_PHASE,
	"enemy_music": AudioCatalog.BGM_ENEMY_PHASE,
	"ally_music": AudioCatalog.BGM_ALLY_PHASE,
	"victory_music": AudioCatalog.BGM_VICTORY,
	"phase_sound": AudioCatalog.SE_PHASE_BANNER,
	"cursor_sound": AudioCatalog.UI_MAP_MOVE,
	"confirm_sound": AudioCatalog.UI_CONFIRM,
}

var pictures: Dictionary = {}
var atlases: Dictionary = {}
var _tracks: Dictionary = {}
var _previous: Dictionary = {}
var _title_player: AudioStreamPlayer


func _load_campaign() -> bool:
	if not await super._load_campaign():
		return false
	var archive := ZIPReader.new()
	var path := OS.get_environment("LOST_MEDIA_ARCHIVE")
	if path.is_empty() or archive.open(path) != OK:
		last_error = "无法读取资源包快照。"
		return false
	var index: Variant = JSON.parse_string(archive.read_file("pack.json").get_string_from_utf8())
	var loaded := _read_media(archive, index)
	archive.close()
	if not loaded:
		last_error = "无法载入自定义图片或声音。"
		return false
	# The launch process owns one campaign. Retain and restore any cached
	# native streams when a test or a return to title disposes the controller.
	for slot: String in CUES:
		if _tracks.has(slot):
			var key := AudioCatalog.path_for(CUES[slot])
			_previous[key] = AudioManager._streams.get(key)
			AudioManager._streams[key] = _tracks[slot]
	if _tracks.has("title_music"):
		_title_player = AudioStreamPlayer.new()
		_title_player.bus = &"BGM"
		_title_player.stream = _tracks.title_music
		add_child(_title_player)
	print("CONTENT MEDIA READY: ", pack_id)
	return true


func _read_media(archive: ZIPReader, index: Variant) -> bool:
	if not index is Dictionary or index.get("pack") != pack_id or not index.get("slots") is Dictionary:
		return false
	for key: String in index.slots:
		var record: Dictionary = index.slots[key]
		var file: String = record.file
		var bytes := archive.read_file(file)
		if bytes.is_empty() or bytes.size() > 16777216:
			return false
		if file.ends_with(".png"):
			var image := Image.new()
			if image.load_png_from_buffer(bytes) != OK:
				return false
			var texture := ImageTexture.create_from_image(image)
			if key.begins_with("atlas."):
				atlases[record.path] = texture
			else:
				pictures[key] = texture
		elif file.ends_with(".wav") and bytes.size() > 44:
			# The workshop has normalized the payload to a canonical PCM header.
			var audio := AudioStreamWAV.new()
			audio.format = AudioStreamWAV.FORMAT_16_BITS
			audio.mix_rate = bytes.decode_u32(24)
			audio.stereo = bytes.decode_u16(22) == 2
			audio.data = bytes.slice(44)
			if key.ends_with("_music"):
				audio.loop_mode = AudioStreamWAV.LOOP_FORWARD
				audio.loop_end = (bytes.size() - 44) / (4 if audio.stereo else 2)
			_tracks[key] = audio
		else:
			return false
	return true


func _show_menu(title: String, body: String, options: Array) -> void:
	super._show_menu(title, body, options)
	if state != "title":
		return
	if is_instance_valid(_title_player) and not _title_player.playing:
		_title_player.play()
	if pictures.has("cover"):
		var cover := TextureRect.new()
		cover.name = "CustomCover"
		cover.texture = pictures.cover
		cover.size = Vector2(240, 160)
		cover.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		cover.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_menu.add_child(cover)
		_menu.move_child(cover, 0)
		# Keep native strings and focus controls legible over light art.
		_menu.get_child(1).color.a = 0.46


func _replace_level(envelope: Dictionary) -> void:
	# Same deferred scene transition as the native controller, with the
	# presentation subclass of the existing level scene.
	if is_instance_valid(_title_player):
		_title_player.stop()
	_remove_level()
	_clear_menu()
	await get_tree().process_frame
	if state != "loading" or is_queued_for_deletion() or not is_inside_tree():
		return
	var level = MEDIA_LEVEL.instantiate()
	current_level = level
	level.configure(self, pack_id, str(envelope.chapter_id), envelope, automated_test, campaign_identity)
	add_child(level)
	if state == "loading":
		state = "playing"


func _exit_tree() -> void:
	for key: String in _previous:
		if _previous[key] == null:
			AudioManager._streams.erase(key)
		else:
			AudioManager._streams[key] = _previous[key]
	super._exit_tree()
