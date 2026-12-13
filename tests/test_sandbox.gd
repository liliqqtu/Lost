extends Level

## 独立沙盒测试关卡（不设为主场景，F6 直接启动）：
## 预置受伤的我方单位（携带伤药/能力药/回复杖）与少量敌军，方便直接实机测试新增系统与特效。

const VULNERARY_TRES := preload("res://data/items/fe8/vulnerary.tres")
const ANGELIC_ROBE_TRES := preload("res://data/items/fe8/angelic_robe.tres")
const SECRET_BOOK_TRES := preload("res://data/items/fe8/secret_book.tres")
const HEAL_STAFF_TRES := preload("res://data/items/fe8/heal.tres")
const IRON_AXE_TRES := preload("res://data/items/fe8/iron_axe.tres")
const IRON_BOW_TRES := preload("res://data/items/fe8/iron_bow.tres")
const IRON_LANCE_TRES := preload("res://data/items/fe8/iron_lance.tres")


func _setup_units() -> void:
	_register_children($Units)
	_prepare_test_loadout()


func _register_children(root: Node) -> void:
	for child in root.get_children():
		if child is Unit:
			var u := child as Unit
			u.cell = Vector2i(roundi(u.position.x / Global.TILE_SIZE), roundi(u.position.y / Global.TILE_SIZE))
			u.position = Vector2(u.cell) * Global.TILE_SIZE
			battle_manager.add_unit(u)
		else:
			_register_children(child)


func _prepare_test_loadout() -> void:
	var te := get_node_or_null("Units/Te") as Unit
	if te != null:
		te.unit_id = &"te"
		te.team = 0
		te.update_team_palette()
		te.hp = maxi(1, te.max_hp - 12)
		te.update_hp_bar()
		_ensure_item(te, VULNERARY_TRES)
		_ensure_item(te, POTION_TRES)
		_ensure_item(te, ANGELIC_ROBE_TRES)
		if cursor_node != null:
			cursor_node.set_cell(te.cell)

	var vera := get_node_or_null("Units/Vera") as Unit
	if vera != null:
		vera.unit_id = &"vera"
		vera.team = 0
		vera.update_team_palette()
		vera.hp = maxi(1, vera.max_hp - 8)
		vera.update_hp_bar()
		_ensure_item(vera, HEAL_STAFF_TRES)
		_ensure_item(vera, VULNERARY_TRES)

	var reyn := get_node_or_null("Units/Reyn") as Unit
	if reyn != null:
		reyn.unit_id = &"reyn"
		reyn.team = 0
		reyn.update_team_palette()
		reyn.hp = maxi(1, reyn.max_hp - 10)
		reyn.update_hp_bar()
		_ensure_item(reyn, VULNERARY_TRES)
		_ensure_item(reyn, SECRET_BOOK_TRES)

	_equip_enemy("Units/Enemy/Brigand1", &"sandbox_brigand_1", IRON_AXE_TRES)
	_equip_enemy("Units/Enemy/Archer1", &"sandbox_archer_1", IRON_BOW_TRES)
	_equip_enemy("Units/Enemy/Soldier1", &"sandbox_soldier_1", IRON_LANCE_TRES)


func _ensure_item(u: Unit, template: Resource) -> void:
	var item := template.duplicate() as Item
	if item == null:
		return
	for existing in u.inventory:
		if existing != null and existing.item_id == item.item_id:
			return
	u.add_item(item)


func _equip_enemy(node_path: String, uid: StringName, weapon_tres: Resource) -> void:
	var enemy := get_node_or_null(node_path) as Unit
	if enemy == null:
		return
	enemy.unit_id = uid
	enemy.team = 1
	if enemy.inventory.is_empty():
		var w := weapon_tres.duplicate() as Weapon
		if w != null and enemy.add_item(w):
			enemy.equip_item(w)


func _start_level_flow() -> void:
	battle_manager.begin_battle()


func _open_chapter_save_menu() -> void:
	SceneTransition.change_scene("res://scene/ui/title_screen.tscn", 0.5, 0.5)
