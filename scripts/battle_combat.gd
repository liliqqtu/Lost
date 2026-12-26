class_name BattleCombat
extends RefCounted

const UI := preload("res://scene/ui/skin/pixel_ui.gd")

const MAP_FX := preload("res://scripts/map_combat_fx.gd")
const COMBAT_AUDIO := preload("res://scripts/combat_audio.gd")
const SWORD_GUARD := preload("res://scripts/battle_sword_guard.gd")

##战斗结算执行（自 battle_manager.gd 分包）：
##读取战斗序列逐次掷骰结算（命中 -> 必杀 -> 伤害），阶段五 5A 结算期间切入战斗动画场景，
##打击节奏复用同一份序列数据（与预览同源，禁止重算）；每击的动画播放完毕后才对地图单位结算伤害；
##每次打击（含未命中、反击、追击）消耗攻击方武器 1 点耐久，归零武器损坏（GBA 行为）。
##升级系统：玩家单位命中结算武器经验，战后按 FE8 公式结算角色经验（exp_box/grade_up 演出）。

var bm: BattleManager
##战斗动画场景（阶段五 5A）
var battle_scene: Node = null
var battle_scene_factory: Callable

func get_full_scene() -> Node:
	if Global.map_battle_enabled:
		return null
	if battle_scene == null and battle_scene_factory.is_valid():
		var factory := battle_scene_factory
		battle_scene_factory = Callable()
		battle_scene = factory.call() as Node
	if battle_scene != null and bm != null and bm.weather_source != null and battle_scene.has_method("set_weather_source"):
		battle_scene.set_weather_source(bm.weather_source)
	return battle_scene

func play_map_strike(attacker: Unit, target_position: Vector2, target: Unit, hit: bool, damage: int, critical := false) -> void:
	if bm.tile_map == null or not bm.tile_map.is_inside_tree() or not attacker.is_inside_tree():
		return
	var prior_focus := bm.cutscene_focus
	bm.cutscene_focus = attacker
	await MAP_FX.strike(bm.tile_map, attacker, target_position, target, hit, damage, critical)
	bm.cutscene_focus = prior_focus

func play_wall_collapse(wall: Interactable) -> void:
	var tile_map := bm.tile_map
	await MAP_FX.collapse(tile_map, tile_map.to_global(tile_map.map_to_local(wall.cell)))

func play_map_text(unit: Unit, caption: String, color: Color) -> void:
	if bm.tile_map == null or not bm.tile_map.is_inside_tree() or not unit.is_inside_tree():
		return
	var prior_focus := bm.cutscene_focus
	bm.cutscene_focus = unit
	await MAP_FX.float_text(bm.tile_map, unit.global_position + Vector2(8, 0), caption, color)
	bm.cutscene_focus = prior_focus


