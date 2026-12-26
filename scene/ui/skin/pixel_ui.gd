extends RefCounted
## Lost 的像素界面共用字阶与九宫格。主题在启动时确定，字体与生成纹理在本次运行内复用。

static var PACK := preload("res://scene/ui/skin/theme_pack.gd").new()
const TINY := preload("res://assets/fonts/fusion/fusion-pixel-8px-proportional-zh_hans.otf")
const BODY := preload("res://assets/fonts/fusion/fusion-pixel-10px-proportional-zh_hans.otf")
const TITLE := preload("res://assets/fonts/fusion/fusion-pixel-12px-proportional-zh_hans.otf")
static var INK: Color = PACK.colors.ink
static var PAPER: Color = PACK.colors.paper
static var LIGHT: Color = PACK.colors.light
static var ICE: Color = PACK.colors.ice
static var MUTED: Color = PACK.colors.muted
static var GREEN: Color = PACK.colors.green
static var RED: Color = PACK.colors.red
static var PANEL: Color = PACK.colors.panel
static var RIM: Color = PACK.colors.rim
static var BRASS: Color = PACK.colors.brass
static var _families := {}
static var _textures := {}


## 原生字阶不做分数缩放。上下各收掉两像素留白，基线保持居中。
static func face(px: int) -> Font:
	if not _families.has(px):
		var variant := FontVariation.new()
		variant.base_font = PACK.fonts.get(px, TITLE if px == 12 else (TINY if px == 8 else BODY))
		variant.spacing_top = -2
		variant.spacing_bottom = -2
		_families[px] = variant
	return _families[px]


## 每个标签独立持有颜色，避免共享 LabelSettings 让整列同时高亮。
static func type_label(label: Label, px := 10, color := PAPER) -> void:
	var style := LabelSettings.new()
	style.font = face(px)
	style.font_size = px
	style.font_color = color
	style.line_spacing = 2
	style.shadow_size = 1
	style.shadow_color = PACK.colors.shadow
	style.shadow_offset = Vector2(0, 1)
	label.material = null
	label.label_settings = style
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER


## 直接使用场景已有控件，将定位对齐到逻辑像素。
static func place(control: Control, x: int, y: int, w: int, h: int) -> void:
	control.set_anchors_preset(Control.PRESET_TOP_LEFT)
	control.size = Vector2(w, h)
	control.position = Vector2(x, y)


