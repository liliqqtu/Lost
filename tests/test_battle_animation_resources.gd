extends "res://tests/test_case.gd"

const Actions = preload("res://scripts/battle_animation_actions.gd")
const ACTION_AUDIO := preload("res://scene/ui/battle_action_audio.gd")
const AUDIO_TRACKS := preload("res://data/battle_action_audio.tres")


const DIRECTORY := "res://data/battle_animation_tres/"
const DODGE_ENDINGS := {
	"Archer_M_frames.tres": [&"bow_dodge", "Bow_027.png", 5],
	"Garr_frames.tres": [&"axe_dodge_ranged", "Handaxe_010.png", 5],
	"Knight_F_frames.tres": [&"lance_dodge", "Lance_043.png", 7],
	"Swordmaster_M_frames.tres": [&"sword_dodge", "Sword_086.png", 3],
	"Bonewalker_frames.tres": [&"sword_dodge", "Sword_000.png", 7],
}
var _failures := 0
var _units: Array[Unit] = []

func _ready() -> void:
	_run()

func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		push_error(message)

func _unit(resource: String, type: int, cell: Vector2i, team: int) -> Unit:
	var unit := Unit.new()
	unit.unit_name = resource
	unit.battle_frames = load(DIRECTORY + resource + ".tres")
	unit.cell = cell
	unit.team = team
	unit.max_hp = 100
	unit.hp = 100
	var weapon := Weapon.new()
	weapon.weapon_type = type
	weapon.display_name = "火炎" if type == Weapon.WeaponType.ANIMA else "测试武器"
	unit.add_item(weapon)
	unit.equip_item(weapon)
	add_child(unit)
	_units.append(unit)
	return unit

