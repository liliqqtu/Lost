# 声明式事件与对白 v1（P1）

**范围：内容格式与离线校验，不是运行时事件系统。** 本阶段的 JSON 不进入 `BattleManager`，不改变 Lost 既有关卡、不重生成原有对白，也不修改存档结构。格式通过校验，不代表事件可执行或关卡可通关；运行适配属于后续 P4。

## 1. 内容形式

使用 [event.schema.json](../../schemas/event.schema.json) 和 [dialogue.schema.json](../../schemas/dialogue.schema.json)。字段、对象及可选能力均严格封闭，不支持任意脚本、表达式、方法名、节点路径或资源路径。所有 ID 是以小写英文字母开头的 1–64 位小写字母、数字或下划线。文本可使用中文等任意语言。事件和对白通过内容清单索引；所属关卡引用事件 ID，事件引用对白 ID；两者不是 Godot 资源文件名。物品引用清单 `resources.items` 的别名。

```json
{
  "id": "arrival",
  "once": true,
  "trigger": { "type": "turn_start", "turn": 2 },
  "conditions": [
    { "type": "unit_alive", "unit": "knight_1" },
    { "type": "flag_equals", "scope": "chapter", "flag": "arrival_done", "value": false }
  ],
  "actions": [
    { "type": "reinforce", "unit": "scout_1" },
    { "type": "dialogue", "dialogue": "arrival_lines" },
    { "type": "give_item", "unit": "knight_1", "item": "vulnerary" },
    { "type": "set_flag", "scope": "chapter", "flag": "arrival_done", "value": true }
  ]
}
```

```json
{
  "id": "arrival_lines",
  "lines": [
    { "speaker": "narrator", "text": "晨雾散开了。" },
    { "speaker": "scout_1", "text": "北边暂时安全。" }
  ]
}
```

以上是独立示意数据；实际使用时应由所属关卡声明 `knight_1` 和隐藏的 `scout_1` 两个实例，并注册 `vulnerary` 物品别名。

### 字段与语义

| 类型 | 字段 | 约束与未来语义 |
| --- | --- | --- |
| 事件 | `id`, `once`, `trigger`, `conditions`, `actions` | 五项必填；只支持 `once: true`。条件数组最多 16 项，全部满足才可执行；动作数组 1–32 项，按顺序执行。 |
| `turn_start` | `type`, `turn` | 指玩家方精确回合数，整数 1–9999；不是“第 N 回合起每回合”。 |
| `unit_alive` | `type`, `unit` | 关卡单位实例 ID；未来仅在单位有效、已登记且 HP > 0 时为真，不把隐藏未登场增援视作在场。 |
| `flag_equals` | `type`, `scope`, `flag`, `value` | 旗标作用域为 `chapter` 或 `story`；值必须是布尔值。未来未设布尔旗标按 false 读取，并明确隔离自定义战役的旗标。 |
| `dialogue` | `type`, `dialogue` | 引用对白 ID，由相应关卡上下文解析说话人。 |
| `reinforce` | `type`, `unit` | 只能引用该关的隐藏预备实例；出生地点取关卡的唯一坐标来源，不在事件中复制坐标。 |
| `give_item` | `type`, `item`, `unit` | 引用物品别名和收件单位实例，未来复制出独立实例，按背包接口收取，满包时尝试运输队。 |
| `set_flag` | `type`, `scope`, `flag`, `value` | 仅赋值布尔旗标；可作为条件输入，不会立即递归触发其他事件。 |
| 对白 | `id`, `lines` | 对白至少 1 行、最多 128 行，保留行顺序，每行文字不能为空或纯空白、最多 1000 字符。 |
| 台词 | `speaker`, `text` | `speaker` 是当前关卡实例 ID，或固定保留字 `narrator`（无名旁白）。不得把 `narrator` 当成关卡单位实例 ID。 |

`chapter` 旗标仅对当前战斗有效；`story` 旗标未来随该内容战役跨章保留。该设计不直接写入现有 `story_flags` 或 `chapter_progress`，以免与原 Lost 旗标冲突。v1 不包含音乐、肖像、背景、镜头、任意移动、战斗演出及地图操作，也暂不支持招募、击破、访问、进区等触发器。

## 2. 离线检查与运行时检查的边界

Schema 能检查对象结构、ID 格式、必填字段、条件/动作类型、枚举和数组边界。跨文件校验负责：

- 每个事件配属于恰好一个关卡；引用不允许指向不存在或其他关卡的单位实例。
- `reinforce` 目标必须在该章定义中为隐藏预备实例。不能通过事件新增一个任意节点或场景。
- `give_item` 的物品别名在清单中存在；收件实例在该章定义中存在。
- 每份纳入清单的对白至少由一个事件引用（尚未使用的草稿可留在清单外）；对白 ID 能解析，对白说话人若非 `narrator` 必须是引用它的事件所属章的单位实例 ID。对白在多个上下文被引用时应分别检查。
- 缺失引用、重复 ID、未归属事件及多关卡同时声明同一事件必须报告；不默默跳过。

离线工具不能断言某个单位在实际回合到来时仍存活、目标格空闲、背包还有空间、演出可正确跳过或流程不会软锁。未来运行时须重新验证这些状态。既有引擎没有所有上述 JSON 语义的适配器。

