# 荒漠（`desert`）战斗背景模板

`scene/battle/desert/` 存放正式打包的荒漠沙丘与遗迹网格（`terrain.res`）与地表着色器（`desert.gdshader`），由 [stage_templates.gd](../../scene/battle/stage_templates.gd) 按目标格地形名（`沙漠`、`荒漠`、`沙地`、`沙丘`）确定性选用，并可在 `tests/valley/crossing.tscn` 中按 `M` 键强制预览。

## 独立预览与自动校验

```powershell
$godot = 'E:/Godot/Godot_v4.7-stable_mono_win64/Godot_v4.7-stable_mono_win64_console.exe'
$scene = 'res://tests/desert/desert_preview.tscn'

# 六组动作与荒漠资源路径校验
& $godot --path . --audio-driver Dummy --fixed-fps 60 $scene -- --desert-check

# 输出白昼、空景、俯视、下降中段、日落、远程、雨雾、月夜、雪天截图到 tests/.runtime_saves/desert/
& $godot --path . --audio-driver Dummy --fixed-fps 60 --resolution 960x640 $scene -- --desert-capture
```

## Blender 重建、导出与打包

源文件位于 `tests/desert/source/`（含 `.gdignore`），由 [battle_bg_exporter.py](../../tools/scripts/battle_bg_exporter.py) 导出中间网格 `tests/.runtime_saves/desert/terrain.bin`，再经 [tests/desert/pack.gd](pack.gd) 或 `tests/valley/pack.gd -- --template desert` 打包写入 `res://scene/battle/desert/terrain.res`。

```powershell
$source = 'tests/desert/source'
$godot = 'E:/Godot/Godot_v4.7-stable_mono_win64/Godot_v4.7-stable_mono_win64_console.exe'

# 仅导出在 desert.blend 中调整后的模型（执行无遮挡检查）
& 'E:/Blender/blender.exe' -b "$source/desert.blend" --python-exit-code 1 --python "$source/build_desert.py" -- --export-only
& $godot --headless --path . --script res://tests/desert/pack.gd

# 从固定随机种子完整重建 desert.blend 并导出打包
& 'E:/Blender/blender.exe' -b --factory-startup --python-exit-code 1 --python "$source/build_desert.py"
& $godot --headless --path . --script res://tests/valley/pack.gd -- --template desert
```
