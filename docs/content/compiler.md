# P2–P6：从创作数据生成 Godot 资源与关卡、事件及战役描述

P1 校验器与 P2 编译器是不同的工具。编译器只负责已验证的数据格式到现有引擎资源的转换，不引入第二套战斗规则。

## 使用

在仓库根目录执行（需 Python 3.11+ 和 P1 依赖）：

```sh
python -m pip install -r tools/content/requirements.txt
python tools/content/validate.py examples/content/first_pack
python tools/content/build.py examples/content/first_pack
python tools/content/build.py examples/content/first_pack --check
```

省略内容包目录时使用 `examples/content/first_pack`。校验通过之后，编译器直接使用校验器捕获的已验证数据，不从输入文件重新读取另一套内容。先在内存生成全部字节，再写入输出。失败时打印诊断，退出码非 0；`--check` 仅比较生成结果与磁盘，不创建、不更新任何输出。内容不变时重复构建不重写文件。

默认固定输出目录：`tests/.runtime_saves/content_build/<pack_id>/`；战役内容包可显式使用 `--runtime` 生成至 `content_runtime/<pack_id>/`，两种模式均可使用 `--check`，生成的资源路径按对应的固定前缀引用。详见 [战役创作格式](campaign_format.md)。以下是旧单章示例默认输出：

```text
tests/.runtime_saves/content_build/nameless_banner_demo/
  .lost-content-build.json
  skills/
    resolve.tres
  classes/
    road_warden.tres
  characters/
    guard.tscn
    lin.tscn
  chapters/
    first_watch.json
  events/
    watch_reinforcement.json
  dialogues/
    watch_warning.json
```

路径也是 Godot 项目内的 `res://tests/.runtime_saves/content_build/...`。所有新资源从同一个包 ID 和内容 ID 计算得到，不依赖时间戳或机器路径。默认测试目录已被 Git 忽略；应提交/保存创作数据与编译器，而不是这些临时产物。没有 `--output` 选项，不会写回现有 `scene/`、`data/` 或玩家存档。

## 映射

- **技能：**生成引用现有 `scripts/skill.gd` 的 `Skill` 资源；使用 `skill_id`、`display_name`、能力修正字典、触发枚举、光环和打击效果等既有字段。图标仅引用已验证的 manifest 别名路径。
- **职业：**生成引用现有 `scripts/class_data.gd` 的 `ClassData` 资源；能力上限、成长率、职业强度、上位职业、骑乘、地图行为和职业标签按原字段映射。同一技能 ID 只生成一份固定路径的 `.tres`，职业及个人技能的外部引用指向同一路径。生成职业的 `explicit_traits_only = true`，克制特征仅采用明确的 `class_traits`，不根据显示名、资源路径或骑乘类型猜测。骑乘类型仍独立影响救援计算；需要飞行或骑兵克制特征时请显式填写 `flier` 或 `cavalry`。旧职业资源未开启该字段，保留原有兼容推断逻辑。
- **角色：**生成继承现有 `scene/character/units/enemy/myrmidon_m.tscn` 的场景，借用现成的地图精灵、战斗帧和血条，**只作为 P2 测试外观**。显式覆盖 ID、名字、简介、职业、基础属性、等级、HP、EXP、个人技能及背包。武器熟练上限转换为 Native `WeaponRank` 枚举；累计熟练经验使用整数武器类型键。可用武器类型未填写 XP 时从 E（1 XP）开始。不可用类型仅标为 `UNUSABLE`，没有 XP；装备引用留空，由既有 `Unit._own_inventory()` 初始化时复制背包中的资源、选取第一件合法武器。重复的物品引用保持输入次序和数量，不把共享模板误当作多个独立运行时物品。所有角色场景初始 HP 满、EXP 为零、阵营为玩家（模板状态）；不会从原敌军外观场景继承敌军阵营。地图上的阵营、坐标、AI、Boss、章内实例身份等由后续关卡构建阶段决定。

