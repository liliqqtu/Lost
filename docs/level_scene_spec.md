# 关卡场景（`level_*.tscn`）通用创建与维护规范

这里约定关卡装配、坐标、数据来源与校验。路线、视野、目标顺序、增援时点、敌人行为和镜头可以围绕玩法重新设计。下文的章节编号采用[当前运行场景](../scripts/campaign_snapshot.gd)，涉及新版故事时先核对[新旧章节对照](story/worldstory.md#新旧章节对照)。

## 关卡设计与试玩

从玩家第一次获得信息的回合开始推演。若设计意图是让玩家在救援和分兵之间取舍，先确认两条路线都赶得上，再比较各自的风险与代价。检查普通和困难模式、可选角色缺席，以及读档后关键事件能否继续。

例如第三章的石闸会截断后续增援。[章节测试](../tests/test_story_campaign.gd)能验证指令和胜利条件，测试里直接移动单位到事件格，无法验证真实回合预算。要判断落闸是否形成战术选择，还需从[实际出场格](../scene/level/level_3/level_3.tscn)走到操作格，对照[增援时点](../scene/level/chapter_layouts.gd)记录能阻断哪一波。具体疑点见[工作看板](issue.md#设计待验证)。

---

## 1. 标准场景树结构

`scene/level/level.gd`（`class_name Level`）在 `_ready()` 阶段通过固定节点路径绑定核心组件。任何 `level_*.tscn` 必须提供以下骨架节点（名称严格区分大小写）：

```text
LevelN (Node2D)                   # 挂载继承自 Level 的脚本（如 level_0.gd 或 story_chapter.gd）
├── Camera                        # 实例：res://scene/ui/camera.tscn（自动适配地图边界）
├── TileMapLayer                  # 地形层（TileMapLayer，绑定合规 TileSet）
├── HighLightMapLayer             # 移动/攻击高亮层（TileMapLayer + res://assets/graphics/UI/maphighlight.png）
├── Units                         # 单位总容器（Node2D）：初始我方与绿色友军直接置于此节点下
│   └── Enemy                     # 敌军容器（Node2D）：困难模式全部非增援初始敌人必须置于此节点下
├── Cursor                        # 实例：res://scene/ui/cursor.tscn（编辑器默认对齐主角忒初始格）
└── CanvasLayer                   # UI 画布层
	├── Phase Switch Shadow       # 可选（TextureRect 背后的半透明遮罩 ColorRect，默认隐藏）
	└── Phase Switch              # 必须存在（TextureRect，回合切换横幅，默认 visible = false）
```

### 运行期动态挂载节点（勿在 `.tscn` 重复摆放）
以下节点均由 `Level._ready()` 与子系统动态实例化并挂入场景，制作 `.tscn` 时无需手工创建：
- `BattleManager`、`LevelAudio`、`Interactables`（由 `scripts/map_tile_objects.gd` 按 `TileMapLayer` 与 `get_tile_objects()` 自动扫描生成）
- `CanvasLayer` 下的面板：`TerrainInfoPanel`、`Battle Preview`、`Action Menu`、`WeaponSelectMenu`、`ItemMenu`、`TradeMenu`、`Convoy`、`UnitInfoPanel`、`InfoViewer`、`Talk` 及 `LevelSystemUI` 菜单
- `BattleAnimation` 在本关首次播放战斗特写时创建，挂在 `CanvasLayer` 内的人物信息与对话面板下方。
- 第 2 至第 24 章的地图目标菱形标记 `StoryMapMarker`（由 `story_chapter.gd` 在 `_on_level_ready()` 中添加到 `TileMapLayer`）

---

### 地图天气

`Level` 自动将天气层放在 Units 与 Cursor 之间。场景只需在根节点设置 `chapter_weather`，无需手工添加天气节点。0 保留原图，1 至 6 依次表示日光、月夜、阵雨、山雾、落雪、雨雾，7 为动态循环。默认仅第一章配置日光。

剧情或回合回调可调用 `level.set_weather(3, 4.0)`，表示在 4 秒内转为阵雨。固定预设之间支持渐变，进入或离开动态循环时直接切换。玩家设置为「随章节」时服从剧情，其他模式采用玩家选择。天气只影响画面，不改变战斗视野、寻路、移动力与地形加成。详见[天气试验场](../tests/weather/README.md)。

## 2. 单位摆放与阵容配置

### 2.1 场景坐标与阵容筛选

- `level_*.tscn` 保存预摆单位的唯一出场坐标。在 Godot 里拖动节点并保存后，章首开战会用新的格子。`ChapterRoster.build()` 先按 `unit_id` 收集坐标，再清理预摆节点并按难度生成单位。开场演出可临时从别处入场，抵达出场格时也读取同一坐标。`Units` 和 `Units/Enemy` 使用关卡原点，位置按 16 像素网格对齐。
- `chapter_layouts.gd` 及 `chapter_layouts_late.gd` 管理阵容、难度、继承资格和增援时机。已预摆的条目写 `[unit_id, team, options]`，未预摆的写 `[unit_id, cell_x, cell_y, team, options]`。`options` 可以省略。
- 编辑器显示困难难度可能出场的首发单位。游戏根据当前难度筛选 `base` 和 `hard_extra`，困难追加的单位不会进入普通战局。章中读档会恢复存档里的实时格坐标。

### 2.2 各节点过滤规则
| 节点路径 | 纳入规则 | 排除内容 |
| --- | --- | --- |
| `Units/Enemy/*` | `chapter_layouts.gd` 困难模式（`base` + `hard_override` + `hard_extra`）中全部 `team == 1` 且未设置 `wave`（或 `wave == 0`）的敌军，包含第 0 章开场伏兵（`hidden_start = true`） | 凡配置了 `wave > 0` 的脚本/回合增援敌军均**不放入**场景（由关卡事件动态显形或创建，避免遮挡出生格） |
| `Units/*` | `base` 中常规首发的我方（`team == 0`）与绿色友军（`team == 2`，如护送车队、伤员、瓦匠） | `optional: true` 的跨章继承角色（视存档决定是否出场）；`wave > 0` 的后援角色（若事件脚本直接引用预摆节点名如第 0 章 `Units/Isar`，须设 `visible = false` 并放在其登场坐标） |

### 2.3 节点命名、外观与属性要求
- **节点命名**：优先使用条目中的 `node_name`，否则采用与 `chapter_roster.gd` 一致的 `id.capitalize().replace(" ", "")`（下划线转空格并各词首字母大写后去空格，例如 `soldier_a -> SoldierA`、`beast_a -> BeastA`）。
- **场景模板与配色**：
  - 敌军优先实例化 `scene/character/units/enemy/<scene>.tscn`（其中魔物统一使用 `story_beast.tscn`）。所有敌军模板场景的 `MapSprite2D` 材质应预设 `shader_parameter/team = 1`，确保在 2D 编辑器中直接呈现红军配色。
  - 我方主角团使用 `scene/character/units/player_team/<id>/<id>.tscn`。绿军马车车队使用 `transporter.tscn`，平民使用 `scene/character/units/npc/villager.tscn` 或 `villager_f.tscn`。关卡在阵容条目的 `scene_path` 指定平民场景。
- **静态检查关键字段**：即使未触发 `_ready()`，场景实例化的预检测试（如 `tests/test_runner.gd`、`tests/test_level_scenes.gd`）也会直接读取 `.tscn` 节点属性：
  - 每个单位的 `position` 必须严格等于 `Vector2(cell) * Global.TILE_SIZE`（`16` 像素/格）。
  - Boss 节点必须写入 `is_boss = true`、`unit_name`，且 `class_data` 指向对应的专属职业资源（如 `boss_zaka.tres`、`boss_brett.tres`、`story_boss_2/4/5/6/7/8/9/10/11/12/13/14/15.tres`）。
  - 敌军节点应同步困难模式下的 `lv`、`max_hp`、`hp`、`str`、`mag`、`skl`、`spd`、`def_h`、`res`、`luk`、`move`、`con`、`inventory`、`current_weapon`、`ai_mode`、`ai_alert_range`、`drop_last_item`，以便在 Inspector 直接核对数值与武器配置。

---

## 3. 坐标、地图瓦片与脚本规范

1. **坐标规范**：遵守 [AGENTS.md](../AGENTS.md) 核心约束——格子坐标统一用 `Vector2i` 和 `cell`，多个格子可写作 `start_cell`、`target_cell`。预摆单位的 `position` 按 `16×16` 网格对齐（即 `x * 16, y * 16`）。
2. **地形与图块集**：
   - 使用 Tiled 的地图在 `tools/tiled/` 下维护。若 `.tmx` 由下方脚本生成，先改生成源，避免重新导出时丢失修改。
   - `TileMapLayer` 所用 `TileSet` 必须符合 [地图瓦片集属性规范](tileset_resources.md) 与 `data/terrain/tileset_catalog.json` 字段定义，不得出现空白占位图块或未定义地形名。
   - 若关卡包含第 2–6 章的程序化地图布局修改，请先编辑 `tools/scripts/story_map_layouts.py`，再运行 `python tools/scripts/build_story_maps.py`（该脚本仅更新 `TileSet` 引用与 `tile_map_data`，会保留已同步的 `Units` 与 `Units/Enemy` 节点）。
   - 第 7–15 章通过 `tools/map_pipeline/build_finale_maps.py`（7–9 章）、`build_chapters_10_12.py`（10–12 章）及 `build_chapters_13_15.py`（13–15 章）维护，从蓝图编译 Tiled 草图、导出 TileSet 并更新场景地形，再运行 `sync_level_units.py` 同步单位。可用 `--chapter N` 指定单章。
   - 第 16–18 章和第 19–21 章分别用 `tools/map_pipeline/build_chapters_16_18.py`、`build_chapters_19_21.py` 导出。第 20 章的雪地瓦片属性保存在 `tools/tiled/Lost_Snow_Quarry.tsx`。第 19–21 章的开门与护送由 `scene/level/grain_road_rules.gd` 调度。
   - 第 22 章用 `tools/map_pipeline/build_chapter_22.py` 导出。接应、撤离、敲轨和无面将破甲由 `scene/level/echo_stair_rules.gd` 调度。
   - 第 23 章和终章用 `tools/map_pipeline/build_chapters_23_24.py` 导出。第 23 章的东栅门、护送与达宁加入由 `scene/level/witness_hall_rules.gd` 调度。终章的携铃、掉铃、压制魔王和落闸由 `scene/level/bell_sealing_rules.gd` 调度。
   - `HighLightMapLayer` 在 `.tscn` 内保持瓦片为空，仅携带高亮图集定义。
3. **脚本职责与拆分**：
   - 通用剧情章节在根节点挂载 `res://scene/level/story_chapter.gd` 并设置 `chapter` 导出变量。复杂跨章规则用独立的 `RefCounted` 子模块实现。
   - 拥有独立开场导演或特殊逻辑的关卡编写专用脚本并 `extends Level`。按职责和可读性决定是否拆分脚本。复杂开场演出或机制可按职责拆出独立 `RefCounted` 子模块（参见 `scene/level/level_0/prologue_opening.gd`）。
4. **可交互物**：
   - 在 `TileMapLayer` 上摆好对应地形图块后，在关卡脚本重写 `get_tile_objects()` 按 `Vector2i` 格子键配置宝箱奖励与替换图块 ID、可破坏墙壁耐久与替换地面、以及武器/道具店货单；民居对话/奖励覆盖 `get_village_dialogue(cell, unit)` 与 `get_village_reward(cell)`。

---

## 4. 新建或更新关卡的标准流程与校验

移动已有首发单位时，直接在 `.tscn` 中编辑位置并保存。新增首发单位时，同时在场景摆出节点并在阵容表登记同一个 `unit_id`。

1. **编辑数据与地形**：
   - 在 `TileMapLayer` 绘制地图（或更新 `story_map_layouts.py` 后执行 `build_story_maps.py`）。
   - 在 `scene/level/chapter_layouts.gd` 中编写或调整普通/困难敌军配置、Boss、掉落与增援波次。
2. 调整职业、物品或数值时，用 `python tools/scripts/sync_level_units.py --chapter N` 同步该章预览属性，把 N 换成运行章号。脚本按场景中的出场格更新节点，将 `Cursor` 对齐主角起点。省略章节号会重写全部关卡。只拖动站位时，保存场景后直接校验。
3. 在项目根目录验证预摆与场景。第一条仅检查，第二条审计地形、出生格和可达性，第三条用 Godot 4.8 检查场景契约。

```powershell
python tools/scripts/sync_level_units.py --check
python tools/level_audit.py
$godot = 'E:/Godot/Godot_v4.8-stable_win64/Godot_v4.8-stable_win64_console.exe'
./tests/run_tests.ps1 -Godot $godot -Cases level_scenes
```

地形变更加测 `tileset_resources`、`story_maps`。目标、阵容或事件变更加测对应章节与难度，跨章变化要覆盖继承和结局。用例选择及完整回归见[测试说明](../tests/README.md)。
