class_name BattleMapInteraction
extends RefCounted

const COMBAT_AUDIO := preload("res://scripts/combat_audio.gd")

const ENEMY_MAP_ACTIONS := preload("res://scripts/enemy_map_actions.gd")
const DIALOGUE_CURSORS_SCRIPT := preload("res://scripts/battle_dialogue_cursors.gd")

##地图交互（自 battle_manager.gd 分包，阶段五 5E）：村庄/宝箱访问、人物对话。
##负责行动菜单附加项探测（访问/开启/对话）、交互执行（消耗钥匙/发放奖励）
##与对话播放（系统提示/人物对话/事件对话共用 talk 场景）。

var bm: BattleManager:
	set(value):
		bm = value
		if dialogue_cursors != null:
			dialogue_cursors.bm = value
##战场对话光标控制器：无 CG 时为新加入发言的地图单位落锁像素光标
var dialogue_cursors: RefCounted = DIALOGUE_CURSORS_SCRIPT.new()
##对话场景（5E 重构：talk.tscn 替代旧 dialogue_box，系统提示/人物对话/事件对话共用）
var talk_scene: Node = null
##人物对话数据提供者（5E）：关卡侧注入 func(unit, target) -> Dictionary
##返回 {"lines": [{"speaker","text","side"}...], "portraits": {说话人: Texture2D}}，空字典=无对话
var talk_provider: Callable
var village_dialogue_provider: Callable
var shop_opener: Callable
var _talk_targets: Array[Unit] = []


##行动菜单附加项探测：脚下村庄/宝箱（宝箱需背包有对应钥匙）+ 邻接对话目标 + 邻接支援目标
##返回顺序：访问 → 开启 → 对话 → 支援（与原 battle_manager._show_action_menu 一致）
func gather_menu_extras(unit: Unit) -> Array[String]:
	var extras: Array[String] = []
	if unit == null:
		return extras
	##村庄直接可访问（5E bugfix：脚下方块判定，不是邻接）；宝箱需要背包里有对应钥匙
	var object := _standing_interactable(unit)
	if object != null:
		if object.kind == Interactable.Kind.VILLAGE:
			extras.append("访问")
		elif object.kind == Interactable.Kind.CHEST and _find_key(unit, object.key_id) != null:
			extras.append("开启")
		elif object.kind == Interactable.Kind.SHOP and shop_opener.is_valid():
			extras.append(ShopCatalog.TITLES[object.shop_type])
	##对话目标按 talk 字段互指
	if not _adjacent_talk_targets(unit).is_empty():
		extras.append("对话")
	##支援目标（5G）：邻接同队、支援表登记、支援值达下一级门槛
	if _adjacent_support_target(unit) != null:
		extras.append("支援")
	return extras


##脚下瓦片查找未使用的可交互物（村庄/宝箱，interactables 组）——单位必须站在民居/宝箱格上才能访问/开启
func _standing_interactable(unit: Unit) -> Interactable:
	for node in bm.get_tree().get_nodes_in_group("interactables"):
		var it := node as Interactable
		if it == null or it.used or it.kind == Interactable.Kind.WALL:
			continue
		if bm.tile_map != null and not bm.tile_map.get_parent().is_ancestor_of(it):
			continue
		if unit.cell == it.cell:
			return it
	return null


##单位背包里找能开指定宝箱的钥匙
func _find_key(unit: Unit, key_id: String) -> Item:
	if unit == null:
		return null
	for item in unit.inventory:
		var k := item as Key
		if k != null and k.key_id == key_id and k.remaining_uses > 0:
			return k
		if key_id.is_empty() and item != null and item.remaining_uses > 0 \
				and item.effect_id in [&"chestkey", &"chestkey_bundle"]:
			return item
	return null


func enemy_targets(actor: Unit) -> Array[Interactable]:
	var targets: Array[Interactable] = []
	if bm.tile_map == null or not bm.is_inside_tree() or actor.team != 1 \
			or actor.class_data == null or actor.class_data.enemy_objective == ClassData.EnemyObjective.NONE:
		return targets
	var level := bm.tile_map.get_parent()
	if level == null:
		return targets
	for node in bm.get_tree().get_nodes_in_group("interactables"):
		var object := node as Interactable
		if object != null and level.is_ancestor_of(object) and ENEMY_MAP_ACTIONS.can_target(actor, object):
			targets.append(object)
	return targets


