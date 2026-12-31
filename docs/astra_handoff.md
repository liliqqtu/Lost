# Lost 工坊与实玩交接

只在 E:\Dream\Lost-astra-20270101 的 dot/astra-20270101 操作。原工作树、main、远端、发布和正式存档均不动。软件测试串行执行，生成物不入库。

## 基线与计划

- 6acee448 为起点。已核对 8 份修改与 118 份新增文件，将已有的工坊、霜铃、媒体、发行工具和说明独立保存为 d63c3e8a。暂存检查 git diff --cached --check 通过。
- 本机 Godot 4.8.stable.official.6b1d9928d 位于 E:/Godot/Godot_v4.8-stable_win64/Godot_v4.8-stable_win64_console.exe。系统 Python 3.13 缺少 jsonschema，隔离安装在 tests/.runtime_saves/local/LostCreator/venv，使用其 Scripts/python.exe。双击入口复测时仅对测试进程把 LOCALAPPDATA 指向 tests/.runtime_saves/local。
- 首个问题是工坊保存时发现 AI 改过任意源文件就只能放弃草稿重载。计划在保留原始防覆盖检查的前提下，让创作者核对并合并独立修改，冲突时保留草稿。先覆盖服务和浏览器，再验证 Godot 读档流程。
- 后续检查实玩中的角色和事件识别、地图预览的可信度。根据复现结果确定优先级。暂未验证浏览器、关卡通关、打包和移动端。

## 进度记录

### 地图草稿与 AI 修改合并

- 计划记录 606300c1。新增只读合并接口、过期保存的明确提示、合并后以新磁盘版本为撤销起点。按格子、部署 ID、事件回合、目标比对，冲突保留旧草稿，校验成功仍须明确保存。
- 开发验证通过：Chrome 1280×800 无头双页面执行 tests/content/creator_browser.py，验证不同格绘制、撤销重做、保存前磁盘不变、同事件回合冲突后两边仍保留各自数值。Node 语法检查和 kit.py --check 通过。test_creator_editor.py 全部 10 项通过，此次仅将锁位置隔离到临时目录，以免和首次资源导入竞争。
- 待完成：标准环境完整内容测试、实际 Windows 启动入口、Godot 读档。跨图集 ID 或同时改尺寸与地形时不自动处理，草稿仍仅保存在页面。

### Windows 初次启动与一键测试

- 上阶段合并功能已提交为 dfa08f1a。真实初次导入耗时约六分半。旧逻辑只看脚本缓存和 imported 目录，两者在导入中途就已存在。第一次导入报错，原日志末尾只有进度，无法确认首条错误。生成 uid_cache.bin 后再导入成功，工坊后台实测 frost_bell 通过。
- 已加 UID 缓存检查、中断标记、导入计时、保留首条错误及一次有条件自动复查。模拟初次错误后复查、复查仍失败、超时、缓存缺失与重试等，test_creator.py 10 项通过。自动复查分支使用模拟输出验证，未为了重现删除已导入的完整缓存。
- 运行 LostCreator.cmd，测试进程的 BROWSER 记录本机地址，Chrome 无头 1280×800 打开该地址。查看霜铃第二章事件和地图，再分别对 frost_bell 和界面新建的 astra_check_0101 点击一键测试。两次均有 CREATOR SMOKE PASSED，首章进入玩家回合、保存、销毁控制器、继续、对比状态通过。临时作品已移至 tests/.runtime_saves/astra_check_0101，地图截图在同一测试根目录的 chain.png。
- 下一步确认 tests/.runtime_saves/astra-tests.log 完整回归和独立包验证。独立战役同阵营单位共用地图外观，调查能否直接看到光标下的姓名和生命值。

### 独立战役的地图辨认

- 上阶段导入恢复提交 c1862c7d。内容套件共 149 项，143 通过，6 项因 Windows 缺少符号链接权限跳过，无失败。独立工坊 kit.py --check 验证 58 个文件通过。双页面 Chrome 回归复跑通过。
- 新增独立战役专用单位卡。显示光标下可见单位的姓名、阵营和生命值，若有满足条件的对话则列出第一名对象。与原生对话共用参与者、条件与动作预检，相邻限制仍由实际菜单与提交检查执行。旧主线和创作源未改。
- 直接对关卡脚本使用 --check-only --script 会因缺少项目的 AudioManager 等自动加载对象而失败，改用完整项目场景验证。旧运行时构建因原生脚本变化被拒绝，重新执行 tools/content/campaign.py examples/content/frost_bell --check-only 后通过。请保留旧构建与对应存档，不保证跨版本继续，未触碰玩家存档。
- 种子 20261229 用原生输入和地图战斗实跑三章。招募与未招募各 77 项通过，分别 24、26 次攻击。另用 OpenGL 兼容模式 720×480 渲染招募路线，88 项通过。实际检查 tests/.runtime_saves/frost_bell_shots/17052_15231266/ 中开场、knight_red、talk_menu 和 knight_blue 等图，入队后阵营变蓝，提示消失。测试加速且使用 Dummy 音频，未验证音频、移动端、特写演出或旧存档迁移。
- 下一步关注工坊事件面板只显示对白 ID 的问题。希望创作者能在地图旁核对开场、结束和事件对白，并找到说话人。
