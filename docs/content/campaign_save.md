# P6 内容战役存档边界

使用独立 `ContentCampaignStore` / `ContentCampaignSnapshot`，不写 Lost 主线槽位，不依赖主线章节目录或按回合事件排列下标。普通目录 `user://lost_content/<pack_id>/slot_<n>.json`，每包独立 1–10 槽；测试仅允许 `res://tests/.runtime_saves/<ascii_id>/` 的隔离目录。内容编译器所有拥有权标记字节的 SHA-256 作为战役身份；不兼容的新构建显式拒绝旧档，不能悄悄恢复不同内容或覆盖旧文件。

## P6.1 原生玩法依赖身份

独立战役的 `content_build_manifest.json` 由格式 1 升级为格式 2：除生成内容的 `sha256`，还记录 `native_sha256`。采用保守失效策略：编译器对可信仓库 `assets/`、`data/`、`scene/`、`scripts/`、`themes/` 下所有原生代码、资源和配置数据（`.gd`、`.gdshader`、`.gdshaderinc`、`.tscn`、`.tres`、`.res`、`.scn`、`.json`、`.cfg`）及根目录 `Global.gd`、`default_bus_layout.tres` 的精确文件字节求 SHA-256。以固定路径和排序输出，既覆盖内容包直接引用的物品、地图资源，也覆盖其传递脚本、原生战斗行为、动态查找的数据；即使生成资源字节不变，原生玩法变化也会更换战役身份。不是原生依赖的精确最小图，因此即使改动某个未使用的原生资源、注释或换行，也可能使存档不兼容。Git 的 `.gitattributes` 已要求文本 LF；手动转换 CRLF 仍按精确字节处理。图片/字体/音频的导入字节、Godot 缓存/工程配置、引擎二进制不包含在此身份中，目标不是完整发行包签名；涉及玩法的配置或引擎版本变动应由作者明确换包或版本迁移。

正常用 `campaign.py` 启动会重新生成、检查全部原生依赖（包含新增和删除文件）。直接打开旧标题时，清单已列出的原生依赖哈希不匹配则拒绝加载；战役启动后每次进度写入/载入也核对原生依赖。只新增未被引用文件的情形在编译/暂存边界发现；新引用必须先改变已指纹化的脚本或资源。重新编译后旧 checkpoint 因构建身份不同而拒绝继续和覆盖，文件仍保留。P6 的格式 1 编译标记可以作为旧输出拥有权证据安全地升级重建，但不可直接加载为 P6.1 战役；升级后旧 P6 存档也不会自动迁移，即使内容未调整。单章测试预览仍保留原格式 1，不共享真实战役存档。

`stage.py` 对复制后的原生依赖逐项比较，拒绝不一致的暂存工程。私下导出保留文本资源和 GDScript 源文件，用于 PCK 中同样的精确字节校验，不将其转换成二进制/压缩脚本。这并非加密或版权授权；不要把含第三方素材的私有测试包作为公共发行物。

回归入口（独立工作树，不与正式运行/导出同时执行）：

```bash
python -m unittest discover -s tests/content -p test_native_identity.py
python tools/content/build.py examples/content/nameless_banner --runtime
godot --headless --path . res://tests/content/test_native_identity.tscn
python tests/content/run_native_identity_live.py --isolated-checkout
```

最后一项创建独立派生测试包及独占的新 JSON 探针，不修改任何已跟踪原生资源，通过真战役标题、新游戏、玩家阶段存档和终局控制器回调验证：清单字节未变但原生依赖改变时，拒绝进度写入、章末推进、继续及确认新游戏，主档与备份保持一致。测试派生包及其隔离存档仅留在忽略的 `content_runtime/` 和 `tests/.runtime_saves/` 目录中，供失败调查。

## 接口

- `ContentCampaignStore.new(pack_id, campaign_identity, chapter_ids, storage_root)`：`load_slot(slot)` 返回校验后的封套，否则空字典及 `last_error`；可恢复有效备份（`recovered_backup`）或完整且校验通过的中断临时档（`recovered_interrupted`）。读取不会覆盖原档，继续/重试时先告知玩家并由其确认恢复。`save_slot(slot, envelope)` 不修改传入对象；先验证再写临时文件，同时旋转有效备份，并原子替换主文件。已有不兼容档拒绝覆盖，损坏档必须存在兼容的可校验恢复来源才允许再次保存。玩家请求新建时先调用 `observe_slot(slot)` 固定待确认的文件版本，明确确认后调用 `replace_slot(slot, envelope)`，在同一槽位事务内核对版本、归档旧档、提交首章。单独归档接口 `archive_slot(slot)` 也必须基于此前观察或已读取/写入的版本。
- `ContentCampaignSnapshot.new_game(context)`：生成首章 `chapter_start`。
- `capture(level, context)`：仅玩家阶段 CURSOR / ACTION_MENU，且未执行事件、未终局。失败返回空字典。
- `restore(level, envelope)`：已装配可信章节和事件后、开场/回合推进前调用。成功返回 true；`battle` 恢复实际回合，`chapter_start` 仅恢复永久队伍/共享状态，再按新章流程运行。
- `next_chapter(level, context, next_id)`：由已完成胜利流程调用；空 ID 生成 `cleared`。不会自动选择主线地图。
- context 包含 `pack_id`、`campaign_identity`、`chapter_id`、`schema_version=1`，及上一存档的 `roster` / `recruited`。运行控制器根据编译战役目录而非存档路径选择关卡。

