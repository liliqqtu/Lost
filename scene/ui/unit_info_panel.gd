extends Control

##人物信息面板（阶段五 5B）：光标停在单位上按 R 开关，左右键切页
##数据全部从 Unit/ClassData/Weapon 实时读取，面板不复制任何数据
class_name UnitInfoPanel

const UI := preload("res://scene/ui/skin/pixel_ui.gd")

##能力值顺序：力/魔/技/速/幸/守/防/移（与能力条列顺序一致）
const STAT_KEYS := ["str", "mag", "skl", "spd", "luk", "def_h", "res", "move"]
##能力值标签节点名（与 STAT_KEYS 一一对应）
const STAT_LABEL_NAMES := ["Str", "Mag", "Skl", "Spd", "Luk", "Def H", "Res", "Move"]
##能力条在布局中可占的最大宽度，实际满刻度取职业上限。
const BAR_MAX_VALUE := 40

##武器类型 -> 武器等级页的类型图标（魔法/杖暂无图标，隐藏）
const WEAPON_TYPE_ICONS := {
	Weapon.WeaponType.SWORD: preload("res://assets/graphics/UI/ItemIconClass/sword.png"), Weapon.WeaponType.LANCE: preload("res://assets/graphics/UI/ItemIconClass/lance.png"),
	Weapon.WeaponType.AXE: preload("res://assets/graphics/UI/ItemIconClass/axe.png"), Weapon.WeaponType.BOW: preload("res://assets/graphics/UI/ItemIconClass/bow.png"),
	Weapon.WeaponType.ANIMA: preload("res://assets/graphics/UI/ItemIconClass/anima.png"), Weapon.WeaponType.LIGHT: preload("res://assets/graphics/UI/ItemIconClass/light.png"),
	Weapon.WeaponType.DARK: preload("res://assets/graphics/UI/ItemIconClass/dark.png"), Weapon.WeaponType.STAFF: preload("res://assets/graphics/UI/ItemIconClass/staff.png"),
}

##武器类型 -> 中文名（信息查看用）
const WEAPON_TYPE_NAMES := {
	Weapon.WeaponType.SWORD: "剑", Weapon.WeaponType.LANCE: "枪",
	Weapon.WeaponType.AXE: "斧", Weapon.WeaponType.BOW: "弓",
	Weapon.WeaponType.ANIMA: "理（魔法）", Weapon.WeaponType.DARK: "暗（魔法）",
	Weapon.WeaponType.LIGHT: "光（魔法）", Weapon.WeaponType.STAFF: "杖",
}

##武器类型说明（信息查看用：三角相克等）
const WEAPON_TYPE_INFO := {
	Weapon.WeaponType.SWORD: "物理武器。克制斧，被枪克制。", Weapon.WeaponType.LANCE: "物理武器。克制剑，被斧克制。",
	Weapon.WeaponType.AXE: "物理武器。克制枪，被剑克制。", Weapon.WeaponType.BOW: "物理武器。基础射程 2，近距离无法反击。",
	Weapon.WeaponType.ANIMA: "魔法。克制光，被暗克制。", Weapon.WeaponType.DARK: "魔法。克制理，被光克制。",
	Weapon.WeaponType.LIGHT: "魔法。克制暗，被理克制。", Weapon.WeaponType.STAFF: "辅助武器（治疗等，效果未实现）。",
}

##手光标场景（光标跟随当前查看项，5F/UI 升级）
const CURSOR_HAND_SCENE := preload("res://scene/ui/cursorhand.tscn")
const FLAT_STYLE := preload("res://data/test_style_box_flat.tres")

