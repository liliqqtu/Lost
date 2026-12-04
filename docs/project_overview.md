# Lost 项目总览

Lost 以《圣魔之光石》（FE8）的回合制战棋为玩法基础，在 Godot 4.7 中实现自己的章节、角色、关卡目标和技能。这里串起游戏流程和系统职责，也可以按[修改目标](#按修改目标查找)快速定位资源、场景、脚本和设计说明。开发约定见 [AGENTS.md](../AGENTS.md)。

## 玩家流程

1. **标题与选档**。新游戏选难度后直接进入序章。继续游戏进入槽位记录的章节。章首存档走开场流程，章中存档恢复到已保存的玩家回合。
2. **关卡开场与回合**。开场剧情结束后交还操作。选中单位、确认落点，再按当前条件选择攻击、道具、对话、救援或待机等指令。玩家回合结束后进入敌方回合，再轮到可行动的绿色友军，随后开始下一轮。
3. **行动结算**。攻击先选武器和目标并查看预报，确认后播放战斗特写或地图演出。结算伤害、耐久、经验和技能效果，再按条件处理再移动或结束行动。章节也会在指定时点处理增援、对话和目标检查。
4. **胜利与败北**。战斗演出与经验结算结束后回到地图，由行动收尾检查胜负。胜利后播放章节结尾、尝试自动保存，再进入下一章。最后一章结束后回标题。败北可以重试或回主菜单。重试优先读取当前槽位的有效存档，无法从存档进入时重开当前地图。

章节剧情见[剧情大纲](story/worldstory.md)，读档和跨章的细节见[存档约定](fixes_and_save_format.md)。

## 架构与交接

| 环节 | 职责与交接 |
| --- | --- |
| 进入章节 | [标题](../scene/ui/title_screen.tscn)进入[选档](../scene/ui/save_slot_menu.gd)。新建或载入会话后，由 [SceneTransition](../scripts/scene_transition.gd) 切换场景。 |
| 装配章节 | [Level](../scene/level/level.gd)接入地图、单位、对话、事件和 UI，并恢复载入的进度。[阵容装配](../scene/level/chapter_roster.gd)按章节配置和存档队伍生成单位。各章脚本提供剧情、事件和目标。 |
| 指令与回合 | [BattleManager](../scripts/battle_manager.gd)持有战场状态和顶层输入，通过[指令模块](../scripts/battle_unit_commands.gd)处理菜单行为，通过[回合模块](../scripts/battle_phases.gd)调度各阵营和回合事件。 |
| 战斗与终局 | [战斗计算](../scripts/battle_calculator.gd)提供预报数值与打击序列，[战斗执行](../scripts/battle_combat.gd)结算并驱动演出。行动结束由 `BattleManager.finalize_action()` 收尾，胜负信号交给关卡处理。 |
| 存档与跨章 | [SaveManager](../scripts/save_manager.gd)管理槽位、会话和文件读写，[CampaignSnapshot](../scripts/campaign_snapshot.gd)捕获或恢复战局并交接跨章队伍。章中存档恢复位置、行动状态和事件进度等战局信息，跨章存档带走队伍成长、装备、资金和运输队等长期进度。 |

## 玩法确定

- **战斗基线**。沿用 FE8 式格子移动、武器相克、攻速追击和武器耐久。命中、伤害、出手顺序与技能触发条件查[战斗规则](combat_system.md)。
- **单位与成长**。个人、职业、武器技能都使用 `Skill` 资源。装备、背包、武器熟练度和支援规则查[单位与物品](unit_and_items.md)。
- **Lost 的关卡规则**。每章各自设置胜负条件、增援、招募和特殊指令。例如第三章有瓦匠撤出和落石闸的事件。修改触发条件或设计新的过关方式时，先查对应的[章节剧本与地图事件](story/level/)。
- **交互与演出**。地图与战斗特写使用同一套战斗规则。菜单焦点、信息窗避让和演出样式查 [UI 与交互](ui_and_interaction.md)及[战斗动画资源](battle_animation_resources.md)。

引用 FE8 时写明沿用的是哪条规则。涉及 Lost 自己的决定时，在对应专题或章节写清触发条件和结果。可以用「待定」标记仍在讨论的内容，用「待实现」标记已决定但还没接入的内容。

## 按修改目标查找

| 想改什么 | 先读 | 打开这些文件 |
| --- | --- | --- |
| 标题、选档卡片、难度选择 | [UI 与交互](ui_and_interaction.md) | [标题场景](../scene/ui/title_screen.tscn)、[选档场景](../scene/ui/save_slot_menu.tscn)、[选档交互脚本](../scene/ui/save_slot_menu.gd) |
| 人物面板、属性箭头、信息窗 | [UI 与交互](ui_and_interaction.md) | [人物面板场景](../scene/ui/unit_info_panel.tscn)、[面板逻辑](../scene/ui/unit_info_panel.gd)、[InfoViewer](../scripts/info_viewer.gd) |
| 行动菜单、地图菜单、武器选择或战斗预报 | [UI 与交互](ui_and_interaction.md) | [行动菜单](../scripts/action_menu.gd)、[地图菜单](../scripts/map_menu.gd)、[武器选择](../scripts/weapon_select_menu.gd)、[预报场景](../scene/ui/battle_preview.tscn)、[预报逻辑](../scripts/battle_forecast.gd) |
| 商店和运输队界面、商品列表 | [UI 与交互](ui_and_interaction.md)、[单位与物品](unit_and_items.md) | [商店场景](../scene/ui/shop.tscn)、[商店逻辑](../scene/ui/shop.gd)、[运输队场景](../scene/ui/convoy.tscn)。关卡货单查本章脚本或共用[章节脚本](../scene/level/story_chapter.gd)。 |
| 战斗特写、命中特效、技能提示 | [战斗动画资源](battle_animation_resources.md)、[战斗规则](combat_system.md) | [战斗动画场景](../scene/ui/battle_animation.tscn)、[动画控制脚本](../scene/ui/battle_animation.gd)、[战斗特效](../scene/ui/battle_animation_fx.gd)、[地图演出](../scripts/battle_animation_actions.gd) |
| 经验条、升级面板 | [战斗规则](combat_system.md) | [经验条场景](../scene/ui/exp_box.tscn)、[升级面板场景](../scene/ui/grade_up.tscn) |
| 肖像、对话背景、地图精灵、UI 贴图 | [美术资源规范](assets.md) | [贴图目录](../assets/graphics/)、[对话场景](../scene/ui/talk.tscn)、[肖像和背景装配](../scripts/chapter_dialogue.gd)、[批处理工具](../tools/README.md) |
| 技能图标、技能效果 | [美术资源规范](assets.md)、[战斗规则](combat_system.md) | [技能资源](../data/skills/)、[技能图标](../assets/graphics/skill/)、[技能模型](../scripts/skill.gd)、[战斗计算](../scripts/battle_calculator.gd) |
| 武器、职业、角色或支援数据 | [单位与物品](unit_and_items.md) | [物品资源](../data/items/)、[职业资源](../data/class_data/)、[角色场景](../scene/character/units/player_team/)、[支援配置](../data/support/)、[单位脚本](../scene/character/units/unit.gd) |
| 关卡地图、地形、道路和门墙 | [关卡场景规范](level_scene_spec.md)、[地图瓦片规范](tileset_resources.md)、[本章地图与事件](story/level/) | [关卡场景](../scene/level/)的 `Units/Enemy` 同步展示困难模式非增援敌军。第二至第六章可用[地图布局源](../tools/scripts/story_map_layouts.py)和[地图生成脚本](../tools/scripts/build_story_maps.py)更新场景。[第七至第九章地图生成脚本](../tools/map_pipeline/build_finale_maps.py)更新 Tiled 草图、地形资源及场景。 |
| 敌军位置、出场阵容、增援和难度 | [关卡场景规范](level_scene_spec.md)、[本章地图与事件](story/level/)、[单位与物品](unit_and_items.md) | 各章共用[阵容配置](../scene/level/chapter_layouts.gd)和[兵种模板](../scene/level/enemy_archetypes.gd)，改完后用[场景单位同步脚本](../tools/scripts/sync_level_units.py)同步到 `level_N.tscn`。增援触发看[序章](../scene/level/level_0/level_0.gd)、[第一章](../scene/level/level_1/level_1.gd)或[第二至第九章事件调度](../scene/level/story_chapter.gd)。 |
| 章节对白、招募、胜负目标和特殊指令 | [剧情大纲](story/worldstory.md)及[本章剧本](story/level/) | 在本章 Markdown 修改对白，用[对白生成脚本](../tools/scripts/build_story_dialogue.py)更新[运行时对白资源](../data/story/)。触发条件和目标查本章关卡脚本及[章节规则](../scene/level/chapter_rules.gd)。 |
| 保存、继续、重试、跨章继承 | [存档约定](fixes_and_save_format.md) | [关卡系统菜单](../scripts/level_system_ui.gd)、[槽位与会话](../scripts/save_manager.gd)、[战局快照](../scripts/campaign_snapshot.gd) |

## 动手前写下修改说明

从上表找到对应位置，把下面几行写进聊天或任务说明。自己改和交给 Codex 改都可以用同一份说明。

```markdown
- **改动位置**（界面、资源或章节，已知时附上文件）
- **当前表现**（从哪一步进入，会看到什么）
- **期望改成**（在什么条件下，显示什么或发生什么）
- **范围**（作用于哪些界面、模式、角色或章节）
- **验收**（按哪些步骤操作，看到什么就算完成）
```

例如要改战斗技能提示，可以写「战斗特写里，右侧单位触发瞬杀时，在其名字下方显示瞬杀图标和文字，从右向左滑入后消失。进一场可触发瞬杀的战斗，确认图标、名称、位置和方向。」手动预览和自动化入口见[测试说明](../tests/README.md)。
