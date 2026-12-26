# P6.2 Astra 独立复审修复与验收

基线 PR #1: `eef1fab11fdf62b13349e577d3f0ee0a83301f2f`。依据用户提供的 `Lost-PR1-eef1fab1-review.zip` 中的复审 Markdown、探针及日志。两项问题均先在该基线复现，再修复、集成并验证原有功能。测试代码基线为 `ecf3d8bb56fab6aa906a2bea8da4b3376fa7e747`；本报告只增加文档。

## 1. 存档交错覆盖

- 旧版两个独立 Store 先读第一章，B 保存第二章，A 用旧快照连续保存两次，两次均返回 true，主档和备份均退回第一章。Linux 和实际 Windows 均复现。
- 现在在持有槽事务声明期间比较读取时的主档/备份摘要；从临时档或备份恢复时也比较相关临时文件。每次新写入生成唯一 revision，防止相同逻辑内容或 A-B-A 变化误判为当前。已有旧 wrapper 可读，仍必须通过构建/内容身份校验。
- 只有显式读档或成功提交更新会话写入预期；单纯查看、失败、重复旧快照写入不刷新预期。任何冲突提示返回标题或继续重新读取，主档/备份/临时档和已归档字节保持不变。章末冲突禁止重试旧结算。
- New 在确认前记录精确槽位状态，确认后在同一事务内比对、归档并新建，避免无锁的空槽窗口；即使原槽为空也不能覆盖另一会话首次写入。恢复、正常 Continue、Retry 和下一章进入均在等待校验后再次检查读取的进度。保留旧文件的显式归档机制。
- 新增 `test_content_session_conflicts.tscn` 44/44，覆盖本进程交错、真正启动另一 Godot 进程、重复保存/结算、归档确认、完整中断恢复、损坏备份、相同 payload 和 ABA、旧格式。新增 `test_campaign_session_conflicts.tscn` 25/25，覆盖实际标题按钮、玩家 Save、结算冲突UI、New/恢复确认中途被其他会话改写、重新 Continue、归档。两个平台均通过，无跳过。跨进程是确定性交错，不是高并发压力或非合作写入测试。

## 2. Windows 同步依赖校验卡顿

标题、新建、继续、保存、结算和切换章节的 native dependency scan 使用后台 Thread；只操作独立 FileAccess/DirAccess/JSON，不访问 SceneTree 和共享玩法对象。每个实际操作完整重新计算一次字节 SHA（不使用时间戳缓存）；校验构建 marker 前后并在使用阶段再次确认 marker。关卡加载采用一次性、精确 marker handoff，仍校验生成文件；脱离正式控制器的入口仍独立校验。主线程只做安全时点快照、菜单/场景装配和存档事务，等待中显示提示并阻止玩法输入/重复操作，退出时等待 worker 结束且不提交已取消操作。CLI 的 smoke frame 从真实标题完成后计数，仍由子进程超时兜底。

### 同一 Windows 电脑、同一 qa_save 复审战役（Godot 4.8 stable）

| 测量 | eef1fab1 基线（ms） | P6.2（ms） |
|---|---:|---:|
| 标题至验证完成 | 2001（同步） | 1584，总耗时；初始化返回 14.6 |
| New 调用 | 5984（同步，尚未进入可操作光标） | 29.8 返回；至可操作光标 2103 |
| Save 1 | 4026（同步） | 1597 总耗时；13.6 返回；最大帧间隔 80.0 |
| Save 2 | 3977（同步） | 1515 总耗时；6.2 返回；最大帧间隔 81.8 |
| Save 3 | 4081（同步） | 1574 总耗时；6.2 返回；最大帧间隔 90.4 |

实际 Windows 保存完成时间约为原来的 39%，三次校验各有 88–92 个主线程帧在 worker 存活时继续处理。New 至可操作光标/Continue 至可操作光标仍分别有约 448/389ms 最大帧间隔（包括资源装配），并非完全无卡顿。新旧 New 计时边界不同，不能直接宣称同指标加速倍数。Astra 原 Windows 日志 Save 5381/5448/5141ms；本轮复跑基线受机器负载和缓存差异影响，采用同机实测比较。Linux 集成 qa_save 保存总耗时约 99.7–100ms，返回 9.4–12.6ms，最大帧间隔 22.5–24.4ms；原探针在独立 Linux 基线为 125–130ms。测试为 headless 实时帧时钟，不是图形渲染 FPS 指标。