##静态信息提供者节点路径（顺序即角色页导航顺序）
const STATIC_INFO_PATHS := [
	"BaseInfo/Info", "BaseInfo/Name", "BaseInfo/Class", "BaseInfo/LV", "BaseInfo/Exp", "BaseInfo/HP", "BaseInfo/AffinityIcon",
	"InfoData/VBoxData1/Str", "InfoData/VBoxData1/Mag", "InfoData/VBoxData1/Skl", "InfoData/VBoxData1/Spd", "InfoData/VBoxData1/Luk", "InfoData/VBoxData1/Def_H", "InfoData/VBoxData1/Res", "InfoData/VBoxData1/Move",
	"InfoData/VBoxData2/Con", "InfoData/VBoxData2/Rescue", "InfoData/VBoxData2/States", "InfoData/VBoxData2/Cmd", "InfoData/VBoxData2/Talk", "InfoData/SkillInfo"
]

##当前显示的页：0 角色信息 1 物品 2 武器&支援等级
var _page_index := 0
var _pages: Array[Control] = []
##当前显示的单位（上下键切换同队伍单位用）
var current_unit: Unit = null
##战场全部单位列表（用于光环技能计算）
var all_units: Array = []

##信息查看器（信息查看系统，Level 装配时注入；R 查看当前页条目说明）
var info_viewer: Node = null
##信息查看：当前条目索引（按页面维护，R 打开时从该条目起）
var _info_index := 0
##手光标实例（信息查看中跟随当前聚焦项）
var _cursor: Control = null
##静态信息提供者（tscn 中挂在各 Label 下的 Info 子节点，_ready 收集）
var _static_providers: Array = []
##技能说明（动态：随当前单位的技能列表变化，追加在角色页末尾）
var _skill_providers: Array = []
## 角色信息面板的说明
var info_list: Array = []
## 物品栏的说明
var item_list: Array = []
##武器类型说明（动态：随当前单位 rank_* 变化，武器&支援页按此导航）
var _weapon_providers: Array = []

@onready var _stat_labels: Array[InfoProvider] = [
	$InfoData/VBoxData1/Str, $InfoData/VBoxData1/Mag, $InfoData/VBoxData1/Skl, $InfoData/VBoxData1/Spd,
	$InfoData/VBoxData1/Luk, $InfoData/VBoxData1/Def_H, $InfoData/VBoxData1/Res, $InfoData/VBoxData1/Move,
]
@onready var _stat_bars: Array[TextureProgressBar] = [
	$InfoData/VBoxData1Bar/StrBar, $InfoData/VBoxData1Bar/MagBar, $InfoData/VBoxData1Bar/SklBar, $InfoData/VBoxData1Bar/SpdBar,
	$InfoData/VBoxData1Bar/LukBar, $InfoData/VBoxData1Bar/Def_HBar, $InfoData/VBoxData1Bar/ResBar, $InfoData/VBoxData1Bar/MoveBar,
]
@onready var _con_label: InfoProvider = $InfoData/VBoxData2/Con
@onready var _con_bar: TextureProgressBar = $InfoData/VBoxData1Bar2/ConBar
@onready var _rescue_label: InfoProvider = $InfoData/VBoxData2/Rescue
@onready var _states_label: InfoProvider = $InfoData/VBoxData2/States
@onready var _cmd_label: InfoProvider = $InfoData/VBoxData2/Cmd
@onready var _talk_label: InfoProvider = $InfoData/VBoxData2/Talk
@onready var _skillinfo: InfoProvider = $InfoData/SkillInfo
@onready var _skill_flow: HFlowContainer = $InfoData/Skill
@onready var _name: InfoProvider = $BaseInfo/Name
@onready var _class: InfoProvider = $BaseInfo/Class
@onready var _lv: InfoProvider = $BaseInfo/LV
@onready var _exp: InfoProvider = $BaseInfo/Exp
@onready var _hp: InfoProvider = $BaseInfo/HP
@onready var _max_hp: Label = $BaseInfo/MAXHP
@onready var _class_card: TextureRect = $BaseInfo/ClassCard
@onready var _map_sprite: AnimatedSprite2D = $BaseInfo/MapSprite2D
@onready var _affinity_icon: InfoProvider = $BaseInfo/AffinityIcon
@onready var _support_box: VBoxContainer = $"Weapon&SupportLevel/SupportLevel"
@onready var _support_row_template: HBoxContainer = $"Weapon&SupportLevel/SupportLevel/character"
@onready var _weapon_xp_box: HFlowContainer = $"Weapon&SupportLevel/WeaponXP"
@onready var _weapon_class_template: HBoxContainer = $"Weapon&SupportLevel/WeaponXP/WeaponClass"
@onready var _weapon_level_template: Label = $"Weapon&SupportLevel/Label"
@onready var _item_rows: Array[ItemRow] = [$Items/VBoxItems/itemrow, $Items/VBoxItems/itemrow2, $Items/VBoxItems/itemrow3, $Items/VBoxItems/itemrow4, $Items/VBoxItems/itemrow5]


