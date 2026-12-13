# 战斗地形采样辅助库，依据双方位置采样左右地貌覆盖量与室内状态。
extends RefCounted
const RADIUS: int = 4
const CATS: String = "林,树|山,峰,丘,崖,岩|河,湖,海,水,溪,池,沼,江|村,居,塞,地板,宝座,王座,城,墙,门,柱,塔,殿,屋,店,阶,箱,坛,废墟,遗迹"
const INDOOR_WORDS: String = "地板,宝座,王座,柱,阶梯,楼梯,宝箱,室内,大厅,走廊,宫殿,神殿,祭坛"


## 采样双方中点周围半径4格，返回左右地貌Vector4、主导地貌名、稳定种子与室内标记。
static func sample(map: TileMapLayer, enemy_cell: Vector2i, hero_cell: Vector2i) -> Dictionary:
	var h: int = (enemy_cell.x * 73856093) ^ (enemy_cell.y * 19349663) ^ (hero_cell.x * 83492791) ^ (hero_cell.y * 50331653) ^ 0x9E3779B9
	var seed_val: int = (h ^ ((h & 0xFFFFFFFF) >> 16)) & 0x7FFFFFFF
	if map == null:
		return {"left": Vector4.ZERO, "right": Vector4.ZERO, "label": "平地", "seed": seed_val, "indoor": false}
	var mid: Vector2 = (Vector2(enemy_cell) + Vector2(hero_cell)) * 0.5
	var dir: Vector2 = Vector2(hero_cell - enemy_cell)
	var axis: Vector2 = dir.normalized() if dir.length_squared() > 0.0 else Vector2.RIGHT
	var left: Vector4 = Vector4.ZERO
	var right: Vector4 = Vector4.ZERO
	var ws: Vector2 = Vector2.ZERO
	var labels: Dictionary = {}
	var label: String = "平地"
	var best_w: float = -1.0
	for y: int in range(floori(mid.y) - RADIUS, ceili(mid.y) + RADIUS + 1):
		for x: int in range(floori(mid.x) - RADIUS, ceili(mid.x) + RADIUS + 1):
			var offset: Vector2 = Vector2(x, y) - mid
			var dist: float = offset.length()
			if dist > float(RADIUS):
				continue
			var terrain: String = Pathfinder.get_terrain_name(map, Vector2i(x, y))
			if terrain.is_empty():
				continue
			var w: float = 1.0 / (1.0 + dist)
			var vec: Vector4 = _classify(terrain)
			var proj: float = offset.dot(axis)
			var split: Vector2 = (Vector2(1.0, 0.0) if proj < -0.0001 else (Vector2(0.0, 1.0) if proj > 0.0001 else Vector2(0.5, 0.5))) * w
			left += vec * split.x
			right += vec * split.y
			ws += split
			var nw: float = float(labels.get(terrain, 0.0)) + w
			labels[terrain] = nw
			if nw > best_w:
				best_w = nw
				label = terrain
	var out_left: Vector4 = (left / ws.x).clamp(Vector4.ZERO, Vector4.ONE) if ws.x > 0.0 else Vector4.ZERO
	var out_right: Vector4 = (right / ws.y).clamp(Vector4.ZERO, Vector4.ONE) if ws.y > 0.0 else Vector4.ZERO
	return {"left": out_left, "right": out_right, "label": label, "seed": seed_val, "indoor": _has_any(Pathfinder.get_terrain_name(map, enemy_cell), INDOOR_WORDS)}


## 将中文地形名映射为Vector4(森林, 山地, 水面, 建筑)覆盖分量。
static func _classify(terrain: String) -> Vector4:
	if terrain.contains("桥"):
		return Vector4(0.0, 0.0, 0.5, 0.5)
	var g: PackedStringArray = CATS.split("|")
	return Vector4(float(_has_any(terrain, g[0])), float(_has_any(terrain, g[1])), float(_has_any(terrain, g[2])), float(_has_any(terrain, g[3])))

## 判断地形名是否包含逗号分隔关键字表中的任一词条。
static func _has_any(text: String, csv: String) -> bool:
	for word: String in csv.split(","):
		if text.contains(word):
			return true
	return false
