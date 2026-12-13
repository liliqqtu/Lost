# 外部工具与资源批处理管线 (External Tools & Asset Pipeline)

本目录用于存放游戏外部辅助工具、Python 自动化处理脚本及待处理素材，**不参与 Godot 引擎内的游戏构建与运行时打包**。

## 导出 Windows 发布包

使用与项目匹配的 Godot 4.7 和 Windows x86-64 发布模板。在项目根目录运行以下 PowerShell 命令，生成的 `Lost.exe` 与 `Lost.pck` 需放在同一目录。

```powershell
New-Item -ItemType Directory -Force .godot/windows-release | Out-Null
godot --headless --path . --export-release "Windows Release" .godot/windows-release/Lost.exe
```

预设保留按路径读取的章节、对白和音频资源，并排除测试及素材处理目录。

战斗动画导入后统一执行 `scripts/normalize_battle_animations.py`：合并重复别名、
补角色待机、提取接触时机并按原脚本拆分施法阶段。三个导入入口已自动接入。
可用 `python tools/scripts/normalize_battle_animations.py --check` 只检查规范化状态；
详细约定见 [战斗动画资源规范](../docs/battle_animation_resources.md)。

## 目录结构说明

- `scripts/` 存放地图切帧、调色板提取、精灵表切割和 TileMap 生成等 Python 工具。`sync_level_units.py` 校验场景出场格，也可同步预摆单位的属性并保留关卡场景中的位置。
- `level_audit.py`：校验全章节出生格边界、重合、地形可通行性与敌人战斗数值平衡。
- `raw_assets/`：存放外部导入的待处理素材（如原始动画切片、未排版的待机/移动精灵帧、参考图等）。
