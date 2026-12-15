# 山谷战斗试验场

正式关卡与以下试验场共用 `res://scene/battle/valley/` 的模型、地形采样和天气材质。正式镜头由 `scene/battle/battle_presentation.gd` 控制。要验证真实伤害、经验和阵亡退场，请运行 `res://tests/test_battle_presentation.tscn`。下方两个试验场继续用于美术调试。

## 第二至五阶段 · 从地图进入山谷

打开 `res://tests/valley/crossing.tscn`，按 F6。场景继承第一章，调用原转场试验场的加载流程，跳过剧情。两人仅在测试实例内换位，固定演示一次命中和 8 点伤害，随后沿原镜头路径返回地图。没有接入正式结算、经验、战后剧情或写档。

| 按键 | 操作 |
|---|---|
| Z / Enter | 确认交锋，播放后自动返回 |
| Tab | 切换加尔近战与伊萨尔魔法 |
| T / Q | 切换实地图取景点 / 改变交锋方向，跳过被占用的测试格 |
| 0–7 | 原图、日光、月夜、雨天、山雾、落雪、雨雾、动态 |
| 空格 / H | 切换标准和快速镜头 / 显示或隐藏提示 |

1. **镜头**。地图先拉近，保留两人的像素帧，交给围绕交锋点下降的 3D 相机。过渡期间用实时画面合成，战斗后退回同一张地图。镜头时长默认 0.90 秒，快档 0.48 秒，受根节点 speed 调整。
2. **天气**。地图推进唯一时钟。天空、地表、转场和现有战斗天气层读取同一个天气源，继承强度、昼夜、积水和积雪。数字键切换为试验场预览，不更改配置文件。
3. **人物和界面**。阵营色、姓名和当前 HP 先显示在左右两角，地图帧在统一脚底锚点交给原战斗精灵，最后显出完整战斗 HUD。反向交锋在纵深上错开。
4. **取景**。以两人中点为圆心扫描半径 4 格内的地形，按交锋轴分别统计两侧的森林、山地、水域和建筑。权重决定山谷模板的林线、岩石高度、远山、河岸和塔楼配色，坐标决定镜头偏角。此处是基于固定山谷模板的程序化变体，无法一一还原每张地图的建筑或道路。第一章提供五个取景点，防守方在室内时保留 2D 战斗背景。

### 验证与性能

Godot 图形模式运行 `res://tests/valley/crossing.tscn`，在 `--` 后传入下列参数。自动测试成功标记为 `CROSS CHECK PASSED`。

- `--cross-check` 立即确认首战，覆盖八种模式、方向、快速连切地点、天气同步、镜头归位、HP 与离屏渲染关闭。
- `--cross-check --cross-ready` 首战也等预热完成，用于对照。记录实际帧间隔时勿启用录制或 fixed-fps。日志中的 wait_us 仅表示地图推进后仍等待站姿的时长，max_frame_us 才是本次进场期间采到的最长帧间隔。
- `--cross-stills` 在 tests/.runtime_saves/valley 下输出 map 和 battle 两组 PNG。
- `--cross-demo` 依次演示日光近战、雨雾魔法和雪天近战，可配合 Movie Maker。

资源请求与地图装配重叠，实例化和首次绘制仍会占用主线程。预热期间提前摆好战斗角色并绘制一帧，允许镜头在原开场等待期间下沉，攻击仍等待开场结束。未显示时关闭两层离屏绘制，进场后撤下需要读取屏幕的过渡材质。

## 第一阶段 · 独立布景

在 Godot 4.7 中打开 `res://tests/valley/valley_preview.tscn`，按 F6。运行时直接加载 `terrain.res`，无需安装 Blender。

| 按键 | 效果 |
| --- | --- |
| ← / →，Z | 选择前后动作，播放当前动作 |
| 空格 | 在原有 2D 背景与 3D 山谷间切换 |
| A / D | 按住环绕战斗中点，观察树木、石塔、山脊的视差 |
| R | 切换 240×160 和 480×320 的立体布景，天空与 2D 角色保持原精度 |
| L | 渐变到日落或日间，同时恢复环境时间 |
| P | 冻结或继续环境时间，仍可手动转镜和演出 |
| B | 显示纯山谷或恢复战斗画面 |
| H | 隐藏或显示调试提示层 |

## 范围

本场景继承天气试验场脚本来构造临时单位并调用真实战斗动画。固定演出数据仅供构图检查。原有地形平台、背景仍留在树内，用空格恢复。测试独立于战役，不加载关卡，不写玩家设置。

布景文件 `valley_stage.tscn` 用独立 SubViewport 绘制山体、河流、树木和草道，最近邻采样后放在战斗层下方。镜头环绕地面原点，脚下道路对齐原始角色的脚底。远程时依据原 2D 镜头的偏移平移 3D 相机。天空、光照和风共享试验场时间。当前只验证一处山谷和两种光照，未接入地图转场、天气同步和战斗加载流程。

## 复现

在项目根目录运行 PowerShell。检查时确认有六行 VALLEY PASS 且无脚本错误。截图输出到 `tests/.runtime_saves/valley/`。

```powershell
$godot = 'E:/Godot/Godot_v4.7-stable_mono_win64/Godot_v4.7-stable_mono_win64_console.exe'
$scene = 'res://tests/valley/valley_preview.tscn'
& $godot --path . --fixed-fps 60 --audio-driver Dummy $scene -- --valley-check
& $godot --path . --fixed-fps 60 --resolution 960x640 $scene -- --valley-capture
& $godot --path . --fixed-fps 60 --write-movie tests/.runtime_saves/valley/film.avi $scene -- --valley-film
```

## 调整模型

打包脚本现在写入 `res://scene/battle/valley/terrain.res`，重新打包会同时更新试验场和正式关卡。

`source/valley.blend` 按景深分组。编辑现有网格时保留材质的 `surface_kind` 属性，保存后用下面的命令重新导出和打包。导出时将材质基础色、法线和类别写入顶点。水流、道路和光照由 Godot 着色器绘制。

近景树冠、岩石、树干与松枝分别使用类别 8、9、10、11。调整这些曲面时保留相邻面的共享顶点和平滑着色，以免再次出现三角形硬边。远处山脊和建筑继续使用平面着色。

```powershell
$source = 'tests/valley/source'
& 'E:/Blender/blender.exe' -b "$source/valley.blend" --python-exit-code 1 --python "$source/build_valley.py" -- --export-only
& $godot --headless --path . --script res://tests/valley/pack.gd
```

如需从固定随机种子重新生成全部网格，导出步骤改为 `& 'E:/Blender/blender.exe' -b --factory-startup --python-exit-code 1 --python "$source/build_valley.py"`，然后同样打包。重新生成会覆盖现有 blend 文件及其手工调整。
