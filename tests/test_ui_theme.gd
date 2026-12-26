extends SceneTree
## 独立测试，故意注入错误色值、目录名和尺寸，预期看到回退警告。
const Pack := preload("res://scene/ui/skin/theme_pack.gd")
var _failures := 0


func _check(ok: bool, message: String) -> void:
	if not ok:
		_failures += 1
		push_error(message)


func _initialize() -> void:
	var base := Pack.new("classic")
	var ember := Pack.new("ember")
	_check(ember.id == "ember" and ember.diamond and ember.colors.panel != base.colors.panel, "余烬没有生效")
	_check(ember.colors.keys() == base.colors.keys(), "主题色名不一致")
	_check(Pack.new("../ember").id == "classic", "越界路径未回退")
	_check(Pack.new("missing_theme_fixture").id == "classic", "缺失主题未回退")
	var fragment := ConfigFile.new()
	fragment.set_value("colors", "paper", "#12345678")
	fragment.set_value("colors", "red", "bad-color")
	fragment.set_value("colors", "typo", "#ffffff")
	var partial := Pack.new("classic")
	partial._read_colors(fragment, false)
	_check(partial.colors.paper == Color("#12345678"), "不支持透明度")
	_check(partial.colors.red == base.colors.red and not partial.colors.has("typo"), "错误色值污染默认主题")
	_check(partial.colors.ink == base.colors.ink and base.colors.paper != partial.colors.paper, "局部覆盖影响原主题")
	var hand := preload("res://assets/graphics/UI/item_cursor.png")
	_check(ember._checked_texture(hand.resource_path, Vector2i(16, 16)) == hand, "合法手光标未载入")
	_check(ember._checked_texture(hand.resource_path, Vector2i(15, 15)) == null, "错误尺寸未拒绝")
	_check(ember.artwork(null) == null, "空贴图必须保留")
	# 在进程内模拟一张已导入的同名图，验证嵌套控件替换且不会污染原资源。
	var custom := Pack.new("classic")
	custom.id = "test_fixture"
	var alternate := ImageTexture.create_from_image(Image.create(16, 16, false, Image.FORMAT_RGBA8))
	alternate.take_over_path("res://themes/test_fixture/art/item_cursor.png")
	var root := Control.new()
	var cursor := TextureRect.new()
	cursor.texture = hand
	root.add_child(cursor)
	custom.apply_art(root)
	_check(cursor.texture == alternate and base.artwork(hand) == hand, "手光标替换失败或影响原主题")
	root.free()
	print("THEME CHECK COMPLETE ", _failures)
	quit(_failures)
