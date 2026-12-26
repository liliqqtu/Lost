extends RefCounted

const BG_DIR := "res://assets/graphics/cutscene/dialogue_bg/"
const PORTRAIT_DIR := "res://assets/graphics/Character Portrait/"
const PORTRAITS := {
	"忒": "te_study_b", "伊萨尔": "Isar", "扎卡": "扎卡", "布雷特": "布雷特", "雷恩": "雷恩", "薇拉": "薇拉",
	"艾莲": "elaine", "克洛伊": "chloe", "奥伦": "oren", "罗安": "rohan", "阿黛拉": "adaella", "凯德": "cade",
	"神父": "priest", "船工": "ferryman", "守备官": "gate_officer", "车队商人": "merchant", "车夫": "merchant",
	"袭击队长": "chapel_captain", "闸房头目": "gate_chief", "渡口头目": "ferry_chief", "夺铃领队": "fort_raider",
	"莉汀": "liting", "维铎": "vidor", "灰侯": "gray_marquis", "赫珀": "herpo",
	"米珂": "miko", "朔恩": "shuoen", "军需官": "quartermaster",
	"花亭袭队队长": "market_captain", "押解队长": "fort_captain", "岸道队长": "bridge_captain",
	"莫丹": "modan", "娅芮": "yarui", "柯瑟": "kose", "伊芙": "eve",
	"潜伏魔将残部": "fort_raider", "瑟兰护卫队长": "fort_captain",
	"舒洛": "shuluo", "瑟兰守桥官": "bridge_officer", "裂角将": "cracked_horn",
	"海涅": "haine", "监交官": "exchange_officer",
	"无面将": "faceless_general",
	"达宁": "daning", "塞勒": "seller", "王卫统领": "royal_guard_commander", "魔王": "demon_king",
	"赛琳": "blue_hair_kanzashi_v3",
	"加尔": "garr",
	"山贼": "bandit_mob",
}
## 嘴型块的左上角坐标以当前入库的 96×80 闭嘴肖像为准。更换肖像时可用闭嘴块校对位置。
const MOUTH_ORIGINS := {
	"te_study_b": Vector2i(24, 40),
	"elaine": Vector2i(24, 48), "chloe": Vector2i(25, 30), "oren": Vector2i(21, 29),
	"rohan": Vector2i(22, 30), "adaella": Vector2i(22, 30), "cade": Vector2i(20, 29),
	"priest": Vector2i(20, 29), "ferryman": Vector2i(21, 26), "gate_officer": Vector2i(20, 27),
	"merchant": Vector2i(24, 32), "chapel_captain": Vector2i(19, 28), "gate_chief": Vector2i(27, 27),
	"ferry_chief": Vector2i(19, 35), "fort_raider": Vector2i(26, 34),
	"liting": Vector2i(19, 34), "vidor": Vector2i(16, 34),
	"gray_marquis": Vector2i(22, 34), "herpo": Vector2i(21, 35),
	"miko": Vector2i(20, 29), "shuoen": Vector2i(21, 25), "quartermaster": Vector2i(19, 28),
	"market_captain": Vector2i(21, 28), "fort_captain": Vector2i(19, 26), "bridge_captain": Vector2i(19, 25),
	"modan": Vector2i(19, 31), "yarui": Vector2i(19, 30), "kose": Vector2i(17, 31), "eve": Vector2i(18, 32),
	"shuluo": Vector2i(18, 33), "bridge_officer": Vector2i(19, 26), "cracked_horn": Vector2i(14, 30),
	"haine": Vector2i(18, 31), "exchange_officer": Vector2i(13, 30),
	"daning": Vector2i(21, 28), "seller": Vector2i(18, 29),
	"royal_guard_commander": Vector2i(19, 29), "demon_king": Vector2i(17, 27),
	"garr": Vector2i(20, 29),
	"bandit_mob": Vector2i(16, 48),
}
var _sections: Dictionary
var _textures := {}

func _init(chapter: int) -> void:
	var data := load("res://data/story/level_%d.tres" % chapter)
	_sections = data.sections

static func load_portrait_texture(speaker: String, fallback: Texture2D = null) -> Texture2D:
	var id: String = PORTRAITS.get(speaker, "")
	var path: String = PORTRAIT_DIR + id + ".png" if not id.is_empty() else ""
	if path.is_empty() or not ResourceLoader.exists(path):
		return fallback
	var source := load(path) as Texture2D
	if source == null:
		return fallback
	if source.get_size() == Vector2(128, 112):
		var cropped := AtlasTexture.new()
		cropped.atlas = source
		cropped.region = Rect2(0, 0, 96, 80)
		cropped.filter_clip = true
		if MOUTH_ORIGINS.has(id):
			cropped.set_meta("story_mouth_frames", _build_mouth_frames(source, MOUTH_ORIGINS[id]))
		return cropped
	return source


static func _build_mouth_frames(source: Texture2D, origin: Vector2i) -> Array[Texture2D]:
	var frames: Array[Texture2D] = []
	var sheet := source.get_image()
	# 按半张、张嘴的顺序合成完整肖像，Talk 翻转整张图时嘴型会一起翻转。
	for x in [32, 0]:
		var face := sheet.get_region(Rect2i(0, 0, 96, 80))
		face.blit_rect(sheet, Rect2i(x, 80, 32, 16), origin)
		frames.append(ImageTexture.create_from_image(face))
	return frames


func portrait(speaker: String) -> Texture2D:
	if not _textures.has(speaker):
		_textures[speaker] = load_portrait_texture(speaker)
	return _textures[speaker]

## keys can reference a whole section or one explicitly selected branch.
func collect(keys: Array, omitted_speakers: Array = [], substitutions: Dictionary = {}) -> Dictionary:
	var result := {"lines": [], "portraits": {}, "clips": []}
	for key in keys:
		for segment in _sections.get(key, []):
			var clip := {"lines": [], "portraits": {}, "bg": null}
			var speakers: Array[String] = []
			for entry in segment.lines:
				var name: String = substitutions.get(entry.speaker, entry.speaker)
				if name in omitted_speakers:
					continue
				var text: String = entry.text
				var texture := portrait(name) if PORTRAITS.has(name) else null
				if texture == null:
					if name not in ["旁白", "系统", ""]:
						text = "%s　%s" % [name, text]
					clip.lines.append({"speaker": "", "text": text})
					continue
				if not speakers.has(name):
					speakers.append(name)
				var slots := ["left1", "right1", "left2", "right2"]
				clip.lines.append({"speaker": name, "text": text, "side": slots[speakers.find(name) % 4]})
				clip.portraits[name] = texture
			if clip.lines.is_empty():
				continue
			var path: String = BG_DIR + segment.bg + ".png"
			if not segment.bg.is_empty() and ResourceLoader.exists(path):
				clip.bg = load(path)
			result.lines.append_array(clip.lines)
			result.portraits.merge(clip.portraits, true)
			result.clips.append(clip)
	if result.clips.size() == 1:
		result["bg"] = result.clips[0].bg
	return result