##执行攻击：读取战斗序列，逐次掷骰结算（命中 -> 必杀 -> 伤害）
##units 传入以结算支援加成（支援对象 3 格内，5G）
func execute_attack(attacker: Unit, defender: Unit) -> void:
	var sequence := BattleCalculator.generate_battle_sequence(attacker, defender, bm.tile_map, bm.units)

	if sequence.is_empty():
		return

	print("=== 战斗开始 ===")
	print("攻击方: %s, 防御方: %s" % [attacker.unit_name, defender.unit_name])

	var prev_state := bm.state
	var full_scene := get_full_scene()
	bm.state = BattleManager.State.BATTLE_ANIM
	bm.cursor.set_process(false)
	var music := AudioManager.push_scoped_bgm(bm, COMBAT_AUDIO.battle_theme(attacker, defender))

	##开场：填充战斗画面标签/动画/地形背景
	if full_scene != null:
		await full_scene.play(attacker, defender, sequence,
				Pathfinder.get_terrain_name(bm.tile_map, attacker.cell),
				Pathfinder.get_terrain_name(bm.tile_map, defender.cell))

	##Boss 首次交战对话（圣魔机制：切入战斗特写后、打击动作前弹出专属对话）
	if bm.has_method("get_boss_battle_dialogue"):
		var boss_quote: Dictionary = bm.get_boss_battle_dialogue(attacker, defender)
		if not boss_quote.is_empty() and boss_quote.has("lines") and not boss_quote["lines"].is_empty():
			await bm.play_dialogue(boss_quote["lines"], boss_quote.get("portraits", {}))

	##经验统计（升级系统）：参战双方记录 是否造成伤害/是否击杀，战后结算（只有玩家方真正获得）
	var exp_stats := {
		attacker: {"damage": false, "kill": false},
		defender: {"damage": false, "kill": false},
	}
	var defeated_id: StringName
	var pending_drops: Array[Dictionary] = []
	var consumed_hold_string := false
	var sword_guard := SWORD_GUARD.new(attacker)

	for strike in sequence:
		var a: Unit = strike["attacker"]
		var d: Unit = strike["defender"]
		if not BattleCalculator.can_attack(a, d) or a.current_weapon != strike.weapon:
			continue
		if not consumed_hold_string and not bool(strike.get("is_counter", false)) and not bool(strike.get("is_double", false)) \
				and BattleCalculator.is_hold_string_ready(a, strike.get("weapon")):
			consumed_hold_string = true
			if bm.tactical_skills != null:
				bm.tactical_skills.consume_hold_string(a)
		await _resolve_strike(a, d, strike, exp_stats[a], full_scene, sword_guard)

		if d.hp <= 0:
			exp_stats[a]["kill"] = true
			if d.team == 1 and d.drop_last_item and not d.inventory.is_empty():
				var drop_item := (d.inventory.back() as Item).duplicate() as Item
				if drop_item != null:
					pending_drops.append({"receiver": a, "item": drop_item})
			if d.is_boss and bm.has_method("get_boss_defeat_dialogue"):
				var defeat_quote: Dictionary = bm.get_boss_defeat_dialogue(d, a)
				if not defeat_quote.is_empty() and defeat_quote.has("lines") and not defeat_quote["lines"].is_empty():
					await bm.play_dialogue(defeat_quote["lines"], defeat_quote.get("portraits", {}))
			var captured: bool = bm.chapter_rules != null and bm.chapter_rules.captures(d)
			if not captured:
				COMBAT_AUDIO.play_defeat(d)
				if d.is_boss and full_scene != null and full_scene.has_method("play_boss_defeat_fx"):
					await full_scene.play_boss_defeat_fx(d)
				if full_scene == null and d.is_inside_tree():
					var fade := d.create_tween()
					fade.tween_property(d, "modulate:a", 0.0, 0.22)
					await fade.finished
			defeated_id = d.unit_id
			bm.remove_unit(d)
			print("%s 被击败！" % d.unit_name)
			break

	##战后经验/升级演出（战斗画面淡出前，经验条与升级面板覆盖在战斗画面上）
	await _settle_exp(attacker, defender, exp_stats)

	##收尾：淡出战斗画面回地图
	if full_scene != null:
		await full_scene.close()
	AudioManager.pop_scoped_bgm(music)
	for drop_entry in pending_drops:
		await _deliver_drop(drop_entry.receiver, drop_entry.item)
	if bm.chapter_rules != null and defeated_id != &"":
		await bm.chapter_rules.after_defeat(defeated_id)
	if bm.chapter_rules != null:
		var safe_a: Unit = attacker if is_instance_valid(attacker) and not attacker.is_queued_for_deletion() else null
		var safe_d: Unit = defender if is_instance_valid(defender) and not defender.is_queued_for_deletion() else null
		await bm.chapter_rules.after_combat(safe_a, safe_d)

	bm.state = prev_state
	bm.cursor.set_process(prev_state != BattleManager.State.ENEMY_TURN)


func _deliver_drop(receiver: Unit, item: Item) -> void:
	if item == null:
		return
	var delivered := false
	var sent_to_convoy := false
	if is_instance_valid(receiver) and receiver.team == 0:
		delivered = receiver.add_item(item)
	if not delivered:
		sent_to_convoy = ConvoyStore.add(item)
		delivered = sent_to_convoy
	if delivered:
		var suffix := "（已送入运输队）" if sent_to_convoy else ""
		await bm.open_dialogue("", ["获得了%s！%s" % [item.display_name, suffix]], AudioCatalog.UI_ITEM_GET)

## 先掷命中，再按生效特技顺序各掷一次。成功后只执行该特技。
func _roll_strike_skill(unit: Unit) -> Skill:
	var skl := unit.get_effective_skl(bm.units)
	for skill in unit.get_all_active_skills():
		if skill.strike_effect != Skill.StrikeEffect.NONE and randi_range(1, 100) <= skill.strike_chance(skl):
			return skill
	return null

