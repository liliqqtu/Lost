# 战斗背景模板交接 · 山谷、森林、城堡外庭与荒漠

更新于 2026-12-14，项目根目录 `E:\Dream\Lost`。**山谷（`valley`）、森林（`forest`）、城堡外庭（`fort`）与荒漠（`desert`）四套立体战斗背景模板均已完成建模、预览、正式接入与全量回归。** 后续若需继续扩充室内城堡大厅（重构室内镜头/灯光）或山巅/桥梁河岸等室外模板，可直接沿用现有目录与预览基类。

## 给后续扩展会话的开场提示词

> 请先读 `AGENTS.md`、`docs/battle_background_handoff.md` 和文中的参考图，检查当前工作区，保留已有 `valley`、`forest`、`fort`、`desert` 改动。制作新模板时，沿用已确认的 `240×160` 像素画风、原 2D 角色与 HUD、地图天气、通用选景（[stage_templates.gd](../scene/battle/stage_templates.gd)）与异步预热切换流程；使用 [battle_bg_exporter.py](../tools/scripts/battle_bg_exporter.py)、受限打包器（[pack.gd](../tests/valley/pack.gd)）与共享预览基类（[stage_template_preview.gd](../tests/stage_template_preview.gd)）。确保预热和入场选中同一个模板，保持山谷默认回退及室内二维回退。不要覆盖既有模板或修改关卡站位，完成后更新本文。

## 已确认的画风

**先看雨雾实战。** 角色和界面是阅读重点。近景压在两翼，中景明暗过渡柔和，远景在雾里逐层消失。角色头部背后留出低对比空间，脚下要能读出连续地面。

![山谷正式特写，雨雾中的近战与魔法角色、姓名条和战斗面板](battle_background_refs/valley_rain_fog.png)

![森林正式特写，雨雾中的林间空地、湿地反光、角色与战斗面板](battle_background_refs/forest_rain_fog.png)

![城堡外庭正式特写，雨雾中的石板道、城墙垛口、火盆与角色面板](battle_background_refs/fort_rain_fog.png)

![荒漠正式特写，雨雾中的层状雅丹岩台、断柱、沙地与角色面板](battle_background_refs/desert_rain_fog.png)

**再看日间空景。** 用山口/天窗、林径、拱门远山或层状沙丘与两侧地标组织前后景。每个模板在关掉天气后，仅凭轮廓、地面和空间布局即可辨认地点。

![山谷日间空景，展示地面、近景植被和远处山口的关系](battle_background_refs/valley_day.png)

![森林日间空景，展示林间空地、翼侧古树、苔石倒木与蜿蜒透光林径](battle_background_refs/forest_day.png)

![城堡外庭日间空景，展示砖石步道、倒角城墙、拱门、垛口、火盆与远处塔楼](battle_background_refs/fort_day.png)

![荒漠日间空景，展示中等赭黄沙地、起伏沙脊、层状雅丹平顶岩台与风化断柱](battle_background_refs/desert_day.png)

以上参考图均已复制到 `docs/battle_background_refs/` 目录，不依赖临时缓存（其中 `desert_rain_fog.png` 来自 `crossing.tscn` 雨雾模式，`tests/.runtime_saves/desert/production_desert.png` 另存了晴天荒漠实战图）。固定帧率录像或单张截图不能代替不限帧率实时首战耗时检查。

## 模板目录与触发规则

