# P6 内容战役存档边界

使用独立 `ContentCampaignStore` / `ContentCampaignSnapshot`，不写 Lost 主线槽位，不依赖主线章节目录或按回合事件排列下标。普通目录 `user://lost_content/<pack_id>/slot_<n>.json`，每包独立 1–10 槽；测试仅允许 `res://tests/.runtime_saves/<ascii_id>/` 的隔离目录。内容编译器所有拥有权标记字节的 SHA-256 作为战役身份；不兼容的新构建显式拒绝旧档，不能悄悄恢复不同内容或覆盖旧文件。

## 接口

- `ContentCampaignStore.new(pack_id, campaign_identity, chapter_ids, storage_root)`：`load_slot(slot)` 返回校验后的封套，否则空字典及 `last_error`；有效旧副本可恢复（`recovered_backup`）。`save_slot(slot, envelope)` 不修改传入对象；先验证再写临时文件，同时旋转有效备份，并原子替换主文件。已存在不兼容或损坏档拒绝覆盖；玩家明确确认新建后可调用 `archive_slot(slot)`，旧文件改名保留。
- `ContentCampaignSnapshot.new_game(context)`：生成首章 `chapter_start`。
- `capture(level, context)`：仅玩家阶段 CURSOR / ACTION_MENU，且未执行事件、未终局。失败返回空字典。
- `restore(level, envelope)`：已装配可信章节和事件后、开场/回合推进前调用。成功返回 true；`battle` 恢复实际回合，`chapter_start` 仅恢复永久队伍/共享状态，再按新章流程运行。
- `next_chapter(level, context, next_id)`：由已完成胜利流程调用；空 ID 生成 `cleared`。不会自动选择主线地图。
- context 包含 `pack_id`、`campaign_identity`、`chapter_id`、`schema_version=1`，及上一存档的 `roster` / `recruited`。运行控制器根据编译战役目录而非存档路径选择关卡。

封套状态有 battle、chapter_start、cleared；事件账本以稳定事件 ID 映射状态，旗标分章内和故事范围，队伍记录以稳定单位实例 ID 索引；共享金币、运输队、支持度、难度、累计时间及阵亡/已招募成员分开存储。battle 内嵌经验证的原生战局字段，不保留主线章节场景与 positional events。原生 `CampaignSnapshot.restore` 前先核验与本章已装配单位的实际场景和静态资源绑定，随后通过事件层按稳定 ID 重建状态。

下一章始终以新章编译坐标、阵营/角色模板为准，只继承匹配单位的成长与背包/装备，章首回满 HP 和重置行动状态；前章未出战的成员保留在 roster 中。已阵亡成员不重新加入。普通难度的撤退单位仍遵循原生继承机制。跨章转职/内容版本迁移不自动处理。

外层 JSON 为槽号、原始封套 JSON 字符串和其 SHA-256 校验值，避免 JSON 数值读回规范化造成误判。校验值用于发现误损坏，不是签名或防作弊机制。只允许固定场景/资源类型及编译包本身的生成路径，拒绝未知字段、目录穿越和脚本路径。存档不参与加载脚本或自定义场景跳转。