func _ready() -> void:
	UI.PACK.apply_art(self)
	$BG.bind(self)
	_pages = [$InfoData, $Items, $"Weapon&SupportLevel"]
	visible = false
	## 手光标（cursorhand.tscn，信息查看时跟随当前项）
	_cursor = CURSOR_HAND_SCENE.instantiate()
	_cursor.name = "Cursor"
	_cursor.visible = false
	add_child(_cursor)
	move_child(_cursor, -1)
	##收集静态信息提供者（tscn 中挂在各 Label 下的 Info 子节点，缺节点自动跳过）
	for path in STATIC_INFO_PATHS:
		var node := get_node_or_null(path)
		if node != null:
			_static_providers.append(node)

	##支援与武器经验行/等级字母模板脱离容器隐藏（升级系统）
	for tmpl in [_support_row_template, _weapon_class_template, _weapon_level_template]:
		tmpl.get_parent().remove_child(tmpl)
		tmpl.visible = false
		add_child(tmpl)

	##方案A：为八项能力与体格按钮附加绿色加成标签（零侵入，不破坏 tscn 与焦点关系）
	for btn in _stat_labels:
		_setup_bonus_label(btn)
	_setup_bonus_label(_con_label)
	if _map_sprite.material != null:
		_map_sprite.material = _map_sprite.material.duplicate()

## 附加值用小一档的像素数字，独立于成长率文字。
func _setup_bonus_label(btn: Button) -> void:
	if btn == null or btn.has_node("BonusLabel"):
		return
	var lbl := Label.new()
	lbl.name = "BonusLabel"
	lbl.position = Vector2(27, 1)
	lbl.size = Vector2(24, 14)
	lbl.add_theme_font_override("font", UI.face(8))
	lbl.add_theme_font_size_override("font_size", 8)
	lbl.add_theme_color_override("font_color", UI.PACK.colors.bonus)
	lbl.add_theme_constant_override("outline_size", 0)
	lbl.add_theme_color_override("font_outline_color", Color(0, 0, 0, 1))
	lbl.visible = false
	btn.add_child(lbl)

## 保持基础数值居中，仅在数值实际增减时显示修正。
func _apply_stat_display(btn: InfoProvider, base_val: int, eff_val: int) -> void:
	var bonus := eff_val - base_val
	var bonus_lbl = btn.get_node_or_null("BonusLabel") as Label
	btn.text = str(base_val)
	btn.alignment = HORIZONTAL_ALIGNMENT_CENTER
	if bonus != 0 and bonus_lbl != null:
		bonus_lbl.text = ("+%d" if bonus > 0 else "%d") % bonus
		bonus_lbl.add_theme_color_override("font_color", UI.PACK.colors.bonus if bonus > 0 else UI.PACK.colors.penalty)
		var font: Font = btn.get_theme_font("font")
		var font_sz: int = btn.get_theme_font_size("font_size")
		var text_w: float = font.get_string_size(btn.text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_sz if font_sz > 0 else 10).x if font != null else (btn.text.length() * 6.0)
		var btn_w: float = btn.size.x if btn.size.x > 0.0 else 40.0
		bonus_lbl.position = Vector2((btn_w + text_w) * 0.5 + 1.0, 1.0)
		bonus_lbl.visible = true
	elif bonus_lbl != null:
		bonus_lbl.visible = false

