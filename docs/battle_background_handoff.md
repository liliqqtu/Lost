# 战斗背景模板交接 · 六套立体舞台完整接入指南

更新于 2026-12-16，项目根目录 `E:\Dream\Lost`。**山谷（`valley`）、森林（`forest`）、城堡外庭（`fort`）、荒漠（`desert`）、半露天神殿（`temple`）与纯室内大厅（`indoor`）六套立体战斗背景模板均已完成建模、预览、正式接入与回归。** 本项目现已升级至 Godot 4.8；全套模板（包括纯室内）统一复用 `orbit()` 俯视降落动画，并根据目标瓦片 `Name`、地图图集纹理与八向墙体围合度实现上下文感知选景。

## 给后续扩展会话的开场提示词

> 请先读 `AGENTS.md`、`docs/battle_background_handoff.md` 和文中的参考图，检查当前工作区，保留已有六套模板改动。制作新模板时，沿用已确认的 `240×160` 像素画风、原 2D 角色与 HUD、地图天气、`TileSet` 图集+围合度选景（[stage_templates.gd](../scene/battle/stage_templates.gd)）与异步预热切换流程；复用 [battle_bg_exporter.py](../tools/scripts/battle_bg_exporter.py)、受限打包器（[pack.gd](../tests/valley/pack.gd)）与共享预览基类（[stage_template_preview.gd](../tests/stage_template_preview.gd)）。确保预热和入场命中同一模板、俯视降落与远程横移无遮挡，并保留缺失演员/关闭特写时的 2D 回退。不要覆盖既有模板或修改关卡站位，完成后更新本文。

## 已确认的画风

**先看雨雾实战。** 角色和界面是阅读重点。近景压在两翼，中景明暗过渡柔和，远景在雾里逐层消失（纯室内则彻底抑制雨雪与地面水渍，仅保留壁炬暖光与微弱浮尘）。角色头部背后留出低对比空间，脚下能读出连续地面。

![山谷正式特写，雨雾中的近战与魔法角色、姓名条和战斗面板](battle_background_refs/valley_rain_fog.png)

![森林正式特写，雨雾中的林间空地、湿地反光、角色与战斗面板](battle_background_refs/forest_rain_fog.png)

![城堡外庭正式特写，雨雾中的石板道、城墙垛口、火盆与角色面板](battle_background_refs/fort_rain_fog.png)

![荒漠正式特写，雨雾中的层状雅丹岩台、断柱、沙地与角色面板](battle_background_refs/desert_rain_fog.png)

![半露天神殿正式特写，雨雾中的残破多棱廊柱、断檐门阙与远景静水](battle_background_refs/temple_rain_fog.png)

![城堡纯室内正式特写，室外雨雾下完全干爽的红金仪毯、高拱花窗与炉火光晕](battle_background_refs/indoor_rain_fog.png)

**再看日间空景。** 用山口/天窗、林径、拱门远山、层状雅丹岩台、断檐门阙或红毯高窗组织前后景。每个模板关掉天气后，仅凭轮廓、地面和空间布局即可辨认地点。

![山谷日间空景，展示地面、近景植被和远处山口的关系](battle_background_refs/valley_day.png)

![森林日间空景，展示林间空地、翼侧古树、苔石倒木与蜿蜒透光林径](battle_background_refs/forest_day.png)

![城堡外庭日间空景，展示砖石步道、倒角城墙、拱门、垛口、火盆与远处塔楼](battle_background_refs/fort_day.png)

![荒漠日间空景，展示中等赭黄沙地、起伏沙脊、层状雅丹平顶岩台与风化断柱](battle_background_refs/desert_day.png)

![半露天神殿日间空景，展示石铺神殿广场、错落断柱、火盆与透空远景群峰](battle_background_refs/temple_day.png)

![城堡纯室内日间空景，展示棋盘方砖地坪、红金王室仪毯、石柱垂旗与王座高窗](battle_background_refs/indoor_day.png)

以上参考图均已复制到 `docs/battle_background_refs/` 目录，不依赖临时缓存（其中 `desert_rain_fog.png` 来自 `crossing.tscn` 雨雾模式，`tests/.runtime_saves/desert/production_desert.png` 另存了晴天荒漠实战图）。固定帧率录像或单张截图不能代替不限帧率实时首战耗时检查。

## 模板目录与三类建筑/地板选景规则