func _resolve_strike(attacker: Unit, defender: Unit, strike: Dictionary, stats: Dictionary, full_scene: Node,
		sword_guard: SWORD_GUARD = null) -> void:
	var weapon: Weapon = strike.weapon
	var hit: bool = randi_range(1, 100) <= strike.hit
	if hit and sword_guard != null:
		sword_guard.record_hit(attacker, weapon)
	var skill := _roll_strike_skill(attacker) if hit else null
	var effect := skill.strike_effect if skill != null else Skill.StrikeEffect.NONE
	if skill != null:
		AudioManager.play_se(AudioCatalog.SE_SKILL)
		print("%s 发动【%s】" % [attacker.unit_name, skill.display_name])
		if full_scene != null and full_scene.has_method("show_skill_activation"):
			await full_scene.show_skill_activation(attacker, skill)
		else:
			await play_map_text(attacker, skill.display_name, UI.PACK.colors.skill)

	var strikes := 5 if effect == Skill.StrikeEffect.ASTRA else 1
	var bulwark_guard: Unit = bm.tactical_skills.consume_bulwark_guard(attacker, defender) if (hit and bm.tactical_skills != null) else null
	for i in strikes:
		if attacker.current_weapon != weapon or defender.hp <= 0:
			break
		if i == 0 and bulwark_guard != null:
			await _resolve_bulwark_hit(attacker, defender, bulwark_guard, weapon, effect, strike, stats, full_scene)
			bulwark_guard = null
			continue
		var critical := false
		var damage := 0
		if hit:
			match effect:
				Skill.StrikeEffect.LETHALITY:
					damage = defender.hp
				Skill.StrikeEffect.ASTRA:
					damage = floori(strike.damage * 0.5)
				_:
					critical = randi_range(1, 100) <= strike.crit
					damage = strike.damage * (3 if critical else 1)
			damage = BattleCalculator.limit_protected_damage(weapon, defender, damage)
			if sword_guard != null:
				var guard_skill := sword_guard.consume_counter_guard(attacker, defender)
				if guard_skill != null:
					damage = maxi(0, damage - SWORD_GUARD.DAMAGE_REDUCTION)
					AudioManager.play_se(AudioCatalog.SE_SKILL)
					if full_scene != null and full_scene.has_method("show_skill_activation"):
						await full_scene.show_skill_activation(defender, guard_skill)
					else:
						await play_map_text(defender, guard_skill.display_name, UI.PACK.colors.guard)
			if bm.tactical_skills != null:
				var hold_pass: Skill = bm.tactical_skills.consume_hold_pass(attacker, defender, weapon)
				if hold_pass != null:
					damage = maxi(damage - 4, 0)
					AudioManager.play_se(AudioCatalog.SE_SKILL)
					if full_scene != null and full_scene.has_method("show_skill_activation"):
						await full_scene.show_skill_activation(defender, hold_pass)
					else:
						await play_map_text(defender, hold_pass.display_name, UI.PACK.colors.guard)
		if full_scene != null:
			await full_scene.play_strike(attacker, hit, critical, damage)
		else:
			await play_map_strike(attacker, defender.global_position, defender, hit, damage, critical)
		_consume_weapon(attacker)
		if hit:
			var actual_damage := mini(defender.hp, damage)
			_apply_damage(defender, actual_damage)
			stats["damage"] = stats["damage"] or actual_damage > 0
			if bm.chapter_rules != null:
				bm.chapter_rules.record_combat_hit(attacker, defender, weapon)
			if attacker.team == 0:
				attacker.gain_weapon_exp(weapon)
			if effect == Skill.StrikeEffect.SOL:
				await _apply_sol(attacker, actual_damage, full_scene)
			print("%s 命中：伤害 %d（%d/%d）" % [attacker.unit_name, actual_damage, defender.hp, defender.max_hp])
		else:
			print("%s 未命中（命中 %d%%）" % [attacker.unit_name, strike.hit])


