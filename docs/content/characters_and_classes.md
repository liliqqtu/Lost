# 角色和职业数据（P1 / v1）

本文依据 2026-12-26 检查的 Lost 提交 `70b05bee`。JSON 描述新内容的**创作定义**，不直接替换既有 `.tscn`、`.tres` 或存档；P1 不承诺已经能由游戏运行时加载新角色。

## 角色：character.schema.json

角色数据负责角色是谁、初始属性、职业、个人技能和背包。出生坐标、阵营、敌军 AI、Boss、战利品标记和增援条件属于关卡实例；当前 HP、经验、行动状态、背包实际耐久、救援关系属于运行状态，不写入这里。新角色初始 HP 等于 `stats.max_hp`，升级经验从 0 开始。

必填字段：

| JSON 字段 | 现有运行字段 / 约束 |
| --- | --- |
| `id` | `Unit.unit_id`，稳定 ID，不随显示名变更 |
| `name` | `Unit.unit_name`，非空显示名 |
| `class` | 职业定义 ID，后续解析到 `Unit.class_data` |
| `level` | `Unit.lv`，1–20 |
| `stats` | `max_hp`、`str`、`mag`、`skl`、`spd`、`def_h`、`res`、`luk`、`con`、`move` 均必填 |
| `skills` | `Unit.personal_skills`，技能定义 ID，不重复，可为空 |
| `inventory` | 物品资源别名 ID 的有序数组，最多 5 个；同一个模板可合法携带多份，不设 uniqueItems |

可选字段：

- `description` → `Unit.info`。
- `weapon_ranks`：键为 `sword/lance/axe/bow/anima/dark/light/staff`，值为 `unusable/E/D/C/B/A/S`，表示**可成长上限**；不是开局当前等级。映射至 Unit 的八项 `rank_*`（-1 至 5）。未列类型为不可用。
- `weapon_xp`：同样的武器类型键，值为 0–251 的累计熟练度。未填写的可用类型由现有 Unit 首次读取设为 1（E）；0 表示尚未入门。等级阈值 E/D/C/B/A/S = 1/31/71/121/181/251。应显式给需要 D 以上开局装备的武器经验，不能仅设上限。P1 JSON Schema 只验证结构和范围；跨字段的经验超过等级上限检查和实际可装备性需要语义校验或引擎测试。角色可携带暂时不能装备的武器。

示例（职业和物品 ID 必须在同一内容包及 manifest 中有实际定义；以下示例单独通过结构校验，不表示项目已能加载它）：

```json
{
  "id": "eiran",
  "name": "艾兰",
  "description": "流浪的枪骑士。",
  "class": "lance_knight",
  "level": 5,
  "stats": {"max_hp": 24, "str": 8, "mag": 0, "skl": 7, "spd": 6, "def_h": 9, "res": 2, "luk": 4, "con": 8, "move": 7},
  "skills": [],
  "inventory": ["iron_lance"],
  "weapon_ranks": {"lance": "A"},
  "weapon_xp": {"lance": 1}
}
```

读入阶段必须遵循 Unit 现有物品接口：每一格从确切模板独立 `duplicate()`；第一次装备可由 `_own_inventory()` 自动选择第一把满足当前熟练度的武器；不能将一个模板对象直接共享到多个单位背包，也不能让装备脱离背包。不调用编辑器逻辑直接修改面板或预报。参考 `scene/character/units/unit.gd:320–354,366–428,444–469`。

## 职业：class.schema.json

`ClassData` 目前是 Resource，没有独立稳定 ID；P1 的 `id` 是创作层 ID，不是 Godot 文件名或 Resource UID。职业承载增长规则和职业技能，但**移动力、武器可用等级、初始能力由 Unit 决定**。原提案中的 `movement_type`、`weapon_types`、`promotions` 不作为 P1 字段；它们需额外运行实现，不能添加后假装支持。

| JSON 字段 | 现有运行字段 |
| --- | --- |
| `id`、`name`、可选 `description` | 注册表 ID、`job_name`、`job_info` |
| `caps` | `cap_hp`、`cap_str`、`cap_mag`、`cap_skl`、`cap_spd`、`cap_def_h`、`cap_res`、`cap_luk`、`cap_con`、`cap_move`（键不带 `cap_`） |
| `growths` | 八项成长键 `hp,str,mag,skl,spd,def_h,res,luk`，映射 `growths_*`，0–100 整数百分比；每级每项最多 +1 |
| `skills` | `ClassData.skills` 的技能引用，不重复 |
| 可选 `class_power`（默认 3） | 经验计算用正整数 Q |
| 可选 `is_promoted`（默认 false） | 上位职业标记，经验等效等级 +20 |
| 可选 `mount_type`（默认 foot） | `foot` / `mounted_male` / `mounted_female`，目前只表示救援力公式 0/1/2，非通用地形移动规则 |
| 可选 `class_traits`（默认 []） | `armor/cavalry/flier/dragon/monster/swordsman`，已有克制标签；`flier` 影响部分地形代价 |
| 可选 `enemy_objective`（默认 none） | `none/raid_village/loot_chest`，现有敌军地图行为 0/1/2，仅在关卡允许的对象上使用 |

