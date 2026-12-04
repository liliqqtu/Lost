extends RefCounted

const PREVIEW_SIZE := Vector2(64, 40)
const ATLASES: Array[Texture2D] = [
	preload("res://assets/graphics/UI/terrain/outdoor.png"),
	preload("res://assets/graphics/UI/terrain/interior.png"),
	preload("res://assets/graphics/UI/terrain/settlement.png"),
]

# Coordinates are the column, row and atlas index, in that order.
const SLOTS := {
	"plains": Vector3i(0, 0, 0), "road": Vector3i(1, 0, 0), "forest": Vector3i(2, 0, 0),
	"mountain": Vector3i(0, 1, 0), "peak": Vector3i(1, 1, 0), "river": Vector3i(2, 1, 0),
	"lake": Vector3i(0, 2, 0), "bridge": Vector3i(1, 2, 0), "ruins": Vector3i(2, 2, 0),
	"floor": Vector3i(0, 0, 1), "pillar": Vector3i(1, 0, 1), "wall": Vector3i(2, 0, 1),
	"breakable_wall": Vector3i(0, 1, 1), "stairs": Vector3i(1, 1, 1), "door": Vector3i(2, 1, 1),
	"escape": Vector3i(0, 2, 1), "chest": Vector3i(1, 2, 1), "throne": Vector3i(2, 2, 1),
	"house": Vector3i(0, 0, 2), "village": Vector3i(1, 0, 2), "building": Vector3i(2, 0, 2),
	"armory": Vector3i(0, 1, 2), "vendor": Vector3i(1, 1, 2), "arena": Vector3i(2, 1, 2),
	"fort": Vector3i(0, 2, 2), "temple_wall": Vector3i(1, 2, 2), "temple_floor": Vector3i(2, 2, 2),
}

# Older TileSets may supply Name without a terrain ID.
const IDS_BY_NAME := {
	"平原": "plains", "道路": "road", "森林": "forest",
	"山地": "mountain", "山": "mountain", "高山": "peak", "峰": "peak",
	"河流": "river", "河": "river", "湖泊": "lake", "湖": "lake",
	"桥梁": "bridge", "桥": "bridge", "遗迹": "ruins",
	"地板": "floor", "柱子": "pillar", "墙壁": "wall", "可破坏墙壁": "breakable_wall",
	"楼梯": "stairs", "门": "door", "逃脱口": "escape", "宝箱": "chest", "宝箱开": "chest",
	"宝座": "throne", "民居": "house", "村庄": "village", "建筑": "building",
	"武器店": "armory", "道具店": "vendor", "斗技场": "arena", "要塞": "fort",
}

static var _textures: Dictionary[Vector3i, AtlasTexture] = {}


static func texture_for(terrain_name: String, atlas_path: String = "", terrain_id: String = "") -> Texture2D:
	if terrain_id == "void":
		return null
	var preview_id := terrain_id
	if not SLOTS.has(preview_id):
		preview_id = IDS_BY_NAME.get(terrain_name, "")
	if not SLOTS.has(preview_id):
		return null
	if preview_id in ["wall", "floor"] and atlas_path.containsn("abandoned temple"):
		preview_id = "temple_" + preview_id
	var slot: Vector3i = SLOTS[preview_id]
	if not _textures.has(slot):
		var preview := AtlasTexture.new()
		preview.atlas = ATLASES[slot.z]
		preview.region = Rect2(Vector2(slot.x, slot.y) * PREVIEW_SIZE, PREVIEW_SIZE)
		preview.filter_clip = true
		_textures[slot] = preview
	return _textures[slot]