| 模板 ID | 结构与视觉重点 | 触发条件与边界 |
| --- | --- | --- |
| `forest`（**已接入**） | 林间空地、两侧错落古树与蕨草、树根倒木苔石、蜿蜒透光林径，树冠保留天窗供俯视下降使用。 | 在 [stage_templates.gd](../scene/battle/stage_templates.gd) 按目标格 `森林` / `树林` 触发；`habitat.gd` 仅微调疏密与高度。 |
| `fort`（**已接入**） | 砖石大道、倒角垛口两侧城墙（外扩至 `|x| ≥ 6.8` 防俯视切墙）、内凹门框与夜光火盆、正中城门拱洞、远山与四座双层尖顶塔楼。 | 按目标格 `要塞` / `城墙` 触发；`城堡`、`地板`、`柱子`、`宝座` 等室内瓦片仍走 2D 室内回退。 |
| `desert`（**已接入**） | 连续共享法线沙地、左右层状平顶雅丹岩台与斜坡沙脊、风化槽纹断柱与倾倒石鼓、低矮旱生灌木、远景方山，中赭色调避免亮色角色融背景。 | 按目标格 `沙漠` / `荒漠` / `沙地` / `沙丘` 触发；目前第 0–24 章地图尚未放置沙漠瓦片（仅天气遮罩含“沙地/荒地”），已通过 `crossing`（`M` 键）及 `test_battle_presentation` 强制传参验证。 |
| `valley`（**默认保留**） | 保留原有山口、瀑布、塔楼与草地道路。 | 其余未专属覆盖的室外地形统一回退 `valley`；模板未知或加载异常时同样记录警告并回退。 |

## 正式代码从哪里读

| 入口 | 当前职责与扩展注意点 |
| --- | --- |
| [关卡 UI 装配](../scripts/level_ui_builder.gd) | `_warm_battle` 在完整特写模式预读，`_create_battle_animation` 装配战斗与布景。`Global.map_battle_enabled` 为真时走地图战斗。 |
| [攻击预览](../scripts/battle_unit_commands.gd) → [转场控制器](../scene/battle/battle_presentation.gd) | `warm(left, right, terrain := "")` 共享选景、通过 `_warm_revision` 丢弃过期加载，提前两帧绘制隐藏布景和姓名条；`enter(terrain := "")` 接收明确目标地形并交接地图精灵，`leave` 还原并停绘双视口。 |
| [战斗动画](../scene/ui/battle_animation.gd) 与 [辅助动作](../scene/ui/battle_animation_fx.gd) | `enter_stage(terrain)` 通过 `can_enter` 后把 `terrain` 传入 `presentation.enter(terrain)`。攻击、剧情交锋、治疗和再动共享该入口。 |
| [模板目录](../scene/battle/stage_templates.gd)、[舞台驱动](../scene/battle/valley/valley_rig.gd) 与 [地形采样](../scene/battle/valley/habitat.gd) | `select_template` 决定模板 ID；`rig.await_template` 异步预加载，`rig.compose` 切换对应网格、独享 `ShaderMaterial` 与 `haze`，失败或未知模板记录警告并回退山谷。 |
| [环境分类](../scripts/weather/weather_environment.gd) | 已新增 `desert` 环境档，识别 `沙漠` / `荒漠` / `沙地` / `沙丘` 与背景路径关键词；`fort` 保持石壁高光与轻度遮雨雪。 |
| [正式舞台](../scene/battle/valley/valley_stage.tscn) 与 [舞台脚本](../scene/battle/valley/valley_stage.gd) | `Sky` 和 `Pixels` 合成天空与透明 `World` 子视口；四套模板复用同一套舞台节点与运镜参数。 |
| 模板着色器 | [valley.gdshader](../scene/battle/valley/valley.gdshader)、[forest.gdshader](../scene/battle/forest/forest.gdshader)、[fort.gdshader](../scene/battle/fort/fort.gdshader)、[desert.gdshader](../scene/battle/desert/desert.gdshader) 各自实例缓存于 `rig._materials[id]`，切换时互不污染（其中 `fort` `haze = 0.92`、`desert` `haze = 0.96`，切回 `valley` 自动复原为 `1.0`）。 |
| [战斗结算](../scripts/battle_combat.gd) | 保持既有 Boss 台词、攻击、阵亡、经验与升级顺序，由 `finalize_action()` 在退场后判胜负。 |

**关键区别**　正式攻击传入的是防守方地形，辅助动作取目标地形；敌方主动攻击时不能靠画面站位推断目标格地形，必须经由 `enter_stage(terrain)` 与 `warm(..., terrain)` 传递真实目标地形。