## 同一上限同时决定条长与满刻度。装备额外加成超过职业上限时，数字仍显示全值。
func _update_stat_bar(bar: TextureProgressBar, cap: int, value: int) -> void:
	bar.custom_maximum_size.x = clampi(cap, 1, BAR_MAX_VALUE)
	bar.max_value = maxi(1, cap)
	bar.value = value


##显示面板并填充 unit 的当前数据（keep_page 为 true 时保持当前页，切换单位用）
func show_panel(unit: Unit, keep_page := false, in_units: Array = []) -> void:
	current_unit = unit
	if not in_units.is_empty():
		all_units = in_units
	elif all_units.is_empty() and unit != null and unit.get_parent() != null:
		all_units = unit.get_parent().get_children().filter(func(n): return n is Unit)
	_fill(unit)
	if not keep_page:
		_page_index = 0
	_apply_page()
	visible = true
	if _cursor != null:
		_cursor.visible = false
	##信息查看条目从头开始
	_info_index = 0

##关闭面板（信息查看中一并收起）
func hide_panel() -> void:
	if _cursor != null:
		_cursor.visible = false
	if info_viewer != null and info_viewer.active:
		info_viewer.close()
	visible = false

##注入信息查看器（Level 装配）
func set_info_viewer(viewer: Node) -> void:
	info_viewer = viewer
	if info_viewer != null:
		if not info_viewer.focused_changed.is_connected(_on_info_focused):
			info_viewer.focused_changed.connect(_on_info_focused)
		if not info_viewer.viewer_closed.is_connected(_on_info_closed):
			info_viewer.viewer_closed.connect(_on_info_closed)

func _on_info_focused(target: Control) -> void: _update_cursor(target)
func _on_info_closed() -> void:
	if _cursor != null: _cursor.visible = false

##更新手光标位置：紧贴目标左侧居中；支持 InfoProvider 自定义 cursor_offset
func _update_cursor(target: Control) -> void:
	if _cursor == null or target == null:
		return
	_cursor.visible = true
	var offset := Vector2(-12.0, (target.size.y - 16.0) / 2.0)
	if target is InfoProvider and (target as InfoProvider).cursor_offset != Vector2.ZERO:
		offset = (target as InfoProvider).cursor_offset
	var pos := target.global_position + offset
	pos.x = maxf(pos.x, 0.0)
	_cursor.global_position = pos

##切页：dir -1 上一页 / 1 下一页，索引回绕
func cycle_page(dir: int) -> void:
	if _cursor != null:
		_cursor.visible = false
	if info_viewer != null and info_viewer.active:
		info_viewer.close()
	_page_index = wrapi(_page_index + dir, 0, _pages.size())
	_apply_page()

##只显示当前页
func _apply_page() -> void:
	$BG.show_page(_page_index)
	for i in _pages.size():
		_pages[i].visible = i == _page_index