func _run() -> void:
	var count := 0
	var voiced_actions := 0
	var static_actions := 0
	for name in AUDIO_TRACKS.get_animation_list():
		var animation := AUDIO_TRACKS.get_animation(name)
		_check(animation.get_track_count() == 1 and animation.track_get_type(0) == Animation.TYPE_AUDIO,
			"Shared action must contain an audio track: " + str(name))
		for key in animation.track_get_key_count(0):
			_check(animation.audio_track_get_key_stream(0, key) != null
				and animation.track_get_key_time(0, key) >= 0.0 and animation.track_get_key_time(0, key) < 1.0,
				"Invalid shared audio key: " + str(name))
	for file in DirAccess.get_files_at(DIRECTORY):
		if not file.ends_with(".tres"):
			continue
		count += 1
		var frames := load(DIRECTORY + file) as SpriteFrames
		if count % 10 == 0:
			print("Resource validation progress: ", count)
		await get_tree().process_frame
		_check(frames != null, "Cannot load " + file)
		if frames == null:
			continue
		if DODGE_ENDINGS.has(file):
			_check_dodge_ending(frames, file)
		for name in frames.get_animation_names():
			_check(frames.get_frame_count(name) > 0, file + "/" + name + " empty")
			for i in frames.get_frame_count(name):
				_check(frames.get_frame_texture(name, i) != null, file + "/" + name + " texture missing")
		if file == "Magic_frames.tres":
			continue
		_check(frames.get_meta("battle_animation_version", 0) == 1, file + " not normalized")
		var aliases: Dictionary = frames.get_meta("battle_animation_aliases", {})
		for alias in aliases:
			_check(frames.has_animation(aliases[alias]), file + " dangling alias " + alias)
		for name in frames.get_animation_names():
			var action := str(name)
			_check(not action.contains("_mode_"), file + " unnamed mode " + name)
			_check(not action.ends_with("_critical"), file + " noncanonical critical " + name)
			if action.contains("_idle"):
				_check(frames.get_animation_loop(name), file + " idle must loop")
			elif not action.contains("_dodge") and not action.begins_with("magic_loop") \
					and not action.begins_with("magic_end"):
				var track := ACTION_AUDIO.shared_track(name)
				_check(AUDIO_TRACKS.has_animation(String(track).get_file()), file + "/" + action + " has no audio profile")
				if frames.get_frame_count(name) >= 2:
					voiced_actions += 1
				else:
					static_actions += 1
		if frames.has_animation("magic_start"):
			_check(frames.has_animation("magic_idle"), file + " missing magic idle")
			_check(frames.has_animation("magic_end"), file + " missing magic end")
			_check(frames.has_animation("magic_loop"), file + " missing magic loop")
			_check(frames.get_animation_loop("magic_loop"), file + " casting must loop")
	print("Loaded and validated %d battle resources" % count)
	print("Action audio coverage: %d animated actions, %d single-frame actions" % [voiced_actions, static_actions])

	var ba = preload("res://scene/ui/battle_animation.tscn").instantiate()
	add_child(ba)
	await get_tree().process_frame
	var mercenary := _unit("Mercenary_M_frames", Weapon.WeaponType.SWORD, Vector2i(1, 1), 0)
	var target := _unit("Brigand_M_frames", Weapon.WeaponType.AXE, Vector2i(2, 1), 1)
	ba.player_anim.speed_scale = 30.0
	ba.enemy_anim.speed_scale = 30.0
	await ba.play(mercenary, target, [], "平原", "平原")
	_check(ba.player_anim.animation == &"sword_idle", "Mercenary intro must stand")
	var played: Array[StringName] = []
	var audio_played: Array[StringName] = []
	ba.player_anim.animation_changed.connect(func(): played.append(ba.player_anim.animation))
	ba.action_audio_player.animation_started.connect(func(track: StringName): audio_played.append(track))
	await ba.play_strike(mercenary, true, true, 3)
	_check(played.has(&"sword_crit"), "Critical action did not play")
	_check(ba.enemy_display_hp == 97, "Critical impact must apply once")
	_check(ba.player_anim.animation == &"sword_idle", "Critical must return to idle")
	_check(audio_played.has(&"Shared/sword_crit"), "Mercenary critical sound track did not start")
	played.clear()
	await ba.play_strike(mercenary, true, false, 2)
	_check(played.has(&"sword"), "Normal strike following critical must select sword")
	_check(not played.has(&"sword_crit"), "Normal strike inherited critical")
	_check(ba.enemy_display_hp == 95, "Second strike impact incorrect")
	_check(audio_played.has(&"Shared/sword"), "Mercenary normal sound track did not start")
	var dodged := [false]
	ba.enemy_anim.animation_changed.connect(func():
		if str(ba.enemy_anim.animation).contains("_dodge"):
			dodged[0] = true)
	await ba.play_strike(mercenary, false, false, 0)
	_check(dodged[0], "Miss must play defender dodge")
	_check(ba.enemy_display_hp == 95, "Miss changed HP")
	_check(ba.enemy_anim.animation == &"axe_idle", "Dodge must return to idle")
	_check(Actions.resolve(target.battle_frames, "axe_critical") == &"axe_crit",
		"Legacy critical alias no longer resolves")

	# Three-phase imported magic and hand-authored Isar both complete and return idle.
	for resource in ["Mage_M_frames", "Mage_Knight_F_frames", "Isar"]:
		var caster := _unit(resource, Weapon.WeaponType.ANIMA, Vector2i(0, 1), 0)
		await ba.play(caster, target, [], "平原", "平原")
		for critical in [false, true]:
			var before: int = ba.enemy_display_hp
			await ba.play_strike(caster, true, critical, 1)
			_check(ba.enemy_display_hp == before - 1, resource + " spell impact must apply once")
			_check(ba.player_anim.animation == &"magic_idle", resource + " must return to idle")
			_check(not ba.magic_anim.visible, resource + " spell remained visible")
	# Isar sword animations imported from [Sage-Base] play close/crit/ranged/miss/dodge cleanly.
	var isar_sword := _unit("Isar", Weapon.WeaponType.SWORD, Vector2i(1, 1), 0)
	await ba.play(isar_sword, target, [], "平原", "平原")
	_check(ba.player_anim.animation == &"sword_idle", "Isar with sword must idle with sword_idle")
	played.clear()
	await ba.play_strike(isar_sword, true, true, 3)
	_check(played.has(&"sword_crit"), "Isar sword critical did not play")
	_check(ba.player_anim.animation == &"sword_idle", "Isar sword crit must return to sword_idle")
	played.clear()
	await ba.play_strike(isar_sword, true, false, 2)
	_check(played.has(&"sword"), "Isar normal sword attack did not play")
	_check(ba.player_anim.animation == &"sword_idle", "Isar sword must return to sword_idle")
	_check(Actions.attack(isar_sword.battle_frames, isar_sword, true, false, false) == &"sword_miss",
		"Isar sword miss action missing")
	_check(Actions.attack(isar_sword.battle_frames, isar_sword, false, true, true) == &"sword_ranged",
		"Isar ranged sword action missing")
	_check(Actions.attack(isar_sword.battle_frames, isar_sword, true, true, true) == &"sword_ranged_crit",
		"Isar ranged sword crit action missing")
	_check(Actions.dodge(isar_sword.battle_frames, isar_sword, false) == &"sword_dodge"
		and Actions.dodge(isar_sword.battle_frames, isar_sword, true) == &"sword_dodge",
		"Isar sword dodge action missing")
	# Ranged selection is independent of damage type; legacy Te clips remain usable.
	var archer := _unit("Te", Weapon.WeaponType.BOW, Vector2i(0, 1), 0)
	_check(Actions.attack(archer.battle_frames, archer, true, true, true) == &"bow_crit",
		"Te ranged critical fallback broken")
	_check(Actions.attack(mercenary.battle_frames, mercenary, false, true, true) == &"sword_ranged",
		"Ranged sword action not selected")
	_check(audio_played.has(&"Shared/magic") and audio_played.has(&"Shared/magic_crit"),
		"Normal and critical casting must start their own audio tracks")

	# Te uses the same ranged projectile pipeline as the other archers.
	var method_tracks: Array[StringName] = []
	ba.anim_player.animation_started.connect(func(track: StringName): method_tracks.append(track))
	ba.player_anim.speed_scale = 1.0
	await ba.play(archer, target, [], "平原", "平原")
	var weapon_sfx := ba.get_node("WeaponSfx") as AudioStreamPlayer
	var bow_audio_started := [false]
	var observe_bow_audio := func():
		bow_audio_started[0] = bow_audio_started[0] or weapon_sfx.playing
	get_tree().process_frame.connect(observe_bow_audio)
	await ba.play_strike(archer, true, false, 2)
	get_tree().process_frame.disconnect(observe_bow_audio)
	_check(audio_played.has(&"Shared/bow") and bow_audio_started[0], "Bow SFX stream did not start")
	_check(not method_tracks.has(&"Te/bow") and ba.enemy_display_hp == 98, "Te ranged damage must follow projectile arrival")
	ba.player_anim.speed_scale = 30.0
	await _check_more_action_audio(ba, target, audio_played)
	await _check_brigand_throw(ba, target)

	for path in ["villager.tscn", "villager_f.tscn"]:
		var villager := (load("res://scene/character/units/npc/" + path) as PackedScene).instantiate() as Unit
		villager.cell = Vector2i(0, 1) if path == "villager_f.tscn" else Vector2i(1, 1)
		add_child(villager)
		_units.append(villager)
		await ba.play(target, villager, [], "平原", "平原")
		_check(villager.team == 2 and villager.inventory.is_empty() and villager.current_weapon == null,
			path + " must stay an unarmed green unit")
		_check(ba.player_anim.animation == &"unarmed_idle", path + " must stand unarmed")
		played.clear()
		await ba.play_strike(target, false, false, 0)
		_check(played.has(&"unarmed_dodge"), path + " must evade unarmed")
		_check(ba.player_anim.animation == &"unarmed_idle", path + " must return to unarmed idle")
	await ba.close()
	ba.free()
	for unit in _units:
		unit.free()
	print("Battle animation normalization and playback: ", "PASS" if _failures == 0 else "FAIL")
	quit(0 if _failures == 0 else 1)

