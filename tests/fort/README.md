# 城堡外庭（`fort`）战斗背景模板

`scene/battle/fort/` 存放正式打包的城堡外庭网格（`terrain.res`）与地表着色器（`fort.gdshader`），由 [stage_templates.gd](../../scene/battle/stage_templates.gd) 按目标格地形名（`要塞`、`城墙`）以及室外地图或城堡外露天广场的 `地板`/`柱子`/`楼梯` 确定性选用，复用 `scene/battle/valley/valley_stage.tscn` 的舞台、天空和转场管线；围合城堡内厅与神殿图集则分别由 `indoor` 与 `temple` 模板承担。

## 独立预览与自动校验

```powershell
$godot = 'E:/Godot/Godot_v4.8-stable_win64/Godot_v4.8-stable_win64_console.exe'
$scene = 'res://tests/fort/fort_preview.tscn'

# 六组动作与城堡外庭资源路径校验
& $godot --path . --audio-driver Dummy --fixed-fps 60 $scene -- --fort-check

# 输出白昼、空景、俯视、下降中段、日落、远程、雨雾、月夜、雪天截图到 tests/.runtime_saves/fort/
& $godot --path . --audio-driver Dummy --fixed-fps 60 --resolution 960x640 $scene -- --fort-capture
```

## Blender 重建、导出与打包

源文件位于 `tests/fort/source/`（含 `.gdignore`），由 [battle_bg_exporter.py](../../tools/scripts/battle_bg_exporter.py) 导出中间网格 `tests/.runtime_saves/fort/terrain.bin`，再经 [tests/fort/pack.gd](pack.gd) 或 `tests/valley/pack.gd -- --template fort` 打包写入 `res://scene/battle/fort/terrain.res`。

```powershell
$source = 'tests/fort/source'
$godot = 'E:/Godot/Godot_v4.8-stable_win64/Godot_v4.8-stable_win64_console.exe'

# 仅导出在 fort.blend 中调整后的模型（执行防穿墙与无遮挡检查）
& 'E:/Blender/blender.exe' -b "$source/fort.blend" --python-exit-code 1 --python "$source/build_fort.py" -- --export-only
& $godot --headless --path . --script res://tests/fort/pack.gd

# 从固定随机种子完整重建 fort.blend 并导出打包
& 'E:/Blender/blender.exe' -b --factory-startup --python-exit-code 1 --python "$source/build_fort.py"
& $godot --headless --path . --script res://tests/valley/pack.gd -- --template fort
```
