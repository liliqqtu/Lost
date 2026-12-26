# 半露天神殿（`temple`）战斗背景模板

`scene/battle/temple/` 存放正式打包的半露天神殿网格（`terrain.res`）与地表着色器（`temple.gdshader`），由 [stage_templates.gd](../../scene/battle/stage_templates.gd) 在 `FE8 - Abandoned temple.png` / `FE8 - Black Temple` 等神殿图集格（或 `神殿` / `祭坛` 地形）时确定性选用，保留俯视降落运镜与半遮蔽室外天光大气。

## 独立预览与自动校验

```powershell
$godot = 'E:/Godot/Godot_v4.8-stable_win64/Godot_v4.8-stable_win64_console.exe'
$scene = 'res://tests/temple/temple_preview.tscn'

# 六组动作与神殿资源路径校验
& $godot --path . --audio-driver Dummy --fixed-fps 60 $scene -- --temple-check

# 输出白昼、空景、俯视、下降中段、日落、远程、雨雾、月夜、雪天截图到 tests/.runtime_saves/temple/
& $godot --path . --audio-driver Dummy --fixed-fps 60 --resolution 960x640 $scene -- --temple-capture
```

## Blender 重建、导出与打包

源文件位于 `tests/temple/source/`（含 `.gdignore`），由 [battle_bg_exporter.py](../../tools/scripts/battle_bg_exporter.py) 导出中间网格 `tests/.runtime_saves/temple/terrain.bin`，再经 [tests/temple/pack.gd](pack.gd) 打包写入 `res://scene/battle/temple/terrain.res`。

```powershell
$source = 'tests/temple/source'
$godot = 'E:/Godot/Godot_v4.8-stable_win64/Godot_v4.8-stable_win64_console.exe'

# 仅导出在 temple.blend 中调整后的模型（执行无遮挡与防穿墙检查）
& 'E:/Blender/blender.exe' -b "$source/temple.blend" --python-exit-code 1 --python "$source/build_temple.py" -- --export-only
& $godot --headless --path . --script res://tests/temple/pack.gd

# 从固定随机种子完整重建 temple.blend 并导出打包
& 'E:/Blender/blender.exe' -b --factory-startup --python-exit-code 1 --python "$source/build_temple.py"
& $godot --headless --path . --script res://tests/valley/pack.gd -- --template temple
```