func execute_enemy_interaction(actor: Unit, object: Interactable) -> void:
	if actor.cell != object.cell or not ENEMY_MAP_ACTIONS.can_target(actor, object):
		return
	var message := "%s 破坏了村庄。" % actor.unit_name
	if object.kind == Interactable.Kind.CHEST:
		var reward := object.reward.duplicate() as Item
		if not actor.add_item(reward):
			return
		actor.drop_last_item = true
		message = "%s 取走了%s。" % [actor.unit_name, reward.display_name]
	object.used = true
	if object.kind == Interactable.Kind.VILLAGE:
		AudioManager.play_se(AudioCatalog.SE_VILLAGE_RAID)
	var cue := AudioCatalog.UI_ITEM_GET if object.kind == Interactable.Kind.CHEST else &""
	await open_dialogue("", [message], cue)


## 四邻接查找，talk 名字匹配且本章确有台词时才显示指令。
func _adjacent_talk_targets(unit: Unit) -> Array[Unit]:
	var targets: Array[Unit] = []
	if is_instance_valid(unit):
		for d in Global.directions:
			var other := bm.get_unit_at(unit.cell + d)
			if not _talk_data(unit, other).is_empty():
				targets.append(other)
	return targets


func _talk_data(actor: Unit, other: Unit) -> Dictionary:
	if not is_instance_valid(actor) or not is_instance_valid(other) or not talk_provider.is_valid():
		return {}
	if other.cell - actor.cell not in Global.directions or bm.get_unit_at(other.cell) != other:
		return {}
	if bm.fog != null and not bm.fog.is_unit_visible(other):
		return {}
	var marked := (actor.talk != "" and actor.talk == other.unit_name) or (other.talk != "" and other.talk == actor.unit_name)
	var data: Dictionary = talk_provider.call(actor, other)
	if (marked or data.get("unlisted", false)) and not data.get("lines", []).is_empty():
		return data
	return {}


##四邻接查找可支援单位（5G）：同队 + 支援表登记 + 支援值达下一级门槛（SupportStore 查表）
func _adjacent_support_target(unit: Unit) -> Unit:
	for d in Global.directions:
		var other := bm.get_unit_at(unit.cell + d)
		if other == null or other == unit or other.team != unit.team:
			continue
		if SupportStore.can_level_up(unit.unit_name, other.unit_name):
			return other
	return null


##支援对话（5G）：两人相邻且支援值达下一级门槛时行动菜单出现"支援"项
##播放对应等级的支援对话（数据在支援表 SupportPair 的 c/b/a_lines）后支援等级 +1
##不结束行动（同"对话"行为修正）：播完回到行动菜单可继续选择；talk 字段不动（支援与人物对话互不影响）
func do_support() -> void:
	bm.commands.action_menu.close()
	var target := _adjacent_support_target(bm.selected_unit)
	if target == null:
		bm.commands.show_action_menu()
		return
	var pair := SupportStore.find_pair(bm.selected_unit.unit_name, target.unit_name)
	if pair == null:
		bm.commands.show_action_menu()
		return
	##先升级再播对话（对话内容取升级后等级及路线分支）
	var next_level := SupportStore.get_level(bm.selected_unit.unit_name, target.unit_name) + 1
	SupportStore.level_up(bm.selected_unit.unit_name, target.unit_name)
	var lines: Array = pair.lines_for_level(next_level, SupportStore.story_flags)
	if not lines.is_empty():
		var cd := preload("res://scripts/chapter_dialogue.gd")
		var portraits := {
			bm.selected_unit.unit_name: cd.load_portrait_texture(bm.selected_unit.unit_name, pair.card_of(bm.selected_unit.unit_name)),
			target.unit_name: cd.load_portrait_texture(target.unit_name, pair.card_of(target.unit_name)),
		}
		await play_dialogue(lines, portraits)
	##回到行动菜单继续行动（支援值已消费在等级上，门槛未到前"支援"项不再出现）
	bm.mark_action_spent()
	bm.commands.show_action_menu()


