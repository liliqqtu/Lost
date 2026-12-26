# 战斗特写天气系统架构与维护说明

本文档说明战斗特写画面如何与地图天气系统共享状态、进行七层视觉合成、适配不同战斗地形，以及验证与已知限制。

---

## 正式关卡的立体战斗背景

新增森林、城堡或荒漠模型时，请先读 [战斗背景模板交接](battle_background_handoff.md)，其中包含构图参考、独立打包路径、选景规则与回归入口。

地图菜单选择「战斗：特写」后，特写场景按目标格地形名、所在地图 `TileSet` 图集纹理与局部围合度切换六套立体背景：目标为 `森林` / `树林` 时使用 `forest` 森林模板，为 `要塞` / `城墙` 或室外图集/露天石坪的 `地板` 时使用 `fort` 城堡外庭模板，为 `沙漠` / `荒漠` / `沙地` / `沙丘` 时使用 `desert` 荒漠模板，位于 `Abandoned temple` / `Black Temple` 图集或显式 `神殿` / `祭坛` 时使用 `temple` 半露天神殿模板，位于围合城堡内厅（`Castle` / `Fort` 围合区域或显式 `宝座` / `城堡` / `室内`）时使用 `indoor` 纯室内大厅模板（复用俯视降落动画并抑制室外雨雪），其余室外地形继续使用 `valley` 山谷模板。地图模式仍直接在地图上结算；地图演员不可见、缺少 `MapSprite2D`、没有活动地图相机或独立打开 `battle_animation.tscn` 未接入立体舞台时保留既有二维演出。

- `scripts/level_ui_builder.gd` 在完整特写模式下利用回合开始时间预读战斗场景，按原工厂顺序创建一次。攻击预览传入目标地形并由 `warm()` 异步预读对应模板网格与姓名条，不执行攻击；切换目标会忽略过期加载。未完成预读时仍可同步创建或由入场兜底加载。
- `scene/battle/battle_presentation.gd` 是战斗节点下方的独立布景层。入场时携带明确目标地形与 `target_cell`，暂存相机、光标与双方站位，镜头统一沿地面降落（纯室内亦复用俯视轨道），地图精灵交接给原特写动画。Boss 对话、打击、经验条和升级由原系统继续处理，原战斗节点保持在对话层之下。退场只还原仍存活且可见的演员，随后关闭两层离屏绘制。
- `scene/battle/stage_templates.gd`、`scene/battle/{valley,forest,fort,desert,temple,indoor}/` 持有上下文选景规则、正式网格、独立着色器和共用相机脚本。地图使用唯一的天气时钟，`valley_rig.gd` 在地图更新后同步天空、湿度、积雪和日照，并在切换模板时切换场景独享 `ShaderMaterial` 与对应 `haze` 基线；`battle_weather_controller.gd` 通过 `template_id` 让室外 `地板` 保留室外雨雪，而纯室内抑制降水与积水。原二维背景和脚下平台暂时隐藏，大气层、角色材质、粒子、魔法和 HUD 沿用既有实现。
- `habitat.gd` 按战斗左右站位采样半径四格内的地形，调整地貌疏密、树高、岩体与色调。六套模板的模型源文件和重建方法见各自 `tests/<id>/README.md`。

回归用例 `battle_presentation` 通过第一章及第 3/6/21/24 章图集校验伤害、耐久、经验、反向击杀、六模板跨模板切换与三类地板分流、过期预热丢弃、敌方先手切景、辅助演出、未知模板回退、模式切换和镜头还原。用图形模式运行 `res://tests/test_battle_presentation.tscn -- --production` 可保存各模板实机特写截图。用例只在测试实例中调整站位、血量与命中，不改关卡文件。

## 一、核心模块与职责分工

| 模块 | 职责 |
| --- | --- |
| `scripts/weather/weather_state.gd` | 地图与战斗共用的只读状态源真源（`WeatherState`）。管理天气模式、玩家配置、剧情交叉淡化、昼夜循环 `phase`、地面积水 `wetness` 与积雪 `snow_cover` 步进，并对外输出只读 `get_render_state()`。 |
| `scripts/weather/map_weather.gd` | 地图端 2D 渲染控制器，持有 `WeatherState` 并在地图场景树推进时钟与循环；通过 `get_render_state()` 向战斗模块提供只读快照。 |
| `scripts/weather/weather_environment.gd` | 根据防御方/双方所在瓦片 `Name` 与背景贴图路径划分 `plains`、`forest`、`mountain`、`water`、`bridge`、`fort`、`desert`、`temple`、`indoor` 环境配置，并自动检测战斗背景上下纯黑信箱遮幅边界。 |
| `scripts/weather/battle_weather_controller.gd` | 战斗特写视角天气编排器（`BattleWeatherController`）。懒初始化一次并复用节点，同步所有着色器与粒子参数；不重复推进天气时钟。 |
| `scripts/weather/battle_precipitation.gd` | 战斗批量粒子绘制器（`BattlePrecipitation`），用单次 `_draw()` 批量渲染远景、近景雨雪/浮尘/萤火虫/落叶及地面雨花/溅水/雪尘脉冲，严禁按粒子创建节点。 |
| `scripts/weather/battle_bg.gdshader` | 战斗远景背景（240×160）天气及昼夜着色器，保留信箱纯黑边，区分天空与远山/远地。 |
| `scripts/weather/battle_terrain.gdshader` | 双方地形平台（80×32）着色器，处理朝向一致的光照受光面/背光面、积水、侧视压缩椭圆涟漪、岩石高光与积雪覆盖/消融。 |
| `scripts/weather/battle_atmosphere.gdshader` | 远近两层大气层着色器：远景处理丁达尔光束、山谷流动雾带与夜间冷光；近景保留角色清晰区减雾窗口。 |
| `data/shader/battle_animation.gdshader` | 在原有阵营换色与受击闪白管线中新增轻量环境调色与 1px 像素级方向轮廓光（默认 `weather_strength = 0.0` 保持原图不变）。 |

