# Lost 内容创作工具 · v1 独立战役模板

需要独立编辑和校验战役时可构建 [P11 工坊源码审阅包](../release/README.md)。它使用色块地图，不含游戏运行时。下文的试玩与导出步骤适用于完整开发工程。

**从战役工坊开始**　Windows 双击 [LostCreator.cmd](../../LostCreator.cmd)，可以新建战役、[编辑地图和预览增援](creator.md#地图编辑与回合预览)、复制 AI 创作指令、测试和启动游戏。见[工坊使用说明](creator.md)。

在工坊右上角选择 **美术与音频**，可以为每部战役设置独立的图片与声音，并交换 [ZIP 资源包](media.md)。

目标：让玩家告诉任意 AI 想做怎样的战棋，AI 能以数据文件表达并自行检查，而不是每个角色、每章都修改引擎。Lost 原作是使用同一套引擎的作品，不是格式规范本身。

## 独立三章战役（P6 本地模板）

完整工作流（内容命令重定向到文件或管道时，其标准输出和标准错误固定为 UTF-8；无需设置 `PYTHONUTF8`，Windows 也可按 UTF-8 解码）：

```bash
python -m pip install -r tools/content/requirements.txt
python tools/content/new.py my_game --name "我的战棋"
python tools/content/campaign.py examples/content/my_game --godot godot
python tools/content/campaign.py examples/content/nameless_banner --godot godot
```

示例 [《无名之旗》](nameless_banner.md) 有六名可玩角色（含可选招募）、五职业、十技能，歼灭、坚守、占领三章。运行独立标题，新游戏/继续、战斗存档、章节继承及通关记录均与旧 Lost 主线分开。默认创作命令生成一个一章起步包；`--empty` 创建不含战役的空白结构。直接预览单章仍使用旧入口，下方说明不变。

- [战役格式](campaign_format.md)（有序章节、条件部署、招募、胜利条件）。
- [事件运行时](event_runtime.md)（回合及原生对话招募、稳定 ID）。
- [战役存档](campaign_save.md)（独立槽位、原生快照、跨章继承）。
- [本地发行检查](release_checklist.md)（独立项目、导出、资产授权限制）。

**内容编译、真实运行和正式公开发布是不同验收。** 当前源码模板复用已有 Lost 美术和音频，仅用于本地验证；不宣称整套资源已获开源再分发授权。旧主线没有全量迁移。

## 原有独立单章预览

旧 P3/P4 单章预览（`preview.py`，含 `--check-only` 与 `--no-events`）仅支持歼灭 `rout` 目标。坚守 `survive` 和占领 `seize` 会在编译/启动预览前明确拒绝，不会显示 READY；若需体验这两种目标，请在 manifest 声明有序 campaign，并使用上面的 `campaign.py` 独立战役入口（可只声明一章）。

1. 在仓库根目录安装 Python 3.11+ 环境中的校验依赖：

   ```bash
   python -m pip install -r tools/content/requirements.txt
   ```

2. 查看 [最小原创样例](../../examples/content/first_pack/manifest.json)，复制目录后改内容清单和数据。
3. 执行 `python tools/content/validate.py examples/content/first_pack`。成功以退出码 0 和 `CONTENT VALIDATION PASSED` 为准；错误以文件、JSON Pointer 和诊断代码定位，修改后重新检查。
4. 执行 `python -m unittest discover -s tests/content -v` 验证格式校验工具本身。
5. 编译并启动独立实验预览（把 `godot` 换成本机 Godot 4.8 可执行程序路径；首次运行需在 Godot 编辑器完成项目导入）：

   ```bash
   python tools/content/preview.py examples/content/first_pack first_watch --godot godot
   python tools/content/preview.py examples/content/second_pack last_post --godot godot
   ```

   可使用 `--no-events` 仅预览 P3 地图与战斗；编译实验见 [compiler.md](compiler.md)。**校验、加载和通关是不同的验收。** 不支持自定义战役持久化、完整剧情招募、导出发行，不能取代原 Lost。

## 规范索引

- [架构和迁移边界](architecture.md)：P0 审计、ID、数据权威、里程碑。
- [角色与职业](characters_and_classes.md)：初始能力、成长、物品、装备限制。
- [技能](skills.md)：真实 Skill 能力子集。
- [地图与关卡](maps_and_chapters.md)：图块 ID、格坐标、单位实例。
- [事件与对白](events.md)：仅定义 P1 结构与未来 P4 语义。
- [独立关卡原型](experimental_level.md) 与 [声明式事件原型](event_experiment.md)：引擎实际预览及当前限制。
- [AI 创作指引](ai_authoring.md)：从自然语言到验证成功的操作顺序。

现有主线所有场景、剧情及旧存档路径保持原状，战役恢复新增可覆写入口，默认行为不变。新内容包引用仓库中已有的美术与物品模板用于本地实验；不意味着这些资源可以任意再发布。正式开源前须梳理引擎许可证、原创素材及第三方授权。

Codex 项目内技能：[lost-content-authoring](../../.agents/skills/lost-content-authoring/SKILL.md)，将任务限制在内容包和独立预览的实际能力内。
