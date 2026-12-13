extends RefCounted

## 静态地势和建筑与动态单位分开，只有位置、可见性、地形变化时才更新纹理。
const SAMPLE := 4
var lamps: Array[Vector2] = []
var texture: ImageTexture
var terrain: ImageTexture
var _base: Image
var _fixed: Array[Vector2] = []
var _last := {}
var _origin: Vector2
var _dirty := true


## 标记开门、破墙等引起的图块变化，合并同一帧内多次通知。
func invalidate() -> void:
	_dirty = true


## 按瓦片的 Name 区分地形，材质索引对应 Blender 烘焙的山峰、树冠与屋顶。
func build(map: TileMapLayer) -> void:
	var rect := map.get_used_rect()
	_origin = Vector2(rect.position * Global.TILE_SIZE)
	_base = Image.create_empty(rect.size.x * SAMPLE, rect.size.y * SAMPLE, false, Image.FORMAT_RGBA8)
	var kinds := Image.create_empty(rect.size.x, rect.size.y, false, Image.FORMAT_RGB8)
	_fixed.clear()
	for cell: Vector2i in map.get_used_cells():
		var name := Pathfinder.get_terrain_name(map, cell)
		var kind := 0
		var height := 0.0
		match name:
			"山", "山地", "高山", "峰":
				kind = 1
				height = 1.0
			"森林", "树林":
				kind = 2
				height = 0.65
			"要塞", "城墙", "村庄", "武器店", "道具店", "民居", "宝座":
				kind = 3
				height = 0.55
				if name not in ["城墙", "要塞"]:
					_fixed.append(Vector2((cell - rect.position) * Global.TILE_SIZE) + Vector2(8, 10))
		var water := float(name in ["河", "河流", "海", "海洋", "湖", "浅滩", "水面"])
		var pooling := float(name in ["平原", "道路", "荒地", "沙地", "草地", "平地"])
		var local := cell - rect.position
		kinds.set_pixelv(local, Color(kind / 3.0, water, pooling))
		_base.fill_rect(Rect2i(local * SAMPLE, Vector2i.ONE * SAMPLE), Color(height, water, 0, 0))
	if terrain == null:
		terrain = ImageTexture.create_from_image(kinds)
	else:
		terrain.update(kinds)
	_dirty = true


## 只统计可见且未被救援的单位，移动中采样实际像素，避免泄露战雾中的敌军。
func update(map: TileMapLayer, actors: Array[Unit]) -> void:
	if _dirty:
		build(map)
	var now := {}
	for actor in actors:
		if is_instance_valid(actor) and actor.is_visible_in_tree() and actor.carried_by == null and actor.hp > 0:
			now[actor] = (actor.global_position - map.global_position - _origin).round()
	if not _dirty and now == _last:
		return
	_dirty = false
	_last = now
	lamps.assign(_fixed)
	var image := _base.duplicate() as Image
	for actor in now:
		if str(actor.unit_id).begins_with("convoy_"):
			lamps.append(now[actor] + Vector2(2, 10))
		_stamp(image, now[actor] + Vector2(8, 6), false)
	for lamp in lamps:
		_stamp(image, lamp, true)
	if texture == null:
		texture = ImageTexture.create_from_image(image)
	else:
		texture.update(image)


## 蓝色存灯火照度，透明度存单位附近的减雾权重。
func _stamp(image: Image, position: Vector2, light: bool) -> void:
	var center := position * SAMPLE / Global.TILE_SIZE
	var radius := 11 if light else 4
	for y in range(maxi(0, int(center.y) - radius), mini(image.get_height(), int(center.y) + radius + 1)):
		for x in range(maxi(0, int(center.x) - radius), mini(image.get_width(), int(center.x) + radius + 1)):
			var color := image.get_pixel(x, y)
			var d := (Vector2(x + 0.5, y + 0.5) - center).length()
			if light:
				color.b = minf(1.0, color.b + exp(-d * 0.46) * (1.0 - smoothstep(6.0, 10.0, d)))
			else:
				color.a = maxf(color.a, 1.0 - smoothstep(0.5, 3.8, d))
			image.set_pixel(x, y, color)
