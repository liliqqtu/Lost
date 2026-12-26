# 单位、物品与角色成长系统

---

## 一、单位（Unit）数据模型

### 编辑器检查器说明

导出字段上方的 `##` 是 Godot 文档注释：把鼠标停在检查器的属性名上，可查看中文说明。`@export_group` / `@export_subgroup` 提供中文折叠分组；属性英文名仍保持原样，以兼容已有场景、资源和存档。

`Unit` 按身份与阵营、等级与基础能力、装备与个人技能、武器等级上限、当前武器熟练度、对话与战斗演出、运行状态与预留字段分组。常用缩写如下：

| 字段 | 中文含义 | 主要用途 |
| --- | --- | --- |
| `str` | 力量 | 物理攻击力 |
| `mag` | 魔力 | 魔法攻击力、治疗量 |
| `skl` | 技术 | 命中、必杀 |
| `spd` | 速度 | 攻速、回避、追击 |
| `def_h` | 守备 | 抵消物理伤害 |
| `res` | 魔防 | 抵消魔法伤害 |
| `luk` | 幸运 | 命中、回避、必杀回避 |
| `con` | 体格 | 武器重量惩罚、救援判定 |
| `move` | 移动力 | 可消耗的地形移动点 |

下位职业即基础职业 能力上限为20，移动10，体格20

这些都是基础值，装备和技能修正另行计算。初始能力在 `Unit` 中配置，升级成长率与上限在 `ClassData` 中配置。`rank_*` 配置可成长的武器等级上限，当前等级由 `weapon_xp` 决定，二者不要混用。

预留字段已在各自提示中标明当前限制：`Unit.status` 尚无异常状态结算，`Unit.cmd` 仅显示指挥星数，`Skill.aura_targets` 尚未控制光环目标筛选。不要仅凭字段存在就假定对应效果已经实现。

### 敌军模板与自动行动

通用敌军场景放在 `scene/character/units/enemy/`。在关卡场景摆放多个实例时，可分别在检查器修改出生位置、属性、初始背包和「自动行动」。脚本生成的单位由 `chapter_layouts.gd` 指定出生格、`items`（物品 ID 列表）、`ai_mode` 和 `ai_alert_range`，可用 `enemy_scene` 选用其他模板。每个敌人使用关卡内唯一且稳定的 `unit_id`，增援也使用不同 ID。

- **主动进攻**会搜寻可攻击的目标，够不到时向最近目标推进。
- **守位**只在原地攻击，查看威胁范围时也按原地射程计算。
- **警戒**在自动行动时检查配置距离内有无敌对单位，触发后保持主动，触发状态随战斗存档恢复。

职业资源的「敌军地图行为」可让山贼优先破坏村庄，或让盗贼优先开启无需专用钥匙的宝箱。关卡用 `get_tile_objects()` 给指定的格设置 `enemy_target = true`。山贼破坏村庄后关闭访问，村庄配置 `replacement` 时会替换图块。盗贼将奖励收入自己有空位的背包。地图目标的使用状态与奖励归属一起保存。火把手等剧情单位继续走关卡规则。

每个在战场上可行动的实体（玩家、友军、敌人）均为一个 `Unit` 实例，核心数据结构包括：

1. **八项能力与体格**：
   - 基础值：`str, mag, skl, spd, luk, def_h, res, move, con, hp, max_hp`。
   - 综合有效值查询统一走 `get_effective_*` 接口（自动计算装备额外加成及光环加成，如 `get_effective_skl()`、`get_effective_def(all_units)`）。
2. **职业数据 (`ClassData`)**：
   - 承载职业名、职业卡、能力上限（`cap_*`）、职业成长率、移动消耗表与骑乘类型（步行 / 骑乘·男 / 骑乘·女）。
3. **救援力 (Aid)**：
   - 步行：$\text{Aid} = \text{体格} - 1$
   - 骑乘·男：$\text{Aid} = 25 - \text{体格}$
   - 骑乘·女：$\text{Aid} = 20 - \text{体格}$

---

## 二、物品与背包生命周期（关键架构约定）

外部代码只通过 [Unit](../scene/character/units/unit.gd) 的接口管理物品。不得直接修改 `unit.inventory` 或给 `current_weapon` 赋值。

```text
[外部系统: 关卡掉落/开箱/交换/运输队/换装]
				 │
				 ▼ 唯一调用入口（严禁直接操作 inventory 数组）
┌────────────────────────────────────────────────────────┐
│ Unit 物品生命周期统一接口：                             │
│ • add_item(item, slot_index = -1) -> bool              │
│ • trade_item_at(index, other, other_index = -1) -> bool│
│ • remove_item(item: Item) -> bool                      │
│ • remove_item_at(index: int) -> bool                   │
│ • equip_item(item: Item) -> bool                       │
│ • consume_weapon_durability() -> bool                  │
│ • break_current_weapon() -> bool                       │
└────────────────────────────────────────────────────────┘
```

### 核心不变量原则：
1. **背包实例唯一性**：`current_weapon` 非空时必须指向 `inventory` 数组内的某个具体实例，严禁脱离背包单独实例化武器。
2. **模板隔离**：所有从 `.tres` 读取的物品，放入背包前必须执行 `duplicate()`，避免多个单位共享同一模板造成耐久互相污染。
3. **损坏自卸装**：武器耐久降至 0 时，自动触发 `break_current_weapon()`，同时卸下装备并从背包中销毁。
4. **背包上限**由 `Unit.BAG_LIMIT = 5` 统一提供。
5. **交换与整理**由 `Unit.trade_item_at(index, other, other_index)` 完成。指定本单位时调换两个槽位，装备绑定保持原物品实例。指定另一单位时，传入对方槽位可满包互换，省略该参数会追加到对方背包末尾。换走的装备自动卸下，失败不改变双方背包或装备。