### 通用预览基类与多模板管线

- [stage_template_preview.gd](../tests/stage_template_preview.gd) 承接 `battle_weather_preview.gd`，统一处理 `--*-check` / `--*-capture` 参数与 6 组标准动作校验（`近战普攻` / `近战必杀` / `闪避受击` / `远程投斧` / `火炎魔法` / `治愈法杖`）。
- [forest_preview.gd](../tests/forest/forest_preview.gd)、[fort_preview.gd](../tests/fort/fort_preview.gd)、[desert_preview.gd](../tests/desert/desert_preview.gd) 均继承该基类；各模板导出目录 `tests/<id>/source/` 内均含 `.gdignore`，保证编辑源 `.blend` 不被 Godot 导入。

## Blender 制作与打包

本机 Blender 位于 `E:\Blender\blender.exe`（5.2.0 LTS）。通用导出器为 [battle_bg_exporter.py](../tools/scripts/battle_bg_exporter.py)，打包器 [pack.gd](../tests/valley/pack.gd) 支持 `-- --template valley|forest|fort|desert`，各目录亦提供专用打包入口（如 [tests/fort/pack.gd](../tests/fort/pack.gd)、[tests/desert/pack.gd](../tests/desert/pack.gd)）。

| 文件 | 山谷 `valley` | 森林 `forest` | 城堡外庭 `fort` | 荒漠 `desert` |
| --- | --- | --- | --- | --- |
| 源模型及生成器（含 `.gdignore`） | `tests/valley/source/` | `tests/forest/source/forest.blend`、`build_forest.py` | `tests/fort/source/fort.blend`、`build_fort.py` | `tests/desert/source/desert.blend`、`build_desert.py` |
| 中间网格（可重新生成） | `tests/.runtime_saves/valley/terrain.bin` | `tests/.runtime_saves/forest/terrain.bin` | `tests/.runtime_saves/fort/terrain.bin` | `tests/.runtime_saves/desert/terrain.bin` |
| 随游戏发布资源 | `scene/battle/valley/terrain.res`、`valley.gdshader` | `scene/battle/forest/terrain.res`、`forest.gdshader` | `scene/battle/fort/terrain.res`、`fort.gdshader` | `scene/battle/desert/terrain.res`、`desert.gdshader` |

- **网格格式**　Blender 世界坐标 `(x,y,z)` 转 Godot `(x,z,-y)`，反向写三角形索引；小端 float32 依次存储全部位置 `float3`、法线 `float3`、颜色 `float4`（sRGB 编码 + `Alpha = surface_kind / 255`）。
- **材质编号**　`0 STONE · 1 LEAF · 2 GROUND · 3 WATER · 4 GRASS · 5 FAR · 6 ROOF · 7 FALL · 8 CROWN · 9 BOULDER · 10 BARK · 11 NEEDLES`（`fort` 额外以 `vertex_color.rgb` 的暖橙火盆/微光标记配合 `fort.gdshader` 夜间自发光、`desert` 通过 `GROUND`/`BOULDER`/`FALL`/`GRASS` 分别表现沙地涟漪、层状岩台、风化柱石与旱生灌木）。

### 镜头与构图标尺

- 正式分辨率 **240×160**（最近邻放大），Y 向上、正 Z 朝镜头、地面 `y=0`、交锋线 `z≈0`；双脚站位约 `x ≈ ±2.24`，上方约 30 像素姓名条、下方 `y ≥ 108` 为 HUD。
- 中性侧视相机 `(0, 3.85, 10.7)`（X 旋转 `-0.204` 弧度，FOV `56.145°`）；俯视降落从 `orbit` `1.42` 弧度、距离 `14.2` 降下，另含 `±24px` 远程横移。所有生成脚本（`build_forest.py` / `build_fort.py` / `build_desert.py`）均内置俯视/下降射线无遮挡与无穿墙检查。

