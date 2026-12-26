extends "res://tests/test_case.gd"

##阶段五 5A 验证脚本：战斗动画场景（标签填充 / 血条更新 / 未命中 / 击杀淡出 / 收尾）
##运行：通过 tests/test_suite.tscn；见 tests/README.md。

func _ready() -> void:
	_run()


func _run() -> void:
	var scene := preload("res://scene/ui/battle_animation.tscn").instantiate()
	add_child(scene)
	##-s 模式下 root 尚未进树，等一帧让 _ready（@onready 绑定）执行
	await get_tree().process_frame

	##造一对交战单位（带战斗动画帧与武器）
	var player := Unit.new()
	add_child(player)
	player.unit_name = "忒"
	player.team = 0
	player.cell = Vector2i(3, 3)
	player.battle_frames = preload("res://data/battle_animation_tres/Ranger_M_frames.tres")
	var sword := Weapon.new()
	sword.display_name = "铁剑"
	sword.weapon_type = Weapon.WeaponType.SWORD
	sword.might = 5
	sword.hit = 100
	player.current_weapon = sword

	var enemy := Unit.new()
	add_child(enemy)
	enemy.unit_name = "山贼"
	enemy.team = 1
	enemy.cell = Vector2i(4, 3)
	enemy.max_hp = 18
	enemy.hp = 18
	enemy.def_h = 2
	enemy.battle_frames = preload("res://data/battle_animation_tres/Brigand_M_frames.tres")
	var axe := Weapon.new()
	axe.display_name = "铁斧"
	axe.weapon_type = Weapon.WeaponType.AXE
	axe.might = 8
	axe.hit = 70
	axe.weight = 10
	enemy.current_weapon = axe

	var sequence := BattleCalculator.generate_battle_sequence(player, enemy, null)

	##加速动画播放，缩短测试耗时
	scene.player_anim.speed_scale = 20.0
	scene.enemy_anim.speed_scale = 20.0

	await scene.play(player, enemy, sequence, "平原", "森林")

	##--- 断言：标签填充（数值全部来自战斗序列，不重算） ---
	var p_strike := {}
	var e_strike := {}
	for strike in sequence:
		if strike["attacker"] == player and p_strike.is_empty():
			p_strike = strike
		if strike["attacker"] == enemy and e_strike.is_empty():
			e_strike = strike

	print("--- 标签填充 ---")
	assert(scene.player_unit == player)
	assert(scene.enemy_unit == enemy)
	assert(scene.player_name_label.text == "忒")
	assert(scene.enemy_name_label.text == "山贼")
	assert(scene.player_weapon_name_label.text == "铁剑 40/40")
	assert(scene.enemy_weapon_name_label.text == "铁斧 40/40")
	assert(scene.player_hit_label.text == str(p_strike["hit"]))
	assert(scene.player_dmg_label.text == str(p_strike["damage"]))
	assert(scene.enemy_hit_label.text == str(e_strike["hit"]))
	assert(scene.enemy_hp_label.text == "18")
	assert(scene.player_health_bar.max_value == player.max_hp)
	assert(scene.enemy_health_bar.value == 18)
	print("标签/血条 OK")

