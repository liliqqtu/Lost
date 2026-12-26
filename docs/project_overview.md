# Lost 项目总览

Lost 使用 Godot 4.8 和 GDScript。本页按改动目标索引相关文件，开发约定见 [AGENTS.md](../AGENTS.md)，已知问题和待验收项见[工作看板](issue.md)。

## 怎样使用这些资料

| 要回答的问题 | 查哪里 |
| --- | --- |
| 玩家现在会遇到什么？ | 运行相应场景，对照脚本、资源、存档和[测试](../tests/README.md)。下文流程描述当前版本。 |
| 哪些设计需要延续？ | 先看任务要求和对应专题里的体验目标。角色选择与世界规则见[剧情总纲](story/worldstory.md)和[人物卡](story/character/)。旧布局、配色、台词和分镜可继续打磨。 |
| 新版剧本对应哪个场景？ | [新旧章节对照](story/worldstory.md#新旧章节对照)列出目标映射。当前存档用[原战役编号](../scripts/campaign_snapshot.gd)。写回对白前先做[只读比较](story/worldstory.md#对白迁移)。 |

## 玩家流程

1. **标题与选档**。新游戏选难度后直接进入序章。继续游戏进入槽位记录的章节。章首存档走开场流程，章中存档恢复到已保存的玩家回合。
2. **关卡开场与回合**。开场剧情结束后交还操作。选中单位、确认落点，再按当前条件选择攻击、道具、对话、救援或待机等指令。玩家回合结束后进入敌方回合，再轮到可行动的绿色友军，随后开始下一轮。
3. **行动结算**。攻击先选武器和目标并查看预报，确认后播放战斗特写或地图演出。结算伤害、耐久、经验和技能效果，再按条件处理再移动或结束行动。章节也会在指定时点处理增援、对话和目标检查。
4. **胜利与败北**。战斗演出与经验结算结束后回到地图，由行动收尾检查胜负。胜利后播放章节结尾，玩家可以选择槽位保存或跳过写盘，随后进入下一章。最后一章结束后回标题。败北可以重试或回主菜单。重试优先读取当前槽位的有效存档，无法从存档进入时重开当前地图。

章节剧情见[剧情大纲](story/worldstory.md)，读档和跨章的细节见[存档约定](fixes_and_save_format.md)。

## 架构与交接

| 环节 | 职责与交接 |
| --- | --- |
| 进入章节 | [标题](../scene/ui/title_screen.tscn)进入[选档](../scene/ui/save_slot_menu.gd)。新建或载入会话后，由 [SceneTransition](../scripts/scene_transition.gd) 切换场景。 |
| 装配章节 | [Level](../scene/level/level.gd)接入地图、单位、对话、事件和 UI，并恢复载入的进度。[关卡界面装配](../scripts/level_ui_builder.gd)按绘制顺序创建面板，战斗特写在首次使用时加载。[阵容装配](../scene/level/chapter_roster.gd)按章节配置和存档队伍生成单位。各章脚本提供剧情、事件和目标。 |
| 指令与回合 | [BattleManager](../scripts/battle_manager.gd)持有战场状态和顶层输入，通过[指令模块](../scripts/battle_unit_commands.gd)处理菜单行为，通过[回合模块](../scripts/battle_phases.gd)调度各阵营和回合事件。 |
| 战斗与终局 | [战斗计算](../scripts/battle_calculator.gd)提供预报数值与打击序列，[战斗执行](../scripts/battle_combat.gd)结算并驱动演出。行动结束由 `BattleManager.finalize_action()` 收尾，胜负信号交给关卡处理。 |
| 存档与跨章 | [SaveManager](../scripts/save_manager.gd)管理槽位、会话和文件读写，[CampaignSnapshot](../scripts/campaign_snapshot.gd)捕获或恢复战局并交接跨章队伍。章中存档恢复位置、行动状态和事件进度等战局信息，跨章存档带走队伍成长、装备、资金和运输队等长期进度。 |

## 玩法与设计依据

- **战斗基线**。沿用 FE8 式格子移动、武器相克、攻速追击和武器耐久。命中、伤害、出手顺序与技能触发条件查[战斗规则](combat_system.md)。
- **单位与成长**。个人、职业、武器技能都使用 `Skill` 资源。装备、背包、武器熟练度和支援规则查[单位与物品](unit_and_items.md)。
- **Lost 的关卡规则**。每章各自设置胜负条件、增援、招募和特殊指令。例如第三章有瓦匠撤出和落石闸的事件。修改触发条件或设计新的过关方式时，先查对应的[章节剧本与地图事件](story/level/)。
- **交互与演出**。地图与战斗特写使用同一套战斗规则。菜单焦点、信息窗避让和演出样式查 [UI 与交互](ui_and_interaction.md)及[战斗动画资源](battle_animation_resources.md)。

记录新决定时，把触发条件、玩家能感知的结果与原因写在对应专题或章节。提案、已确定但待实现的设计和当前行为分开标明，其他文档链接到该处。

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
| 敌军位置、出场阵容、增援和难度 | [关卡场景规范](level_scene_spec.md)、[本章地图与事件](story/level/)、[单位与物品](unit_and_items.md) | 首发单位在[关卡场景](../scene/level/)中拖动，保存后即改变格坐标。[阵容配置](../scene/level/chapter_layouts.gd)管理难度、出场名单和未预摆单位的坐标。[校验及预览属性同步](../tools/scripts/sync_level_units.py)保留场景中的出场格。 |
| 章节对白、招募、胜负目标和特殊指令 | [对白迁移](story/worldstory.md#对白迁移)及[本章剧本](story/level/) | [运行时对白](../data/story/)由[对白读取器](../scripts/chapter_dialogue.gd)按键收集。触发条件和目标查本章脚本、[章节目录](../scene/level/story_chapter_catalog.gd)和[章节规则](../scene/level/chapter_rules.gd)。 |
| 保存、继续、重试、跨章继承 | [存档约定](fixes_and_save_format.md) | [关卡系统菜单](../scripts/level_system_ui.gd)、[槽位与会话](../scripts/save_manager.gd)、[战局快照](../scripts/campaign_snapshot.gd) |

## 怎样判断改动有效

- **界面**要用真实角色、物品和长文本走一遍选择与取消。看玩家能否辨认当前焦点、比较收益和风险，并回到原位置。
- **关卡**要按实际出场格、移动力和事件时点推演关键回合。检查玩家何时得到信息、何时能行动，以及不同选择有没有不同后果。
- **演出**要考虑玩家此时知道什么，决定用动作、镜头、声音或对白交代信息。连看演出前后的操作，确认跳过与正常播放到达同一战局。

需要复现问题时，说明从哪一步进入、看到什么、希望改变什么即可。开放设计可以从体验目标出发，先试做再决定细节。
