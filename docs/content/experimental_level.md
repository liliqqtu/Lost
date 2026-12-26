# P3 独立可玩实验：第一哨

这不是 Lost 主线新增章节，也没有迁移现有战役。它以 `examples/content/first_pack` 的声明式地图和关卡为源，使用 P2 生成的原生角色资源、实际 Godot `TileMapLayer`、`Level`、`BattleManager` 和其现有寻路／菜单／战斗／敌方行动逻辑。没有第二套战斗规则。

## 运行

从仓库根目录：

```sh
python -m pip install -r tools/content/requirements.txt
python tools/content/validate.py examples/content/first_pack
python tools/content/build.py examples/content/first_pack
godot --headless --path . --editor --import --quit
godot --path . res://tests/content/content_experiment_level.tscn
```

请开启一个独立 Godot 进程（不要作为已运行主线的子场景加入）；编辑器中也可在 **没有运行任何游戏进程** 的情况下打开该场景运行 F6。开始会显示实验范围说明，确认后正式进入回合。使用原版方向键、Z 确认、X 返回／取消，原生作战目标菜单可查看胜负要求。地图菜单的「主菜单」在此实验中表示退出预览，不会进入 Lost 主线标题。胜败后确认即可结束预览。

P3 **不执行事件或增援**：样例中可见的林（蓝军）和巡卫 Guard 1（红军）参加战斗；第二名巡卫 Guard 2 被标为隐藏，其生成与激活需要 P4，暂不实例化。因此实验胜利条件为歼灭**在场**红军，败北条件为全体蓝军被击败。禁止在实验里保存、从战役槽位读取／重试或修改天气偏好；不生成新战役存档。本次只是用已有界面和战斗底层证明 AI 可独立定义地图及阵容，正式可导出的自定义战役需后续阶段支持。

## P5 通用预览入口

构建目录与内容包 ID／章节 ID 统一，不再要求用户编辑 Godot 脚本。建议 AI 或创作者通过一条命令打开已校验的内容：

```sh
python tools/content/preview.py examples/content/first_pack first_watch --godot godot
```

Windows 可将 `--godot` 指向具体 Godot 4.8 控制台 EXE；脚本通过参数数组启动，不经 shell。默认进入 P4 事件实验，若只希望保留 P3 可见单位的歼灭实验，添加 `--no-events`。添加 `--check-only` 只执行校验、构建和构建字节检查，不启动引擎。若需要无窗口的有限启动检查，使用 `--headless --quit-after 180`，检查日志中的 `CONTENT PREVIEW LOADED: <pack>/<chapter> WxH visible=N`（原生地图／阵容装配结束后输出）。包装脚本要求该标记、退出码 0 且没有意外引擎错误。固定帧数强制退出时可能发生既有的 ObjectDB／资源清理警告，仅这种明确的退出资源报错被排除，其他 ERROR 或 SCRIPT ERROR 会导致失败。启动检查不等同于实际回合测试。

包装脚本先检查清单与所有引用是否有效、章节是否登记；完整编译并检查生成物字节一致后才启动固定实验场景。Godot 仅接收一对 ID 参数 `--content-pack=<id> --content-chapter=<id>`，拒绝任意路径、多余参数、重复参数、缺少其中一项及非法 ID。默认 F6 场景仍使用第一哨示例。也可通过 Inspector 的 `pack_id` / `chapter_id` 选择已构建的包和章节，但推荐使用包装命令，确保输出与输入一致。

运行时由 ID 推导生成目录和描述文件，检查编译器的所有权文件所列 SHA256 和引用路径。它是本地生成文件的一致性校验，不是针对恶意第三方原生 Godot 文件的签名或沙箱。只在可信项目中运行；不要手工修改生成文件或在预览运行时同时重建同一包。包装命令提供独立进程和临时用户数据目录，不接触实际玩家槽位或天气偏好；本次实际验证为 Linux XDG 隔离，Windows APPDATA／LOCALAPPDATA 隔离已实现但未在物理 Windows 环境实机验证。P3/P4 均为测试预览，不支持持久化存档和发行打包。

