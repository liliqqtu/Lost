# Lost 内容创作工具 · v1 实验阶段

目标：让玩家告诉任意 AI 想做怎样的战棋，AI 能以数据文件表达并自行检查，而不是每个角色、每章都修改引擎。Lost 原作是使用同一套引擎的作品，不是格式规范本身。

## 从这里开始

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

现有主线所有场景、剧情及存档保持原状。新内容包引用仓库中已有的美术与物品模板用于本地实验；不意味着这些资源可以任意再发布。正式开源前须梳理引擎许可证、原创素材及第三方授权。

Codex 项目内技能：[lost-content-authoring](../../.agents/skills/lost-content-authoring/SKILL.md)，将任务限制在内容包和独立预览的实际能力内。