| 模板 ID | 结构与视觉重点 | 触发条件与边界 |
| --- | --- | --- |
| `forest`（**已接入**） | 林间空地、两翼古树蕨草、树根倒木苔石、透光林径，树冠留天窗供俯视下降。 | 目标格 `森林` / `树林`。 |
| `fort`（**已接入**） | 砖石大道、倒角垛口两侧城墙（外扩至 `|x| ≥ 6.8` 防穿墙）、拱门与远处塔楼。 | 目标格 `要塞` / `城墙`；以及位于室外图集（`Village` / `Mountainous` / `Fields` / `Snow`）或 `Castle` / `Fort` 未围合露天石坪（如第 21、23 章南门外广场）的**纯室外 `地板` / `柱子` / `楼梯`**。 |
| `desert`（**已接入**） | 连续共享法线沙地与沙脊、层状平顶雅丹岩台、风化断柱与旱生灌木。 | 目标格 `沙漠` / `荒漠` / `沙地` / `沙丘`（当前第 0–24 章暂未放置荒漠瓦片，已于测试场与实战脚本验证）。 |
| `temple`（**已接入**） | 青灰古石祭坛地坪、多棱整柱与斜茬断柱、倾倒鼓节、火盆、中空断檐门阙与远景水池峡谷，保留天光与半遮蔽室外大气。 | **半露天神殿**：目标为建筑/地板类格且地图 `TileSetAtlasSource` 纹理路径含 `temple`（覆盖第 3、9、22 章 `FE8 - Abandoned temple.png` 与第 24 章 `FE8 - Black Temple - 5f006061.png`），或显式 `神殿` / `祭坛`。 |
| `indoor`（**已接入**） | 棋盘磨光方砖、红金仪毯、八角石柱、壁挂双色垂旗、炉火暖光与后壁三扇高拱尖窗；高墙外扩封边 + 后厅拱梁敞顶设计，在复用原 `orbit()` 俯视降落的同时零穿墙且零室外漏天，彻底抑制室内雨雪积水。 | **纯室内大厅**：目标为 `宝座` / `王座` / `室内` / `城堡` / `地牢` 等严格室内地形；或 `Castle` / `Fort` 图集（第 2、6、11、15、21、23 章）中被墙/门围合的 `地板` / `柱子` / `楼梯` / `门` / `宝箱`；无地图上下文时显式 `地板` / `室内` 亦落入 `indoor`。 |
| `valley`（**默认保留**） | 山口、瀑布、塔楼与草地道路。 | 其余未专属覆盖的室外地形统一回退 `valley`；模板未知或资源异常时记警告回退。 |

## 正式代码从哪里读

| 入口 | 当前职责与扩展注意点 |
| --- | --- |
| [关卡 UI 装配](../scripts/level_ui_builder.gd) | `_warm_battle` 在完整特写模式预读，`_create_battle_animation` 装配战斗与布景。`Global.map_battle_enabled` 为真时走地图战斗。 |
| [攻击预览](../scripts/battle_unit_commands.gd) → [转场控制器](../scene/battle/battle_presentation.gd) | `warm(left, right, terrain := "")` 与 `enter(terrain := "", target_cell := INVALID_CELL)` 携带目标格坐标以支持上下文选景，`can_enter` 对纯室内/神殿/室外地板统一放行并复用 `orbit()`；仅在缺少相机/天气源/可见演员/`MapSprite2D` 时退回 2D。 |
| [战斗动画](../scene/ui/battle_animation.gd) 与 [辅助动作](../scene/ui/battle_animation_fx.gd) | 攻击、剧情交锋、治疗与再动先从 `presentation.resolve_template(bg_t, target_cell)` 解析模板 ID，再调用 `prepare_weather_stage(..., stage_template)` 与 `enter_stage(..., target_cell)`，保证天气粒子与 3D 场景严格同源。 |
| [模板目录](../scene/battle/stage_templates.gd) | `detect_map_atlas_kind(map)` 读取 `TileSetAtlasSource.texture.resource_path`（避免被第 0–1 章名为 `Abandoned_temple.tres` 却贴 `Mountainous` 的资源名误导）；`is_cell_enclosed(map, cell)` 沿 4 正交+4 斜向射线判围合度。 |
| [舞台驱动](../scene/battle/valley/valley_rig.gd) 与 [地形采样](../scene/battle/valley/habitat.gd) | `compose` 将 `target_cell` 传给 `select_template`；始终启用立体舞台（`view.visible = true`）与原俯视降落；六套着色器各自独立缓存于 `rig._materials[id]`。 |
| [战斗天气编排](../scripts/weather/battle_weather_controller.gd) 与 [环境分类](../scripts/weather/weather_environment.gd) | 新增 `"temple"` 半遮蔽档；`on_battle_open(..., template_id)` 根据已选 3D 模板覆盖两侧脚下与前景粒子环境档，确保室外 `地板`（`fort`）保留雨雪而纯室内（`indoor`）绝对干燥抑雨。 |
| 模板着色器 | [valley.gdshader](../scene/battle/valley/valley.gdshader)、[forest.gdshader](../scene/battle/forest/forest.gdshader)、[fort.gdshader](../scene/battle/fort/fort.gdshader)、[desert.gdshader](../scene/battle/desert/desert.gdshader)、[temple.gdshader](../scene/battle/temple/temple.gdshader)、[indoor.gdshader](../scene/battle/indoor/indoor.gdshader)。 |

