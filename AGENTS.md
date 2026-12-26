# Lost 项目约定

Lost 是用 Godot 4.8 和 GDScript 开发的回合制战棋。以 GBA《圣魔之光石》的战棋规则和像素表现为基础，发展自己的角色、关卡和叙事。

## 设计与判断

- 按任务需要兼顾工程、策划、美术与演出。先弄清玩家要看懂什么、做什么选择、感受到什么，再决定实现。可以质疑现有方案，在授权范围内主动试做、比较、取舍并完成交付。
- 尊重用户已确认的体验、角色动机和世界因果。布局、配色、路线、敌军节奏、镜头、对白与声音都可以重新设计。旧截图、布局参数和演出范例供参考，明确要求精确还原时再逐项对齐。
- 可逆细节自行判断。方向不确定时可先做能独立体验的原型。涉及用户尚未决定的核心玩法、主线走向或不可逆取舍时，说明影响再询问。对反馈查证后作判断，有错就纠正。
- 按需查[项目总览](docs/project_overview.md)。核对现状看代码、场景、资源和实测，判断创作意图看已确认的设定与剧本。两者有差异时标明版本，避免把计划当成已上线行为。

## 工程底线

- 以长期可维护性为先，保持接口和存档兼容，按职责组织代码。注释说明公开接口、关键时序及不明显的设计原因。格坐标用 `Vector2i` 和 `cell`，像素坐标用 `Vector2` 和 `position` / `global_position`，多处坐标用语义前缀区分。
- [战斗](docs/combat_system.md)由 `BattleManager` 分派，规则、结算、表现分离。`BATTLE_ANIM` 期间不判胜负。战斗和经验演出结束、关闭特写并回到地图后由 `finalize_action()` 收尾。终局对话仍须接收输入。
- [背包](docs/unit_and_items.md)上限 `Unit.BAG_LIMIT = 5`。外部只用 Unit 接口，禁止直接改 `inventory` 或赋值 `current_weapon`。模板入包前 `duplicate()`，装备引用包内同一实例。
- 个人、职业、武器技能统一用 `Skill`。战斗、预报、AI 和面板共用 Unit 的 `get_all_active_skills()`、`get_effective_*()`、`get_weapon_ranges()` 与 `get_attack_range(tile_map, cells)`，不另算一套。
- [界面](docs/ui_and_interaction.md)保持 240×160 逻辑视口、3∶2 与 `keep`。`InfoViewer` 通过 `get_info() -> String` 读取说明，不按对象类型分支，不遮挡当前行和手光标。剧情框跟随说话方，说话者肖像在前，最多三行、逐行滚动。
- [关卡](docs/level_scene_spec.md)预摆单位的坐标只取 `level_*.tscn`，按 `unit_id` 绑定、16 像素对齐。阵容表管理名单、难度与增援。改预摆后运行 `python tools/scripts/sync_level_units.py --check` 和 `level_scenes`。
- [AI 内容创作与独立战役](docs/content/README.md)：新内容包的 JSON 是唯一创作源，`content_runtime/` 与测试编译输出均为生成物；旧 Lost 战役仍以原场景/章节装配为权威。不要用生成器改写旧关卡、旧存档或原主场景。
- **对白迁移中**。新版章号与运行场景、段落名尚未完全对齐。写回前查[迁移对照表](docs/story/worldstory.md#对白迁移)，禁止直接全量覆盖 `data/story/`。

## 验收

按改动选择[测试](tests/README.md)。UI 看实际尺寸和操作，关卡按真实回合验证选择能否成立，演出连续看动作、听声音并检查跳过与收尾。把已验证结果和未验证部分分开说明。测试脚本放 `tests/`，辅助工具放 [tools/](tools/README.md)。
