# 外部工具与资源批处理管线 (External Tools & Asset Pipeline)

本目录用于存放游戏外部辅助工具、Python 自动化处理脚本及待处理素材，**不参与 Godot 引擎内的游戏构建与运行时打包**。

## 工程入口

- [P11 发行准备](../docs/release/README.md)使用 [audit.py](release/audit.py) 盘点文件、生成授权台账，使用 [kit.py](release/kit.py) 制作和验证独立工坊源码包。

- [Lost 战役工坊](../docs/content/creator.md) 由 [creator/app.py](creator/app.py) 提供本地界面，复用内容工具链。Windows 用户可双击根目录的 [LostCreator.cmd](../LostCreator.cmd)。

- 测试脚本和预览场景放在 [tests/](../tests/README.md)。地图、素材和资源转换脚本放在本目录。运行下列命令时以项目根目录为工作目录。
- [关卡检查与单章同步](../docs/level_scene_spec.md)区分只读检查和会写回场景的命令。
- [剧情对白](../docs/story/worldstory.md#对白迁移)处于章号迁移期。先做只读比较，确认章名、事件和对白键对应，再单独生成目标章节。
- 本机另有 `tools/local_environment.md` 时，可查离线 API 资料、参考素材目录和网络设置。该文件不随仓库分发。

## 导出 Windows 发布包

使用与项目匹配的 Godot 4.8 和 Windows x86-64 发布模板。在项目根目录运行以下 PowerShell 命令，生成的 `Lost.exe` 与 `Lost.pck` 需放在同一目录。

```powershell
New-Item -ItemType Directory -Force .godot/windows-release | Out-Null
$godot = 'E:/Godot/Godot_v4.8-stable_win64/Godot_v4.8-stable_win64_console.exe'
& $godot --headless --path . --export-release "Windows Release" .godot/windows-release/Lost.exe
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
