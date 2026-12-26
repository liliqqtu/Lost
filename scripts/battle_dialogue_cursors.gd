class_name BattleDialogueCursors
extends RefCounted

const UI := preload("res://scene/ui/skin/pixel_ui.gd")

## 战场地图对话光标控制器：
## 在无 CG 且未被全屏战斗动画遮挡时，于新加入说话的单位脚下/身上落锁专用像素光标，
## 待光标缩放提示与必要镜头平滑到位后再弹出对话框；同一时间最多保留 2 个光标，
## 便于两人对谈时同步框住双方，并区分当前主讲人与听话人状态。

const CURSOR_TEXTURE: Texture2D = preload("res://assets/graphics/UI/dialogue_cursor.png")
const CURSOR_SHADER: Shader = preload("res://data/shader/dialogue_cursor.gdshader")

const MAX_CURSORS := 2
const TILE_CENTER_OFFSET := Vector2(8.0, 8.0)
const CAMERA_DEADZONE := Vector2(56.0, 40.0)
const CAMERA_LIMIT_MARGIN := Vector2(64.0, 48.0)
const CAMERA_PAN_MIN := 0.14
const CAMERA_PAN_MAX := 0.34
const CAMERA_PAN_SPEED := 360.0
const POP_IN_SCALE := Vector2(1.45, 1.45)
const POP_IN_DURATION := 0.14
## 光标落锁到位后、弹出对话框前的额外停顿时长
const LOCK_SETTLE_DURATION := 0.48
const CURSOR_Z_INDEX := 15

var bm: BattleManager
## 已落锁的光标条目：每项 { "unit": Unit, "node": Node2D, "sprite": Sprite2D, "material": ShaderMaterial }
var _entries: Array[Dictionary] = []
var _cam_anchor: Node2D = null
var _saved_focus: Node2D = null
var _has_saved_focus := false
var _active_unit: Unit = null
var _session_id := 0


## 开始一段对话前记录原镜头焦点并清理残留光标。
func begin_session(_bg_texture: Texture2D) -> void:
	_clear_cursors()
	_session_id += 1
	if bm != null:
		_saved_focus = bm.cutscene_focus
		_has_saved_focus = true


## 判断当前对话是否在可见战场地图上进行（排除 CG 背景与全屏战斗动画）。
func is_map_visible(bg_texture: Texture2D) -> bool:
	if bg_texture != null or bm == null or not bm.is_inside_tree():
		return false
	if bm.tile_map == null or not bm.tile_map.is_inside_tree():
		return false
	if bm.combat != null and bm.combat.battle_scene != null and is_instance_valid(bm.combat.battle_scene):
		if bm.combat.battle_scene.visible:
			return false
	return true


## 同步判断该句是否属于“新加入地图说话单位”，决定 Talk 是否先隐藏并等待光标到位。
func needs_speaker_intro(line: Dictionary, bg_texture: Texture2D) -> bool:
	if not is_map_visible(bg_texture):
		return false
	var unit := _resolve_speaker_unit(str(line.get("speaker", "")))
	if unit == null:
		return false
	return _find_entry_index(unit) == -1


## 无阻塞同步更新：若当前说话人已框中则切换主高亮并置为最近活跃，否则弱化已有光标。
func sync_framed_speaker(line: Dictionary, bg_texture: Texture2D) -> void:
	if not is_map_visible(bg_texture):
		return
	var unit := _resolve_speaker_unit(str(line.get("speaker", "")))
	if unit == null:
		_update_highlights(null)
		return
	var idx := _find_entry_index(unit)
	if idx != -1:
		_promote_entry(idx)
		_update_highlights(unit)


## 异步引入新说话单位：必要时平滑移镜，超出上限淘汰最旧光标，落锁动画完毕再继续对话。
func intro_speaker(line: Dictionary, bg_texture: Texture2D) -> void:
	var my_session := _session_id
	if not is_map_visible(bg_texture):
		return
	var unit := _resolve_speaker_unit(str(line.get("speaker", "")))
	if unit == null:
		_update_highlights(null)
		return
	var existing_idx := _find_entry_index(unit)
	if existing_idx != -1:
		_promote_entry(existing_idx)
		_update_highlights(unit)
		return

	_update_highlights(null)
	await _pan_camera_to_unit(unit)
	if _session_id != my_session or not is_instance_valid(unit) or _get_host() == null:
		return

	while _entries.size() >= MAX_CURSORS:
		_retire_oldest_cursor()

	var entry := _spawn_cursor(unit)
	if entry.is_empty():
		return
	_update_highlights(unit)
	if AudioManager != null:
		AudioManager.play_se(AudioCatalog.UI_MAP_MOVE, 0.0, 0.08)

	var sprite: Sprite2D = entry["sprite"]
	sprite.scale = POP_IN_SCALE
	var tween := sprite.create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_property(sprite, "scale", Vector2.ONE, POP_IN_DURATION)
	tween.tween_interval(LOCK_SETTLE_DURATION)
	await tween.finished