## 抽查短闪避、远程闪避和已经回位的长动作，固定末帧素材与时长。
func _check_dodge_ending(frames: SpriteFrames, file: String) -> void:
	var expected: Array = DODGE_ENDINGS[file]
	var action: StringName = expected[0]
	var count: int = expected[2]
	var subject := "%s/%s" % [file, action]
	if not frames.has_animation(action) or frames.get_frame_count(action) != count:
		_check(false, subject + " 闪避帧数错误")
		return
	var tail := frames.get_frame_texture(action, count - 1)
	_check(tail != null and tail.resource_path.get_file() == expected[1]
		and is_equal_approx(frames.get_frame_duration(action, count - 1), 1.0)
		and not frames.get_animation_loop(action), subject + " 闪避收尾错误")


## 验证远近程、飞行职业、法杖与再动的动作音轨。
func _check_more_action_audio(ba: Node2D, target: Unit, audio_played: Array[StringName]) -> void:
	var fighter := _unit("Fighter_M_frames", Weapon.WeaponType.AXE, Vector2i(1, 1), 0)
	await ba.play(fighter, target, [], "平原", "平原")
	await ba.play_strike(fighter, true, false, 1)
	_check(audio_played.has(&"Shared/axe"), "Fighter uses the shared axe sound track")

	var soldier := _unit("Soldier_M_frames", Weapon.WeaponType.LANCE, Vector2i(0, 1), 0)
	await ba.play(soldier, target, [], "平原", "平原")
	await ba.play_strike(soldier, true, false, 1)
	_check(audio_played.has(&"Shared/lance_ranged"), "Ranged lance uses a throwing sound track")

	var pegasus := _unit("Pegasus_Knight_F_frames", Weapon.WeaponType.LANCE, Vector2i(1, 1), 0)
	pegasus.class_data = ClassData.new()
	pegasus.class_data.class_traits = [&"flier"]
	await ba.play(pegasus, target, [], "平原", "平原")
	await ba.play_strike(pegasus, true, true, 1)
	_check(audio_played.has(&"Shared/lance_crit_air"), "Pegasus critical uses a wingbeat sound track")

	var bishop := _unit("Bishop_M_frames", Weapon.WeaponType.STAFF, Vector2i(1, 1), 0)
	target.hp -= 3
	await ba.play_staff_heal(bishop, target, bishop.current_weapon, 2)
	_check(audio_played.has(&"Shared/staff") and ba.enemy_display_hp == target.hp + 2,
		"Staff uses its preparation track and resolves healing")
	target.hp = target.max_hp

	var dancer := _unit("Dancer_F_frames", Weapon.WeaponType.SWORD, Vector2i(1, 1), 0)
	await ba.play_dance_refresh(dancer, target, "再动")
	_check(audio_played.has(&"Shared/refresh"), "Dancer uses the refresh audio track")