##填充全部数据（每次打开都重新读取，保证与 Unit 当前状态一致）
func _fill(unit: Unit) -> void:
	#基本信息
	_name.text = unit.unit_name
	_name.description = unit.info
	_lv.text = str(unit.lv)
	_exp.text = str(unit.exp % 100)
	_hp.text = str(unit.hp)
	_max_hp.text = str(unit.max_hp)

	#职业名/职业卡/技能（ClassData）
	var cd: ClassData = unit.class_data
	if cd != null:
		_class.text = cd.job_name
		_class.description = cd.job_info
		_class_card.texture = cd.class_card
		if cd.class_card != null:
			# 切换时清掉上张卡片留下的最小尺寸。小图保持原像素，大图等比缩入头像框。
			var source := cd.class_card.get_size()
			var scale_factor := minf(1.0, minf(96.0 / source.x, 80.0 / source.y))
			_class_card.size = (source * scale_factor).floor()
			_class_card.position = Vector2(floorf((97 - _class_card.size.x) / 2.0), 82 - _class_card.size.y)
	else:
		_class.text = "——"
		_class_card.texture = null

	$BG.refresh(unit, STAT_KEYS, _stat_labels, _hp)
	#八项能力值（方案A：基础属性保持原样，加成属性以绿色 +x 区分显示）
	for i in STAT_KEYS.size():
		var key: String = STAT_KEYS[i]
		var base_val: int = unit.get(key) if key in unit else 0
		var eff_val: int = unit.get_effective_stat(key, all_units) if unit.has_method("get_effective_stat") else base_val
		_apply_stat_display(_stat_labels[i], base_val, eff_val)
		_update_stat_bar(_stat_bars[i], _get_cap(unit, key), eff_val)

	var base_con: int = unit.con
	var con_val: int = unit.get_effective_con(all_units) if unit.has_method("get_effective_con") else base_con
	_apply_stat_display(_con_label, base_con, con_val)
	_update_stat_bar(_con_bar, _get_cap(unit, "con"), con_val)

	# 救出中的目标在左右切页后仍来自同一个单位。
	_rescue_label.text = unit.carried_unit.unit_name if unit.carried_unit != null else "—"
	_states_label.text = "—"
	_cmd_label.text = "%d★" % unit.cmd if unit.cmd > 0 else "—"
	_talk_label.text = unit.talk if unit.talk != "" else "—"

	_fill_skills(unit)
	_fill_map_sprite(unit)
	_fill_items(unit)
	_fill_affinity(unit)
	_fill_weapon_page(unit)
	_fill_support_list(unit)
	#信息查看：静态 + 技能
	if not _static_providers.is_empty():
		info_list = _static_providers.duplicate()
		info_list.append_array(_skill_providers)
	for info in info_list:
		if info_viewer != null:
			var callable: Callable = info_viewer._on_button_focus_entered.bind(info)
			if not info.focus_entered.is_connected(callable):
				info.focus_entered.connect(callable)

##技能栏：展示单位当前所有生效技能（职业 + 个人 + 装备武器附加，上限 6 个）
func _fill_skills(unit: Unit) -> void:
	for child in _skill_flow.get_children():
		child.queue_free()
	_skill_providers.clear()
	var skills: Array[Skill] = unit.get_all_active_skills() if unit.has_method("get_all_active_skills") else []
	if skills.is_empty():
		_link_skill_focus([])
		return
	for skill in skills:
		if skill == null:
			continue
		if _skill_providers.size() >= 6:
			break
		var provider := _create_info_provider(Vector2(16, 16), "技能：%s\n%s" % [skill.display_name, skill.description], Vector2(-120, -50), Vector2(-12, 0))
		provider.icon = skill.icon
		_skill_flow.add_child(provider)
		_skill_providers.append(provider)
	_link_skill_focus(_skill_providers)

##技能焦点连接：3列网格，上接 Talk，左接 Res / Move
func _link_skill_focus(skill_items: Array) -> void:
	_link_grid_focus(skill_items, 3, _skillinfo, null, [_stat_labels[6], _stat_labels[7]])
	if skill_items.is_empty():
		_skillinfo.focus_neighbor_bottom = _stat_labels[7].get_path()
		_stat_labels[6].focus_neighbor_right = _skillinfo.get_path()
		_stat_labels[7].focus_neighbor_right = _skillinfo.get_path()
	else:
		_skillinfo.focus_neighbor_bottom = skill_items[0].get_path()
		_stat_labels[6].focus_neighbor_right = skill_items[0].get_path()
		_stat_labels[7].focus_neighbor_right = skill_items[mini(3, skill_items.size() - 1)].get_path()

##通用 2D 网格焦点编排函数：将 items 列表排成 cols 列，自动连接内部上下左右与边界
func _link_grid_focus(items: Array, cols: int, top_b: Node = null, bottom_b: Node = null, left_b: Array = [], right_b: Array = []) -> void:
	var count := items.size()
	for i in count:
		var item := items[i] as InfoProvider
		var r := i / cols
		var c := i % cols
		item.focus_neighbor_top = items[i - cols].get_path() if r > 0 else (top_b.get_path() if top_b != null else item.get_path())
		item.focus_neighbor_bottom = items[i + cols].get_path() if i + cols < count else (bottom_b.get_path() if bottom_b != null else item.get_path())
		var lb = left_b[mini(r, left_b.size() - 1)] if not left_b.is_empty() else null
		item.focus_neighbor_left = items[i - 1].get_path() if c > 0 else (lb.get_path() if lb != null else item.get_path())
		var rb = right_b[mini(r, right_b.size() - 1)] if not right_b.is_empty() else null
		item.focus_neighbor_right = items[i + 1].get_path() if (c < cols - 1 and i + 1 < count) else (rb.get_path() if rb != null else item.get_path())