##--- 命中：命中帧 on_impact 即时扣血（画面血条同步） ---
	var hit_path := AudioCatalog.path_for(AudioCatalog.SE_HIT)
	AudioManager._last_se_sec.erase(hit_path)
	var sparks_on_enemy := [0]
	var sample_enemy_hit := func(_hp: float):
		var sparks: Node2D = scene.battlefield.get_node_or_null("HitSparks")
		if sparks != null and sparks.position == scene.enemy_hit_anchor.position:
			sparks_on_enemy[0] = sparks.get_child_count()
	scene.enemy_health_bar.value_changed.connect(sample_enemy_hit)
	await scene.play_strike(player, true, false, p_strike["damage"])
	scene.enemy_health_bar.value_changed.disconnect(sample_enemy_hit)
	assert(AudioManager._last_se_sec.has(hit_path))
	assert(scene.enemy_display_hp == 18 - p_strike["damage"])
	assert(scene.enemy_hp_label.text == str(18 - p_strike["damage"]))
	assert(sparks_on_enemy[0] == 6, "白色短芒应出现在受击的左侧角色周围")
	print("命中扣血 OK（18 -> %d）" % scene.enemy_display_hp)

	##--- 未命中：不动血量 ---
	var miss_path := AudioCatalog.path_for(AudioCatalog.SE_MISS)
	AudioManager._last_se_sec.erase(miss_path)
	var miss_fx_seen := [false]
	var sample_miss := func():
		if scene.battlefield.position != Vector2.ZERO or scene.battlefield.has_node("HitSparks"):
			miss_fx_seen[0] = true
	get_tree().process_frame.connect(sample_miss)
	await scene.play_strike(enemy, false, false, 0)
	get_tree().process_frame.disconnect(sample_miss)
	assert(AudioManager._last_se_sec.has(miss_path))
	assert(scene.player_display_hp == player.hp)
	assert(not miss_fx_seen[0], "未命中时不应震动或产生白色短芒")
	print("未命中不掉血、不震动、不产生白色短芒 OK")

	await _check_brigand_strikes(scene, enemy)

	# 战斗特写中的日耀恢复要同步血条和数字，两侧共用同一接口。
	player.hp -= 3
	await scene.show_skill_activation(player, preload("res://data/skills/sol.tres"))
	await scene.show_skill_recovery(player, 2)
	assert(scene.player_display_hp == player.hp and scene.player_health_bar.value == player.hp)
	assert(scene.player_hp_label.text == str(player.hp))

	##--- 击杀：血量归零防御方淡出 ---
	await scene.play_strike(player, true, false, 999)
	assert(scene.enemy_display_hp == 0)
	assert(scene.enemy_anim.modulate.a == 0.0)
	print("击杀淡出 OK")

	##--- 收尾：整场淡出隐藏 ---
	var exp_path := AudioCatalog.path_for(AudioCatalog.SE_EXP_TICK)
	AudioManager._last_se_sec.erase(exp_path)
	await scene.show_exp(33, 38)
	assert(AudioManager._last_se_sec.has(exp_path))
	assert(scene.fx._exp_box.z_index > scene.magic_anim.z_index, "经验条图层应高于战斗特效节点")
	var old_scale := Engine.time_scale
	Engine.time_scale = 16.0
	await scene.show_level_up(player, {"hp": 1})
	Engine.time_scale = old_scale
	assert(scene.fx._grade_up.z_index > scene.magic_anim.z_index and scene.fx._grade_up.z_index > 1, "升级面板图层应高于战斗角色与特效")
	await scene.close()
	assert(scene.visible == false)
	print("收尾隐藏 OK")

	var transporter: Unit = preload("res://scene/character/units/enemy/transporter.tscn").instantiate()
	transporter.cell = Vector2i(4, 3)
	add_child(transporter)
	assert(transporter.current_weapon == null)
	await scene.play(player, transporter, [], "平原", "平原")
	assert(scene.enemy_anim.animation == &"unarmed_idle")
	var poses: Array[StringName] = []
	scene.enemy_anim.animation_changed.connect(func(): poses.append(scene.enemy_anim.animation))
	await scene.play_strike(player, true, false, 1)
	assert(scene.enemy_display_hp == transporter.hp - 1)
	assert(scene.enemy_anim.animation == &"unarmed_idle")
	await scene.play_strike(player, false, false, 0)
	assert(poses.has(&"unarmed_dodge"))
	assert(scene.enemy_anim.animation == &"unarmed_idle")
	transporter.rank_sword = Weapon.WeaponRank.E
	var equipped_sword := sword.duplicate() as Weapon
	assert(transporter.add_item(equipped_sword) and transporter.equip_item(equipped_sword))
	await scene.play(player, transporter, [], "平原", "平原")
	assert(scene.enemy_anim.animation == &"sword_idle")
	await scene.close()
	transporter.free()
	print("运输马车空手待机、受击、回避与装备切换 OK")

	await _check_general_armor_palette(scene, player, enemy, axe)

	print("=== test_battle_animation 全部通过 ===")
	player.free()
	enemy.free()
	scene.free()
	quit()

func _check_general_armor_palette(scene: Node2D, player: Unit, brigand: Unit, axe: Weapon) -> void:
	var general: Unit = preload("res://scene/character/units/enemy/general_m.tscn").instantiate()
	general.cell = brigand.cell
	general.rank_axe = Weapon.WeaponRank.E
	add_child(general)
	var weapon := axe.duplicate() as Weapon
	assert(general.add_item(weapon) and general.equip_item(weapon))
	await scene.play(player, general, [], "平原", "平原")
	var material := scene.enemy_anim.material as ShaderMaterial
	assert(scene.enemy_anim.animation == &"axe_idle")
	assert(material.get_shader_parameter("team") == 1)
	var general_colors: PackedVector4Array = material.get_shader_parameter("team_colors")
	assert(Vector3(general_colors[0].x, general_colors[0].y, general_colors[0].z).is_equal_approx(Vector3(64, 88, 160) / 255.0))
	await scene.play(player, brigand, [], "平原", "平原")
	assert(material.get_shader_parameter("team_colors") != general_colors, "重甲配色不能保留到下一位敌人")
	await scene.close()
	general.free()


