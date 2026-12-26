extends RefCounted

const UI := preload("res://scene/ui/skin/pixel_ui.gd")
## 远处的驿城与山路。固定随机种子，第一次打开时绘制并缓存一张 240×160 像素的原始背景。

static var _texture: Texture2D


## 天空、雾中远山、塔楼、松树分层绘制，保留上方标题区。
static func texture() -> Texture2D:
	if UI.PACK.images.has("skyline"):
		return UI.PACK.images.skyline
	if _texture != null:
		return _texture
	var art := Image.create(240, 160, false, Image.FORMAT_RGBA8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7231
	var sky := [UI.PACK.colors.sky_top, UI.PACK.colors.sky_high, UI.PACK.colors.sky_mid, UI.PACK.colors.sky_low,
		UI.PACK.colors.sky_glow, UI.PACK.colors.sky_horizon]
	for y in 160:
		var blend := minf(float(y) / 10.0, 4.99)
		var color: Color = sky[int(blend)].lerp(sky[int(blend) + 1], snappedf(fmod(blend, 1.0), 0.2))
		art.fill_rect(Rect2i(0, y, 240, 1), color)
	for i in 83:
		var x := rng.randi_range(0, 239)
		var y := rng.randi_range(0, 32)
		var starlight := UI.PACK.colors.star if i % 4 == 0 else UI.PACK.colors.star_dim
		art.set_pixel(x, y, starlight)
		if i % 13 == 0:
			art.fill_rect(Rect2i(x, y - 1, 1, 3), starlight)
			art.fill_rect(Rect2i(x - 1, y, 3, 1), starlight)
	for y in range(-11, 12):
		for x in range(-11, 12):
			var dist := Vector2(x, y).length()
			if dist < 10.6:
				var c := UI.PACK.colors.moon_shade if y > 4 else UI.PACK.colors.moon
				art.set_pixel(166 + x, 20 + y, c)
	for i in 23:
		var x := rng.randi_range(0, 238)
		var y := rng.randi_range(23, 45)
		art.fill_rect(Rect2i(x, y, rng.randi_range(6, 40), 1), UI.PACK.colors.cloud_low if y > 34 else UI.PACK.colors.cloud_high)
		art.fill_rect(Rect2i(x + 6, y - 1, rng.randi_range(3, 12), 1), UI.PACK.colors.wisp_low if y > 34 else UI.PACK.colors.wisp_high)
	_ridge(art, 38, 0, UI.PACK.colors.ridge_far)
	_ridge(art, 45, 29, UI.PACK.colors.ridge_mid)
	for tower in [Vector3i(111, 32, 3), Vector3i(118, 29, 4), Vector3i(126, 22, 4),
			Vector3i(132, 27, 3), Vector3i(137, 34, 4), Vector3i(147, 35, 2)]:
		_tower(art, tower.x, tower.y, tower.z)
	art.fill_rect(Rect2i(126, 6, 1, 13), UI.PACK.colors.pole)
	for x in 12:
		art.fill_rect(Rect2i(127 + x, 7 + roundi(sin(x * 0.5)), 1, 4 - x / 4), UI.PACK.colors.flag)
	_ridge(art, 51, 59, UI.PACK.colors.ridge_near)
	_ridge(art, 60, 93, UI.PACK.colors.hill)
	_ridge(art, 76, 134, UI.PACK.colors.valley)
	for i in 95:
		var x := rng.randi_range(0, 239)
		var y := rng.randi_range(65, 135)
		if x < 18 or x > 219:
			y -= 28
		var h := rng.randi_range(10, 35)
		art.fill_rect(Rect2i(x, y, 1, h + 5), UI.PACK.colors.pine_trunk)
		for j in h:
			var w := int(j * 0.22) - (j % 5) / 2
			if w > 0:
				art.fill_rect(Rect2i(x - w, y + j, w * 2 + 1, 1), UI.PACK.colors.pine)
	art.fill_rect(Rect2i(0, 140, 240, 20), UI.PACK.colors.ink)
	art.fill_rect(Rect2i(0, 140, 240, 1), UI.PACK.colors.footer_line)
	_texture = ImageTexture.create_from_image(art)
	return _texture


## 折线山脊在月亮下方留出天际线，近景边缘向上收拢。
static func _ridge(art: Image, y: int, phase: int, color: Color) -> void:
	for x in 240:
		var f := float(x + phase)
		var top := y + roundi(5.0 * sin(f * 0.08) + 3.0 * sin(f * 0.23) + 1.3 * sin(f * 0.85))
		top -= maxi(0, 30 - mini(x, 240 - x)) / 3
		art.fill_rect(Rect2i(x, top, 1, 160 - top), color)


## 一座逆光塔楼，屋顶、垛口与窗灯均按单像素定位。
static func _tower(art: Image, x: int, y: int, w: int) -> void:
	var wall := UI.PACK.colors.tower
	art.fill_rect(Rect2i(x - w, y, w * 2 + 1, 56 - y), wall)
	art.fill_rect(Rect2i(x - w, y + 1, w + 1, 53 - y), UI.PACK.colors.tower_side)
	for i in w + 2:
		art.fill_rect(Rect2i(x - i, y - (w + 1 - i) * 2, 2 * i + 1, 2), wall)
	for i in 3:
		art.fill_rect(Rect2i(x - 1, y + 3 + 6 * i, 1, 2), UI.PACK.colors.window)
	art.fill_rect(Rect2i(x + w, y + 1, 1, 52 - y), UI.PACK.colors.tower_edge)