## 对话结束或跳过时清理所有光标并恢复原有镜头焦点。
func clear() -> void:
	_session_id += 1
	_clear_cursors()
	_restore_camera_focus()


## 返回当前活跃的说话光标节点列表（供调试与测试校验）。
func get_active_cursors() -> Array[Node2D]:
	var result: Array[Node2D] = []
	for entry in _entries:
		var node: Node2D = entry.get("node")
		if is_instance_valid(node):
			result.append(node)
	return result


## 返回当前被光标框中的单位列表，按最早到最晚排序。
func get_framed_units() -> Array[Unit]:
	var result: Array[Unit] = []
	for entry in _entries:
		var unit: Unit = entry.get("unit")
		if is_instance_valid(unit):
			result.append(unit)
	return result


## 返回当前高亮主讲单位。
func get_active_speaker_unit() -> Unit:
	return _active_unit if is_instance_valid(_active_unit) else null


## 销毁全部光标节点与状态。
func _clear_cursors() -> void:
	for entry in _entries:
		var node: Node2D = entry.get("node")
		if is_instance_valid(node):
			node.queue_free()
	_entries.clear()
	_active_unit = null


## 清理临时镜头锚点并恢复进入对话前的 cutscene_focus（兼容序章/第一章开场镜头锚点）。
func _restore_camera_focus() -> void:
	if bm != null and _has_saved_focus:
		if is_instance_valid(_saved_focus):
			if _cam_anchor != null and is_instance_valid(_cam_anchor) \
					and not (_saved_focus is Unit) and _saved_focus.name == "OpeningCameraAnchor":
				_saved_focus.global_position = _cam_anchor.global_position
			bm.cutscene_focus = _saved_focus
		else:
			bm.cutscene_focus = null
	_has_saved_focus = false
	_saved_focus = null
	if _cam_anchor != null and is_instance_valid(_cam_anchor):
		_cam_anchor.queue_free()
	_cam_anchor = null


## 在世界地图坐标系查找光标挂载宿主节点。
func _get_host() -> Node2D:
	if bm == null or bm.tile_map == null or not bm.tile_map.is_inside_tree():
		return null
	var parent := bm.tile_map.get_parent() as Node2D
	return parent if parent != null else bm.tile_map


## 查找匹配的可见战场单位；重名单位按与当前对话参照格的曼哈顿距离就近消歧。
func _resolve_speaker_unit(speaker: String) -> Unit:
	var trimmed := speaker.strip_edges()
	if trimmed.is_empty() or bm == null:
		return null
	var candidates: Array[Unit] = []
	for unit in bm.units:
		if unit == null or not is_instance_valid(unit):
			continue
		if unit.unit_name != trimmed or unit.hp <= 0 or unit.carried_by != null:
			continue
		if unit.cell == Unit.OFF_MAP_CELL or not unit.is_visible_in_tree():
			continue
		candidates.append(unit)
	if candidates.is_empty():
		return null
	if candidates.size() == 1:
		return candidates[0]
	var ref_cell := _get_reference_cell()
	var best: Unit = candidates[0]
	var best_dist := _manhattan(best.cell, ref_cell)
	for i in range(1, candidates.size()):
		var dist := _manhattan(candidates[i].cell, ref_cell)
		if dist < best_dist:
			best = candidates[i]
			best_dist = dist
	return best


## 获取就近消歧的参考格坐标：优先当前发言/已框住单位，其次镜头焦点或地图光标。
func _get_reference_cell() -> Vector2i:
	if is_instance_valid(_active_unit):
		return _active_unit.cell
	if not _entries.is_empty():
		var last_unit: Unit = _entries[-1].get("unit")
		if is_instance_valid(last_unit):
			return last_unit.cell
	if bm.cutscene_focus != null and is_instance_valid(bm.cutscene_focus):
		if bm.cutscene_focus is Unit:
			return (bm.cutscene_focus as Unit).cell
		if bm.tile_map != null:
			return bm.tile_map.local_to_map(bm.tile_map.to_local(bm.cutscene_focus.global_position))
	if bm.camera != null and bm.tile_map != null:
		return bm.tile_map.local_to_map(bm.tile_map.to_local(bm.camera.global_position))
	if bm.cursor != null and "cell" in bm.cursor:
		return bm.cursor.cell
	return Vector2i.ZERO