封套状态有 battle、chapter_start、cleared；事件账本以稳定事件 ID 映射状态，旗标分章内和故事范围，队伍记录以稳定单位实例 ID 索引；共享金币、运输队、支持度、难度、累计时间及阵亡/已招募成员分开存储。battle 内嵌经验证的原生战局字段，不保留主线章节场景与 positional events。原生 `CampaignSnapshot.restore` 前先核验与本章已装配单位的实际场景和静态资源绑定，随后通过事件层按稳定 ID 重建状态。

下一章始终以新章编译坐标、阵营/角色模板为准，只继承匹配单位的成长与背包/装备，章首回满 HP 和重置行动状态；前章未出战的成员保留在 roster 中。已阵亡成员不重新加入。普通难度的撤退单位仍遵循原生继承机制。跨章转职/内容版本迁移不自动处理。

外层 JSON 为槽号、原始封套 JSON 字符串及其 SHA-256 校验值，P6.2 新写入还附带随机 `revision`，每次提交都不同；读取兼容没有该字段的旧封装（仍须通过战役身份校验）。原始字符串校验避免 JSON 数值读回规范化造成误判。校验值用于发现误损坏，不是签名或防作弊机制。只允许固定场景/资源类型及编译包本身的生成路径，拒绝未知字段、目录穿越和脚本路径。存档不参与加载脚本或自定义场景跳转。


## P6.1 损坏恢复与中断写入

- 主档损坏或缺失时优先读取有效备份，后续保存将坏档及中断文件按唯一名称归档，保留原恢复备份副本；正常备份轮换不会再次覆盖该副本。有效主档始终优先于未提交的临时文件。
- 如主档和备份均不可读且无不兼容版本阻断，可从具有完整校验和有效封套的中断临时档恢复。若这是唯一完整进度，先保留一个可读备份，再归档临时文件并写新主档；即使再度中断，仍有可恢复进度。不完整临时档只归档，不当作已提交进度。
- 每次槽位读写/归档先在同一目录原子创建带 PID 和随机标识的独立事务声明，再检查其余本槽声明。活动或状态未知的进程阻断当前事务，可确认不存在的旧进程声明改名保留。不会盲删残留，文件和声明均拒绝符号链接。不依赖文件修改时间猜测活动写入；PID 重用保守视作活动。Linux 检查本机 /proc，Windows 通过非交互、固定参数的 PowerShell .NET 进程状态检查，无法确认时拒绝。此为共享同一槽位、遵守该协议的本地进程间协调，不提供跨机器文件同步或恶意并发改写路径的防御。
- P6.0 旧版没有事务声明，无法识别其活动临时文件。升级前应退出所有旧游戏进程；不同版本不要并行访问同一槽位。对旧版遗留的固定 `.tmp`、`.bak.tmp` 保留原始字节后移出活动路径。未知的文件/目录或不能确认是否仍活动的声明不会自动删除或抢占，遇到拒绝请退出并确认不再有其他游戏写入。
- 新游戏确认归档同时保留主档、备份和中断临时档，即便它们不兼容或损坏；链接或活动声明会阻止归档。旧 Lost 主线存档流程未改。


## P6.2 会话间版本冲突

槽位事务声明只能阻止同时写文件，不能识别两个已读旧进度的会话。每个 Store 成功读取/写入时记录主档与备份精确字节的 SHA-256；若读取的是恢复档，则同时记录两份活动临时文件。写入和章末结算在持有槽位声明后、任何实际写入或归档之前再次核对这些已观察的版本。正常主档旁出现的中断临时文件仍按 P6.1 原样保留，不阻断已有进度的保存；恢复档、明确归档确认则严格核对所观察的四个活动文件。

- 旧会话不能手动保存、反复保存、章末结算、归档或覆盖另一个会话刚提交的进度。查看槽位状态和失败的重试不会更新旧会话的读版本。每次成功提交使用随机版本值，即使封套内容相同，正常写入也不会产生相同的外层字节。普通 Save 不允许未读取的 Store 覆盖已有可恢复进度。
- New 确认前固定观察版本；确认后在同一个声明内完成核对、归档和新建，不开放归档后、首写前的无锁空槽。若待确认的空槽或旧档已被其他会话更新，返回标题，保留文件，不自动确认新的版本。
- Continue/Retry 的恢复确认也再次核对此前读到的版本。冲突时指引返回标题并通过 Continue 读取最新进度；结算菜单禁用无效的旧进度重试。普通 IO 失败仍可提示重试。
- 这是遵守当前版本事务协议的 Store 之间的乐观并发控制，不是分布式锁、防篡改签名或掉电级原子事务。独立归档与新写入虽然由同一槽声明保护，写入失败时仍可能只有已经保留的归档文件；并行运行未实现版本检查的旧版游戏不受保护。升级前应先关闭旧进程。
- 新版原生代码改变会更新格式 2 构建身份，旧构建 checkpoint 仍按 P6.1 规则拒绝自动加载；不等于旧封装 JSON 格式不能读取。

专项回归（隔离工作树）：
```bash
python tools/content/build.py examples/content/nameless_banner --runtime
godot --headless --path . --editor --import
godot --headless --path . res://tests/content/test_content_session_conflicts.tscn
godot --headless --path . --fixed-fps 60 --audio-driver Dummy res://tests/content/test_campaign_session_conflicts.tscn
godot --headless --path . res://tests/content/test_content_save_recovery.tscn
```
Store 套件包含独立 Godot 子进程的真实交错写入，控制器套件使用原生标题及恢复确认界面和章末结算回调，不需要同时装配两个共用同一进程原生全局状态的战局。
