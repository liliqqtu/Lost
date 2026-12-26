extends RefCounted
## 每次启动只解析一次。只读配置与纹理，场景无需监听变化或重建焦点。
const ROOT := "res://themes/"
const ART := "res://assets/graphics/UI/"
const SIZES := {
	"skyline": Vector2i(240, 160),
	"frame": Vector2i(15, 15),
	"frame_accent": Vector2i(15, 15),
	"highlight": Vector2i(32, 13),
}
var id := "classic"
var colors: Dictionary[String, Color] = {}
var images: Dictionary[String, Texture2D] = {}
var fonts: Dictionary[int, Font] = {}
var diamond := false
var title := ""
var _replacements := {}


func _init(requested := "") -> void:
	if requested.is_empty():
		requested = ProjectSettings.get_setting("gui/skin/active", "classic")
		for arg in OS.get_cmdline_user_args():
			if arg.begins_with("--ui-theme="):
				requested = arg.trim_prefix("--ui-theme=")
	var defaults := ConfigFile.new()
	if defaults.load(ROOT + "classic/theme.cfg") != OK:
		push_error("缺少 themes/classic/theme.cfg，请检查导出过滤器")
		return
	_read_colors(defaults, true)
	if requested == "classic":
		return
	var config := ConfigFile.new()
	var path_cfg := ROOT + requested + "/theme.cfg"
	if not requested.is_valid_ascii_identifier() or not FileAccess.file_exists(path_cfg) or config.load(path_cfg) != OK:
		push_warning("无法加载 UI 主题 %s，使用 classic" % requested)
		return
	id = requested
	_read_colors(config, false)
	title = str(config.get_value("style", "title", "")).strip_edges()
	diamond = config.get_value("style", "corners", "brass") == "diamond"
	for key in SIZES:
		var path: String = ROOT + id + "/" + key + ".png"
		if ResourceLoader.exists(path):
			var tex := _checked_texture(path, SIZES[key])
			if tex:
				images[key] = tex
	for px in [8, 10, 12]:
		var path := ROOT + id + "/font_%d.otf" % px
		if ResourceLoader.exists(path):
			var font := load(path) as Font
			if font:
				fonts[px] = font
			else:
				push_warning("无法载入主题字体 %s，已回退" % path)


func _read_colors(config: ConfigFile, defaults: bool) -> void:
	if not config.has_section("colors"):
		return
	for key in config.get_section_keys("colors"):
		var value = config.get_value("colors", key)
		if not defaults and not colors.has(key):
			push_warning("未知 UI 色名 %s/%s" % [id, key])
		elif value is String and Color.html_is_valid(value):
			colors[key] = Color.html(value)
		else:
			push_warning("无效 UI 色值 %s/%s" % [id, key])


func _checked_texture(path: String, expected: Vector2i) -> Texture2D:
	var tex := load(path) as Texture2D
	if tex and Vector2i(tex.get_size()) == expected:
		return tex
	push_warning("UI 贴图 %s 需要尺寸 %s，已回退" % [path, expected])
	return null


## 仅在已接入的 UI 场景中替换同名、同尺寸原图，不改共享资源或游戏内容。
func artwork(original: Texture2D) -> Texture2D:
	if not original or id == "classic" or not original.resource_path.begins_with(ART):
		return original
	var path := ROOT + id + "/art/" + original.resource_path.trim_prefix(ART)
	if not _replacements.has(path):
		_replacements[path] = _checked_texture(path, Vector2i(original.get_size())) if ResourceLoader.exists(path) else null
	return _replacements[path] if _replacements[path] else original


func apply_art(root: Node) -> void:
	if id == "classic":
		return
	if root is TextureRect or root is Sprite2D or root is NinePatchRect:
		root.texture = artwork(root.texture)
	elif root is TextureProgressBar:
		root.texture_under = artwork(root.texture_under)
		root.texture_over = artwork(root.texture_over)
		root.texture_progress = artwork(root.texture_progress)
	for child in root.get_children():
		apply_art(child)
