# 森林战斗背景模板

`scene/battle/forest/` 存放正式打包的森林林间空地网格（`terrain.res`）与地表着色器（`forest.gdshader`），由 [stage_templates.gd](../../scene/battle/stage_templates.gd) 根据目标格地形名（`森林`、`树林`）确定性选用，并复用 `scene/battle/valley/valley_stage.tscn` 的舞台、天空和转场管线。

## 独立预览与自动校验

在 Godot 4.7 中打开 `res://tests/forest/forest_preview.tscn` 按 F6，可直接预览白昼空景、动作演出与多天气表现（不修改关卡与玩家配置）。

| 按键 | 效果 |
| --- | --- |
| ← / →，Z | 切换并播放六组战斗与辅助动作 |
| 空格 | 在原 2D 草地背景与 3D 森林舞台间切换 |
| A / D | 环绕交锋中点观察近景古树、苔石、中景倒木与远景林径的视差 |
| R | 切换 `240×160` 与 `480×320` 立体背景精度 |
| L / P | 切换日落光照 / 冻结或恢复时钟 |
| B / H | 隐藏 2D 角色与 UI 看空景 / 隐藏提示 |
| 0–7 | 切换无天气与晴、夜、雨、雾、雪、雨雾、动态循环 |

```powershell
$godot = 'E:/Godot/Godot_v4.7-stable_mono_win64/Godot_v4.7-stable_mono_win64_console.exe'
$scene = 'res://tests/forest/forest_preview.tscn'

# 六组动作与森林资源路径校验
& $godot --path . --audio-driver Dummy --fixed-fps 60 $scene -- --forest-check

# 输出白昼、空景、俯视、下降中段、日落、远程、雨雾、月夜、雪天截图到 tests/.runtime_saves/forest/
& $godot --path . --audio-driver Dummy --fixed-fps 60 --resolution 960x640 $scene -- --forest-capture
```

## Blender 重建、导出与打包

源文件位于 `tests/forest/source/`（含 `.gdignore`），由 `tools/scripts/battle_bg_exporter.py` 导出中间网格 `tests/.runtime_saves/forest/terrain.bin`，再经 `tests/forest/pack.gd`（或 `tests/valley/pack.gd -- --template forest`）打包写入 `res://scene/battle/forest/terrain.res`。该流程不会修改山谷模板的任何资产。

```powershell
$source = 'tests/forest/source'
$godot = 'E:/Godot/Godot_v4.7-stable_mono_win64/Godot_v4.7-stable_mono_win64_console.exe'

# 仅导出在 forest.blend 中手工调整后的模型（执行俯视无遮挡检查）
& 'E:/Blender/blender.exe' -b "$source/forest.blend" --python-exit-code 1 --python "$source/build_forest.py" -- --export-only
& $godot --headless --path . --script res://tests/forest/pack.gd

# 从固定随机种子完整重建 forest.blend（会覆盖手工调整）并导出打包
& 'E:/Blender/blender.exe' -b --factory-startup --python-exit-code 1 --python "$source/build_forest.py"
& $godot --headless --path . --script res://tests/valley/pack.gd -- --template forest
```