##快速构造透明焦点 InfoProvider 按钮
func _create_info_provider(size: Vector2, desc: String, info_pos: Vector2, cursor_off: Vector2) -> InfoProvider:
	var p := InfoProvider.new()
	p.custom_minimum_size = size
	p.flat = true
	p.description = desc
	p.info_position = info_pos
	p.cursor_offset = cursor_off
	p.expand_icon = true
	p.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	p.vertical_icon_alignment = VERTICAL_ALIGNMENT_CENTER
	for state in ["focus", "normal", "hover", "pressed", "disabled"]:
		p.add_theme_stylebox_override(state, FLAT_STYLE)
	return p

##地图立绘：复制单位的地图精灵帧，同步阵营着色器（0蓝/1红/2绿）并播放选中动画
func _fill_map_sprite(unit: Unit) -> void:
	var src: AnimatedSprite2D = unit.get_node_or_null("MapSprite2D")
	if src == null or src.sprite_frames == null:
		return
	_map_sprite.sprite_frames = src.sprite_frames
	var anim := &"idle_selected" if src.sprite_frames.has_animation(&"idle_selected") else &"idle"
	if src.sprite_frames.has_animation(anim):
		_map_sprite.play(anim)
	var mat := _map_sprite.material as ShaderMaterial
	if mat == null:
		mat = ShaderMaterial.new()
		mat.shader = preload("res://data/shader/UnitShader.gdshader")
		_map_sprite.material = mat
	mat.set_shader_parameter("team", unit.team)
	mat.set_shader_parameter("red_tint", unit.team == 1)
	mat.set_shader_parameter("grayscale", false)
	mat.set_shader_parameter("remove_background", true)

##物品页：遍历 unit.inventory 填充 ItemRow；空槽位 clear() 隐藏
func _fill_items(unit: Unit) -> void:
	var items: Array[Item] = unit.inventory
	item_list.clear()
	for i in _item_rows.size():
		var row: ItemRow = _item_rows[i]
		if i < items.size() and items[i] != null:
			row.set_item(items[i])
		else:
			row.clear()
	for row in _item_rows:
		if row.visible:
			item_list.append(row)