## 计算两个地图格坐标之间的曼哈顿距离。
func _manhattan(a: Vector2i, b: Vector2i) -> int:
	return absi(a.x - b.x) + absi(a.y - b.y)


## 查找单位在已框定列表中的索引，不存在返回 -1。
func _find_entry_index(unit: Unit) -> int:
	for i in range(_entries.size()):
		if _entries[i].get("unit") == unit:
			return i
	return -1


## 将已存在的光标条目标记为最近活跃，确保第 3 人插话时淘汰最久未发言的旧光标。
func _promote_entry(idx: int) -> void:
	if idx < 0 or idx >= _entries.size() - 1:
		return
	var entry: Dictionary = _entries[idx]
	_entries.remove_at(idx)
	_entries.append(entry)


## 移除并销毁最早加入的对话光标，维持最多两个光标的上限。
func _retire_oldest_cursor() -> void:
	if _entries.is_empty():
		return
	var oldest: Dictionary = _entries[0]
	_entries.remove_at(0)
	var node: Node2D = oldest.get("node")
	if is_instance_valid(node):
		node.queue_free()


## 在单位所在格中心实例化对话光标节点及独立着色器材质。
func _spawn_cursor(unit: Unit) -> Dictionary:
	var host := _get_host()
	if host == null:
		return {}
	var holder := Node2D.new()
	holder.name = &"DialogueCursor"
	holder.z_index = CURSOR_Z_INDEX
	host.add_child(holder)
	holder.global_position = unit.global_position + TILE_CENTER_OFFSET

	var sprite := Sprite2D.new()
	sprite.texture = UI.PACK.artwork(CURSOR_TEXTURE)
	sprite.centered = true
	sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var mat := ShaderMaterial.new()
	mat.shader = CURSOR_SHADER
	mat.set_shader_parameter("is_active", true)
	sprite.material = mat
	holder.add_child(sprite)

	var entry := {
		"unit": unit,
		"node": holder,
		"sprite": sprite,
		"material": mat,
	}
	_entries.append(entry)
	return entry


## 同步刷新全部光标着色器的主讲/聆听高亮状态，并同步节点坐标。
func _update_highlights(active: Unit) -> void:
	_active_unit = active
	for entry in _entries:
		var unit: Unit = entry.get("unit")
		var node: Node2D = entry.get("node")
		var mat: ShaderMaterial = entry.get("material")
		if is_instance_valid(unit) and is_instance_valid(node):
			node.global_position = unit.global_position + TILE_CENTER_OFFSET
		if is_instance_valid(mat):
			mat.set_shader_parameter("is_active", active != null and unit == active)


## 若目标单位接近或超出视口边缘，通过临时锚点平滑拉动摄像机直至单位清晰入画。
func _pan_camera_to_unit(unit: Unit) -> void:
	var host := _get_host()
	if host == null or bm == null or bm.camera == null:
		return
	var unit_center := unit.global_position + TILE_CENTER_OFFSET
	var cam_pos := bm.camera.global_position
	var diff := unit_center - cam_pos
	if absf(diff.x) <= CAMERA_DEADZONE.x and absf(diff.y) <= CAMERA_DEADZONE.y:
		return

	if _cam_anchor == null or not is_instance_valid(_cam_anchor):
		_cam_anchor = Node2D.new()
		_cam_anchor.name = &"DialogueCursorCameraAnchor"
		host.add_child(_cam_anchor)
	var boundary := cam_pos + Vector2(
		clampf(diff.x, -CAMERA_LIMIT_MARGIN.x, CAMERA_LIMIT_MARGIN.x),
		clampf(diff.y, -CAMERA_LIMIT_MARGIN.y, CAMERA_LIMIT_MARGIN.y)
	)
	_cam_anchor.global_position = boundary
	bm.cutscene_focus = _cam_anchor

	var dist := boundary.distance_to(unit_center)
	if dist < 2.0:
		_cam_anchor.global_position = unit_center
		return
	var duration := clampf(dist / CAMERA_PAN_SPEED, CAMERA_PAN_MIN, CAMERA_PAN_MAX)
	var tween := _cam_anchor.create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tween.tween_property(_cam_anchor, "global_position", unit_center, duration)
	await tween.finished
