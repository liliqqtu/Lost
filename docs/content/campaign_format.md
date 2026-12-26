# 战役创作格式（P6）

战役是内容包中一组按顺序推进的原创章节。使用同一套角色、职业、技能、地图、事件和对白 JSON 规范，不需要修改 Lost 的已有章节。旧单章内容包仍然合法；下面新增的 `campaign`、章节生命周期对白和招募相关字段均不要求旧包填写。

## 1. 战役顺序

在原有 manifest 内加入：

```json
"campaign": {
  "chapters": ["journey_01", "journey_02", "journey_03"]
}
```

上例 ID 须对应 `content.chapters` 中已声明的章节记录，不能写文件名或路径。数组必须包含每个已声明章节恰好一次，不允许重复、不存在的 ID 或未排入战役的章节。顺序以这个数组为准，与文件列表顺序无关。暂不支持条件跳转、循环章节或关卡分支。

生成的战役描述位于输出包根目录 `campaign.json`，结构如下：

```json
{
  "id": "my_campaign",
  "name": "我的战役",
  "chapters": ["journey_01", "journey_02", "journey_03"]
}
```

此文件是编译产物；其 `id` 与 `name` 来源于 manifest，章节顺序不变。不要手工修改生成文件。

## 2. 玩家实例 ID 与招募

每一章仍以 `units` 声明初始放置，彼此分开：`character` 是可重复引用的角色模板，`id` 是这个具体人物在地图上的实例 ID。当某实例作为玩家或可招募人物时，整个战役必须保持该实例 ID 的角色模板一致；切勿换一个 ID 来假冒同一个跨章人物，否则会被当作新人物。允许多个不同人物引用相同模板，也允许一般敌军重复使用模板，持久身份始终由实例 ID 区分。

一个章节中的例子：

```json
{
  "id": "traveller",
  "character": "wanderer",
  "team": "ally",
  "cell": [2, 2]
}
```

通过事件招募（下一节），如果在之后章节引用此人，应继续使用完全相同的 `id` 和 `character`，并设置：

```json
{
  "id": "traveller",
  "character": "wanderer",
  "team": "player",
  "cell": [1, 2],
  "requires_recruited": true
}
```

`requires_recruited` 省略时为 false。其 true 值仅适用于战役中的初始可见玩家实例，且之前章节必须实际声明过以同一实例 ID、同一角色模板为目标的合法招募动作。没有成功招募的情况下，之后章节应不部署该人物。不要将前章可招募人物写成后章无条件玩家，也不要把已成为玩家/可招募的持久身份在以后章节重新用作敌方或友方 NPC。正常从第一章已加入的角色，后续章节继续使用相同 ID、模板，不需要条件字段。

每章仍必须有至少一名无条件初始可见玩家及一名初始可见敌人；条件招募不是唯一启动角色。所有已声明单位的位置（含条件单位和隐藏增援）都不能重叠，且应在地图范围内、可通行。离线校验保证静态声明的一致性，而不是保证在任何死亡、选装和战斗选择下都必然能通关。

战役生成的放置描述在 `id`、`scene_path`、`team`、`cell`、`hidden` 外包含 `character` 字段，便于运行入口核对模板。仅当源文件填写 `requires_recruited` 时写入该可选字段。普通旧包的生成放置结构不变。

## 3. 事件与说得

新增 `recruit` 动作仅针对本章**初始可见的非玩家单位**，不能对已是玩家、隐藏增援或不存在的实例使用。它可由原有 `turn_start` 触发，也可以由新授予的 `talk` 触发：

```json
{
  "id": "convince_traveller",
  "once": true,
  "trigger": {"type": "talk", "actor": "captain", "target": "traveller"},
  "conditions": [{"type": "unit_alive", "unit": "traveller"}],
  "actions": [
    {"type": "dialogue", "dialogue": "traveller_join_words"},
    {"type": "recruit", "unit": "traveller"},
    {"type": "set_flag", "scope": "story", "flag": "traveller_joined", "value": true}
  ]
}
```

事件须加入本章 `events` 列表，并且只归该章所有。说得者应是本章初始可见的玩家，目标是初始可见的非玩家。当前说得事件必须先连续播放至少一个对白动作，然后执行状态动作，其中仅有一次招募且恰好招募触发器指定的 target；状态动作之后不能再次安排对白，同一说得者与目标不得有重复事件。这些限制是为了使用既有说得演出和完成回调，而不是增加任意脚本或新的对话语言。

`turn_start` 仍保留原有形式；例如第 2 回合直接招募可见非玩家目标的事件可以使用 `{"type":"turn_start","turn":2}`。每章每个目标只能有一个招募动作。与原事件规范一样，`unit_alive`、`flag_equals` 和 `set_flag` 等允许的条件及动作通过明确字段声明；不开放脚本或用户路径。

## 4. 章首、章末与目标

章节可增加两个可选对白 ID：

```json
"opening_dialogue": "chapter_intro",
"ending_dialogue": "chapter_victory"
```

两者均必须引用 manifest 中已声明的对白，行的 `speaker` 必须是本章实例 ID 或 `narrator`。同一对白可用于多个章节，但每个引用章都必须有其所需的说话人 ID；对白可以只被章首/末引用而不属于任何事件。注意角色可能阵亡或因未招募而缺席；建议必经章末、章首对白使用旁白或确定在场的人物，运行入口应处理缺席的说话人。

章节必填 `objectives` 当前支持三个互斥结构：

| 模式 | JSON | 语义 |
|---|---|---|
| 歼灭 | `{"victory":"rout","defeat":"loss_all_players"}` | 击溃敌方 |
| 坚守 | `{"victory":"survive","defeat":"loss_all_players","rounds":3}` | 完成指定数量的整回合，范围 1–99 |
| 占领 | `{"victory":"seize","defeat":"loss_all_players","cell":[5,4]}` | 玩家占领指定坐标 |

`rounds` 只允许于 survive 且必填；`cell` 只允许于 seize 且必填，目标须在地图范围内、地面可通行。胜利模式不会改变 `loss_all_players` 的失败规则。具体完成回合、占领判定、入章/退章及人物成长的时机由原生运行入口处理；Schema 只约束可创作形式。

## 5. 构建与资源位置

先验证后构建：

```sh
python tools/content/validate.py path/to/my_campaign
python tools/content/build.py path/to/my_campaign
python tools/content/build.py path/to/my_campaign --check
python tools/content/build.py path/to/my_campaign --runtime
python tools/content/build.py path/to/my_campaign --runtime --check
```

- 默认模式仍输出 `tests/.runtime_saves/content_build/<pack_id>/`，供独立测试入口。
- `--runtime` 要求 manifest 有合法 campaign，固定输出 `content_runtime/<pack_id>/`，供战役运行入口。角色、技能、职业和章描述里的生成资源路径统一引用该模式的前缀，不混用测试目录。
- 两种模式均从已验证数据图生成资源和描述，包含有序 `campaign.json`。测试模式的隐藏 `.lost-content-build.json` 与生产模式的可见 `content_build_manifest.json` 均记录所有数据产物的 SHA-256（标记自身除外）；生产使用可见标记以便正常导出。只允许替换编译器有权管理且未被改变的完整输出、拒绝未知文件、符号链接和非法路径。 `--check` 不写内容。源数据修改后需重新构建。

本规范及编译器不启动 Godot、不执行战役、不修改旧 Lost 内容；实际战役保存/恢复、对话、招募延续、目标完成、导出行为分别由引擎运行测试验收。必须通过独立运行入口实测才可宣称可玩。旧存档和测试内容仍使用原路径及原接口。
