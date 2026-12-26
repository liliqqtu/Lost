extends Control

## 角色页的纸张、独立属性名、成长率与武器摘要。原有 InfoProvider 保管焦点和数值。
const UI := preload("res://scene/ui/skin/pixel_ui.gd")
const NAMES := ["力量", "魔力", "技巧", "速度", "幸运", "防守", "魔防", "移动"]
const TITLES := ["角色信息", "随身物品", "武器与支援"]
const LOW := 25
const HIGH := 50
var _titles: Array[Label] = []
var _percents: Array[Label] = []
var _hp_title: Label
var _hp_percent: Label
var _title: Label
var _number: Label
var _pages: Array[Control] = []
var _equipment: Label
var _details: Label
var _partners: Label
var _health: ColorRect


## 只在打开面板时计算颜色。缺少职业或没有成长字段的属性用中性蓝。
static func growth_color(rate: int) -> Color:
	if rate < 0:
		return UI.ICE
	if rate <= LOW:
		return UI.RED
	if rate >= HIGH:
		return UI.GREEN
	return UI.PAPER


## 建立三页共用的底板和排版。先于数值和立绘绘制，不参与输入。
func bind(sheet: Control) -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	UI.fill(self, Rect2i(0, 0, 240, 160), UI.INK)
	UI.panel(self, Rect2i(0, 0, 97, 100), UI.PACK.colors.portrait, UI.BRASS)
	UI.fill(self, Rect2i(3, 82, 91, 15), UI.PACK.colors.inset)
	UI.fill(self, Rect2i(3, 82, 91, 1), UI.BRASS)
	UI.panel(self, Rect2i(0, 100, 97, 60))
	UI.panel(self, Rect2i(98, 0, 142, 160))
	UI.fill(self, Rect2i(102, 4, 134, 16), UI.PACK.colors.header)
	UI.fill(self, Rect2i(102, 20, 134, 1), UI.BRASS)
	_title = UI.caption(self, "", Rect2i(105, 4, 81, 16), 12, UI.LIGHT)
	_number = UI.caption(self, "", Rect2i(185, 4, 49, 16), 10, UI.ICE, HORIZONTAL_ALIGNMENT_RIGHT)
	for i in 3:
		var page := Control.new()
		page.mouse_filter = MOUSE_FILTER_IGNORE
		add_child(page)
		_pages.append(page)
	sheet.get_node("BaseInfo/Info").description = "升级成长率\n红色 ≤ %d%%   绿色 ≥ %d%%" % [LOW, HIGH]
	_setup_profile(sheet)
	_setup_stats(sheet)
	_setup_bag()
	_setup_supports()
	for node in sheet.find_children("*", "Button", true, false):
		node.add_theme_font_override("font", UI.face(10))
		node.add_theme_font_size_override("font_size", 10)
		node.add_theme_constant_override("outline_size", 0)
		node.add_theme_color_override("font_color", UI.PAPER)
	for row in sheet.find_children("*", "ItemRow", true, false):
		UI.type_label(row.get_node("ItemName"), 10)
		UI.type_label(row.get_node("ItemDurability"), 10, UI.ICE)
	UI.type_label(sheet.get_node("BaseInfo/MAXHP"), 10)
	UI.type_label(sheet.get_node("Weapon&SupportLevel/Label"), 10, UI.LIGHT)
	UI.type_label(sheet.get_node("Weapon&SupportLevel/SupportLevel/character/Name"), 10)
	UI.type_label(sheet.get_node("Weapon&SupportLevel/SupportLevel/character/Level"), 10, UI.ICE)


## 左页在三种模式下位置一致，头像下保留职业、等级和血量。
func _setup_profile(sheet: Control) -> void:
	var base := sheet.get_node("BaseInfo")
	UI.place(base.get_node("Name"), 8, 83, 71, 14)
	UI.place(base.get_node("Class"), 3, 104, 64, 14)
	UI.place(base.get_node("LV"), 17, 120, 17, 14)
	UI.place(base.get_node("Exp"), 46, 120, 18, 14)
	UI.place(base.get_node("HP"), 16, 135, 19, 14)
	UI.place(base.get_node("MAXHP"), 39, 135, 20, 14)
	UI.caption(self, "Lv", Rect2i(7, 120, 13, 14), 10, UI.LIGHT)
	UI.caption(self, "EX", Rect2i(36, 120, 12, 14), 10, UI.LIGHT)
	_hp_title = UI.caption(self, "HP", Rect2i(6, 135, 13, 14))
	_hp_percent = UI.caption(self, "", Rect2i(63, 143, 28, 12), 8, UI.MUTED, HORIZONTAL_ALIGNMENT_CENTER)
	UI.caption(self, "/", Rect2i(34, 135, 6, 14), 10, UI.MUTED)
	UI.fill(self, Rect2i(6, 150, 56, 3), UI.INK)
	_health = UI.fill(self, Rect2i(6, 150, 56, 2), UI.ICE)


