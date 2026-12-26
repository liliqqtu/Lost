# AI 创作指引（v1）

给 Agent 的任务示例：

> 在复制出的内容包中新建两个角色、一个职业、一个被动技能、一张小地图及一个回合增援事件。只修改包中的 JSON，使用明确的已有资源别名。通过校验器；不要修改 Lost 引擎、旧场景、旧剧情或存档。

## 步骤

1. 先阅读 [内容规范](README.md) 与任务涉及的 Schema；复制 [first_pack](../../examples/content/first_pack/manifest.json) 所在完整目录作为新内容包。
2. 声明包 ID；先创建职业、技能与已有物品/TileSet 的**明确别名**；再创建角色。按实际字段使用 `def_h`、`max_hp` 等，成长写职业，初始装备由现有 Unit 接口管理。
3. 新关卡声明正整数尺寸内的地图格，角色模板由关卡实例 ID 绑定。不要把新地图坐标写回旧 `level_*.tscn`。检查首发玩家与敌人、出生格不重叠。
4. 事件的引用单位必须存在且属于该章。对白中 speaker 引用实例 ID 或 narrator。隐藏增援仅可生成一次；未知条件/动作必须停止并说明，不要发明并声称可运行。
5. 每次小修改后执行 `python tools/content/validate.py <pack>`。针对诊断的文件与 JSON Pointer 修复，而不是删除必需约束、扩大白名单或更改验证器。
6. P2–P4 测试见 [编译实验](compiler.md)，通过 `python tools/content/preview.py <pack> <chapter_id> --godot <Godot路径>` 启动独立预览并实际验证地图和支持的回合事件。报告：校验、编译、实际加载、操作或通关的结果，以及哪些运行时能力尚未验证。禁止把通过 Schema 说成通关。

多个 Agent 协同：分工按文件或功能，指定接口、非目标、测试标准；并行只编辑不同文件，协调者审查冲突、跑完整入口和保留基线。发布不得把未获许可的第三方素材当成自由可再分发内容。

## 独立战役创作

使用 `python tools/content/new.py <id> --name "<标题>"` 创建新包（默认一个可运行的起步章）。阅读 [战役格式](campaign_format.md)，在 manifest 明确列出章节顺序；同一可继承角色跨章使用相同实例 ID 与角色模板。条件部署只允许先前实际招募并保留的角色。关卡开始与结束对白可以引用本章实例；战役目标只用已实现的歼灭、坚守、占领。执行 `python tools/content/campaign.py <pack-dir> --check-only`，再在专属标题入口进行新游戏、存档、继续、跨章通关验收。不要修改生成文件或旧游戏源数据。使用本地发行前先查 [授权边界](release_checklist.md)。
