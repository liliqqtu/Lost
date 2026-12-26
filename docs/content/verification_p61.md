# P6.1 独立审查修复与复测记录

针对 [PR #1 的 8 项独立审查意见](https://github.com/liliqqtu/Lost/pull/1#issuecomment-8088014869)。修复基线 `c67c7977`。在独立工作树分别先复现、添加会在旧版失败的断言、修复、验证，再集成到 `dot/content-p6`。本轮不合并 main、不启用自动合并，不改变旧主线工程入口、原剧情、现有资源或原导出预设。

## 逐项结果

| 审查项 | 旧版实测与修复 | 专项回归 |
|---|---|---|
| P1-01 | 旧版可读备份但重存、重启、章末推进失败。现在显示并确认恢复提示，保留损坏主档和恢复源，恢复后可保存及结算。拒绝不兼容存档。 | `test_content_save_recovery.tscn`、`test_campaign_integration.tscn` 的 recovery 模式；P1 两项合计旧版 16 断言中 10 失败；修复后 35/35、旧存档 34/34；自然恢复战役 88/88。 |
| P1-02 | 有效主档旁的残留 .tmp / .bak.tmp 会阻断保存及归档。按槽位声明事务，活跃/不可确认的声明拒绝并发，遗留内容保留，首次完整写入或仅备份可恢复；拒绝链接。 | 同一恢复套件覆盖主档、仅备份、首次中断（完整/不完整）、归档、活跃/遗留事务、符号链接及保留字节。 |
| P2-01 | 旧版首回合或第二回合招募最后一个红军后 outcome 胜利却仍交还光标；新测试 67 断言中 4 失败。独立内容 opt-in：在同批所有异步地图事件完成后才统一结算，不提前结束稍后的增援。 | `test_content_event_runtime.gd::_turn_start_rout`：67/67；原 P4 48/48；额外两包原生标题/New/Continue 的 18 项通过（单独模块工作树）。 |
| P2-02 | 唯一蓝军满五件，首回合溢出奖励进入无法访问的运输队；旧版新测试第 6 项失败。独立内容关卡允许可操作蓝军从原生行动菜单访问共享运输队，旧战役仍按单位权限。 | `prepare_convoy_regression.py` + `test_convoy_regression.tscn` 25/25；实际满包拒取、寄存/取回、存档恢复、跨章继承。 |
| P2-03 | 旧版铁剑 might 5→50 后构建 SHA 未变，check 错误通过。格式 2 包含原生玩法文件精确字节 SHA，原生标题与 checkpoint 边界验证，暂存工程核验复制并保留原生文本和脚本。 | `test_native_identity.py` 4/4；`test_native_identity.tscn` 6/6，真实独立工作树修改铁剑并重建的 record/reject 8+8/8+8（stale check exit 1、stale title exit 2，旧档字节不变）；`run_native_identity_live.py --isolated-checkout` 12/12（去掉 guard 时 5/12 失败）。 |
| P2-04 | 旧版 guard_1→aux 校验/编译/标题均成功，New Game error，原生 ID 断言 22/111 失败。全部 schema、Python 和 Godot 统一便携 ID 规则；保留近似但合法的名称。 | `test_validate.py` 的四个 `test_p61_*`（原版 313 个失败子项），`test_content_ids.tscn` 111/111，`test_content_id_campaign.tscn` 9/9（真实标题、事件旗标、保存与 fresh Continue）。 |
| P2-05 | 旧版 survive/seize 的单章检查得到假 READY，实际启动失败。单章预览明确只支持 rout，不支持的目标在构建/READY 前拒绝并提示正式 campaign 入口；也核对实际构建描述防止校验后编辑。 | `test_preview.py` 三个 `test_p61_*`（旧版 5 个失败子项），rout 实际预览加载成功。 |
| P3-01 | 原版 Linux 模拟 CP936 输入 102 项有 3 个解码错误；实际 Windows Python 3.13.12、jsonschema 4.26.0、utf8_mode=0 locale=cp936 原版 102 项 5 错误、5 跳过。7个 CLI 的重定向标准流显式 UTF-8，保留交互式终端编码，不强制全局 PYTHONUTF8。 | `test_cli_encoding.py` 四组中文路径/JSON/诊断/脚本与模块真实子进程测试，旧版 9 个错误子项，修复后 Linux CP936 模拟全套通过。 |

## 集成实测（Linux · Godot 4.8 stable）

- Python：117 项全通过，无跳过（默认环境及 CP936 模拟环境分别运行）；`PYTHONUTF8=0 PYTHONIOENCODING=cp936 python -B -m unittest discover -s tests/content -v`。原版正常 Linux 环境 102 项通过，作为回归基线。
- 原 7 组内容专项：47（编译）、37（原生移动战斗）、48（P4 事件）、59（通用预览）、9（显式职业）、34（存档）、67（事件运行），均通过，共 301 检查（P6 原 268）。
- 新专项：恢复 35（0 跳过）、运输队 25、便携 ID 111、近似合法 ID 战役 9、原生身份 6（另跨进程实测 8+8、活动依赖漂移 12），均通过。
- 正式三章受控集成 71/71；原生自然战斗三个固定随机种子 20261226、20261227、20261228 各 71/71；无 HP、命中率覆盖。恢复模式同样自然战斗，种子 20261226，88/88，覆盖两次主档损坏（恢复后手动 Save 与恢复后直接章末自动结算）。
- 原主线测试：`level_scenes unified_skills campaign_save level_system regressions` 5 组全通过；亦运行 `chapter_rule_lifetime phase_end bm_public_api campaign_13_15 ch1_convoy item_lifecycle` 6 组全通过，共 11 组。
- 上述 Godot 运行退出码 0，无 SCRIPT ERROR。编辑器导入退出码 0；有 ObjectDB 快照目录和富文本图像初始化告警，个别用例退出仍有既有类型资源清理告警，不宣称修复。
- 测试运行使用独立数据路径与测试槽位，没有读取或覆盖玩家旧 Lost 存档。仅提交源码、测试、示例数据及文档，不含新增发行二进制或第三方素材。

## 复现命令

在隔离工作树、Godot 4.8 stable、Python 3.11+ 下执行。Windows PowerShell 替换 `godot` 为本机 console EXE，环境变量使用 `$env:...`。

```sh
python -m pip install -r tools/content/requirements.txt
python -B -m unittest discover -s tests/content -v
python tools/content/build.py examples/content/first_pack
python tools/content/build.py examples/content/second_pack
python tools/content/build.py examples/content/nameless_banner --runtime
python tools/content/build.py examples/content/nameless_banner --runtime --check
python tools/content/build.py tests/content/fixtures/portable_ids --runtime
python tests/content/prepare_convoy_regression.py
godot --headless --path . --editor --import

# 各专项；均需检查退出码和输出的结束标志。
for scene in test_content_build content_experiment_test content_event_experiment_test test_explicit_traits test_content_campaign_save test_content_event_runtime test_content_save_recovery test_convoy_regression test_content_ids test_content_id_campaign test_native_identity; do
  godot --headless --path . --fixed-fps 60 --audio-driver Dummy "res://tests/content/$scene.tscn"
done
godot --headless --path . --fixed-fps 60 --audio-driver Dummy res://tests/content/content_experiment_generic_test.tscn -- --content-pack=letter_beyond_the_rain --content-chapter=last_post
godot --headless --path . --fixed-fps 60 --audio-driver Dummy res://tests/content/test_campaign_integration.tscn
for seed in 20261226 20261227 20261228; do
  LOST_QA_NATURAL=1 LOST_QA_SEED=$seed godot --headless --path . --fixed-fps 60 --audio-driver Dummy res://tests/content/test_campaign_integration.tscn
done
LOST_QA_NATURAL=1 LOST_QA_RECOVERY=1 LOST_QA_SEED=20261226 godot --headless --path . --fixed-fps 60 --audio-driver Dummy res://tests/content/test_campaign_integration.tscn

# 仅在无其他运行中编译/战役/导出的独立工作树。
python tests/content/run_native_identity_live.py --isolated-checkout
godot --headless --path . --fixed-fps 60 --audio-driver Dummy res://tests/test_suite.tscn -- level_scenes unified_skills campaign_save level_system regressions chapter_rule_lifetime phase_end bm_public_api campaign_13_15 ch1_convoy item_lifecycle
```

跨进程原生依赖更改测试请参阅 [campaign_save.md](campaign_save.md)，仅对特意创建的临时工作树更改铁剑资源并在测试后恢复，不要修改开发中的主工作树。

独立临时工作树中的 cross-process fixture（先确认其测试存档路径为空）：

1. 编译原始《无名之旗》，用 `LOST_NATIVE_IDENTITY_TEST_PHASE=record godot --headless --path . res://tests/content/test_native_identity.tscn` 创建测试 checkpoint。
2. 只在此临时工作树把 `data/items/weapon_iron_sword.tres` 的 `might = 5` 改成 50。旧 marker 不变时，`build.py ... --runtime --check` 应 exit 1，直接打开原生独立标题应 exit 2。
3. 重建，确认 marker SHA 改变，再用 `LOST_NATIVE_IDENTITY_TEST_PHASE=reject godot --headless --path . res://tests/content/test_native_identity.tscn` 验证旧 checkpoint 拒绝加载及覆盖，文件原样保留。恢复临时铁剑资源，勿提交。

## Windows 实机 Python 回归（独立临时工作树）

Python 3.13.12、jsonschema 4.26.0，实际中文 Windows，`sys.flags.utf8_mode=0`、locale CP936/GBK。不设置 `PYTHONUTF8=1`。基线实际运行 102 项，5 项编码错误、5 项权限跳过；集成代码 `ecee7d29` 实际运行 117 项，**111 项通过、6 项跳过、0 失败**。六项均因 Windows 不能创建测试符号链接，分别是：

- `test_build.py::test_unknown_symlink_is_not_traversed`、`test_parent_symlink_is_not_traversed`
- `test_campaign_format.py::test_runtime_symlink_output_refused`
- `test_inspect_content.py::test_catalog_does_not_follow_external_symlink`
- `test_native_identity.py::test_symlink_is_not_followed`
- `test_validate.py::test_symlink_rejected_even_if_target_exists_inside_pack`

六项在 Linux 已测通过。Windows venv 与 QA 工作树隔离，原本地 main 仍为 `70b05bee`，无工作区变更。

Windows Godot 4.8 stable 真正运行 `test_content_save_recovery.tscn`：完成编辑器导入后 **32 项通过、0 失败、1 项因符号链接创建权限跳过**（Linux 另测外部 /proc PID 两项，Windows 使用实际 PowerShell PID 检查，遗留死 writer reclaim 通过）。活跃事务拒绝、损坏恢复、重存/重启/章末推进、首写中断与不兼容保留均通过。

同一 Windows 工作树执行 `python -B tools/content/campaign.py examples/content/nameless_banner --godot <Godot 4.8 console EXE> --smoke-frames 180`，实际编译+确定性 check+原生依赖格式 2 校验通过，输出 READY 和 TITLE: nameless_banner，exit 0。未做 Windows 完整三章通关。

## 发行版验证与仍有边界

- 全部集成代码的独立暂存项目验证、编辑器导入、Linux release 真实导出成功；独立 ELF + PCK 运行 `--headless --quit-after 180`，输出 `CONTENT CAMPAIGN TITLE: nameless_banner`，exit 0。格式 2 原生依赖的精确字节校验在实际 PCK 上通过。
- Windows release 也实际导出成功（100 MiB PE32+ x86-64 EXE + 122 MiB PCK）；用 Linux Godot 4.8 以 `--main-pack <Windows PCK> --headless --quit-after 180` 实际启动，title marker 正确，exit 0。未执行 Windows 发行 EXE；不等同于在 Windows 发行版中完成游玩。导出只存私有测试环境，不随 PR 上传。
- P6.1 marker 升级为格式 2；**旧 P6 内容战役存档不会自动迁移**，继续及覆盖会被拒绝，原字节保留。若需重玩，应先关闭旧版进程，经明确确认归档后新建；旧 Lost 主线存档不受此规则影响。
- 依赖身份为保守精确字节策略，不是发行签名；依赖清单不覆盖引擎二进制、工程配置与纯视觉/音频导入字节。跨机器/不守事务协议的并发写、断电级持久化、全面漏洞审计、完整旧主线全套、Android/macOS、图形盲玩和完整发行版三章实机游玩不在本次已验证范围。