## 右侧第一列保留基础值与临时加成，成长率另列展示。
func _setup_stats(sheet: Control) -> void:
	var page := _pages[0]
	UI.fill(page, Rect2i(176, 25, 1, 126), UI.PACK.colors.divider)
	UI.place(sheet.get_node("InfoData/VBoxData1"), 111, 24, 40, 128)
	UI.place(sheet.get_node("InfoData/VBoxData1Bar"), 124, 36, 44, 117)
	UI.place(sheet.get_node("InfoData/VBoxData1Bar2"), 201, 36, 30, 117)
	UI.place(sheet.get_node("InfoData/VBoxData2"), 194, 24, 40, 128)
	for i in NAMES.size():
		var y := 24 + i * 16
		if i % 2 == 0:
			UI.fill(page, Rect2i(102, y, 73, 16), UI.PACK.colors.row)
		var tag := UI.caption(page, NAMES[i], Rect2i(104, y, 20, 15))
		tag.name = "StatName%d" % i
		_titles.append(tag)
		_percents.append(UI.caption(page, "", Rect2i(151, y, 22, 15), 8, UI.MUTED, HORIZONTAL_ALIGNMENT_RIGHT))
	var fields := ["体格", "救出", "状态", "指挥", "对话"]
	for i in fields.size():
		UI.caption(page, fields[i], Rect2i(179, 24 + 16 * i, 20, 16), 10, UI.ICE)
	UI.fill(page, Rect2i(179, 105, 55, 1), UI.RIM)
	UI.caption(page, "技能", Rect2i(180, 106, 40, 12), 10, UI.LIGHT)
	UI.place(sheet.get_node("InfoData/Skill"), 179, 120, 56, 34)
	UI.place(sheet.get_node("InfoData/SkillInfo"), 180, 106, 20, 12)
	sheet.get_node("InfoData/SkillInfo").cursor_offset = Vector2(-20, -2)


## 背包下方只展示武器本身的数据与本单位的实际射程，避免混入假想目标。
func _setup_bag() -> void:
	var page := _pages[1]
	for i in Unit.BAG_LIMIT:
		UI.fill(page, Rect2i(103, 23 + i * 16, 132, 16), UI.PACK.colors.row if i % 2 == 0 else UI.PANEL)
	UI.fill(page, Rect2i(103, 105, 132, 1), UI.RIM)
	UI.caption(page, "装备", Rect2i(107, 108, 24, 14), 10, UI.LIGHT)
	_equipment = UI.caption(page, "", Rect2i(132, 108, 101, 14))
	_details = UI.caption(page, "", Rect2i(107, 122, 126, 30), 10, UI.ICE)


## 武器与支援各自有独立区域，无支援时明确说明。
func _setup_supports() -> void:
	var page := _pages[2]
	UI.fill(page, Rect2i(103, 61, 132, 1), UI.RIM)
	_partners = UI.caption(page, "", Rect2i(110, 64, 118, 14), 10, UI.LIGHT)


## 切页只影响标题和底纹，不改变原面板的导航顺序。
func show_page(index: int) -> void:
	for i in _pages.size():
		_pages[i].visible = i == index
	_title.text = TITLES[index]
	_number.text = "<  %d / 3  >" % (index + 1)


## 更新成长率，主数值不随成长率变色，保留当前装备修正的独立颜色。
func refresh(unit: Unit, keys: Array, providers: Array, hp: InfoProvider) -> void:
	var cd := unit.class_data
	for i in keys.size():
		var rate := -1
		var key := "growths_" + str(keys[i])
		if cd != null and key in cd:
			rate = int(cd.get(key))
		_titles[i].label_settings.font_color = growth_color(rate)
		_percents[i].text = "%d%%" % rate if rate >= 0 else ""
		_growth_info(providers[i], rate)
	var hp_rate := cd.growths_hp if cd != null else -1
	_hp_title.label_settings.font_color = growth_color(hp_rate)
	_hp_percent.text = "%d%%" % hp_rate if hp_rate >= 0 else ""
	_growth_info(hp, hp_rate)
	_health.size.x = roundf(56.0 * unit.hp / maxi(1, unit.max_hp))
	_health.color = UI.RED if unit.hp * 4 <= unit.max_hp else UI.ICE
	var weapon := unit.current_weapon
	_equipment.text = weapon.display_name if weapon else "未装备"
	_details.text = ""
	if weapon:
		var reach := unit.get_range_for_weapon(weapon)
		var span := str(reach.min) if reach.min == reach.max else "%d-%d" % [reach.min, reach.max]
		_details.text = "威力 %d   命中 %d   必杀 %d\n重量 %d   射程 %s" % [weapon.might, weapon.hit, weapon.crit, weapon.weight, span]
	_partners.text = "支援关系" if not SupportStore.get_supports_of(unit.unit_name).is_empty() else "暂无支援关系"


## R 查看时明确说明百分数含义。保留原描述，切换单位不重复拼接。
func _growth_info(btn: InfoProvider, rate: int) -> void:
	if not btn.has_meta("base_help"):
		btn.set_meta("base_help", btn.description)
	var lines := str(btn.get_meta("base_help")).split("\n")
	if rate >= 0:
		lines[0] += "  成长率 %d%%" % rate
	btn.description = "\n".join(lines)