### 通用预览基类与多模板管线

- [stage_template_preview.gd](../tests/stage_template_preview.gd) 承接 `battle_weather_preview.gd`，统一处理 `valley` / `forest` / `fort` / `desert` / `temple` / `indoor` 六套预览的 `--*-check` / `--*-capture` 与 6 组动作校验。
- [tests/temple/](../tests/temple/) 与 [tests/indoor/](../tests/indoor/) 结构与既有一致，源目录含 `.gdignore`。

## Blender 制作与打包

本机 Blender 位于 `E:\Blender\blender.exe`（5.2.0 LTS），引擎使用 `E:\Godot\Godot_v4.8-stable_win64\Godot_v4.8-stable_win64_console.exe`。通用导出器为 [battle_bg_exporter.py](../tools/scripts/battle_bg_exporter.py)，打包器 [pack.gd](../tests/valley/pack.gd) 支持 `-- --template valley|forest|fort|desert|temple|indoor`。

| 文件 | `valley` | `forest` | `fort` | `desert` | `temple` | `indoor` |
| --- | --- | --- | --- | --- | --- | --- |
| 源模型与生成器 | `tests/valley/source/` | `tests/forest/source/` | `tests/fort/source/` | `tests/desert/source/` | `tests/temple/source/` | `tests/indoor/source/` |
| 中间网格 `.bin` | `.runtime_saves/valley/` | `.runtime_saves/forest/` | `.runtime_saves/fort/` | `.runtime_saves/desert/` | `.runtime_saves/temple/` | `.runtime_saves/indoor/` |
| 正式发布 `.res` 与着色器 | `scene/battle/valley/` | `scene/battle/forest/` | `scene/battle/fort/` | `scene/battle/desert/` | `scene/battle/temple/` | `scene/battle/indoor/` |

- **镜头与无遮挡约定**：正式分辨率 `240×160`；中性侧视 `(0, 3.85, 10.7)`、俯视 `1.42` rad 降落、远程横移 `±24px`；所有生成脚本（`build_forest.py` / `build_fort.py` / `build_desert.py` / `build_temple.py` / `build_indoor.py`）均内置射线遮挡与防穿墙校验。

## 验证入口和实测记录（2026-12-16 · Godot 4.8）

```powershell
$godot = 'E:/Godot/Godot_v4.8-stable_win64/Godot_v4.8-stable_win64_console.exe'
$blender = 'E:/Blender/blender.exe'

# Blender --export-only 与独立打包（以 temple / indoor 为例）
& $blender -b 'tests/temple/source/temple.blend' --python-exit-code 1 --python 'tests/temple/source/build_temple.py' -- --export-only
& $godot --headless --path . -s 'res://tests/temple/pack.gd'
& $blender -b 'tests/indoor/source/indoor.blend' --python-exit-code 1 --python 'tests/indoor/source/build_indoor.py' -- --export-only
& $godot --headless --path . -s 'res://tests/indoor/pack.gd'

# 六套模板独立预览 6 组动作校验
foreach ($t in @('valley','forest','fort','desert','temple','indoor')) {
  & $godot --path . "res://tests/$t/${t}_preview.tscn" -- "--${t}-check"
}

# 试验场全天气与六模板切换、固定帧截图与不限帧率实时性能对比
& $godot --path . --fixed-fps 60 'res://tests/valley/crossing.tscn' -- --cross-check --cross-stills
& $godot --path . 'res://tests/valley/crossing.tscn' -- --cross-check
& $godot --path . 'res://tests/valley/crossing.tscn' -- --cross-check --cross-ready

# 第一章及跨章节选景实机全流程验证（含 production_temple / production_indoor 截图）
& $godot --path . 'res://tests/test_battle_presentation.tscn' -- --production

# 相关子系统全绿回归套件
& $godot --headless --path . 'res://tests/test_suite.tscn' -- battle_presentation map_features battle_weather weather battle_animation battle_animation_resources strike_skills level_system battle_forecast enemy_ai level_scenes story_maps tileset_resources

# 关卡预摆坐标与单位校验
python tools/scripts/sync_level_units.py --check
```