- **关卡（P3）：**生成 `chapters/<id>.json` 描述文件供独立测试入口使用。编译器读取 manifest 中已验证的 TileSet 文本，精确匹配唯一的 `sources/<id> = SubResource(...)` 到 TileSetAtlasSource，并从 `图块ID` 自定义数据层获得对应原生格子四元组 `[source_id, atlas_x, atlas_y, alternative]`（不会假设 source ID 是 0 或 alternative 固定为 0）。支持严格的单 atlas 字面文本格式；映射有歧义、资源丢失、格式不符或超过大小限制时拒绝构建。地图行列原样保留；阵营转为 0/1/2、坐标为整数、隐藏标志保留，角色模板由固定生成路径引用。章节描述保留按源数据声明顺序排列的事件 ID 列表，目标保留当前支持的 `rout`、`survive`、`seize` 与 `loss_all_players` 结构。编译器自身不执行事件或对白。这个描述不是覆盖旧关卡的场景文件，必须由独立内容运行入口显式加载。

- **事件与对白（P4）：**每个已验证事件及对白分别生成 `events/<id>.json`、`dialogues/<id>.json`。事件触发、条件和动作仍按原顺序，只将 `give_item` 动作的 `item` 别名解析为 `item_path`（指向已验证 manifest 中既有 `res://data/items/<path>.tres` 模板）；不接受来自作者的任意路径或脚本。其它字段保持已验证内容，回合数转为整数。对白保留原说话人 ID、行顺序及完整 Unicode 文本。P4 运行入口按同包固定 ID 加载这些描述；编译器不进行回合、发放道具、演出、增援或标记变更。

- **战役（P6）：**已声明 `campaign` 时，根目录增加 `campaign.json`（有序章节 ID、包 ID 和名称）；章描述保留可选 `opening_dialogue`、`ending_dialogue`，战役放置包含模板 `character` ID 和可选 `requires_recruited`，事件支持明确的说得触发及招募动作。普通旧包输出不会无故多出这些字段。

资源使用原生 Godot 文本格式，所有来自 JSON 的字符串都作为带引号的 Variant 字符串写入，包含中文、引号、反斜杠或换行的文字不会被当成资源节或字段。编译器不调用 `eval`、不执行 Godot、脚本或外部命令。

## 输出安全

- 输出父目录必须是普通目录，不接受符号链接、Windows 重解析点或其他特殊路径。
- 测试模式使用 `.lost-content-build.json`、生产模式使用可见的 `content_build_manifest.json`；都记录编译器格式、包 ID 与所有生成数据文件 SHA-256，标记自身不参与递归校验。替换仅在旧目录及全部内容与该标记一致时允许。不覆盖没有标记的目录、手工修改文件或未知子文件，即使目录名相同。
- 每次构建使用独立暂存目录和包级别目录锁。全部文件写入成功后，旧的已识别产物移至暂存备份，再将新目录整体重命名至最终路径。发布失败时尽量回滚；无法回滚时保留旧备份并报告位置。并发的编译器进程不能同时覆盖同一包；请勿在构建期间手工操作该输出目录。进程强制中断可能留下锁或暂存目录，需先确认没有构建在运行、保全旧备份之后再处理。此标记是误覆盖防护，不是对恶意本机用户的签名认证，也不承诺断电级事务。
- 使用 `--check` 可以确认输出与当前输入完全一致。检查过期的已识别输出会失败，需重新构建；手工修改或新增不明文件会拒绝构建，避免数据丢失。若需保留修改，先将整个旧输出目录移出编译器的工作空间，再重新构建。

## 验收与边界

编译器生成原生资源文本与规范化关卡、事件及对白描述，允许独立加载角色场景或隔离关卡。验证应继续使用项目真实入口中的 Unit、BattleCalculator、BattleCombat 和 SaveCodec；检查技能 HP 阈值，真实武器耐久以及跨单位模板隔离，验证存读档资源仍指向正确的固定项目路径。只有在 Godot 实际装配、运行并完成相应检查后，才可以声称通过引擎集成验收。

本编译器仅生成原生资源和可信描述。P3 地图与单位装配、P4 事件及对白执行、P6 战役推进需通过独立运行入口验证；具体已支持的事件范围以事件规范和运行测试为准。剧情分支、人物独立美术、转职树和新的技能规则不在当前范围。本工具不会独自生成完整战役或自动改写 Lost 第一章等旧内容。作者应通过独立战役运行入口完成端到端验收。
