extends RefCounted
class_name WeatherEnvironment

## 根据战斗地形与背景资源划分环境特征，用于适配草原、森林、山地、水域与室内天气表现。

static var _bounds_cache: Dictionary[int, Dictionary] = {}

const DEFAULT_BOUNDS := {
	"top_px": 8.0,
	"bottom_px": 104.0,
	"top_uv": 0.05,
	"bottom_uv": 0.65,
	"horizon_uv": 0.35,
}

const PROFILES := {
	"plains": {
		"id": "plains",
		"label": "草原",
		"outdoor": 1.0,
		"rain_scale": 1.0,
		"snow_scale": 1.0,
		"splash_scale": 1.0,
		"puddle_scale": 1.0,
		"snow_cover_scale": 1.0,
		"mist_scale": 1.0,
		"sunbeam_scale": 1.0,
		"mote_scale": 1.0,
		"firefly_scale": 1.0,
		"indoor_lamp": 0.0,
		"leaf_drift": 0.0,
		"rock_sheen": 0.0,
		"water_ripple": 0.0,
		"wind_scale": 1.0,
		"tint_strength": 1.0,
	},
	"forest": {
		"id": "forest",
		"label": "森林",
		"outdoor": 1.0,
		"rain_scale": 0.55,
		"snow_scale": 0.50,
		"splash_scale": 0.60,
		"puddle_scale": 0.65,
		"snow_cover_scale": 0.75,
		"mist_scale": 1.10,
		"sunbeam_scale": 1.25,
		"mote_scale": 1.0,
		"firefly_scale": 1.15,
		"indoor_lamp": 0.0,
		"leaf_drift": 1.0,
		"rock_sheen": 0.0,
		"water_ripple": 0.0,
		"wind_scale": 0.70,
		"tint_strength": 1.0,
	},
	"mountain": {
		"id": "mountain",
		"label": "山地",
		"outdoor": 1.0,
		"rain_scale": 1.0,
		"snow_scale": 1.05,
		"splash_scale": 0.55,
		"puddle_scale": 0.35,
		"snow_cover_scale": 1.0,
		"mist_scale": 1.35,
		"sunbeam_scale": 1.0,
		"mote_scale": 0.65,
		"firefly_scale": 0.35,
		"indoor_lamp": 0.0,
		"leaf_drift": 0.0,
		"rock_sheen": 1.0,
		"water_ripple": 0.0,
		"wind_scale": 1.25,
		"tint_strength": 1.0,
	},
	"water": {
		"id": "water",
		"label": "河流",
		"outdoor": 1.0,
		"rain_scale": 1.0,
		"snow_scale": 0.90,
		"splash_scale": 1.25,
		"puddle_scale": 1.0,
		"snow_cover_scale": 0.15,
		"mist_scale": 1.05,
		"sunbeam_scale": 1.05,
		"mote_scale": 0.65,
		"firefly_scale": 0.95,
		"indoor_lamp": 0.0,
		"leaf_drift": 0.0,
		"rock_sheen": 0.0,
		"water_ripple": 1.0,
		"wind_scale": 1.05,
		"tint_strength": 1.0,
	},
	"bridge": {
		"id": "bridge",
		"label": "桥梁",
		"outdoor": 1.0,
		"rain_scale": 1.0,
		"snow_scale": 0.95,
		"splash_scale": 1.0,
		"puddle_scale": 0.75,
		"snow_cover_scale": 0.85,
		"mist_scale": 1.0,
		"sunbeam_scale": 1.0,
		"mote_scale": 0.65,
		"firefly_scale": 0.60,
		"indoor_lamp": 0.0,
		"leaf_drift": 0.0,
		"rock_sheen": 0.25,
		"water_ripple": 0.85,
		"wind_scale": 1.10,
		"tint_strength": 1.0,
	},
	"fort": {
		"id": "fort",
		"label": "要塞",
		"outdoor": 1.0,
		"rain_scale": 0.85,
		"snow_scale": 0.80,
		"splash_scale": 0.70,
		"puddle_scale": 0.45,
		"snow_cover_scale": 0.75,
		"mist_scale": 0.90,
		"sunbeam_scale": 0.85,
		"mote_scale": 0.65,
		"firefly_scale": 0.35,
		"indoor_lamp": 0.35,
		"leaf_drift": 0.0,
		"rock_sheen": 0.85,
		"water_ripple": 0.0,
		"wind_scale": 0.95,
		"tint_strength": 0.92,
	},
	"desert": {
		"id": "desert",
		"label": "荒漠",
		"outdoor": 1.0,
		"rain_scale": 0.75,
		"snow_scale": 0.65,
		"splash_scale": 0.40,
		"puddle_scale": 0.25,
		"snow_cover_scale": 0.40,
		"mist_scale": 0.85,
		"sunbeam_scale": 1.15,
		"mote_scale": 1.25,
		"firefly_scale": 0.25,
		"indoor_lamp": 0.0,
		"leaf_drift": 0.0,
		"rock_sheen": 0.45,
		"water_ripple": 0.0,
		"wind_scale": 1.20,
		"tint_strength": 0.96,
	},
	"temple": {
		"id": "temple",
		"label": "神殿",
		"outdoor": 1.0,
		"rain_scale": 0.55,
		"snow_scale": 0.45,
		"splash_scale": 0.45,
		"puddle_scale": 0.35,
		"snow_cover_scale": 0.45,
		"mist_scale": 1.25,
		"sunbeam_scale": 1.35,
		"mote_scale": 0.85,
		"firefly_scale": 0.45,
		"indoor_lamp": 0.65,
		"leaf_drift": 0.0,
		"rock_sheen": 0.70,
		"water_ripple": 0.25,
		"wind_scale": 0.55,
		"tint_strength": 0.88,
	},
	"indoor": {
		"id": "indoor",
		"label": "室内",
		"outdoor": 0.0,
		"rain_scale": 0.0,
		"snow_scale": 0.0,
		"splash_scale": 0.0,
		"puddle_scale": 0.0,
		"snow_cover_scale": 0.0,
		"mist_scale": 0.25,
		"sunbeam_scale": 0.18,
		"mote_scale": 0.45,
		"firefly_scale": 0.0,
		"indoor_lamp": 1.0,
		"leaf_drift": 0.0,
		"rock_sheen": 0.20,
		"water_ripple": 0.0,
		"wind_scale": 0.0,
		"tint_strength": 0.72,
	},
}


