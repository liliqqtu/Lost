extends "res://tests/content/test_campaign_integration.gd"

## P2-02: compile via prepare_convoy_regression.py. One blue unit with a full
## bag receives a turn-one reward. Exercise real action menu and ConvoyPanel
## input, not direct inventory manipulation; verify disk and chapter transition.
const CONVOY_PACK := "p61_convoy_regression"
const REWARD_CH1 := "first_watch"
const REWARD_CH2 := "second_watch"


func _new_controller() -> bool:
	var scene := load(CAMPAIGN) as PackedScene
	if not check(scene != null, "authored campaign scene loads"):
		return false
	controller = scene.instantiate()
	controller.pack_id = CONVOY_PACK
	controller.storage_root = storage_root
	controller.automated_test = true
	add_child(controller)
	return await _wait_until(func(): return controller.state == "title")


func _open_convoy_from_action() -> bool:
	var bm := _bm()
	if bm.state != BattleManager.State.ACTION_MENU:
		return false
	var menu = bm.commands.action_menu
	# Navigate visible menu rather than invoking hidden command indices.
	for i in 20:
		if menu.get_selected_text() == "运输队":
			_press(bm, &"yes")
			return bm.state == BattleManager.State.CONVOY and bm.commands.convoy_panel.visible
		_press(bm, &"ui_down")
	return false


func _convoy_signature() -> Array:
	var items: Array = []
	for item: Item in ConvoyStore.items:
		items.append([String(item.item_id), int(item.durability) if "durability" in item else -1])
	return items


func _exercise() -> bool:
	if not check(await _new_controller() and _title_button("新游戏"), "new authored reward fixture starts") or not check(await _wait_until(func(): return _playing(REWARD_CH1), 4200), "chapter one reaches native cursor"):
		return false
	var actor := _actor("lin_1")
	var bm := _bm()
	if not check(bm.units.size() == 2 and actor != null and actor.inventory.size() == Unit.BAG_LIMIT and ConvoyStore.get_current_items() == 1 and _level().event_status.watch_reinforcement == "completed", "turn-one full-bag reward completed with one blue unit and one convoy item"):
		return false
	var reward: Item = ConvoyStore.items[0]
	if not check(await _native_move(actor, actor.cell), "native movement opens action menu"):
		return false
	if not check(_open_convoy_from_action(), "visible native transport command available to authored blue unit"):
		return false
	var panel: ConvoyPanel = bm.commands.convoy_panel
	var before := _weapon_state(actor)
	_press(bm, &"yes") # Take; category starts at swords.
	_press(bm, &"yes") # Full bag: must fail without removing reward.
	check(panel._phase == ConvoyPanel.Phase.TAKE and _weapon_state(actor) == before and ConvoyStore.items.size() == 1 and ConvoyStore.items[0] == reward, "taking reward with full bag leaves both stores unchanged")
	_press(bm, &"no")
	_press(bm, &"ui_right")
	_press(bm, &"yes") # Deposit.
	_press(bm, &"ui_down") # Medicine, not equipped sword.
	var deposit: Item = actor.inventory[1]
	var equipped := actor.current_weapon
	_press(bm, &"yes")
	check(actor.inventory.size() == 4 and ConvoyStore.items.size() == 2 and ConvoyStore.items.has(deposit) and actor.current_weapon == equipped, "native deposit frees exactly one slot and keeps equipment")
	_press(bm, &"no")
	_press(bm, &"ui_left")
	_press(bm, &"yes")
	_press(bm, &"yes") # Take the original reward (sword category).
	if not check(actor.inventory.size() == 5 and actor.inventory.has(reward) and not ConvoyStore.items.has(reward) and ConvoyStore.items == [deposit], "native Take retrieves the actual reward; deposited item remains"):
		return false
	_press(bm, &"no")
	_press(bm, &"no")
	check(bm.state == BattleManager.State.ACTION_MENU and not panel.visible and not actor.has_acted, "transport returns to action menu without spending turn")
	_press(bm, &"no")
	_press(bm, &"no")
	if not check(_cursor_ready(), "return to stable native cursor"):
		return false
	var bag_before := _weapon_state(actor)
	var convoy_before := _convoy_signature()
	if not check(_map_menu_index(1), "native map Save invoked") or not check(await _wait_until(func(): return _cursor_ready()), "save notice closes"):
		return false
	if not await _restart_and_continue(REWARD_CH1):
		return false
	actor = _actor("lin_1")
	if not check(_weapon_state(actor) == bag_before and _convoy_signature() == convoy_before, "fresh Continue preserves rewarded bag, equipment and convoy exactly"):
		return false
	if not check(await _end_turn() and controller.state == "chapter_complete", "one completed native enemy round advances survive chapter"):
		return false
	if not check(_title_button("下一章") and await _wait_until(func(): return _playing(REWARD_CH2), 4200), "chapter two opens from native chapter-complete menu"):
		return false
	actor = _actor("lin_1")
	if not check(actor.inventory.size() == 5 and _convoy_signature() == convoy_before and str(actor.inventory.back().item_id) == str(reward.item_id), "retrieved reward and deposited convoy item carry into next chapter"):
		return false
	if not check(await _native_move(actor, actor.cell) and _open_convoy_from_action(), "continued chapter still offers shared convoy"):
		return false
	# Isolate the legacy policy and command/team guard on the test instance,
	# restoring the runtime state before passing input back to the native panel.
	bm = _bm()
	bm.shared_convoy_access = false
	check(not actor.has_convoy and not bm.commands._can_access_convoy(), "unit without native convoy flag remains ineligible when shared transport is disabled")
	actor.has_convoy = true
	check(bm.commands._can_access_convoy(), "unit with native convoy flag remains eligible when shared transport is disabled")
	actor.has_convoy = false
	bm.shared_convoy_access = true
	bm.selected_unit = _actor("guard_1")
	check(not bm.commands._can_access_convoy(), "red unit cannot use shared transport even if selected")
	bm.selected_unit = actor
	_press(bm, &"no")
	return true


func _run() -> void:
	seed(20261226)
	Engine.time_scale = 6.0
	Global.map_battle_enabled = true
	storage_root = "res://tests/.runtime_saves/p61_convoy_" + str(Time.get_ticks_usec())
	legacy_original_root = SaveManagerClass.storage_directory
	var result := await _exercise()
	await _dispose_controller()
	SaveManagerClass.storage_directory = legacy_original_root
	Engine.time_scale = 1.0
	if not result:
		failures += 1
	print("P61 CONVOY CHECKS: ", checks, "; FAILURES: ", failures)
	if failures == 0:
		print("P61 CONVOY ALL PASSED")
	get_tree().quit(0 if failures == 0 else 1)