## 数据路径与边界

- 编译器将已校验地图的稳定 tile ID 转换为原生 TileSet 的 source、atlas x/y、alternative 坐标，并生成 test-only 的结构化章节描述：`tests/.runtime_saves/content_build/nameless_banner_demo/chapters/first_watch.json`；P2 角色场景仍位于同一输出目录的 `characters/`。
- 实验场景 `tests/content/content_experiment_level.tscn` 默认使用上述示例描述，也可由受限的包和章节 ID 选择编译产物；不接受任意内容包路径或外部 GDScript。地图格通过原生 `TileMapLayer.set_cell()` 在 Level 初始化前装配。
- `_setup_units()` 用原生 PackedScene 实例化角色模板，并在 `add_child` 前写入自己的 instance ID、team、cell 和 position，通过 `BattleManager.add_unit()` 登记。Unit 自己拥有并初始化装备，不利用章号特殊的 ChapterRoster 配置逻辑重新覆盖角色属性。
- 使用现有 `BattleObjectives.check()` 的默认胜负判定，不加 chapter_rules，也不添加全局管理器。胜负信号转向本实验结尾对话。保存、主菜单和天气偏好写出回调均从实验中替换。SaveManager 存储目录为 `res://tests/.runtime_saves/content_experiment`，且以空会话开始；已有玩家存档无需操作。
- 此处生成文件不作为创作源；若要改变地图、单位的初始状态，应修改 `examples/content/first_pack` 或后续自定义内容包并重新编译。本阶段没有更改任何现有场景、预摆坐标或战斗规则。

## 独立自动化验证

```sh
godot --headless --path . --fixed-fps 60 res://tests/content/content_experiment_test.tscn
```

预期结束标记：`CONTENT EXPERIMENT ALL PASSED`；同时检查退出码和 Godot 脚本错误。测试以生产场景加载生成描述，检查地图 5×5、平原和森林图块 ID、森林移动消耗 2、初始格与阵营、装备隔离及会写入战役存档／天气偏好的回调已断开。随后驱动生产选择、真实动画移动、武器菜单、目标和战斗预报，执行实际攻击、武器耐久扣除、敌方行动、XP 结算、玩家第二回合及端到端 rout 判定，另验证独立败北信号。为稳定测试，首战仅在测试实例上将命中设为确定值，最后将敌人 HP 设为 1 以验证击败后的收尾；不改变源 JSON、生成资源或游戏公式。

本次验收使用 Godot 4.8 stable 官方引擎，测试在独立 Linux 用户数据目录运行，真实两轮行动全部通过。不证明完整主线迁移、事件执行或发行包支持。

### 第二个独立内容包（P5 交叉验收）

`examples/content/second_pack` 使用全新的内容包 ID `letter_beyond_the_rain`、章 ID `last_post`、7×6 地图及自己的角色、职业、技能与事件数据。无需为了此内容包添加脚本分支、修改资源路径或改动原战斗规则。

```sh
python tools/content/preview.py examples/content/second_pack last_post --godot godot --headless --quit-after 180
godot --headless --path . --fixed-fps 60 res://tests/content/content_experiment_generic_test.tscn -- --content-pack=letter_beyond_the_rain --content-chapter=last_post
```

实际 Godot 4.8 Linux 验收：第一条命令退出码 0，输出 `CONTENT PREVIEW LOADED: letter_beyond_the_rain/last_post 7x6 visible=3`；第二条完成 **59 项检查**，退出码 0，无警告或脚本错误。通用测试逐格检查 42 个原生瓦片与编译描述一致，核对 4 个角色实例的 ID、阵营和落点（3 个可见、1 个隐藏增援），验证原生首回合、事件登记、真实选择、移动动画、待机及操作收尾。测试未特判第二个内容包的角色名称或坐标，也未推进该包第二回合的实际事件执行；事件通用行为由 P4 独立测试覆盖。
