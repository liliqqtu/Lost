# AI 创作数据 v1：地图与关卡

本页约定独立内容实验的编写格式。**P1 是结构与引用校验，不是运行时加载器，也不代表现有战役已迁移。** 现有 Lost 仍遵循 [关卡场景规范](../level_scene_spec.md)；本接口只针对新的实验内容，不写回主线剧情、场景或存档。

## 地图

地图 ID 和名称必填。选择清单中登记的现有瓦片集别名，而非直接写文件路径。例如在 manifest 的 `resources.tilesets` 中登记：

```json
{
  "fort": "data/terrain/chapter_2_tileset.tres",
  "temple": "data/Tilesets/Abandoned_temple.tres"
}
```

这两个资源都已核实具有单一图集与稳定图块 ID。清单路径必须是允许的仓库相对路径，位于 `data/terrain/` 或 `data/Tilesets/` 下的现有 `.tres` 文件。地图数据本身不允许任意资源路径。

`rows` 是二维矩阵，每行 1～100 格，共 1～100 行；所有行必须等宽，不能留空格。坐标从左上角 `[0,0]` 开始，向右是 x，向下是 y；`rows[y][x]` 即该格的图块 ID。不是按像素写坐标，也不是直接写 atlas 坐标、图集资源编号或地形大类。

下面是一个 4×3 的格式示例，两个图块 ID 均存在于堡垒瓦片集中：

```json
{
  "id": "demo_fort",
  "name": "堡垒试验场",
  "tileset": "fort",
  "rows": [
    ["fe8_fort_06_00", "fe8_fort_06_00", "fe8_fort_06_00", "fe8_fort_06_00"],
    ["fe8_fort_06_00", "fe8_fort_00_08", "fe8_fort_06_00", "fe8_fort_06_00"],
    ["fe8_fort_06_00", "fe8_fort_06_00", "fe8_fort_06_00", "fe8_fort_06_00"]
  ]
}
```

在所选 TileSet 的自定义属性中查 `图块ID`（目前为 `custom_data_2`）。例如 `fe8_fort_06_00` 对应平原，`fe8_fort_00_08` 对应森林。两者的 `地形ID` 分别是 `plains`、`forest`；地形 ID 用来分类，不唯一标识外观。后续可从该目录生成 AI 可查询的图块索引，但不宜从颜色或图片自动猜测通行属性。

v1 校验至少检查矩形尺寸、瓦片集别名已登记且指向允许的现有资源、每个图块 ID 在该瓦片集中唯一存在。移动规则仍由 Godot 的 `Pathfinder.get_terrain_cost` 与实际职业消耗表决定；`地面规则=按兵种` 或飞行标记不等于所有单位都能进入。不要额外实现另一套战斗或寻路规则。若静态检查没有职业消耗表可用，应明确标记未能验证通行性，由实际 Godot 测试补足。

## 关卡

示例如下（`demo_hero`、`demo_guard` 是示意性的角色 ID，需要在对应内容包中真实定义）：

```json
{
  "id": "demo_skirmish",
  "name": "堡垒遭遇战",
  "map": "demo_fort",
  "units": [
    { "id": "hero", "character": "demo_hero", "team": "player", "cell": [0, 1] },
    { "id": "guard_a", "character": "demo_guard", "team": "enemy", "cell": [3, 1] }
  ],
  "events": [],
  "objectives": { "victory": "rout", "defeat": "loss_all_players" }
}
```

- `unit.id` 是本章唯一实例 ID，对应运行期 `Unit.unit_id`。它与可复用的 `character` 模板 ID 分开。同一角色模板可给多个不同实例复用，运行时装备和状态仍须是独立实例。
- 阵营为 `player`（蓝军、0）、`enemy`（红军、1）、`ally`（绿军、2）。仅静态的初始出场格 `cell`，不允许阵容表/场景另外声明同一出场坐标。
- 可选 `hidden` 默认 false，表示初始隐藏。P1 不负责显示、激活、增援、招募或事件执行；因此首个可玩实验不应使用隐藏单位，且必须有至少一个可见蓝军和可见红军。
- `events` 只登记事件 ID，目前负责引用校验，保持显式数组（无事件时为空）。
- 旧 P3/P4 单章预览入口唯一胜利条件 `rout` 为消灭全部在场红军；败北条件 `loss_all_players` 为蓝军全灭。P6 正式独立战役还支持 `survive` 与 `seize`（见 [战役格式](campaign_format.md)）；单章预览会提前拒绝这两种目标，包括检查模式。沿用现有 `scripts/battle_objectives.gd` 默认判定及战斗特写结束后结算，不在本格式添加 Boss、章号、援军波次、难度覆盖、强制出击、守护、逃离、任意脚本等未经实现的字段。

