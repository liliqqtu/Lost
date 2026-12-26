# 自动化测试

使用 Godot 4.8 stable，在项目根目录运行。Windows 下把 `$godot` 设为本机控制台程序路径。

```powershell
$godot = 'E:/Godot/Godot_v4.8-stable_win64/Godot_v4.8-stable_win64_console.exe'
# 示例：检查预摆场景与回归用例。
./tests/run_tests.ps1 -Godot $godot -Cases level_scenes,regressions
# 需要完整回归时，省略 -Cases。
./tests/run_tests.ps1 -Godot $godot
```

[包装脚本](run_tests.ps1)检查退出码、`SUITE ALL PASSED` 和脚本错误。日志在 `tests/.runtime_saves/suite.stdout.log` 与 `suite.stderr.log`。每次运行会重写这两个文件。直接调用也可用 `& $godot --headless --path . res://tests/test_suite.tscn -- campaign_save regressions`，此时自行检查日志和结束标记。

## 界面复测

在编辑器运行 [ui_review.tscn](ui_review.tscn) 或在根目录执行以下命令。它使用 `tests/.runtime_saves/ui_review/slots` 中的演示存档，进入第二章，操作整备、人物、地图与战斗菜单，并在完成时自动退出。最后一张菜单对比图同时显示两种菜单，正常游戏中分别出现。

```powershell
& $godot --path . --resolution 720x480 --fixed-fps 60 --audio-driver Dummy res://tests/ui_review.tscn
```

[界面主题](../docs/ui_themes.md)可用 `python tools/scripts/preview_theme.py ember --godot $godot` 对比原版与自定义主题。它也会检查标题、天气取消、转职选择和确认画面。给 ui_review 或 test_suite 的用户参数加 `--ui-theme=ember` 可以单独切换。独立执行 `& $godot --headless --path . --script res://tests/test_ui_theme.gd` 验证回退，预期五条故意输入错误触发的警告，结束标记为 `THEME CHECK COMPLETE 0`。

截图保存在 `tests/.runtime_saves/ui_review/after/`。改用 `--resolution 240x160` 时写入 `native/`。加 `--headless` 仅运行逻辑检查。成功标志为 `UI REVIEW COMPLETE 0` 且没有脚本报错。检查包含成长率边界、切换人物刷新、R 键说明避让、存档滚动与末项可见性。另有战斗预报、对白、商店、交换、运输队、经验与升级画面，检查对白逐行推进和商店说明切行。预报采用演示攻击序列，商店使用隔离钱包，加点采用指定增量。

## 按改动选用例

| 改动 | 可选的 `-Cases` 名称 |
| --- | --- |
| 战斗、装备、范围与技能 | `bm_public_api`, `item_lifecycle`, `attack_range_union`, `unified_skills`, `strike_skills`, `regressions` |
| 对话与菜单 | `dialogue_cursors`, `regressions`, `shop`, `preparations_ui` |
| 地图、移动与难度 | `level_scenes`, `tileset_resources`, `story_maps`, `movement_rules`, `allied_turns`, `difficulty_and_new_features` |
| 序章和前期战役 | `prologue_and_boosters`, `ch1_convoy`, `ch1_garr_and_balance`, `story_campaign`, `campaign_finale` |
| 中后期战役 | `campaign_late`, `campaign_13_15`, `campaign_16_18`, `campaign_19_21`, `campaign_22`, `campaign_ending` |
| 存档与跨章状态 | `campaign_save`, `save_system`, `tactical_save`, `chapter_rule_lifetime` |

用例全集见 [test_suite.gd](test_suite.gd)，已知失败见[工作看板](../docs/issue.md#自动化回归待排查)。章号对应现行战役。无界面通过后，按改动补看实际布局、回合节奏和连续演出。触控单测命令见[移动端说明](../docs/ui_and_interaction.md#测试与导出)。

## 运行与隔离

- 所有用例在项目 autoload 初始化之后作为 Node 运行，不再使用 `-s` 启动 SceneTree 测试。
- `test_case.gd` 提供完成信号。套件默认超时为 30 秒，部分章节及资源用例在 `test_suite.gd` 中单独延长。
- `test_runner.gd` 保留原集成测试；完整入口是 `test_suite.tscn`。
- `test_campaign_save.gd` 使用真实章节装配、JSON 文件和加载流程，检查章中恢复、跨章成长、装备绑定、事件、救援、仓库、支援、备份和槽位隔离。
- `test_regressions.gd` 走真实法杖确认、动画/无动画结算、耐久中断、攻击资格、AI 武器选择、再移动和败北界面。
- 存档测试显式覆盖存储目录到 `res://tests/.runtime_saves/` 下，目录已忽略；不删除或改写玩家 `user://` 槽位。

### 移动、战术技能与 AI

- `movement_rules` 覆盖预览返回原点、再移动和递令遭遇伏兵、AI 遵守章节禁入格。
- `tactical_save` 通过第 10、12 章真实存档检查递令、稳阵与备份轮换。
- `item_lifecycle` 包含同包排序、满包互换、拒绝非法转移和装备实例检查。
- 可选的 `godot --headless --path . res://tests/test_suite.tscn -- ai_benchmark` 使用困难模式第 3、10、16 章固定初始站位，各运行五轮。检查目标、武器与落点稳定性，报告整批决策耗时中位数（微秒）。该用例不含动画，也不纳入默认套件。比较性能时使用相同机器、引擎与阵容，避免同时运行其他测试。

### 物品与商店

- `fe8_item_catalog`：138 件原版资源全量加载、九类运输队、逐件 JSON 存档往返、模板实例隔离及背包上限。
- `shop`：三店默认货单、买入/取消/出售确认、余额、耐久折价、满包寄送与满仓失败原子性。
- `party_funds`：共用钱包存档往返、章节继承与旧存档兼容；`deferred_items`：未实现道具不误消耗、特殊法杖不误入治疗。
- 在编辑器打开 `tests/shop_demo.tscn` 按 F6，按 1/2/3 切换三类商店，使用独立钱包与仓库。直接在 `tests/test_shop.tscn` 按 F6 也会进入同一预览。方向键选择、Z 确认、X 返回、S 查看说明，Enter 跳过对话。自动化可用 `--headless` 单独运行 `tests/test_shop.tscn`，或通过测试套件执行 `shop`。
- `tests/shop_capture.tscn` 为非 headless 视觉检查入口，截图写入 `tests/.runtime_saves/shop_*.png`；需作为普通场景启动，以便先初始化 autoload。

### 章节与演出

- `QuietPrologue` / `QuietChapter` 仅跳过自动开场，不替换生产的单位、UI、保存、恢复及结算实现。

- `battle_animation_resources` 加载全部战斗资源，检查待机、别名、纹理与施法阶段，
  实际验证必杀接普攻、回避和普通/必杀施法的单次命中与待机收尾；允许 180 秒完成全量资源加载。

## 友军通行与绿色回合回归

`allied_turns` 覆盖狭窄通道穿过同队/友方单位、敌对阻路、普通移动与再移动的占用落点拒绝、绿色 AI 穿过同队阻挡后实际攻击、绿色治疗蓝军、三阵营回合顺序、横幅期间输入锁定，以及说得后跳过绿色阶段。该用例已加入统一测试入口。
