# Lost 工坊与实玩交接

只在 E:\Dream\Lost-astra-20270101 的 dot/astra-20270101 操作。原工作树、main、远端、发布和正式存档均不动。软件测试串行执行，生成物不入库。

## 基线与计划

- 6acee448 为起点。已核对 8 份修改与 118 份新增文件，将已有的工坊、霜铃、媒体、发行工具和说明独立保存为 d63c3e8a。暂存检查 git diff --cached --check 通过。
- 本机 Godot 4.8.stable.official.6b1d9928d 位于 E:/Godot/Godot_v4.8-stable_win64/Godot_v4.8-stable_win64_console.exe。系统 Python 3.13 缺少 jsonschema，隔离安装在 tests/.runtime_saves/local/LostCreator/venv，使用其 Scripts/python.exe。双击入口复测时仅对测试进程把 LOCALAPPDATA 指向 tests/.runtime_saves/local。
- 首个问题是工坊保存时发现 AI 改过任意源文件就只能放弃草稿重载。计划在保留原始防覆盖检查的前提下，让创作者核对并合并独立修改，冲突时保留草稿。先覆盖服务和浏览器，再验证 Godot 读档流程。
- 后续检查实玩中的角色和事件识别、地图预览的可信度。根据复现结果确定优先级。暂未验证浏览器、关卡通关、打包和移动端。

## 进度记录