语义层需要检查：角色、地图、事件引用是否存在；实例 ID 唯一；所有初始位置在地图边界内且互不重叠；至少存在可见蓝军与可见红军；在实际职业规则下出场格可通行。事件引用涉及某个单位时应依据本章实例 ID，而非模板 ID。检查失败应指出关卡、实例及字段路径，避免构建后静默跳过内容。

## 现有战役坐标与新内容的迁移边界

1. **现有 25 个运行关卡（0～24）：** `scene/level/level_N/level_N.tscn` 是预摆坐标的唯一权威，`chapter_layouts.gd` / `chapter_layouts_late.gd` 管理名单、难度、增援与可变属性。`ChapterLayouts.get_layout()` 把阵容规范为五列，x/y 为 null 则 `ChapterRoster.read_scene_cells()` 按 ID 取场景坐标；`ChapterRoster.build()` 再清理预摆节点、实例化运行单位。不把这些坐标重复写到新 JSON。
2. **新的独立实验内容：** JSON 是创作源，生成的 scene/资源是产物。将来若需要 Godot 编辑器双向创作，应提供显式导入导出命令和冲突检查，不能同时编辑两处并静默覆盖。
3. **以后迁移：** 每章分别指定哪份是编辑源，完成属性、坐标、难度阵容、回合事件、对白引用、存档恢复对照后才切换，并保留回归路径。不同章节脚本包含特殊规则，不能简单替换为统一的 rout 目标。现有对白仍处于迁移中。

## P3 实验装配建议（待实现）

以独立实验场景验证，而非加入已有战役章号。复用 `Level._ready()`、战斗系统、原始 TileSet 和相关 UI；保留 `TileMapLayer`、`HighLightMapLayer`、`Cursor`、`Camera`、`Units/Enemy`、`CanvasLayer/Phase Switch` 的既有节点约定。生成瓦片时，在通用 Level 初始化前完成地图，使镜头边界、寻路和交互扫描使用真实地图；角色装配通过 `_setup_units()` 等已有钩子。建议第一版通过离线生成原生场景/资源避免运行时未打包 JSON 的问题；地图编译可参照 `tools/map_pipeline/export_tmx_to_godot.py` 的既有编码，或通过 Godot 原生 API 设置 `TileMapLayer.set_cell`，再保存 PackedScene。

不要把新实验脚本挂载为 `story_chapter.gd` 的 25 号关卡：它有 2～24 的运行章号限制、专用规则和固定对白路径；`ChapterRoster` 的通用 Boss 生成仍按现有章号覆盖职业资源。不要只为了演示而硬编码新角色为 Lost 主角忒、直接修改战斗结算、引入任意 GDScript，或调整全局存档格式。

存档方面，`scripts/campaign_snapshot.gd` 目前以固定章节清单和场景路径为基础，`scripts/save_manager.gd` 的验证仅接受已知章 ID 或 cleared；章中事件进度也按列表保存。新的战役、稳定事件 ID、章节注册及存档版本迁移是后续环节。首次实验只能使用隔离的测试入口及测试存档，不改动玩家槽位，不宣称已支持自定义战役继续/重试。导出时 `export_presets.cfg` 排除了 tools、docs、tests（Android 还排除 game）；运行时若读取新 JSON 或 Markdown，需在打包预设中明确包含并实际进行 PCK/APK 验证。

## 验收

- 新内容正例：两种瓦片、边界格、两个相同模板的不同实例、绿军及空事件列表。
- 反例：未知 TileSet 别名或清单中未授权的瓦片集路径、未知图块或错把地形 ID 当图块 ID、不等宽行、空行、越界/非整型坐标、重叠初始格、重复实例 ID、未知地图/角色/事件、没有可见蓝军或红军、未支持的目标/难度/波次字段、为实际职业不可达的出场格。
- 保持现有关卡不变：`python tools/scripts/sync_level_units.py --check`、`python tools/level_audit.py`，Godot 测试用例 `level_scenes`、`tileset_resources`、`story_maps`、`regressions`。
- 进入运行阶段后，使用生产 Level 和真实玩家回合验证：格数与矩阵一致、单位显示在正确格且不重叠，能移动、预报、实际攻击、AI 行动，并正常判胜或败。不能用仅通过 Schema 的结果替代实际可玩的验收。

P0 检查基线（2026-12-26，仓库提交 `70b05bee0ddd4b0cbc96f8de6909fc84ff7569b0`）：上述两个 Python 校验均通过，覆盖现有 0～24 章（Normal/Hard）。尚未由本页的审计独立运行 Godot 套件。
