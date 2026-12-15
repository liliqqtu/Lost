class_name ActionCutsceneBattle
extends MapAction
const COMBAT_AUDIO := preload("res://scripts/combat_audio.gd")

## 剧情演出战动作：使用战斗特写或地图演出播放固定结果交战。
## 不消耗武器耐久、不结算经验，也不触发/消耗 Boss 首次交战台词记录。

@export var attacker_node_path: String = ""
@export var defender_node_path: String = ""
@export var strikes: Array[Dictionary] = []
@export var apply_damage := true

var attacker_unit: Unit
var defender_unit: Unit


func execute(ctx) -> void:
	var bm: BattleManager = ctx.battle_manager if ctx != null else null
	if bm == null:
		return
	var atk := _resolve_unit(ctx, attacker_unit, attacker_node_path)
	var def := _resolve_unit(ctx, defender_unit, defender_node_path)
	if atk == null or def == null or strikes.is_empty():
		return

	var prev_state := bm.state
	var full_scene: Node = bm.combat.get_full_scene() if bm.combat != null else null
	var sequence := _build_preview_sequence(bm, atk, def)
	bm.state = BattleManager.State.BATTLE_ANIM
	if bm.cursor != null:
		bm.cursor.set_process(false)
	var music := AudioManager.push_scoped_bgm(bm, COMBAT_AUDIO.battle_theme(atk, def))

	if full_scene != null:
		await full_scene.play(atk, def, sequence,
			Pathfinder.get_terrain_name(bm.tile_map, atk.cell),
			Pathfinder.get_terrain_name(bm.tile_map, def.cell))

	for entry in strikes:
		var quote: Variant = entry.get("before_dialogue", {})
		if quote is Dictionary and not quote.is_empty():
			var lines: Array = quote.get("lines", [])
			if not lines.is_empty():
				await bm.play_dialogue(lines, quote.get("portraits", {}), quote.get("bg"))
		var from_attacker: bool = entry.get("side", "attacker") == "attacker"
		var a := atk if from_attacker else def
		var d := def if from_attacker else atk
		var hit: bool = entry.get("hit", true)
		var crit: bool = entry.get("crit", false)
		var damage: int = int(entry.get("damage", 0)) if hit else 0
		if full_scene != null:
			await full_scene.play_strike(a, hit, crit, damage)
		elif bm.combat != null:
			await bm.combat.play_map_strike(a, d.global_position, d, hit, damage, crit)
		if apply_damage and hit and damage > 0:
			var floor_hp := 1 if entry.get("non_lethal", false) else 0
			var was_alive := d.hp > 0
			d.hp = maxi(d.hp - damage, floor_hp)
			d.update_hp_bar()
			if was_alive and d.hp == 0:
				COMBAT_AUDIO.play_defeat(d)

	if full_scene != null:
		await full_scene.close()
	AudioManager.pop_scoped_bgm(music)
	bm.state = prev_state
	if bm.cursor != null:
		bm.cursor.set_process(
			prev_state != BattleManager.State.ENEMY_TURN and prev_state != BattleManager.State.EVENT
		)


func _resolve_unit(ctx, direct: Unit, path: String) -> Unit:
	if is_instance_valid(direct):
		return direct
	if ctx != null and not path.is_empty():
		return ctx.get_node_or_null(path) as Unit
	return null


func _build_preview_sequence(bm: BattleManager, atk: Unit, def: Unit) -> Array[Dictionary]:
	var sequence: Array[Dictionary] = []
	for side in ["attacker", "defender"]:
		var first_entry := _first_strike_for_side(side)
		if first_entry.is_empty():
			continue
		var a := atk if side == "attacker" else def
		var d := def if side == "attacker" else atk
		var dmg := _resolve_preview_damage(bm, a, d, first_entry)
		var hit := int(first_entry.get("preview_hit",
			BattleCalculator.calculate_hit_rate(a, d, bm.tile_map, bm.units)))
		var crit := int(first_entry.get("preview_crit",
			BattleCalculator.calculate_crit_rate(a, d, bm.units)))
		sequence.append({
			"attacker": a, "defender": d, "weapon": a.current_weapon,
			"damage": dmg, "hit": hit, "crit": crit,
			"is_counter": side == "defender", "is_double": false,
		})
	return sequence


func _first_strike_for_side(side: String) -> Dictionary:
	for entry in strikes:
		if entry.get("side", "attacker") == side:
			return entry
	return {}


func _resolve_preview_damage(bm: BattleManager, a: Unit, d: Unit, entry: Dictionary) -> int:
	if entry.has("preview_damage"):
		return int(entry["preview_damage"])
	if entry.get("hit", true) and entry.has("damage"):
		return int(entry["damage"])
	return BattleCalculator.calculate_damage(a, d, bm.tile_map, bm.units)
