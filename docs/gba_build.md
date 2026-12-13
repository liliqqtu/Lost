# Lost GBA 样片构建

在项目根目录运行 PowerShell 命令。

```powershell
.\tools\gba\build.cmd
.\tools\gba\build.cmd --play
```

构建使用 Python 3、Pillow 和 FEBuilderGBA 自带的 Event Assembler。默认底版为 `E:\FFB\ROM\fire-emblem-sacred-stones-us.gba`，FEBuilderGBA 根目录为 `E:\FFB`，模拟器为 `E:\mGBA\mGBA.exe`。其他安装位置可通过 `--rom`、`--ffb`、`--mgba` 指定。从项目根目录运行 `.\tools\gba\build.cmd --help` 可查看参数。

## 序章样片

从新游戏选择 Normal。进入地图后移动光标到空地，打开地图菜单并选择 End。第 2 个我方回合，伊萨尔的替身单位出现在忒右侧，并显示剧本中「山脊来客」的首句中文。此样片使用 FE8 的底版地图和职业图像。正式移植以 Lost 现有技能的触发条件和效果为准。

已在 mGBA 0.10.5 验证第 2 回合的入场、中文提示和对话结束回到地图。进入第 3 回合后，伊萨尔仍在队伍中，入场对白没有重播。

## 地址和调试

| 产物 | 用途 |
| --- | --- |
| `Lost.gba` | 从干净 FE8U 底版生成的测试 ROM |
| `Lost.sym` | EA 导出的标签及 ROM 文件偏移 |
| `addresses.csv` | 按名称查询 ROM 文件偏移、GBA 地址以及固定写入的前后字节 |

构建完成后会打印 `tools/gba/out/` 下的产物目录。目录名由产物内容生成，相同产物复用同一目录。ROM 或地址表变化时会使用新目录，mGBA 可以继续运行上一版。

修改事件时使用 `tools/gba/prologue.event` 的标签。进场事件是 `LostIsarArrives`，对应的单位表是 `LostIsarUnits`。固定写入地址和数据预算集中在 `tools/gba/build.py`。构建校验底版、写入区间和入口指针，每次从同一份底版开始。中文字模从 Lost 的 MyPixel13 图集提取。UTF-8 文本和 Anti-Huffman 补丁来自本机 FEBuilderGBA 配置。