func _check_brigand_throw(ba: Node2D, target: Unit) -> void:
	var brigand := _unit("Brigand_M_frames", Weapon.WeaponType.AXE, Vector2i(0, 1), 0)
	brigand.remove_item(brigand.current_weapon)
	var hand_axe := preload("res://data/items/fe8/hand_axe.tres").duplicate() as Weapon
	brigand.add_item(hand_axe)
	brigand.equip_item(hand_axe)
	await ba.play(brigand, target, [], "平原", "平原")
	var start_position: Vector2 = ba.player_anim.position
	var saw_release := [false]
	var sample_flight := func():
		var shot := ba.battlefield.get_node_or_null("ProjectileFlight/RangedProjectile") as AnimatedSprite2D
		if shot == null or not shot.visible:
			return
		saw_release[0] = saw_release[0] or (shot.animation == &"hand_axe"
			and ba.player_anim.animation == &"axe_ranged_crit"
			and ba.player_anim.frame == 6 and ba.enemy_display_hp == target.hp)
	get_tree().process_frame.connect(sample_flight)
	await ba.play_strike(brigand, true, true, 4)
	get_tree().process_frame.disconnect(sample_flight)
	_check(saw_release[0], "Brigand critical must spawn the axe on the release pose before resolving damage")
	_check(ba.enemy_display_hp == target.hp - 4 and ba.player_anim.position == start_position
		and ba.player_anim.animation == &"axe_idle", "Brigand must apply one impact and return to idle")
	await ba.play_strike(brigand, false, false, 0)
	_check(ba.enemy_display_hp == target.hp - 4, "A missed throw must leave HP unchanged")
	var returned := [false]
	var sample_return := func():
		returned[0] = returned[0] or (ba.visible and is_equal_approx(ba.battle_camera.position.x, -24.0))
	get_tree().process_frame.connect(sample_return)
	await ba.close()
	get_tree().process_frame.disconnect(sample_return)
	_check(returned[0] and is_zero_approx(ba.battle_camera.position.x),
		"A battle without a counter must return to the opening framing before closing")