---

### 面板、预报与战斗共用的数据

个人、职业和武器都挂载 [Skill](../scripts/skill.gd)。用 `Unit.get_all_active_skills()` 读取当前生效技能，用 `get_effective_*()` 读取含装备与技能修正的数值。武器射程和能攻击到的格子分别查 `Unit.get_weapon_ranges()` 和 `Unit.get_attack_range(tile_map, cells)`。传入的攻击起点只包含合法停留格。比较指定武器时使用 Unit 的对应查询接口，避免临时更改装备。

## 三、武器等级与熟练度（Weapon Rank）

武器熟练度定义在 `scripts/weapon.gd` 中，阈值遵循 FE8 原版标准：

| 等级 | 所需武器经验 (WEXP) | 说明 |
| :---: | :---: | :--- |
| **E** | 1 | 基础入门武器（铁系武器） |
| **D** | 31 | 进阶武器（钢系武器、投枪） |
| **C** | 71 | 特殊效果武器（破甲剑、必杀剑、勇者武器） |
| **B** | 121 | 高级武器（银系武器） |
| **A** | 181 | 顶级武器 |
| **S** | 251 | 专属神器（如断弦，附带特技与高额属性增益） |

- **数据归属**：`rank_*` 归属于 `Unit`，表示该单位各武器类型的可用性与**等级上限**；`weapon_xp` 字典存储各类型累计经验。
- **初始熟练度**：未配置 `weapon_xp` 的可用类型从 E 阈值 1 开始；角色场景显式配置初始经验，保留现有角色的开局等级。`rank_*` 只限制上限，不再把首次查询直接初始化到上限。
- **装备判定**：`can_equip()` 校验单位当前的有效等级（`get_weapon_ex`）是否满足武器的 `required_rank`。

### FE8 原版物品目录与商店元数据

- 原版独立模板存放于 `data/items/fe8/`；图标按 `docs/assets.md` 的八种武器与杂物目录归档。具体清单、原版数据来源与效果接入状态见 `docs/fe8_item_catalog.md`。
- `Item.buy_price` 为满次数买入总价；`0` 表示未定价或禁止交易。`can_sell` 控制能否出售。`item_kind` 为道具细分类；运输队武器类别仍统一读取 `Weapon.weapon_type`。
- 原始使用次数保存在普通 `Item.remaining_uses/max_uses`，武器与已支持消耗品继续使用 `durability/max_durability`。通用物品行统一显示对应次数。
- `effect_id`、`effect_implemented` 与 `original_data` 登记原版效果及待实现边界，不自动执行效果。未实现道具保留为普通 `Item`，避免误入伤药流程；新特殊法杖未实现时不可进入治疗指令。未填写效果 ID 的旧治疗杖保持原行为。
- 商店购买从模板 `duplicate(true)` 生成独立物品，再调用 `Unit.add_item()` 或 `ConvoyStore.add()`。出售调用 `Unit.remove_item()`，同步卸下被售出的装备。

### 共用资金与存档

`SaveManager.party_funds` 是 `{ "gold": int }` 钱包。商店默认使用此对象，测试可注入独立字典。金币通过战役快照的 `gold` 字段保存、加载并带入下一章；旧存档缺少该字段时为 0，新游戏重置为 0。交易本身不立即写入磁盘，仍遵循原有存档流程。

---

## 四、支援系统（Support System）

采用 FE8 属性加成与定制的章节出战积累机制：
1. **积累规则**：我方胜利结算时，双方均登场出战的支援对自动增加 1 点支援值（上限达 A 级门槛）。
2. **升级触发**：满足该组合的点数与剧情条件后，行动菜单在相邻时动态显示“支援”选项，播放对话后正式升阶。忒和伊萨尔升 B 需要 3 点，升 A 还需满足剧情条件。
3. **加成结算**：曼哈顿距离 $\le 3$ 格生效，根据双方属性（炎/暗/理/雷/冰/光/风）贡献度之和乘以支援等级倍率（C:1x, B:2x, A:3x）。

---

## 五、难度模式与全章兵种驱动布局

1. **双难度模式（`正常` / `困难`）**：
   - 新建游戏时在 `SaveSlotMenu`（`SELECT_DIFFICULTY`）选择难度；存档元数据保存 `difficulty` 字段。
   - `SaveSlotMenu` 为困难存档显示难度角标。classic 沿用原有着色器，其他主题用 `hard` 指定底色，避免依赖原有蓝色像素。
   - **战败规则**：剧情强制撤退保护之外的蓝军阵亡时，「正常」模式仅本关退场（`casual_withdrawn = true`）并于下一章满血归队；「困难」模式记入 `SaveManager.fallen_units` 永久阵亡。
2. **兵种原型与数据驱动关卡 (`enemy_archetypes.gd` / `chapter_layouts.gd` / `chapter_roster.gd`)**：
   - 各章通过 `ChapterLayouts.get_layout(chapter, SaveManager.is_hard_difficulty())` 筛选出场单位。`base` 定义基础阵容，`hard_override` 调整困难数值，`hard_extra` 追加困难单位。预摆单位在关卡场景中摆放，运行时按 `unit_id` 读取格坐标。
   - 敌军数值由 `EnemyArchetypes.compute_stats(type_key, lv, hard)` 按兵种基础值、成长率与难度补正推算后再叠加单兵定制字段。
   - 数值校验工具：`tools/level_audit.py` 解析全部 `.tscn` 地形、`player_team` 面板与武器/职业 `.tres`，审计全 7 章双难度的落点合法性、全图可达性、兵种克制与伤害/命中/追击/经验曲线。