## 3. 后续 P4 集成边界

现行源码有可复用的地图事件时序：

- [`MapEvent`](../../scripts/map_event.gd) 仅有 `TURN_START`；`BattlePhases._run_map_events()` 在玩家回合横幅与要塞恢复之后精确匹配回合，阻塞地图光标，调用关卡 runner（[`battle_phases.gd`](../../scripts/battle_phases.gd)）。
- [`Level.run_map_event()`](../../scene/level/level.gd) 顺序 `await action.execute(self)`。现有 `ActionDialogue` 仅接受简单说话者及文本，`ActionReinforce` 可显示预摆节点或实例化场景，`ActionGiveItem` 用显示名匹配收件人。未来适配不能让内容直接传入这些内部节点或场景路径；应由已校验的实例与资源 ID 解析。
- 原序章 [`level_0.gd`](../../scene/level/level_0/level_0.gd) 的伊萨尔增援在胜利提前发生时也会被强制执行；第 2–24 章 [`story_chapter.gd`](../../scene/level/story_chapter.gd) 在回合事件里读取旧阵容波次并调用分章规则。这些事件不是简单 MapAction 列表，不可机械转换。
- `chapter_rules.gd` 及后期章规则还拥有胜负、救援、地形、特殊命令、AI 及战斗命中钩子；不等同于 v1 事件。特殊玩法缺乏能力时，必须明确报不支持。

建议实验章先接入独立、有类型分派的事件执行器；不增加任意脚本入口。对同一事件的条件评估必须无副作用。执行时保留 EVENT/DIALOGUE 输入锁，等演出完成再回到正常状态；跳过演出不跳过状态提交。增援应先验证未登记、目标格可落脚，防止 `BattleManager.add_unit()` 重复追加。物品使用 `duplicate()`、`Unit.add_item()`、`ConvoyStore.add()` 的现有接口，背包及运输队都满时不得显示奖励已发或吞掉奖励。设计上应在不可逆动作前尽可能预检整批；中途失败不能盲目重放已成功部分，实际失败恢复策略需在 P4 明确并测试。招募后续复用 `BattleMapInteraction.do_talk()` 的相邻查询、对白等待、阵营变化和 Canto/行动收尾，禁止在菜单可用性探测时产生副作用。

### 完成状态与存档（计划）

现有 `MapEvent.done` 是运行时状态；[`campaign_snapshot.gd`](../../scripts/campaign_snapshot.gd) 保存顺序对应的布尔数组 `events`，而不是事件 ID。重排或插入原事件会使旧存档错配。**保留原数组及其解释方式不变**，新内容后续单独引入按稳定 ID 的章内完成记录，区分未执行、执行中、完成；不得把数据文件的 `once` 或内容定义当成可变状态。`SaveManager.save_level()` 已经限制只可在玩家方 CURSOR/ACTION_MENU 状态保存。新执行器在运行中同样禁止保存、重入和任意事件递归；完成后再进入安全存档点。转入下一章时清除章内事件记录；故事旗标持续。版本兼容、重复加载以及重排 ID 必须有独立测试。

## 4. 原对白保护与迁移

现行 `ChapterDialogue` 从 `res://data/story/level_N.tres` 读取分段；[`build_story_dialogue.py`](../../tools/scripts/build_story_dialogue.py) 按 Markdown 标题映射键，默认可写回同号资源。但 [当前迁移说明](../story/worldstory.md#对白迁移) 明确章节槽位和段落名称并未完全对齐，禁止直接全量覆盖 `data/story/`。

新内容对白 v1 使用上面的独立 ID 与结构化台词，不替换旧 Markdown/Resource 管线；若未来扩展 Markdown 创作，应先独立编译到新内容目录并校验所引用的段落。旧章迁移必须逐章核对实际运行章号、调用键和剧情分支，尊重既有舞台表现与玩家行为。

## 5. 验收用例

| 用例 | 预期 |
| --- | --- |
| `turn: 0`、`turn: 10000`、ID 尾部换行、`once: false`、缺少字段、未知动作、额外 `script` 字段 | 离线拒绝。 |
| 动作目的单位 ID 跨章、未登记、增援目标非隐藏实例、物品别名不存在 | 校验失败并指向具体字段。 |
| 对白空数组、纯空白文字、无效说话实例、`narrator` 被当作单位 ID | 拒绝，旁白保留字独立处理。 |
| 同事件重复归属、同 ID 重复定义或未被章引用 | 拒绝。 |
| 严格按回合触发、剧情跳过后奖励只发一次 | P4 在真实关卡中测试。 |
| 保存后读取、重排事件声明顺序、重新进入同回合 | 新 ID 完成记录正确恢复，不重复执行，既有数组机制不受影响。 |
| 增援落点被占、单位已登记、收件人无效、满包满仓 | P4 在实际回合验证，严格处理失败，不重复追加或伪造成功。 |
| 原 Lost 序章、第一章和多个旧存档恢复 | P4 回归，保留原剧情和动作结算。 |

P1 只验证结构和可静态判定的引用。运行时用例尚未执行，不可用本文件宣称 P4 已实现。