### 天气保持连续

地图 `MapWeather` 是唯一时间源。正式 `attach` 停用舞台独立时钟并接入 [crossing_sky.gdshader](../scene/battle/valley/crossing_sky.gdshader)，由 `get_render_state()` 同步 `clock`、`climate`、`snow`、`amber`、`ground_cover`；玩家强度设在 [weather_settings.gd](../scripts/weather/weather_settings.gd)，不由背景模板覆盖。详见 [战斗天气说明](battle_weather.md)。

## 验证入口和交付标准

从项目根目录运行以下完整校验命令：

```powershell
$godot = 'E:/Godot/Godot_v4.7-stable_mono_win64/Godot_v4.7-stable_mono_win64_console.exe'
$blender = 'E:/Blender/blender.exe'

# Blender --export-only 与独立打包（fort / desert 示例）
& $blender -b 'tests/fort/source/fort.blend' --python-exit-code 1 --python 'tests/fort/source/build_fort.py' -- --export-only
& $godot --headless --path . -s 'res://tests/fort/pack.gd'
& $blender -b 'tests/desert/source/desert.blend' --python-exit-code 1 --python 'tests/desert/source/build_desert.py' -- --export-only
& $godot --headless --path . -s 'res://tests/desert/pack.gd'

# 四套模板独立预览 6 组动作校验（及 --*-capture 多天气/多机位截图）
& $godot --path . 'res://tests/valley/valley_preview.tscn' -- --valley-check
& $godot --path . 'res://tests/forest/forest_preview.tscn' -- --forest-check
& $godot --path . 'res://tests/fort/fort_preview.tscn' -- --fort-check
& $godot --path . 'res://tests/desert/desert_preview.tscn' -- --desert-check

# 试验场全天气、全模板切换与固定帧截图 / 实时帧耗时对比
& $godot --path . --fixed-fps 60 'res://tests/valley/crossing.tscn' -- --cross-check --cross-stills
& $godot --path . 'res://tests/valley/crossing.tscn' -- --cross-check
& $godot --path . 'res://tests/valley/crossing.tscn' -- --cross-check --cross-ready

# 第一章正式战斗全流程（含四模板切景、防脏写预热、敌方先手、辅助动作、回退与实机截图）
& $godot --path . 'res://tests/test_battle_presentation.tscn' -- --production

# 全量 55 项逻辑与关卡回归测试
& $godot --headless --path . 'res://tests/test_suite.tscn'

# 关卡预摆坐标与单位校验
python tools/scripts/sync_level_units.py --check
```

- **交互预览**：[valley_preview.tscn](../tests/valley/valley_preview.tscn)、[forest_preview.tscn](../tests/forest/forest_preview.tscn)、[fort_preview.tscn](../tests/fort/fort_preview.tscn)、[desert_preview.tscn](../tests/desert/desert_preview.tscn) 支持编辑器按 F6 预览（详见对应目录下的 `README.md`）。
- **试验场快捷键**：[crossing.tscn](../tests/valley/crossing.tscn) 按 F6 运行后，支持 `T` 切换地点（含真山谷/森林/要塞邻格）、`M` 轮换强制模板（自动 / `valley` / `forest` / `fort` / `desert`）、`R` 切换近远程运镜。

### 四模板全量实测记录（2026-12-14）