##武器&支援等级页：按 Unit rank_* 可用武器类型逐行显示（升级系统）
func _fill_weapon_page(unit: Unit) -> void:
	for child in _weapon_xp_box.get_children():
		_weapon_xp_box.remove_child(child)
		child.queue_free()
	_weapon_providers.clear()
	for type in Weapon.WeaponType.values():
		if not unit.can_use_weapon(type):
			continue
		##武器经验行：图标 + 当前等级内进度条
		var row: HBoxContainer = _weapon_class_template.duplicate()
		row.visible = true
		var icon_rect: TextureRect = row.get_node("Icon")
		icon_rect.texture = WEAPON_TYPE_ICONS.get(type)
		var rank: int = unit.get_weapon_ex(type)
		var cap: int = unit.get_weapon_rank(type)
		var xp: int = unit.get_weapon_xp(type)
		var bar: TextureProgressBar = row.get_node("XP bar")
		if rank >= Weapon.WeaponRank.S or rank >= cap:
			bar.max_value = 1
			bar.value = 1
		else:
			var cur_t: int = Weapon.WEXP_THRESHOLDS[rank]
			var next_t: int = Weapon.WEXP_THRESHOLDS[rank + 1]
			bar.max_value = next_t - cur_t
			bar.value = clampi(xp - cur_t, 0, next_t - cur_t)

		##信息查看提供者挂在 Icon 上（覆盖 Button），位置与图标重合
		var weapon_idx := _weapon_providers.size()
		var desc := "%s 等级 %s（上限 %s） 经验 %d\n%s" % [WEAPON_TYPE_NAMES.get(type, "武器"), Weapon.rank_to_text(rank), Weapon.rank_to_text(cap), xp, WEAPON_TYPE_INFO.get(type, "")]
		var provider := _create_info_provider(Vector2(16, 16), desc, Vector2(-40, 20 if weapon_idx < 2 else -40), Vector2(-12, 0))
		provider.name = "Info"
		icon_rect.add_child(provider)
		_weapon_providers.append(provider)
		_weapon_xp_box.add_child(row)

		##等级字母（与经验行一一对应）
		var lv_label: Label = _weapon_level_template.duplicate()
		lv_label.visible = true
		lv_label.text = Weapon.WeaponRank.find_key(rank)
		lv_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lv_label.custom_minimum_size.x = 9
		row.add_child(lv_label)
		row.move_child(lv_label, 1)

	##编排武器等级 2x2 网格焦点
	_link_grid_focus(_weapon_providers, 2)
	for wp in _weapon_providers:
		if info_viewer != null:
			var callable: Callable = info_viewer._on_button_focus_entered.bind(wp)
			if not wp.focus_entered.is_connected(callable):
				wp.focus_entered.connect(callable)


##属性图标（5G）：ClassData.affinity，普通敌人无属性留空
func _fill_affinity(unit: Unit) -> void:
	var tex: Texture2D = null
	if unit.class_data != null and unit.class_data.affinity != null:
		tex = unit.class_data.affinity.icon
	_affinity_icon.icon = tex
	_affinity_icon.visible = tex != null


##支援列表（5G，Weapon&SupportLevel/SupportLevel）：每条支援一行
func _fill_support_list(unit: Unit) -> void:
	for child in _support_box.get_children():
		_support_box.remove_child(child)
		child.queue_free()
	for info in SupportStore.get_supports_of(unit.unit_name):
		var row: HBoxContainer = _support_row_template.duplicate()
		row.visible = true
		var aff: Affinity = info["affinity"]
		(row.get_node("Icon") as TextureRect).texture = aff.icon if aff != null else null
		(row.get_node("Name") as Label).text = info["partner"]
		(row.get_node("Level") as Label).text = SupportStore.LEVEL_TEXT.get(info["level"], "——")
		_support_box.add_child(row)


## 取能力上限：优先 ClassData；无职业数据或缺少上限字段时回落到默认上限。
func _get_cap(unit: Unit, key: String) -> int:
	var cap_prop := "cap_" + key
	if unit.class_data != null and cap_prop in unit.class_data:
		var cap: Variant = unit.class_data.get(cap_prop)
		if cap != null:
			return int(cap)
	return int(StatBoosters.DEFAULT_CAPS.get(cap_prop, 20))

##==================== 信息查看（信息查看系统） ====================

##信息查看输入（由 BattleUnitCommands.handle_unit_info_input 最先调用）
func handle_info_input(event: InputEvent) -> bool:
	if info_viewer == null:
		return false
	if info_viewer.active:
		info_viewer.handle_input(event)
		return true
	if event.is_action_pressed("R"):
		var providers := _page_providers(_page_index)
		if providers.is_empty():
			return false
		_info_index = clampi(_info_index, 0, providers.size() - 1)
		if info_viewer.open(providers[_info_index], _nav_info):
			return true
	return false

##信息查看导航（本面板的导航规则，InfoViewer 只透传方向）
func _nav_info(dir: Vector2i) -> Node:
	var providers := _page_providers(_page_index)
	if dir.y != 0 and not providers.is_empty():
		_info_index = wrapi(_info_index + dir.y, 0, providers.size())
		return providers[_info_index]
	return null

##当前页的可查看对象列表
func _page_providers(page: int) -> Array:
	match page:
		0: return info_list
		1: return item_list
		2: return _weapon_providers
	return []