## 增加独立可翻译的文字层，装饰不接管方向键或鼠标。
static func caption(host: Node, text: String, rect: Rect2i, px := 10, color := PAPER, align := HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var label := Label.new()
	label.text = text
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.horizontal_alignment = align
	type_label(label, px, color)
	host.add_child(label)
	place(label, rect.position.x, rect.position.y, rect.size.x, rect.size.y)
	return label


## 窄线和色带共享同一套整数边界。
static func fill(host: Node, rect: Rect2i, color: Color) -> ColorRect:
	var block := ColorRect.new()
	block.mouse_filter = Control.MOUSE_FILTER_IGNORE
	block.color = color
	host.add_child(block)
	place(block, rect.position.x, rect.position.y, rect.size.x, rect.size.y)
	return block


## 切角、内阴影和黄铜铆钉由 15 像素母版生成，菜单高度可随命令数量变化。
static func frame_texture(base := PANEL, edge := RIM) -> Texture2D:
	if base == PANEL and edge == BRASS and PACK.images.has("frame_accent"):
		return PACK.images.frame_accent
	if base == PANEL and edge == RIM and PACK.images.has("frame"):
		return PACK.images.frame
	var key := base.to_html() + edge.to_html()
	if _textures.has(key):
		return _textures[key]
	var image := Image.create(15, 15, false, Image.FORMAT_RGBA8)
	var cut := 4 if PACK.diamond else 2
	for y in 15:
		for x in 15:
			var u := mini(x, 14 - x)
			var v := mini(y, 14 - y)
			if u + v < cut:
				continue
			var d := mini(mini(u, v), u + v - cut)
			var color := base
			if d == 0:
				color = INK
			elif d == 1:
				color = edge if y < 13 else edge.darkened(0.25)
			elif d == 2:
				color = base.darkened(0.36)
			elif y <= 5:
				color = base.lightened(0.035 * (6 - y))
			elif y >= 10:
				color = base.darkened(0.045 * (y - 9))
			if PACK.diamond:
				if u + v == 5:
					color = BRASS
			elif (u == 1 and v in [3, 4, 5]) or (v == 1 and u in [3, 4, 5]):
				color = BRASS
			if u == v and u == (3 if PACK.diamond else 2):
				color = PACK.colors.glint
			image.set_pixel(x, y, color)
	_textures[key] = ImageTexture.create_from_image(image)
	return _textures[key]


## 给已有容器换肤，保留节点路径、事件绑定与焦点。
static func frame(box: NinePatchRect, base := PANEL, edge := RIM) -> void:
	box.texture = frame_texture(base, edge)
	box.region_rect = Rect2()
	for side in 4:
		box.set_patch_margin(side, 6)
	box.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST


## 创建底板，先于内容加入父节点。
static func panel(host: Node, rect: Rect2i, base := PANEL, edge := RIM) -> NinePatchRect:
	var box := NinePatchRect.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame(box, base, edge)
	host.add_child(box)
	place(box, rect.position.x, rect.position.y, rect.size.x, rect.size.y)
	return box


## 选中行左端为高光金线，另一端渐隐。纹理复用，移动只更新位置。
static func highlight(strip: TextureRect) -> void:
	if PACK.images.has("highlight"):
		_textures["highlight"] = PACK.images.highlight
	if not _textures.has("highlight"):
		var image := Image.create(32, 13, false, Image.FORMAT_RGBA8)
		for x in 32:
			var opacity := 1.0 - pow(float(x) / 32.0, 2.0)
			for y in 13:
				var c := PACK.colors.highlight if y != 0 and y != 12 else PACK.colors.highlight_edge
				c.a = opacity
				if x == 0:
					c = LIGHT
				image.set_pixel(x, y, c)
		_textures["highlight"] = ImageTexture.create_from_image(image)
	strip.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	strip.stretch_mode = TextureRect.STRETCH_SCALE
	strip.texture = _textures["highlight"]
	strip.material = null
	strip.modulate = Color.WHITE
	strip.mouse_filter = Control.MOUSE_FILTER_IGNORE


## 标记按键与提示语，使用可翻译的文字而非写入背景的按键贴图。
static func key_hint(host: Control, x: int, y: int, key: String, text: String) -> void:
	var width := maxi(13, key.length() * 5 + 5)
	fill(host, Rect2i(x, y + 1, width, 11), PACK.colors.key_shadow)
	fill(host, Rect2i(x, y, width, 10), LIGHT)
	var label := caption(host, key, Rect2i(x, y, width, 10), 8, INK, HORIZONTAL_ALIGNMENT_CENTER)
	label.label_settings.shadow_size = 0
	caption(host, text, Rect2i(x + width + 3, y - 1, text.length() * 10, 12))


## 指定像素行距，供战斗预报的多行数字和剧情窗口共用。测量与实际显示使用同一字体。
static func line_height(label: Label, height: int) -> void:
	var style := label.label_settings
	var font := style.font.duplicate() as FontVariation
	var extra := height - roundi(font.get_height(style.font_size))
	font.spacing_top += floori(extra * 0.5)
	font.spacing_bottom += ceili(extra * 0.5)
	style.line_spacing = 0
	style.font = font


## 横向紧凑的物品行保留耐久栏，长名称截断后仍可以用 R 阅读详情。
static func item_row(row: ItemRow, width: int) -> void:
	var title: Label = row.get_node("ItemName")
	type_label(title)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	title.custom_minimum_size.x = width
	title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	type_label(row.get_node("ItemDurability"), 8, ICE)
