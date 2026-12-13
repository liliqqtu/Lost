# 第一章天气试验场

在 Godot 4.7 打开 `res://tests/weather/weather_preview.tscn` 后按 F6。默认展示雨雾。选中根节点可在检查器调整启动预设。强度沿用已保存的画面偏好。

| 按键 | 用途 |
| --- | --- |
| 0 | 撤下天气，恢复原始地形材质 |
| 1 / 2 / 3 | 日光 / 月夜 / 阵雨 |
| 4 / 5 / 6 | 山雾 / 落雪 / 雨雾 |
| 7 | 动态循环，试验场 30 秒一轮，正式地图 120 秒一轮 |
| Enter | 进入与正式游戏相同的天气设置 |
| 空格 | 在原图与最近使用的天气间切换 |
| - / + | 临时按 5% 调整当前天气，范围为 0% 至 150% |
| P | 暂停或恢复天气，单位仍播放待机动画 |
| H | 隐藏或显示光标、地形面板和预览提示 |
| 方向键 | 移动光标并滚动地图 |

本场景继承第一章，沿用地图、阵容、镜头和地形面板。跳过开场演出和回合调度，禁用战斗和存档指令。天气只影响画面，独立于战斗视野和寻路规则。

## 正式地图与试验场共用的设置

正式游戏在地图菜单选择「天气设置」。第一行左右切换随章节、关闭、六种固定天气或动态循环。其余六行独立调节强度，选中后会预览对应天气。Z 保存，X 放弃。「恢复默认」仅重置草稿，需再按 Z 确认保存。配置保存在 `user://map_weather.cfg`，所有战役共用。试验场按 Enter 可保存当前调试参数。

日光默认 85%，月夜 100%，山雾 120%，阵雨、落雪、雨雾各 150%。默认随章节，第一章为日光，未配置的章节保留原图。战中存档保留本章天气目标、昼夜进度、地面积水和积雪，跨章清除。不记录每一粒雨雪的位置。

## 渲染与调度

运行时代码位于 `res://scripts/weather/`。

- `map_weather.gd` 处理模式、天气交叉渐变、积水与融雪。动态循环依次经过晨雾、日光、阵雨、黄昏雨雾、月夜、飘雪，最后回到晨雾。每段最后 40% 用于过渡。
- `weather_mask.gd` 从地形名称生成水面、受光、积水遮罩。可见单位位置变化会更新减雾范围和车灯。地形变更后重新采样，隐藏单位和被救援单位不产生标记。
- `land.gdshader` 只处理地形。原始像素的亮度决定积雪，地势参与受光。
- `air.gdshader` 用两层流动噪声生成雾带，光束随云层变化。该层位于单位上方、光标下方。
- `precipitation.gd` 绘制雨滴和溅水、远近雪花、浮尘与萤光。

- `relief.tres` 存放 Blender 网格生成的局部法线与高度，供山峰、树冠和建筑复用。重新烘焙时在项目根目录运行 `& "E:\Blender\blender.exe" -b --factory-startup --python tools/scripts/bake_weather_relief.py`。普通游玩无需 Blender。

## 复现

使用图形渲染器运行下列命令会把七张同机位截图与六宫格对照图写入 `tests/.runtime_saves/weather/`，然后自动退出。

```powershell
& "E:\Godot\Godot_v4.7-stable_mono_win64\Godot_v4.7-stable_mono_win64_console.exe" --path . --resolution 960x640 --fixed-fps 60 --audio-driver Dummy res://tests/weather/weather_preview.tscn -- --weather-capture
```

---

# 战斗天气试验场

在 Godot 4.7 打开 `res://tests/weather/battle_weather_preview.tscn` 后按 F6，可独立观察真实战斗特写场景下的六种天气、动态昼夜、不同地形环境以及待机、近战、必杀、闪避、远程投斧、火炎魔法和治愈法杖演出。

| 按键 | 用途 |
| --- | --- |
| 0 | 撤下天气，恢复原始战斗画面 |
| 1 / 2 / 3 | 日光 / 月夜 / 阵雨 |
| 4 / 5 / 6 | 山雾 / 落雪 / 雨雾 |
| 7 | 动态循环（30 秒一轮，正式战斗跟随地图 120 秒一轮） |
| Enter | 打开与正式游戏共用的「天气设置」面板 |
| 空格 | 在原图与最近使用的天气间切换 |
| - / + | 临时按 5% 调整当前天气强度（0%–150%） |
| P | 暂停或恢复天气效果 |
| H | 隐藏或显示调试提示 |
| Z | 播放当前选定的攻击/魔法/治疗演出 |
| Tab | 切换战斗地形环境（平原 / 森林 / 山地 / 河流 / 桥梁 / 室内） |
| ← / → | 切换测试动作（近战普攻 / 近战必杀 / 闪避受击 / 远程投斧 / 火炎魔法 / 治愈法杖） |

## 战斗天气截图复现

运行下列命令会把六种固定天气对照图、昼夜四时段图、环境适配对照图及夜间魔法/雨战抓拍写入 `tests/.runtime_saves/battle_weather/`：

```powershell
& "E:\Godot\Godot_v4.7-stable_mono_win64\Godot_v4.7-stable_mono_win64_console.exe" --path . --resolution 960x640 --fixed-fps 60 --audio-driver Dummy res://tests/weather/battle_weather_preview.tscn -- --battle-weather-capture
```
