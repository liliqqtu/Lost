# 内容层架构与迁移

## P0 基线（2026-12-26）

审计基于远端 main `70b05bee`，Godot 4.8。按 [项目约定](../../AGENTS.md) 保持原规则和 240×160 视口。预摆坐标检查 `python tools/scripts/sync_level_units.py --check`、`python tools/level_audit.py` 通过第 0–24 章/两档难度。运行时回归结果另见交付记录，不能以 Python 校验代替。

| 模块 | 真实现状 | 迁移约束 |
|---|---|---|
| 角色 | Unit 场景字段、单位 ID、武器经验与物品 | 新内容声明模板，关卡另给实例 ID；成长及装备状态属于存档 |
| 职业 | ClassData 成长、能力上限、骑乘、职业技能 | 不新增虚构职业字段；技能统一复用资源 |
| 技能 | Skill 资源及按 ID 硬编码的特殊机制 | 首批只表达有实现的字段，保留原 ID |
| 物品 | Item/Weapon/Consumable/Key .tres，部分原版与旧模板的原生 item_id 相同 | 以精确路径别名区分；不修改现有模板或重写耐久 |
| 关卡 | level_*.tscn 预摆坐标唯一权威，chapter_layouts/roster 管理阵容、难度和波次 | 现有关卡不引入第二坐标源；后续新实验关卡使用 JSON 唯一源 |
| 事件 | MapEvent 回合触发、专章规则；旧存档含位置式 events 布尔表 | 后续独立稳定 ID 账本；保留现有版本和剧情迁移表 |
| 导出 | export_presets 排除 tests/tools/docs；JSON 不是自动资源 | P2 仅本地生成；P3+ 明确资源包含规则再导出 |

## 内容目录和 ID

```
pack/
  manifest.json
  characters/*.json
  classes/*.json
  skills/*.json
  maps/*.json
  chapters/*.json
  events/*.json
  dialogues/*.json
```

清单必填 `schema_version: 1`、`id`、`name`、`content`、`resources`。七个 content kind 都列出 JSON 相对路径，允许空列表。ID 是 1–64 位 ASCII 小写字母、数字、下划线，以字母开头；文件 basename 必须等于定义 ID。引用按**类型**解析，关卡内 roster 实例 ID 独立于角色模板 ID。允许同一角色模板出现多个实例。V1 只验证单包，不合并其他包，也不充当原游戏全局 ID 注册表。

`resources.items`、`resources.tilesets`（必填）和 `resources.icons`（可选）使用 ID→仓库内明确的相对 POSIX 路径，受目录和后缀白名单限制。其余定义只能引用 ID，不可加载任意文件、运行 GDScript、指定脚本路径或网络地址。清单中的资源由本地已有仓库提供，离线校验不执行资源。P2 原型假设**引擎仓库本身可信**，不把此工具当作完整安全沙箱。

例如历史 `data/items/weapon_iron_bow.tres` 与 `data/items/fe8/iron_bow.tres` 虽同属 iron_bow，前者耐久 40、后者 45，不应由模糊搜索决定。可命名两个不同别名。内容也不应使用现存硬编码特殊技能 ID 冒充普通被动。

## 流程和验收门

自然语言 → AI 修改内容目录 → JSON Schema（字段与类型）→ ID/资源/关卡语义校验 → 经过信任边界的编译 → Godot 原生资源 → 运行时验收。输入与生成结果分开；禁止覆盖旧章节、原人物场景与 `data/story/`。默认值为作者协议和后续编译规则，不由校验器修改输入。

| 阶段 | 交付/验收 |
|---|---|
| P0 | 本基线审计与兼容边界 |
| P1 | 8 个严格 Schema，manifest、七类内容、CLI、正反例、单包引用和位置检查 |
| P2 | 最小编译原型：加载新角色/职业/技能原生资源，实际查验属性、技能、装备实例隔离和战斗计算；生产美术和持久存档另验收 |
| P3 | 独立实验关卡的 JSON 图块布局、阵容加载；不覆盖 25 章主线；从实际游戏入口验证地图、选择、行动与胜负 |
| P4 | 声明式回合事件、增援、奖励、对白，测试重复、失败与保存/恢复，再追加对话招募等 |
| P5 | AI 只凭文档创建一章，自动校验 + 实际试玩；无引擎修改 |
| P6 | 独立原创短篇《无名之旗》三章完整游戏，平台导出、持久存档、模板、授权核查与发布流程 |

每一阶段先独立实现、再集成验证；没有通过验收的阶段不得宣称完成。引擎缺失功能时，明确报不支持，不以静默忽略伪装成功。

## 发布前的授权边界

仓库缺少统一根许可证，且 [美术资源说明](../assets.md) 及原始素材清单含 FE8 原版资源与社区素材。开源应先划分（1）用户可授权的引擎代码，（2）Lost 原创故事与资源，（3）外部素材各自许可证或不可再分发的部分。示例文本与数值可原创；现有资源引用用于本地测试，不复制资产到补丁。未得到授权前不添加通用许可证、不发布完整资源包。

## 本轮已实测

- Python P1：48 项单元/CLI/语义测试通过；独立随机变异 196 次无未处理异常。
- Godot 4.8 全新导入后：`level_scenes unified_skills chapter_rule_lifetime campaign_save` 四组通过（退出码 0、SUITE ALL PASSED）；首次 UID 扫描曾有临时类型推断错误，导入后不再出现；退出时有原有资源泄漏日志。未运行全部原游戏测试。
- P2：默认原创包生成 4 个原生资源，`build.py --check` 通过；实际 Godot `tests/content/test_content_build.tscn` 47 项通过、退出码 0，无错误。旧运行时代码、旧资源与原剧情未修改。自定义关卡、事件、UI 和完整流程、Android 导出尚未验收。