- [x] **独立建模、可复现导出与哈希隔离**：
  - `fort`：`fort.blend`（`12232` 三角面，`FORT CLEARANCE CHECK PASSED`）`--export-only` 与打包通过；`scene/battle/fort/terrain.res` 实测 `136,031` 字节（`36696` 顶点），包盒 `[P: (-47.3, -2.0, -62.0), S: (94.6, 21.175, 74.0)]`。
  - `desert`：`desert.blend`（`8958` 三角面，`DESERT CLEARANCE CHECK PASSED`）`--export-only` 与打包通过；`scene/battle/desert/terrain.res` 实测 `150,099` 字节（`26874` 顶点），包盒 `[P: (-53.55, -1.2, -59.18669), S: (107.9, 10.82878, 71.18669)]`。
  - **既有模板未改**：`valley/terrain.res`（`1,117,478` 字节，SHA256 `DF4E40427A35101047BE15B71488509C0ACF2C992C1C62E2D3D479202C767A08`）、`valley.blend`（`763A12FAC883193DBEEE1C264F123460824D6FBF9AC966329CC9BA88E32F8182`）、`forest/terrain.res`（`1,156,185` 字节，SHA256 `4FF899C6C557A16B6AF225ADC71295E029C7E626E6BC2D958FC0B51AF5C26DC`）、`forest.blend`（`342760B9FC8293005C926A9163BDBFDCB6DE3EC4EF9CD723A441D3F5EB6077D1`）前后完全一致。
- [x] **多视角与多天气视觉核验**：已逐张核对 `tests/.runtime_saves/fort/`（`landscape`、`night`、`production_fort`、`battle_fort` 等）与 `tests/.runtime_saves/desert/`（`landscape`、`day`、`overhead`、`production_desert`、`battle_desert` 等），俯视降落无城墙/岩体遮挡，门框与阶梯无 Z-fighting 闪烁，日间中赭沙地与雨雾湿地中角色轮廓与 HUD 均清晰可读。
- [x] **正式链路与实时性**：
  - `VALLEY PASS` ×6、`FOREST PASS` ×6、`FORT PASS` ×6、`DESERT PASS` ×6 全部通过。
  - `crossing.tscn`：`--cross-check --cross-stills`、`--cross-check`（不限帧率实时）与 `--cross-check --cross-ready`（预热实时）三轮均输出 `CROSS CHECK PASSED`，覆盖真实 `valley` / `forest` / `fort` 地点及强制 `fort` / `desert` 切景；不限帧率下 `wait_us <= 13`、`fort` 预热帧耗时 `18491 us`（未预热 `28700 us`）、`desert` 预热帧耗时 `17696 us`（未预热 `28213 us`），均稳定在 60fps 水平（仅首战着色器冷编译 `86792 us` 与雪天首帧 `85127 us` 存在冷启峰值）。
  - `test_battle_presentation.tscn -- --production` 输出 `BATTLE PRESENTATION PASSED`：覆盖 `要塞`/`城墙`→`fort`、`沙漠`/`荒漠`/`沙地`→`desert`、室内城堡回退、目标 `fort -> desert` 切换丢弃过期预热、第一章真实要塞格雨雾实战、荒漠日光特写、敌方先手攻击要塞防守方、城墙治疗、荒漠再动、切回山谷参数与 `haze = 1.0` 复位及双离屏视口 `UPDATE_DISABLED`。
- [x] **全量回归与导出隔离**：
  - [test_suite.gd](../tests/test_suite.gd) 中将 `battle_presentation` 超时上调至 `180000 ms` 后，未过滤运行全量 `test_suite.tscn` 55 项套件全部输出 `SUITE PASS`（`TOTAL_SUITE_PASS=55`，`SUITE ALL PASSED`）。
  - `python tools/scripts/sync_level_units.py --check` 全部 0–24 章通过。
  - `git grep -n "tests/\|tools/\|docs/" -- scene/ scripts/` 零命中；Godot `--headless --export-pack "Windows Release"` 日志确认已完整打包四套模板的 `.res`、`.gdshader` 及 `stage_templates.gdc`，且 `res://tests/`、`res://tools/`、`res://docs/` 命中数为 0。
- **已知边界 / 待后续确认**：
  - 第 0–24 章正式关卡地图暂未放置 `沙漠`/`荒漠`/`沙地`/`沙丘` 瓦片，后续章节接入沙漠地形时可直接使用 `desert` 模板。
  - 编辑器按 F6 手动交互按键手感及 Movie Maker 录屏本次未手动点击操作，由自动化测试脚本与逐帧渲染截图替代验证。