- [x] **独立建模、哈希隔离与打包体积**：
  - `temple`：`8038` 三角面（`TEMPLE CLEARANCE CHECK PASSED`），`terrain.res` `89,969` 字节（`24114` 顶点，SHA256 `DEB634061BC888AF60BC85B6728EFB6489C3C1F1FD56F38B9BF0AB5339614EAF`）。
  - `indoor`：`5906` 三角面（`INDOOR CLEARANCE CHECK PASSED`），`terrain.res` `60,755` 字节（`17718` 顶点，SHA256 `6B93689AF26F5DF10C6F8344D5990816501E413E3E5227DF128656C215556CDB`）。
  - **既有模板字节未改**：`valley/terrain.res`（`1,117,478` B, `DF4E4042...`）、`forest/terrain.res`（`1,156,185` B, `4FF899C6...`）、`fort/terrain.res`（`136,031` B, `B5CD4A56...`）、`desert/terrain.res`（`150,099` B, `0FE3E9C8...`）全部保持原 SHA256。
- [x] **六模板预览、转场与实时帧耗时**：`VALLEY` / `FOREST` / `FORT` / `DESERT` / `TEMPLE` / `INDOOR` 各 6 组动作全过；`crossing.tscn` 三轮 `CROSS CHECK PASSED`，不限帧率下 `wait_us <= 14`，预热切换 `temple` 峰值 `17366 us`、`indoor` 峰值 `17330 us`（非预热首战 `17222 us` / `17549 us`）。
- [x] **实机链路与回归边界**：
  - `test_battle_presentation --production` 输出 `BATTLE PRESENTATION PASSED`，覆盖第 1 章室外 `地板`（`Abandoned_temple.tres` 复用 `Mountainous` 图集）走 `fort` 保留雨雾积水、第 3/24 章神殿走 `temple`、第 6/21 章城堡围合内厅走 `indoor`（而第 21 章南门外石坪走 `fort`）、`temple -> indoor` 防脏写预热、室内零室外降水粒子及多轮切回 `valley` 后 `haze = 1.0` 与双视口 `UPDATE_DISABLED`。
  - 相关 13 项回归套件（`battle_presentation`, `map_features`, `battle_weather`, `weather`, `battle_animation`, `battle_animation_resources`, `strike_skills`, `level_system`, `battle_forecast`, `enemy_ai`, `level_scenes`, `story_maps`, `tileset_resources`）全部 `SUITE ALL PASSED`；独立复测 `battle_weather` 与 `strike_skills` 均为 `0` 失败。（注：全量 55 项跑批中工作区既有的 `prologue_and_boosters` 30 秒超时遗留 `Global.map_battle_enabled = true` 及上游 `regressions` 对话/行动失败，均属本任务范围外的前序改动状态。）
  - `sync_level_units.py --check` 0–24 章通过；`scene/`、`scripts/` 对 `tests/`/`tools/`/`docs/` 零运行时依赖；Godot 4.8 `--export-pack "Windows Release"` 确认完整打包全部 6 套模板资源且 `NON_SHIPPED_HITS=0`。
- **已知边界 / 待后续确认**：
  - 第 0–24 章暂未放置荒漠地形瓦片，`desert` 已在预览场、试验场（`M` 键）与 `test_battle_presentation` 传参下验证。
  - 若未来在第 24 章终章希望让黑神殿区别于白石废墟神殿，可在保留 `temple` 架构下追加暗紫/深渊变体着色参数或独立模板。
  - F6 手动交互按键与录屏本次未人工操作，由自动化命令与多机位/多天气截图替代验证。
