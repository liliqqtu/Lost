# P6 三章战役验收记录

环境：Godot 4.8 stable 官方 Linux 版本、Python 3.12；基线为 `697e9238`（第一轮内容创作原型）。工作树 `dot/content-p6` 集成模块提交，原 main 没有合并或推送。原有主场景、资源、旧存档和原导出配置未改；唯一 P6 旧生产文件改动是 Level 的可覆写恢复入口，默认仍执行原 SaveManager。

## 实际验收

- 格式、编译、预览、战役创建/目录检查等 Python 共 **102 项通过**。示例《无名之旗》44 个编译产物和可见校验清单，`--runtime --check` 通过。新包命令拒绝覆盖同名目录，单章预览兼容。
- 原 Lost：第 0–24 章预摆检查、四组关键既有 Godot 测试与 `regressions --fixed-fps 60` 通过。未跑完整旧游戏全集。
- 既有与新增内容专项：P2 47、P3 37、P4 48、P5 通用 59、显式职业 9、新存档 33、新事件 35；总计 268 项，均通过。
- 新存档：独立 per-pack 槽位、备份/损坏恢复、正确构建标识、恶意路径拒绝、稳定事件 ID 重排、原生单位/耐久快照、跨章战队继承、招募状态。活动战役中改动编译标记时拒绝存档/章末结算/新游戏归档/继续；独立 13 项实测通过，旧存档与备份字节不变。
- 完整三章正式集成测试：71 项全部通过，真实标题、新游戏、移动、对话招募、敌军 AI、回合增援和奖励、战斗消耗耐久/获得经验、Save 菜单、销毁并重建标题后 Continue，稳定状态恢复、歼灭、坚守恰好三轮、占领菜单、通关记录。旧存档哨兵文件字节不变。
- 自然策略复测：启用 `LOST_QA_NATURAL=1`，不调 HP 或命中率；真实可达格和菜单输入，三个不同种子均通关，回合数 2 / 3 / 2。示例原始种子六位可玩角色全部存活、可选招募达成。另在最终构建标识防护提交后，复跑原始自然种子 71 项通过。自动策略有具体路线选择，不能视作独立盲玩评价或全面数值平衡证明。
- 所有以上测试退出码均为 0，无脚本错误。个别旧套件/退出场景有 ObjectDB 或资源清理告警，不宣称修复。

## 复现实例

```sh
python tools/content/build.py examples/content/nameless_banner --runtime
python tools/content/build.py examples/content/nameless_banner --runtime --check
python -m unittest discover -s tests/content -p 'test_*.py' -v
python tools/content/campaign.py examples/content/nameless_banner --godot godot --smoke-frames 180
LOST_QA_NATURAL=1 godot --headless --path . --fixed-fps 60 --audio-driver Dummy res://tests/content/test_campaign_integration.tscn
```

Windows PowerShell 将 `LOST_QA_NATURAL=1` 换成 `$env:LOST_QA_NATURAL = "1"`，`godot` 替换本机控制台 EXE。运行测试最好使用隔离的 OS 用户数据目录；测试存档使用试验路径，不读取或覆盖原 Lost 战役槽位。
