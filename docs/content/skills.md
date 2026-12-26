# 技能数据规范（v1）

本规范面向人和 AI，描述现有 Godot `Skill` Resource 能直接表达的内容。P1 只提供离线数据约定和校验；JSON 通过校验不代表 Godot 已加载该技能。P2 再编写转换器及运行时接入，不在本阶段改动战斗公式、现有关卡或存档。字段依据 [skill.gd](../../scripts/skill.gd)、[unit.gd](../../scene/character/units/unit.gd) 和现有战斗逻辑。正式约束见 [skill.schema.json](../../schemas/skill.schema.json)。

## 新建技能

一份 JSON 定义一个技能，角色、职业和武器使用稳定的技能 ID 引用它。ID 匹配 `^[a-z][a-z0-9_]{0,63}$`，在技能注册表中唯一，不能与引擎保留 ID 或内置技能冲突。

例如新建 `guardian`，使邻接的其他同阵营单位守备和魔防各提高 2：

```json
{
  "id": "guardian",
  "name": "守护",
  "description": "相邻的其他同阵营单位守备与魔防提高2点。",
  "stat_modifiers": {"def_h": 2, "res": 2},
  "aura_range": 1
}
```

一个限定自身半血及以下时生效的被动技能：

```json
{
  "id": "resolve",
  "name": "不屈",
  "description": "自身HP不超过50%时，守备提高3点。",
  "hp_threshold_percent": 50,
  "stat_modifiers": {"def_h": 3}
}
```

一个通过现有 SOL 效果重用已有战斗机制的技能（不是定义新的任意吸血规则）：

```json
{
  "id": "life_bloom",
  "name": "生息",
  "description": "命中时有有效技术÷2（向下取整）%的概率恢复该击实际造成伤害的生命。",
  "strike_effect": "sol",
  "strike_chance_per_skl": 0.5
}
```

## 字段映射

| JSON 字段 | Godot 字段 | 缺省/含义 |
| --- | --- | --- |
| `id` | `skill_id` | 必填，稳定 ID |
| `name` | `display_name` | 必填，显示名不可用于定义效果 |
| `description` | `description` | 必填，说明文字不会创造游戏规则 |
| `icon` | `icon` | 可省略；仅用逻辑图标别名（与 ID 相同格式），由 manifest 的 `resources.icons` 映射到 `assets/graphics/skill/` 下的现有相对 PNG 路径，禁止直接提交资源路径、绝对磁盘路径、路径穿越和脚本 |
| `trigger` | `trigger` | `passive`（0）；其余枚举见下 |
| `min_range_delta` | 同名 | 0，整数 |
| `max_range_delta` | 同名 | 0，整数 |
| `hp_threshold_percent` | 同名 | 0（不限制），1–100 表示持有者 HP 比例不超过该值 |
| `stat_modifiers` | 同名 | 空对象；只允许下列能力键 |
| `aura_range` | 同名 | 0 作用于自己；正数仅使范围内的其他同阵营单位获得属性修正 |
| `strike_effect` | 同名 | `none`（0）、`sol`（1）、`lethality`（2）、`astra`（3） |
| `strike_chance_per_skl` | 同名 | 1；有效技术 × 系数向下取整并限制在 0–100，只有非 none 打击特技才使用 |

具体可用能力键：`str`（力量）、`mag`（魔力）、`skl`（技术）、`spd`（速度）、`def_h`（守备）、`res`（魔防）、`luk`（幸运）、`con`（体格）、`move`（移动力）。不要写 `hp`、`def`、`defense`，也不要同时填写旧式 `bonus_*` 字段。体格修正影响武器重量惩罚，不影响救援判定中的基础体格；属性最终效果应由 Unit 接口计算。v1 限制加成整数在 ±999，射程增减在 ±32，光环距离在 0–32，概率系数在 0–100；这些是内容安全范围，不是原引擎已有的角色平衡上限。

### 行动触发器

| 值 | 运行时含义 |
| --- | --- |
| `passive` | 不授予再移动或额外行动，技能其它字段仍可产生效果 |
| `post_action_no_attack` | 非攻击行动后消耗剩余移动点再移动 |
| `post_action_all` | 攻击或非攻击行动后消耗剩余移动点再移动；与上一种同时激活时优先 |
| `act_again` | 当前玩家攻击行动后，每回合获得一次再次行动机会；不是每次命中、每个技能一次，也不能保证敌军 AI 使用 |

这些行为由 `BattleManager._end_action()` 和 `Unit.get_canto_trigger()` 等既有调用实现，并不是任意触发词。移动、待机、战斗终局等限制仍由原引擎决定。`hp_threshold_percent` 是所有生效技能的 HP 过滤条件；光环的 HP 过滤以**光环持有者**为准。

### 射程和光环