---

## 二、七层渲染层级

`BattleWeatherController` 在 `BattleAnimation` 内保持零 `z_index` 污染（全树顺序绘制，不干扰 `Talk`、`ExpBox`、`GradeUp` 等同级覆盖窗口）：

1. **远景天空与背景调色层**：`BackGround`（挂载 `battle_bg.gdshader`）。
2. **远景云雾、阳光与远处雨雪**：`FarWeatherLayer`（`FarAtmosphere` + `FarParticles`，位于 `BackGround` 之上、`BattleCamera` 之下，随远程横移按 0.30 倍视差移动）。
3. **战斗地形平台与地表环境效果**：`Battlefield/PlayerTerrain`、`Battlefield/EnemyTerrain`（挂载 `battle_terrain.gdshader`）及紧邻其上的 `GroundWeatherFX`（平台雨花、突进/受击/闪避/落地溅水与雪尘）。
4. **战斗角色与武器动画**：`PlayTreamAnimation`、`EnemyTreamAnimation`（阵营色 → 环境调色与 1px 轮廓光 → 受击闪白）。
5. **近景雨雪、薄雾与浮尘**：`Battlefield/NearWeatherLayer`（位于角色之上、`MagicAnimation` 之下，每帧抵消镜头/震动偏移锁定至 240×160 画面并按 0.85 倍视差流动，角色周围减雾）。
6. **战斗技能特效与关键演出**：`MagicAnimation`（保持原生 `magic.gdshader` 不变）、`ProjectileFlight`、`HitSparks`。
7. **战斗 UI 与结算面板**：`BattleScreen`（无天气材质，保持 100% 原色与清晰度）及上层对话/经验/升级框。

---

## 三、同步与生命周期约定

- **单时间源**：`Level._ready()` 将 `weather` 注入 `battle_manager.set_weather_source(weather)`；`BattleCombat.get_full_scene()` 将其传递至 `battle_scene`。`MapWeather._process` 是唯一推进 `_clock`、`phase`、`wetness`、`snow_cover` 的时间源；战斗期间双方共用同一实时进度，退出战斗返回地图后无缝延续。
- **关闭与设置同步**：沿用 `WeatherPanel`（`user://map_weather.cfg`）与地图菜单“天气设置”入口，不另设战斗专属强度配置。玩家设为“关闭”或强度全零时，自动还原全部原始材质并隐藏叠加层。
- **独立向后兼容**：独立运行 `battle_animation.tscn` 未绑定天气源时，默认保持原始无天气画面。多次开闭复用 `BattleAnimation`（含近战、远程、魔法、法杖治疗与舞者再动）不重复创建天气节点，关闭时清空瞬态水花粒子池。

---

## 四、环境适配策略

| 环境类别 | 触发地形示例 | 表现策略 |
| --- | --- | --- |
| 草原 / 平地 | 平原、道路、村庄、民居、遗迹 | 完整日照浮尘、草地积水与涟漪、积雪、雨雪。 |
| 森林 | 森林、树林 | 林间光束增强（1.25×）、树叶飘动、树冠适度遮雨雪（0.50–0.55×）。 |
| 山地 | 山、山地、高山、峰 | 山间雾气加浓（1.35×）、强风偏角、岩石湿润反光、少低洼积水。 |
| 河流 / 桥梁 | 河、河流、湖、湖泊、桥梁 | 水面波纹与雨滴涟漪增强，河面不形成大面积厚积雪。 |
| 要塞 | 要塞、城墙、室外/未围合地板 | 轻度遮挡雨雪并增强石壁高光反光，配合 `fort` 外庭石板地面积水效果。 |
| 荒漠 | 沙漠、荒漠、沙地、沙丘 | 热昼晴朗偏暖且较少植被遮挡，配合 `desert` 中赭沙地与层状岩台轮廓。 |
| 神殿（半露天） | 神殿、祭坛、神殿图集地板/柱子 | 半遮蔽降雨与积雪、增强高束天光与石柱雾气，配合 `temple` 残破廊柱与远山静水。 |
| 城堡 / 室内 / 地牢 | 围合内厅地板、柱子、宝箱、门、宝座 | 保留夜间/昏暗氛围调色与窗光束、彻底抑制室外降雨、降雪与地面水花，配合 `indoor` 大厅壁炬暖光；正式特写中复用立体俯视降落舞台。 |

---

## 五、已知限制

- 项目当前仅配置了 `草地.png` 与 `草地地形.png` 两张战斗基础图（`TERRAIN_BG` 与 `TERRAIN_SPRITE` 待后续扩展新背景资源时直接登记即可）。当前环境适配（如森林遮雨/落叶、山地增雾、室内抑雨、河流涟漪）已在现有背景与平台材质基础上按实际地形落实；待后续加入城堡/森林/山地/河流专属战斗背景贴图后，`WeatherEnvironment.detect_scene_bounds()` 与路径识别会自动匹配新纹理的遮幅与水面区域。
- 地面积水/融雪进度在战斗期间持续随地图天气推进；当玩家从室外直接切换至室内地形战斗时，平台自身湿润与积雪显示会被室内规则屏蔽，但不会重置地图室外积水/积雪状态。
