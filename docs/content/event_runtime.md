# P6 内容战役事件执行与状态接口

P4 的独立预览执行器已迁移至 `scripts/content/content_event_level.gd`，预览场景保持原入口并继承该执行器。它与 P6 内容战役共用同一套封闭操作码，继续使用原 `Level`、`MapEvent`、`BattlePhases`、`BattleMapInteraction`、`Unit`、`ConvoyStore` 和对话系统，不修改原 Lost 的事件定义或旧存档机制。内容编译产物依旧需要清单与哈希一致性检查，不能将任意脚本、方法名或节点路径写入事件数据。

## 回合事件、招募、旗标

回合事件保持 P4 语义：玩家指定回合横幅和要塞恢复后执行一次；条件不满足或整批预检失败时，消耗本次精确回合触发，不在同回合重试。`MapEvent.done` 表示尝试已消费，而事件状态表区分 `unattempted`、`skipped_conditions`、`blocked`、`executing`、`completed` 与 `failed`。

P6 新增两类数据能力：

- `talk` 触发器（`actor` 为当前章蓝方实例 ID，`target` 为可对话的非蓝方实例 ID）。双方必须存活、登记、可见、未被携带、四邻接，方向固定；隐藏预备单位不作为初版招募对象。
- `recruit` 动作：通过现有 `Unit.team` 阵营 setter 将当前合法目标加入蓝军，不更换实例、ID 或库存。加入的 ID 为战役中稳定的单位 **placement ID**，不是可复用的角色模板 ID。后续章节可声明相同 ID、相同角色模板的 `requires_recruited` 蓝军出场项。未招募不出场，是否跨章继承以及阵亡处理由内容战役装配/存档层负责。

招募对话事件严格要求：一个或多个前置对白动作，之后仅允许同步状态操作，必须正好招募 `trigger.target` 一次；状态动作开始后禁止再插入对白。这个约束与现有 `BattleMapInteraction.do_talk()` 原生行为一致：先等待全部对白，之后同步调用内部回调，再走不可撤销动作标记与再移动/行动菜单。菜单查询只评估条件、合法性与容量，不可修改任何状态；未满足时不显示对话命令，玩家可重新调整位置或容量。真实对话结束后才再次预检、提交状态动作、消耗事件，不得通过调用查询来领取奖励。回合事件也允许 `recruit`，但必须满足当前目标合法性。

整批预检按照动作顺序模拟单位登记、阵营变化、背包与运输队空间：例如先招募、后给该单位药品时，预检把它视作蓝方；非法目标、占用格、容量不足在动作前拦截。状态动作执行时再次使用现有 API 验证；同步 talk callback 中不等待异步动作，也不把原生 `recruit:true` 标记交给框架提前修改阵营。若出现违反预检的不期而遇的运行错误，标记 `failed` 且不自动重放；不提供任意脚本事务回滚。

`opening_dialogue` 与 `ending_dialogue` 是已编译且通过上下文检查的可选对白 ID。由现有 Level 开场/胜利演出流程调用 `get_opening_dialogue()` 与 `get_ending_dialogue()`，采用纯文本对白包，不添加肖像、背景、音乐或自定义脚本。在标题、通关、读取恢复的生命周期由战役层决定。预览默认仍不具有保存和跨章功能。

## 稳定事件状态接口

下列接口供内容战役独立存档适配器调用，不直接读写玩家文件：

```gdscript
capture_event_state() -> Dictionary
restore_event_state(state: Dictionary) -> bool
```

字段形式：

```json
{
  "event_status": {"offer_the_road": "completed", "find_the_banner": "unattempted"},
  "chapter_flags": {},
  "story_flags": {"guide_joined": true},
  "recruited_ids": ["jin_chuan"]
}
```

- 捕获只允许原生玩家 CURSOR/ACTION_MENU 安全状态或已结算的胜利终态；拒绝执行中的事件和正在播放的对白/战斗演出。原生 talk 的对白结束前状态仍是 `unattempted`，因此也须按 `BattleManager.state` 拒绝捕获。
- `event_status` 保留 ID→状态对应关系，不保存事件资源或 `MapEvent` 实例身份。恢复拒绝不完整、未知或执行中的事件 ID/状态，以及非法布尔旗标、重复招募 ID。不同章节的存档由适配器建立当前章状态，再恢复跨章故事旗标与招募 ID；同章恢复必须匹配其内容版本与完整事件集合。
- 先通过原生快照恢复单位、注册状态、装备、位置和地形，随后调用 `restore_event_state()`。执行器扫描实际场景中的 Unit 并按稳定实例 ID 重建 actor/隐藏预备注册表，禁止沿用已释放节点；`speaker_names` 保留已编译角色目录，不根据恢复时的对象位置或显示名作 ID 匹配。`MapEvent.done` 根据事件 ID 恢复，不按数组下标。这一层不改变原 Lost 旧存档的 positional array 逻辑。
- `chapter_flags` 属于当前关卡，`story_flags` 与 `recruited_ids` 由战役适配器跨章持久；独立预览中只在当前实例存在。执行器不保存原始内容定义或重新执行已完成事件。

## 独立验收

在仓库根目录：

```bash
python tools/content/build.py
godot --headless --path . --audio-driver Dummy res://tests/content/content_event_experiment_test.tscn
godot --headless --path . --audio-driver Dummy res://tests/content/test_content_event_runtime.tscn
```

原 P4 测试覆盖原生第二回合、对白锁定/跳过、一次性增援、奖励、旗标、满背包/运输队及占用格等。新增 P6 测试在编译后的独立 P4 示例中插入 **只存在于测试实例内存** 的招募事件与未来回合事件，验证实际光标移动/行动菜单/对话命令、查询纯度、对白结束后招募和奖励、不可重复、执行中禁止捕获。另真实调用原生 `CampaignSnapshot.capture()` 与 `restore()`，故意在恢复前重排事件列表并删除已生成单位节点，验证位置式一次性标记错配由稳定 ID 状态修复、Unit 引用重建、未来事件仍能触发。此测试不是完整战役持久化与三章通关的替代，后者由正式内容战役集成测试单独验收。