`test_content_async_check.tscn` Linux qa_save 与《无名之旗》各 34/34，Windows qa_save 34/34：每次操作完整扫描次数恰为一、真实 Map Menu 保存后恢复原战斗状态、过程中拒绝重复保存/返回、执行 worker 后取消节点时主备文件摘要不变。Windows 测得真实帧间隔，不将后台总耗时误称为无等待。Linux 与 Windows 各运行 `run_native_identity_live.py --isolated-checkout` 12/12，持续校验有效原生文件变更后拒绝 Save/结算/Continue/正式 New 确认并保留主备字节。

## 回归验收

- Linux Python：默认环境与强制 CP936 各 117/117。
- Linux 上 P6.1 原 487 项内容专项全部通过，另外新增冲突 44+25，性能测试两个战役各 34，合计本轮新增 137 项检查。另实际 native drift 12/12。
- 原生三章受控 71/71；3 个自然种子 20261226/20261227/20261228 各 71/71，恢复模式自然战斗 88/88。原主线 11 组 `level_scenes unified_skills campaign_save level_system regressions chapter_rule_lifetime phase_end bm_public_api campaign_13_15 ch1_convoy item_lifecycle` 全部 PASS。所有上述正式 Linux 测试退出 0，无 SCRIPT ERROR。
- Windows Python 3.13.12 默认 CP936 运行 117 项，111 通过、6 项符号链接创建权限跳过（与 P6.1 同六项，Linux 均通过）。Windows 两个冲突专项共 69/69、性能 34/34、原存档恢复 32 通过，1 个符号链接测试因权限跳过（Linux 通过）；原生身份活动漂移 12/12，真实 CLI smoke 1 帧返回 READY + TITLE、exit 0。
- 发行验证：独立暂存工程的 native hash 清单一致；Linux release ELF + PCK 成功导出并实际以 headless 启动，真实 TITLE 后 1 帧退出 0；Windows PCK 成功导出并用 Linux Godot 4.8 --main-pack 实际启动 TITLE 后 exit 0。未在 Windows 执行发行 EXE；不等于发行版性能或完整游玩验证。暂存工程首次导入出现旧脚本依赖类推断的 9 个 SCRIPT ERROR；完成扫描后的再次导入、实际两次导出和两次发行启动均无 SCRIPT ERROR。未改变旧脚本以掩盖导入顺序问题；仅私有验收，不发布资源包。
- 隔离目录执行，未读写真实旧主线存档。未改 main、未合并。编辑器导入、个别测试退出仍有既有 ObjectDB/富文本/资源释放等告警。

## 复现命令

使用独立工作树，Godot 4.8 stable 与 Python 3.11+，先参考 [P6.1](verification_p61.md) 构建各测试包、导入及既有回归命令。新增测试：

```sh
python tools/content/build.py examples/content/nameless_banner --runtime
godot --headless --path . --editor --import
godot --headless --path . res://tests/content/test_content_session_conflicts.tscn
godot --headless --path . --fixed-fps 60 --audio-driver Dummy res://tests/content/test_campaign_session_conflicts.tscn
# 实时帧计时，不传 fixed-fps
godot --headless --path . --audio-driver Dummy res://tests/content/test_content_async_check.tscn
# 若独立复审提供的 qa_save 已放入隔离工作树，可在同一测试中使用相同小战役
python tools/content/build.py examples/content/qa_save --runtime
LOST_CONTENT_PERF_PACK=qa_save godot --headless --path . --audio-driver Dummy res://tests/content/test_content_async_check.tscn
python tools/content/campaign.py examples/content/nameless_banner --smoke-frames 1
python tests/content/run_native_identity_live.py --isolated-checkout
```

Windows 设置环境变量使用 PowerShell `$env:LOST_CONTENT_PERF_PACK='qa_save'`，Godot 替换为 console EXE。原提交的复审附件 qa_save 和 qa_sessions 等探针是临时复审材料，不随 PR 提交；默认《无名之旗》性能测试无需附件。

## 未测与限制

- 原生构建身份绑定精确代码字节，P6.2 代码更新后需重建；P6.1 的战役旧 checkpoint 因身份不一致会拒绝继续，保留原字节，不承诺迁移。旧主线存档不变。升级前关闭旧版运行实例；旧程序不了解新 revision 保护。禁止用不同版本同时写槽。
- 仅合作事务协议内的同机多会话交错已验证，不承诺网络文件系统、非合作程序直接编辑、断电级原子性、构建文件被外部瞬时/并发篡改的事务隔离。磁盘异常仍可能需要明确重读或归档；不静默重试旧快照。
- 校验后台化不消除所有主线程 IO/资源实例化延迟。Android/macOS、正式 Windows EXE 全流程、GPU 图形表现、全部旧主线测试、资产权属仍未完整验证。
