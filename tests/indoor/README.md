# 纯室内大厅（`indoor`）战斗背景模板

`scene/battle/indoor/` 存放正式打包的城堡纯室内大厅网格（`terrain.res`）与地表着色器（`indoor.gdshader`），由 [stage_templates.gd](../../scene/battle/stage_templates.gd) 在 `FE8 - Castle` / `FE8 - Fort` 等封闭室内区格（或 `宝座` / `城堡` / `室内` / `地牢` 地形）时确定性选用；通过敞顶高壁设计继续复用原有 `orbit()` 俯视降落动画，同时抑制室内雨雪与积水并点亮火盆暖光与花窗天光。

## 独立预览与自动校验

```powershell
$godot = 'E:/Godot/Godot_v4.8-stable_win64/Godot_v4.8-stable_win64_console.exe'
$scene = 'res://tests/indoor/indoor_preview.tscn'

# 六组动作与纯室内资源路径校验
& $godot --path . --audio-driver Dummy --fixed-fps 60 $scene -- --indoor-check

# 输出白昼、空景、俯视、下降中段、日落、远程、雨雾、月夜、雪天截图到 tests/.runtime_saves/indoor/
& $godot --path . --audio-driver Dummy --fixed-fps 60 --resolution 960x640 $scene -- --indoor-capture
```

## Blender 重建、导出与打包

源文件位于 `tests/indoor/source/`（含 `.gdignore`），由 [battle_bg_exporter.py](../../tools/scripts/battle_bg_exporter.py) 导出中间网格 `tests/.runtime_saves/indoor/terrain.bin`，再经 [tests/indoor/pack.gd](pack.gd) 打包写入 `res://scene/battle/indoor/terrain.res`。

```powershell
$source = 'tests/indoor/source'
$godot = 'E:/Godot/Godot_v4.8-stable_win64/Godot_v4.8-stable_win64_console.exe'

# 仅导出在 indoor.blend 中调整后的模型（执行无遮挡与防穿墙检查）
& 'E:/Blender/blender.exe' -b "$source/indoor.blend" --python-exit-code 1 --python "$source/build_indoor.py" -- --export-only
& $godot --headless --path . --script res://tests/indoor/pack.gd

# 从固定随机种子完整重建 indoor.blend 并导出打包
& 'E:/Blender/blender.exe' -b --factory-startup --python-exit-code 1 --python "$source/build_indoor.py"
& $godot --headless --path . --script res://tests/valley/pack.gd -- --template indoor
```