func _resolve_bulwark_hit(attacker: Unit, defender: Unit, guard: Unit, weapon: Weapon, effect: Skill.StrikeEffect, strike: Dictionary, stats: Dictionary, full_scene: Node) -> void:
	var critical := false
	var base_dmg := BattleCalculator.calculate_damage(attacker, guard, bm.tile_map, bm.units)
	var damage := 0
	match effect:
		Skill.StrikeEffect.LETHALITY:
			damage = guard.hp
		Skill.StrikeEffect.ASTRA:
			damage = floori(base_dmg * 0.5)
		_:
			critical = randi_range(1, 100) <= strike.crit
			damage = base_dmg * (3 if critical else 1)
	damage = BattleCalculator.limit_protected_damage(weapon, guard, damage)
	if full_scene != null:
		await full_scene.play_strike(attacker, false, false, 0)
	else:
		await play_map_text(guard, "稳阵", UI.PACK.colors.guard)
		await play_map_strike(attacker, guard.global_position, guard, true, damage, critical)
	_consume_weapon(attacker)
	var actual_damage := mini(guard.hp, damage)
	_apply_damage(guard, actual_damage)
	stats["damage"] = stats["damage"] or actual_damage > 0
	if attacker.team == 0:
		attacker.gain_weapon_exp(weapon)
	if effect == Skill.StrikeEffect.SOL:
		await _apply_sol(attacker, actual_damage, full_scene)
	print("%s 发动【稳阵】替 %s 承受伤害 %d（%d/%d）" % [guard.unit_name, defender.unit_name, actual_damage, guard.hp, guard.max_hp])
	if guard.hp <= 0:
		COMBAT_AUDIO.play_defeat(guard)
		if full_scene == null and guard.is_inside_tree():
			var fade := guard.create_tween()
			fade.tween_property(guard, "modulate:a", 0.0, 0.22)
			await fade.finished
		bm.remove_unit(guard)

func _apply_sol(attacker: Unit, actual_damage: int, full_scene: Node) -> void:
	var healing := mini(maxi(attacker.max_hp - attacker.hp, 0), actual_damage)
	if healing <= 0:
		return
	attacker.hp += healing
	attacker.update_hp_bar()
	AudioManager.play_se(AudioCatalog.SE_HP_RECOVERY)
	if full_scene != null and full_scene.has_method("show_skill_recovery"):
		await full_scene.show_skill_recovery(attacker, healing)
	else:
		await play_map_text(attacker, "+%d" % healing, UI.PACK.colors.heal)

##"""战后经验结算（升级系统）：参战的玩家单位（team 0）按 FE8 公式获得经验
##经验条逐段填充：填满 100 → grade_up 升级加点动画 → 继续填余下经验（可连升多级）
##阵亡单位不结算（已被 remove_unit 释放，is_instance_valid 先验活再取属性，
##否则报 Invalid access to property 'team' on previously freed）；满级（Unit.LEVEL_CAP）不再获得经验
##武器经验已在战斗循环中按命中结算（Unit.gain_weapon_exp），不在此处理"""
func _settle_exp(attacker: Unit, defender: Unit, stats: Dictionary) -> void:
	for unit in [attacker, defender]:
		if not is_instance_valid(unit) or unit.team != 0 or unit.hp <= 0 or unit.lv >= Unit.LEVEL_CAP:
			continue
		var other := defender if unit == attacker else attacker
		var s: Dictionary = stats[unit]
		var gain := BattleCalculator.calculate_exp_gain(unit, other, s["damage"], s["kill"])
		if gain <= 0:
			continue
		print("%s 获得 %d 经验" % [unit.unit_name, gain])
		await award_exp(unit, gain)


func award_exp(unit: Unit, gain: int) -> void:
	var full_scene := get_full_scene()
	if Global.map_battle_enabled and gain > 0 and unit.lv < Unit.LEVEL_CAP:
		AudioManager.play_se(AudioCatalog.SE_EXP_TICK, 0.0, 0.09, -12.0)
		await play_map_text(unit, "EXP +%d" % gain, UI.PACK.colors.experience)
	var remaining := gain
	while remaining > 0 and unit.lv < Unit.LEVEL_CAP:
		var old_exp := unit.exp as int
		var step := mini(100 - old_exp, remaining)
		unit.gain_exp(step)
		remaining -= step
		if full_scene != null:
			await full_scene.show_exp(old_exp, unit.exp)
		if unit.exp >= 100:
			var gains := BattleCalculator.roll_level_up(unit)
			unit.level_up(gains)
			print("%s 升级！Lv%d 加点：%s" % [unit.unit_name, unit.lv, str(gains)])
			if full_scene != null:
				await full_scene.show_level_up(unit, gains)
			elif Global.map_battle_enabled:
				AudioManager.play_se(AudioCatalog.SE_LEVEL_UP)
				await play_map_text(unit, "升级 Lv.%d" % unit.lv, UI.PACK.colors.experience)


##消耗攻击方武器耐久（每次打击后调）；归零由 Unit.consume_weapon_durability 内部负责移除背包并卸装
func _consume_weapon(unit: Unit) -> void:
	COMBAT_AUDIO.consume_weapon(unit)


##对单位造成伤害
func _apply_damage(unit: Unit, damage: int) -> void:
	unit.hp = max(unit.hp - damage, 0)
	unit.update_hp_bar()