`caps.hp` 与 `stats.max_hp` 对应。其余能力键保持原样；特别注意 `def_h` 不叫 `defense`。移动/体格上限目前供面板显示，并不影响普通升级掷骰（参见 `scripts/battle_calculator.gd:317–334`）。部分既有角色/敌人初始属性可能超出上限，历史行为并非在加载时自动截断。P1 限制 HP 和一般能力为 0–999（HP 最低 1），移动/体格为 0–99，作为新创作数据的有限数值边界，不声称是引擎原有全局硬上限。选填字段的 JSON Schema default 只是文档注解，不会自动向输入写值。

例：

```json
{
  "id": "lance_knight",
  "name": "枪骑士",
  "caps": {"hp": 60, "str": 25, "mag": 20, "skl": 25, "spd": 23, "def_h": 26, "res": 20, "luk": 20, "con": 20, "move": 10},
  "growths": {"hp": 80, "str": 45, "mag": 0, "skl": 40, "spd": 35, "def_h": 50, "res": 20, "luk": 30},
  "skills": [],
  "mount_type": "mounted_male",
  "class_traits": ["cavalry"]
}
```

## 资源引用与迁移风险

1. 现有 21 个玩家角色场景在 `scene/character/units/player_team/<id>/<id>.tscn`，职业资源在 `data/class_data/`，技能 `data/skills/`，物品 `data/items/`。保留场景、资源路径及稳定 `unit_id`。存档 `scripts/save_codec.gd:93–118` 记录完整单位字段、物品实例属性、装备槽位和动画资源路径，不能把新的定义直接当作存档。
2. 现有 154 个物品资源中有 5 个重复原生 `item_id`（brave_bow、iron_bow、iron_sword、fire、chest_key）。同 ID 差异包括旧铁弓耐久 40、FE8 铁弓 45；旧火炎威力/命中 7/95、FE8 火炎 5/90；旧宝箱钥匙是 Key、FE8 版本为 Item。P1 manifest 的物品别名显式绑定确切资源路径，不按文件名或原生 ID 猜测。旧关卡 `ChapterRoster._set_inventory()` 的优先顺序是 fe8、普通、weapon_ 前缀，仅保留旧行为，不用它定义新包的资源绑定。
3. 职业肖像、地图精灵与战斗 SpriteFrames、Affinity 需要独立可验证的资产绑定，P1 角色/职业 Schema 不接收路径或任意脚本。现有 ClassData.class_card 常直接使用角色肖像，因此通用职业视觉层不得无条件覆盖旧资源。
4. `ClassData.has_trait()` 对旧职业仍按职业显示名与资源路径兜底；P2/P3 生成的新职业显式启用 `explicit_traits_only`，只读取明确标签，避免因命名产生隐藏克制/飞行特征。骑乘类型仍独立影响救援；需要骑兵/飞行标签应明确声明。`UnitPromotion`（`scripts/unit_promotion.gd:19–92,250–266`）现为忒专属剧情分支及按角色 ID 定义的转职道具表，不支持任意职业树 JSON。
5. `Unit.talk`、支援关系与既有剧情对白仍有按显示名匹配的接口（`unit.gd:91–92`、`scripts/support_pair.gd:10–17`、`scripts/support_store.gd:50–54`）。迁移时不能只保留 ID 而随意改现有中文名。
6. P1 不迁移成长/数值、战斗规则、职业救援逻辑、剧情或存档，不改变旧章节。

## 测试验收

- 两个有效定义通过 Draft 2020-12 Schema，非法额外字段、错误 ID、6 件背包、负数属性、0 HP、等级 21、成长率 101 均拒绝。
- 角色职业、个人/职业技能、每个库存别名都必须被解析；不存在或歧义引用需报告具体文件及字段路径。
- 对 P2 的追加验收：创建纯数据新角色，用枪可正常显示预报并完成战斗；两份相同模板的物品实例耐久隔离；错等级武器不能装备，可正常携带；保存并恢复后保持 ID、成长、武器熟练度与装备绑定；旧 `campaign_save`、`save_system`、`tactical_save`、`all_class_scenes` 等测试不中断。P1 的 Schema 通过仅证明结构有效，不应报告为已完成 P2。