## 按地形名称与背景纹理路径解析环境类别标识。
static func classify(terrain_name: String, bg_path := "") -> String:
	var normalized := terrain_name.strip_edges()
	var lower_path := bg_path.to_lower()
	match normalized:
		"森林", "树林":
			return "forest"
		"山", "山地", "高山", "峰":
			return "mountain"
		"河", "河流", "海", "海洋", "湖", "湖泊", "浅滩", "水面":
			return "water"
		"桥", "桥梁":
			return "bridge"
		"要塞", "城墙":
			return "fort"
		"沙漠", "荒漠", "沙地", "沙丘":
			return "desert"
		"神殿", "祭坛":
			return "temple"
		"地板", "柱子", "墙壁", "可破坏墙壁", "楼梯", "阶梯", "宝箱", "宝箱开", "门", "宝座", "王座", "逃脱口", "室内", "城堡", "地牢", "大厅", "走廊", "宫殿":
			return "indoor"
		"遗迹":
			return "fort" if lower_path.contains("temple") else "plains"
	for hint in ["室内", "城堡", "地牢", "神殿", "interior", "castle", "dungeon", "temple", "cave"]:
		if lower_path.contains(hint):
			return "indoor"
	for hint in ["森林", "forest"]:
		if lower_path.contains(hint):
			return "forest"
	for hint in ["沙漠", "荒漠", "desert", "sand"]:
		if lower_path.contains(hint):
			return "desert"
	for hint in ["山", "mountain", "peak"]:
		if lower_path.contains(hint):
			return "mountain"
	for hint in ["河", "湖", "水", "river", "lake", "sea"]:
		if lower_path.contains(hint):
			return "water"
	for hint in ["桥", "bridge"]:
		if lower_path.contains(hint):
			return "bridge"
	return "plains"


## 返回对应地形的环境适配参数副本，供背景、平台与粒子层使用。
static func profile_for(terrain_name: String, bg_path := "") -> Dictionary:
	var kind := classify(terrain_name, bg_path)
	return PROFILES.get(kind, PROFILES["plains"]).duplicate()


## 检测战斗背景图上下纯黑信箱遮幅边界，避免天气色调染灰黑边。
static func detect_scene_bounds(texture: Texture2D) -> Dictionary:
	if texture == null:
		return DEFAULT_BOUNDS.duplicate()
	var id := texture.get_instance_id()
	if _bounds_cache.has(id):
		return _bounds_cache[id]
	var image := texture.get_image()
	if image == null or image.get_width() <= 0 or image.get_height() <= 0:
		return DEFAULT_BOUNDS.duplicate()
	var w := image.get_width()
	var h := image.get_height()
	var top := 0
	while top < h and _is_black_row(image, top, w):
		top += 1
	var bottom := h - 1
	while bottom >= top and _is_black_row(image, bottom, w):
		bottom -= 1
	var bottom_exclusive := mini(h, bottom + 1)
	if top >= bottom_exclusive:
		top = 0
		bottom_exclusive = h
	var top_uv := float(top) / float(h)
	var bottom_uv := float(bottom_exclusive) / float(h)
	var bounds := {
		"top_px": float(top),
		"bottom_px": float(bottom_exclusive),
		"top_uv": top_uv,
		"bottom_uv": bottom_uv,
		"horizon_uv": lerpf(top_uv, bottom_uv, 0.50),
	}
	_bounds_cache[id] = bounds
	return bounds


## 判定整行像素是否均处于信箱纯黑区。
static func _is_black_row(image: Image, y: int, width: int) -> bool:
	var step := maxi(1, width / 24)
	for x in range(0, width, step):
		var c := image.get_pixel(x, y)
		if c.a > 0.05 and (c.r > 0.015 or c.g > 0.015 or c.b > 0.015):
			return false
	return true