`Unit.get_range_for_weapon()` 叠加实际装备或候选武器所带技能、职业技能和个人技能的射程增减，最后分别将最小、最大射程限制为至少 1。两端各自限制不保证最小值小于等于最大值。作者或语义校验器应检查实际持有者与可装备武器的组合：叠加后不可出现射程倒置或异常大范围。特别是叠加多个技能时，单个文件通过 Schema 不意味着其组合有效。射程修改只作用于技能持有者；不会通过光环传播，也不应承诺改变治疗杖距离。

`aura_range` 为 0 时属性修正给持有者；正数时只对其他**阵营编号完全相同**的单位生效，距离为曼哈顿格数，携带中的光环来源被排除。友方绿军与玩家蓝军不能互相吃到这个光环。不同来源可叠加。不要把光环写成敌方 DEBUFF、跨阵营友军或包括自己。光环只传播 `stat_modifiers`，其它字段仍属于持有者。

### 命中后打击特技

- `sol`：实际造成伤害后回复等量生命，过量伤害不算，治疗不超过缺失生命。
- `lethality`：尝试造成目标剩余 HP 的伤害，仍受已有防护、减伤、保护剧情等结算限制。
- `astra`：本次原始打击替换为最多五次半伤害打击，每次消耗耐久，武器损坏或目标死亡时提前结束。
- 先判命中，再按照生效技能顺序（职业、个人、装备）掷骰；每次原始打击最多发动第一个成功技能。

战斗预报与实际结算使用 `BattleCalculator.generate_battle_sequence()`；特技的随机效果由 `BattleCombat._roll_strike_skill()` 及 `_resolve_strike()` 执行。预报显示基础打击序列，不是随机特技发动后的确切伤害或次数；AI 也只评估候选站位、装备的基础伤害/命中，不应宣称能主动规划随机特技或专属主动技能。不要新建独立的预报、AI 或结算公式。

## 禁止伪支持及保留项

现有 `data/skills/*.tres` 仍可供后续经过确认的内置引用。禁止在普通 JSON 定义中冒充或改写内置 ID。现有 19 个内置 ID（`astra`、`blood_boil`、`clear_insight`、`flourish`、`hold_pass`、`hold_string`、`keep_edge`、`lethality`、`lost`、`mitsein`、`relay_order`、`relentless_advance`、`return_rope`、`seek`、`sol`、`steady_bulwark`、`surge`、`tideward`、`vigilance`）全部保留；`brave`、`dance`、`play` 也保留。另有引擎依据 ID 或显示名作的特殊分支：

- `clear_insight`、`hold_pass`、`hold_string`、`keep_edge`、`relay_order`、`steady_bulwark`：内置主动菜单、状态、战斗钩子及存档语义。
- `dance`、`play`：触发已有舞蹈/奏乐行为。
- `mitsein`（以及特殊显示名“公在”“共在”）、`relentless_advance`：历史兼容分支。
- `brave`：仅在武器勇者逻辑中识别；`is_brave` 也不是通用个人或职业技能机制。

`aura_targets` 是未实现的预留字段，`is_brave` 是武器侧特性，均不开放给 v1 新技能定义。不得输入任意 `effects`、`target`、`conditions`、`script`、回调、未知触发器或新特技枚举。需要新增效果时，应先提交引擎能力设计并验证其战斗预报、实际结算、AI 和存档，不要只写提示文本冒充功能。

## 后续转换、兼容与验收

1. P2 用唯一、可持久化的 ID→Resource 映射，为每个新定义构建一个固定项目路径下的 `.tres`，再让角色、职业、武器共同引用同一个资源；不改变既有 `data/skills/` 及旧存档资源路径。`Unit.get_skills_with_weapon()` 按对象引用去重，如果为同一 ID 重复新建 Resource，可能导致重复加成，而不是自动按 ID 去重。
2. 原引擎存档 `save_codec.gd` 将资源保存为 `resource_path`。仅在内存 `Skill.new()` 而不给资源可加载的稳定路径，读档可能丢失技能。后续构建须验证可加载路径与存档往返，迁移技能文件名/路径需单独设计。
3. Schema 校验关注结构与枚举；语义校验应检查 ID 唯一性、保留名称/ID、引用、图标别名、manifest 图标路径规范及实际文件、可装备组合的射程。没有机制的描述只是一段说明文字，不等于效果实现。
4. P2 增加运行回归：职业/个人/武器共享同一技能对象不重复加成；HP 50% 与 51% 的状态边界，候选武器射程切换、不可倒置；光环距离边界及敌方/异阵营/自身/携带者；再移动优先级、额外行动的单回合计数与存档；命中后只触发首个成功特技；使用同一序列验证真实攻击与预报，确认 AI 不改动真实装备；项目中保存并加载新技能资源。
5. 使用项目现有回归入口：`godot --headless --path . res://tests/test_suite.tscn -- unified_skills strike_skills attack_range_union item_lifecycle bm_public_api tactical_save regressions`。这些是 P2 运行验证的建议用例，本 P1 文件不声称已通过引擎集成验收。