##访问村庄 / 开启宝箱：消耗钥匙（宝箱）、发放奖励（背包满进运输队）、对话框提示、结束行动
func do_interaction() -> void:
	if bm.selected_unit == null:
		return
	var it := _standing_interactable(bm.selected_unit)
	if it == null:
		return
	if it.kind == Interactable.Kind.SHOP:
		if shop_opener.is_valid():
			shop_opener.call(bm.selected_unit, it)
		return
	var key: Item
	if it.kind == Interactable.Kind.CHEST:
		key = _find_key(bm.selected_unit, it.key_id)
		if key == null:
			return
	bm.commands.action_menu.close()
	# 最后一把钥匙使用后会腾出背包格，可直接接收箱中物品。
	var key_frees_slot := key != null and key.remaining_uses == 1
	if it.reward != null and not key_frees_slot and bm.selected_unit.inventory.size() >= Unit.BAG_LIMIT \
			and ConvoyStore.get_current_items() >= ConvoyStore.MAX_ITEMS:
		await open_dialogue("", ["背包和运输队都满了。"])
		bm.commands.show_action_menu()
		return
	if key != null:
		key.remaining_uses -= 1
		if key.remaining_uses == 0:
			bm.selected_unit.remove_item(key)
	it.used = true
	if it.kind == Interactable.Kind.VILLAGE and village_dialogue_provider.is_valid():
		var dialogue_data: Dictionary = village_dialogue_provider.call(it.cell, bm.selected_unit)
		if not dialogue_data.is_empty():
			await _play_dialogue_bundle(dialogue_data)
	var got := ""
	var sent_to_convoy := false
	if it.reward != null:
		var reward: Item = it.reward.duplicate() as Item
		if not bm.selected_unit.add_item(reward):
			sent_to_convoy = ConvoyStore.add(reward)
		got = reward.display_name
	if got != "":
		var suffix := "（已送入运输队）" if sent_to_convoy else ""
		await open_dialogue("", ["获得了%s！%s" % [got, suffix]], AudioCatalog.UI_ITEM_GET)
	else:
		var cue := AudioCatalog.UI_ITEM_GET if it.kind == Interactable.Kind.CHEST else &""
		await open_dialogue("", ["空无一物……"], cue)
	bm.end_action()

## 墙壁只作为地图攻击目标，不进入单位列表或胜负判定。
func wall_at(cell: Vector2i) -> Interactable:
	return find_wall(bm.tile_map, cell)

static func find_wall(tile_map: TileMapLayer, cell: Vector2i) -> Interactable:
	if tile_map == null or not tile_map.is_inside_tree():
		return null
	var container := tile_map.get_parent().get_node_or_null("Interactables")
	if container == null:
		return null
	var wall := container.get_node_or_null("Tile_%d_%d" % [cell.x, cell.y]) as Interactable
	if wall != null and wall.kind == Interactable.Kind.WALL and not wall.used:
		return wall
	return null

func attack_wall(unit: Unit, wall: Interactable) -> void:
	var weapon := unit.current_weapon
	if wall.used or not unit.get_attack_range_for_weapon(bm.tile_map, [unit.cell], weapon).has(wall.cell):
		return
	var damage := BattleCalculator.calculate_wall_damage(unit, wall.wall_defense, bm.units)
	bm.state = BattleManager.State.BATTLE_ANIM
	bm.cursor.set_process(false)
	await bm.combat.play_map_strike(unit, bm.tile_map.to_global(bm.tile_map.map_to_local(wall.cell)), null, true, damage)
	COMBAT_AUDIO.consume_weapon(unit)
	wall.wall_hp = maxi(0, wall.wall_hp - damage)
	if wall.wall_hp == 0:
		wall.used = true
		await bm.combat.play_wall_collapse(wall)
		if bm.chapter_rules != null and bm.chapter_rules.has_method("after_wall_broken"):
			await bm.chapter_rules.after_wall_broken(wall.cell)
	bm.state = BattleManager.State.TARGET_SELECT
	bm.mark_attack_action()
	bm.end_action()


## 唯一对象直接对话。多人时保留单位引用，不能按姓名或方向顺序替玩家决定招募谁。
func do_talk() -> void:
	var actor := bm.selected_unit
	var targets := _adjacent_talk_targets(actor)
	if targets.is_empty():
		bm.commands.show_action_menu()
		return
	if targets.size() == 1:
		await _talk_to(targets[0])
		return
	_talk_targets = targets
	var names: Array[String] = []
	var sides := {Vector2i.UP: "上", Vector2i.DOWN: "下", Vector2i.LEFT: "左", Vector2i.RIGHT: "右"}
	for target in targets:
		var title := target.unit_name.replace("\n", " ").replace("\r", " ")
		names.append("%s  %s" % [sides[target.cell - actor.cell], title])
	bm.state = BattleManager.State.TALK_SELECT
	bm.commands.action_menu.open_targets(names)
	bm.commands.action_menu.update_side(actor, bm.camera)
	bm.cursor.set_cell(targets[0].cell)