func _check_brigand_strikes(scene: Node2D, brigand: Unit) -> void:
	var contacts: Array[int] = []
	var contact_offsets: Array[Vector2] = []
	var spark_counts: Array[int] = []
	var spark_sizes: Array[Vector2] = []
	var sparks_from_anchor := [false]
	var battlefield: Node2D = scene.battlefield
	var hit_anchor: Marker2D = scene.player_hit_anchor
	var previous_scale := hit_anchor.scale
	hit_anchor.scale = Vector2(3, 3)
	var record_contact := func(_hp: float):
		contacts.append(scene.enemy_anim.frame)
		contact_offsets.append(battlefield.position)
		var sparks := battlefield.get_node_or_null("HitSparks") as Node2D
		if sparks != null and sparks.get_child_count() > 0:
			spark_counts.append(sparks.get_child_count())
			var spark := sparks.get_child(0) as Polygon2D
			sparks_from_anchor[0] = sparks.position == hit_anchor.position and spark.position == Vector2.ZERO \
				and spark.scale.is_equal_approx(hit_anchor.scale) and sparks.scale == Vector2.ONE
			var bounds := Rect2(spark.polygon[0], Vector2.ZERO)
			for vertex in spark.polygon:
				bounds = bounds.expand(vertex)
			spark_sizes.append(bounds.size)
	scene.player_health_bar.value_changed.connect(record_contact)
	var audio := scene.get_node("ActionSfx") as AudioStreamPlayer
	var previous_speed: float = scene.enemy_anim.speed_scale
	scene.enemy_anim.speed_scale = 1.0

	for critical: bool in [false, true, false]:
		contacts.clear()
		contact_offsets.clear()
		spark_counts.clear()
		sparks_from_anchor[0] = false
		var previous_hp: int = scene.player_display_hp
		var sound_track := &"Brigand_M/axe_crit_sfx" if critical else &"Brigand_M/axe_sfx"
		var sound_started := [false]
		var sparks_scattering := [false]
		var check_reaction := func():
			if scene.anim_player.current_animation == sound_track and audio.playing:
				sound_started[0] = true
			var sparks := battlefield.get_node_or_null("HitSparks") as Node2D
			if sparks != null and sparks.modulate.a < 1.0:
				var spark := sparks.get_child(0) as Node2D
				sparks_scattering[0] = sparks_scattering[0] or spark.position.length() > 20.0
		get_tree().process_frame.connect(check_reaction)
		await scene.play_strike(brigand, true, critical, 1)
		get_tree().process_frame.disconnect(check_reaction)
		assert(contacts == [22 if critical else 12], "山贼每击应在接触帧显示一次扣血")
		assert(contact_offsets.size() == 1 and contact_offsets[0] != Vector2.ZERO, "屏震应在命中帧开始")
		assert(spark_counts == [6], "命中帧应在防守方周围产生六道白色短芒")
		assert(sparks_from_anchor[0], "锚点放大时白芒应从受击点射出，轨迹保持原始比例")
		assert(sparks_scattering[0], "白色短芒应向外散开并淡出")
		assert(not battlefield.has_node("HitSparks"), "淡出后应清理白色短芒")
		assert(battlefield.position == Vector2.ZERO, "打击结束后战斗画面应复位")
		assert(scene.player_display_hp == previous_hp - 1)
		assert(sound_started[0], "山贼动作的音频轨道没有开始播放")
		assert(scene.enemy_anim.animation == &"axe_idle")
		assert(not audio.playing, "动作音效在回到待机后仍在播放")

	assert(spark_sizes.size() == 3 and spark_sizes[0] == spark_sizes[2])
	assert(spark_sizes[1].x > spark_sizes[0].x and spark_sizes[1].y > spark_sizes[0].y, "必杀白芒应比普攻更长、更宽")
	hit_anchor.scale = previous_scale
	scene.enemy_anim.speed_scale = previous_speed
	scene.player_health_bar.value_changed.disconnect(record_contact)
	print("山贼普攻、必杀、再普攻的接触帧、音轨、屏震和白色短芒 OK")
