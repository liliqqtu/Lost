# AI 内容创作：检查工具与渐进迁移

## 查找数据和引用（只读）

创作者先验证内容包，再查询具体记录。例如：

```sh
python tools/content/inspect_content.py examples/content/first_pack character lin
python tools/content/inspect_content.py examples/content/first_pack class road_warden
python tools/content/inspect_content.py examples/content/first_pack chapter first_watch
python tools/content/inspect_content.py examples/content/first_pack item legacy_iron_sword
```

支持 character/class/skill/map/chapter/event/dialogue 及对应复数名，也可以检查 manifest 的 item/tileset/icon 资源别名，或者用 campaign 和包 ID 查询战役。

输出 JSON，包括源文件位置、原始已校验记录 `record`、有类型的正向 `references` 和反向 `referenced_by`。事件涉及本章实例时，引用包含所属 `chapter`，避免把章节实例 ID 当作角色模板 ID。无效内容包不会返回不完整记录；先按 stderr 中的校验错误代码、源文件、JSON Pointer 修复，再重试。资源别名检查会附上原生资源可读的字面元数据（图标仅路径）。

入口名为 `inspect_content.py`，不用 `inspect.py`，以避免与 Python 标准库模块冲突。

## 查询真实资源目录

```sh
python tools/content/inspect_content.py catalog items
python tools/content/inspect_content.py catalog items --query iron_sword
python tools/content/inspect_content.py catalog tilesets --query chapter_2_tileset
```

目录工具只查看已允许引用的项目内原生资源：`data/items/`、`data/Tilesets/`、`data/terrain/`。不加载运行时资源，不执行脚本，不复制素材，不跟随符号链接。物品目录显示准确的相对路径、原生 item ID、资源类型和已明确序列化的标量字段；未写进资源的默认值不会被冒充为已读取的数值。`duplicate_native_ids` 列出实际重复 ID 的所有路径，作者需选择准确文件并在 manifest 赋予自己的别名，不应自动按原生 ID 替换资源。

TileSet 目录为支持的单 atlas 文本格式显示实际 `图块ID`、地形名称和对应的 `[source_id, atlas_x, atlas_y, alternative]`。无法解析或不属于当前格式的资源列在 `unsupported` 中，不能猜测坐标。查询按路径或字面元数据不区分大小写过滤。目录结果是静态文本证据，资源是否能加载及机制是否已实现仍以运行测试为准。

## 迁移现有 Lost 项目时

这个工具不自动转换已有 25 章、旧角色场景或剧情代码。原始资源具有许多章节专属脚本、历史兼容 ID、地图行为、对白迁移表及素材许可边界。不要把 P6 独立战役原型宣称为整个 Lost 的无损自动迁移。

建议每次只迁移一个可独立验证的内容：

1. 对照 `AGENTS.md`、`docs/level_scene_spec.md` 和旧场景：原关卡预摆坐标仍以 `.tscn` 为唯一权威。在新的独立内容包中建立 JSON，未经确认不得反向覆盖旧文件。
2. 用 catalog 选出原生物品模板及 TileSet 的准确路径、稳定图块 ID；核查自有素材、第三方素材许可与再分发权，不捆绑无授权资产。
3. 记录每个角色的原场景、模板 ID、初始数值、装备、技能及武器熟练度。使用 inspect_content 查询新记录的双向引用，确认同一角色的稳定实例 ID，避免旧档及跨章成长被误合并。
4. 将符合现有声明能力的职业、技能和事件转为独立 JSON。超出支持范围的特殊技能、复杂条件、转职树、分支剧情、演出、地图机关或章节专属脚本先列入待迁移能力清单，不写伪造的字段代替实际逻辑。
5. 保留旧 `.tscn`、`.tres`、对白和存档路径；明确新内容包仅为候选迁移副本。在 Godot 实测初始阵容、攻击预报与结算、敌 AI、事件、地图目标、跨章状态及存档往返，与旧版进行对照。
6. 通过内容校验、确定性构建、原生集成测试和逐章体验之后，才能决定该章是否迁移；是否替换旧权威数据需要单独确定。不能用生成物覆盖旧关卡，不能把素材目录自动复制发布。