func handle_talk_input(event: InputEvent) -> void:
	var menu := bm.commands.action_menu
	if event.is_action_pressed("no"):
		AudioManager.play_se(AudioCatalog.UI_CANCEL)
		_cancel_talk_selection()
		return
	if event.is_action_pressed("ui_up") or event.is_action_pressed("ui_left"):
		menu.move_selection(-1)
	elif event.is_action_pressed("ui_down") or event.is_action_pressed("ui_right"):
		menu.move_selection(1)
	elif not event.is_action_pressed("yes"):
		return
	var index: int = menu.get_selected()
	if index < 0 or index >= _talk_targets.size():
		_cancel_talk_selection()
		return
	var target := _talk_targets[index]
	if not is_instance_valid(target):
		_cancel_talk_selection()
	elif event.is_action_pressed("yes"):
		AudioManager.play_se(AudioCatalog.UI_CONFIRM)
		_talk_targets.clear()
		bm.cursor.set_cell(bm.selected_unit.cell)
		await _talk_to(target)
	else:
		bm.cursor.set_cell(target.cell)


func _cancel_talk_selection() -> void:
	_talk_targets.clear()
	bm.cursor.set_cell(bm.selected_unit.cell)
	bm.commands.show_action_menu()


## 确认时重新取台词和回调。完成对话后，有焕发且有剩余移动力时进入非攻击再移动。
func _talk_to(target: Unit) -> void:
	var actor := bm.selected_unit
	var data := _talk_data(actor, target)
	if data.is_empty():
		bm.commands.show_action_menu()
		return
	bm.commands.action_menu.close()
	await _play_dialogue_bundle(data)
	if actor.talk == target.unit_name:
		actor.talk = ""
	if target.talk == actor.unit_name:
		target.talk = ""
	if data.get("recruit", false):
		target.team = 0
	var callback: Callable = data.get("callback", Callable())
	if callback.is_valid():
		callback.call()
	bm.mark_action_spent()
	if actor.canto_remaining > 0 and actor.can_canto_after_non_attack():
		bm.end_action()
	else:
		bm.commands.show_action_menu()


##播放由 {"clips": [...]} 或单一 {"lines": [...]} 组成的对话数据
func _play_dialogue_bundle(data: Dictionary) -> void:
	for clip in data.get("clips", [data]):
		var lines: Array = clip.get("lines", [])
		if not lines.is_empty():
			await play_dialogue(lines, clip.get("portraits", {}), clip.get("bg"))


##简单对话/系统提示（无肖像）：转成 talk 场景格式播放（村庄宝箱发奖提示、事件对话用）
func open_dialogue(speaker: String, lines: Array[String], cue: StringName = &"") -> void:
	var data: Array = []
	for line in lines:
		data.append({"speaker": speaker, "text": line})
	if not data.is_empty() and not cue.is_empty():
		data.front()["cue"] = cue
	await play_dialogue(data)


##正式对话（5E 重构）：lines 每项 {"speaker","text","side"}，portraits 说话人->肖像，bg 背景CG
##DIALOGUE 状态阻塞输入，播完恢复原状态
func play_dialogue(lines: Array, portraits: Dictionary = {}, bg_texture: Texture2D = null) -> void:
	if talk_scene == null or lines.is_empty():
		return
	var prev := bm.state
	bm.state = BattleManager.State.DIALOGUE
	if bm.cursor != null:
		bm.cursor.set_process(false)
	dialogue_cursors.bm = bm
	dialogue_cursors.begin_session(bg_texture)
	var has_hooks := "speaker_gate" in talk_scene and "speaker_sync" in talk_scene and "speaker_presenter" in talk_scene
	if has_hooks:
		talk_scene.speaker_gate = func(line: Dictionary) -> bool:
			return dialogue_cursors.needs_speaker_intro(line, bg_texture)
		talk_scene.speaker_sync = func(line: Dictionary) -> void:
			dialogue_cursors.sync_framed_speaker(line, bg_texture)
		talk_scene.speaker_presenter = func(line: Dictionary) -> void:
			await dialogue_cursors.intro_speaker(line, bg_texture)
	talk_scene.open(lines, portraits, bg_texture)
	await talk_scene.closed
	dialogue_cursors.clear()
	if has_hooks and is_instance_valid(talk_scene):
		talk_scene.speaker_gate = Callable()
		talk_scene.speaker_sync = Callable()
		talk_scene.speaker_presenter = Callable()
	if bm != null and is_instance_valid(bm):
		bm.state = prev
