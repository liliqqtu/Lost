# 界面与交互系统（UI & Interaction）

本项目所有 UI 均严格基于 GBA 原始分辨率（$240 \times 160$）像素基准进行排版与适配。

行动菜单的 `get_selected()` 返回逻辑命令索引：隐藏“运输队”等固定项不会改变后续命令映射。保存及取消返回标题确认后，由 `LevelSystemUI` 恢复原菜单上下文。败北确认由系统 UI 继续接收输入，提供重试/主菜单。再移动选点和动画执行通过忙碌标记区分，移动完成前不接受重复确认或取消。

---

## 一、信息查看系统（InfoViewer）

`scripts/info_viewer.gd` 负责全游戏所有面板的通用说明查看流程（按 R 键进入、方向键切换、R/X 退出），**不包含任何特定物品或角色的硬编码分支**，一切对象统一依赖 `get_info() -> String` 接口。

### 1. 经典“上下避让”排版原则
为了完全复刻 GBA《火焰纹章》原作体验，无论条目文本多长，说明框绝对不可遮挡玩家正在查看的当前行与手光标：

```text
[屏幕上半区条目 (row_pos.y < 70)]          [屏幕下半区条目 (row_pos.y >= 70)]
┌────────────────────────────┐             ┌────────────────────────────┐
│ [选择项] 铁弓 40/40 ◄(光标) │             │ ┌────────────────────────┐ │
│ ┌────────────────────────┐ │             │ │ 说明框（向上展开避让） │ │
│ │ 说明框（向下展开避让） │ │             │ └────────────────────────┘ │
│ └────────────────────────┘ │             │ [选择项] 伤药 3/3 ◄(光标)  │
└────────────────────────────┘             └────────────────────────────┘
```

- **水平位置自适应**：
  - 起始 X 坐标从当前条目左侧微调起步（`row_pos.x - 12.0`），自然对齐手光标腕部与条目左缘。
  - 当长文本向右延伸超出屏幕边界时，自动向左收缩平移，确保留有 4px 安全边距且内容不裁切。

---

## 二、角色信息面板（UnitInfoPanel）

对应场景 `scene/ui/unit_info_panel.tscn`（三页架构：角色信息 / 物品背包 / 武器与支援等级）。

### 1. 属性加成显示规范（方案 A）
- **基础数值位置锁定**：
  基础数值保持默认居中对齐（`HORIZONTAL_ALIGNMENT_CENTER`），位置在任何情况下均维持不变，与整列数值严格对齐。
- **加成数值自适应挂载**：
  通过 `BonusLabel` 挂载在数值控件右侧。系统通过字体测量基础数字宽度，将绿色 `+x`（增益）或橙红 `-x`（减益）精准定位于基础数值正右侧（保留 1px 呼吸间距）。

### 2. 焦点与导航编排
- 角色页静态属性由 Inspector 预设焦点图；
- 动态技能（最多 6 个，3×2 网格）与武器类型图标（最多 4 个，2×2 网格）在填充时由 `_link_grid_focus` 算法自动编排二维网格导航关系。

---

## 三、武器选择菜单（WeaponSelectMenu）

在进入战斗目标选择后，按确认键唤起武器选择菜单进行实时选装与战斗数值预览：

1. **升降指示箭头 (`scripts/stat_arrow.gd`)**：
   - 复刻 GBA 原版 UI 纹理 `res://assets/graphics/UI/up_and_down.png`（宽 30 高 10，左半 15x10 蓝▲上升，右半 15x10 红▼下降）。
   - 包含微动浮动动画（垂直上下轻微位移 1~1.5px），生动呈现换装带来的属性增减。

---

## 四、游戏标题界面（TitleScreen）

对应场景：`res://scene/ui/title_screen.tscn`（原 `scene/animation/interface.tscn` 迁移规范化）。

### 1. 节点构成与美术资源
- **根节点**：`Control`（视口 240×160，全屏铺满）。
- **背景图片**：`res://assets/graphics/UI/界面标题.png`（带“火焰之纹章 存在与虚无”定制 Logo 及城堡远景，240×160）。
- **提示文字**：`res://assets/graphics/UI/01.png`（"Press start" 贴图，尺寸 80×16），放置于底部浅色提示框（`offset_left = 80, offset_top = 107`）。
- **材质着色器**：挂载 `res://data/shader/press_start.gdshader`，实现经典 GBA 呼吸高亮闪烁效果。

### 2. 交互与状态控制
- 玩家按下确认键（Z、Enter、Space 或手柄 Start / A 键）：
  - 触发确认动画（加速快速频闪或短暂停顿锁定反馈）。
  - 调用 `get_tree().change_scene_to_file("res://scene/ui/save_slot_menu.tscn")` 进入存档选择界面。

---

## 五、存档系统与槽位界面（Save System & SaveSlotMenu）

底层管理器：`scripts/save_manager.gd`（Autoload 单例 `SaveManager`）。  
界面场景：`res://scene/ui/save_slot_menu.tscn`。

### 1. 存档数据存储规范（SaveManager）
- **物理路径**：Godot 用户安全目录 `user://save_slot_{1,2,3}.json`。
- **数据结构模型**：
  ```json
  {
    "version": 1,
    "slot_id": 1,
    "is_empty": false,
    "chapter_id": "level_0",
    "chapter_name": "序章 一寸之遥的呼吸",
    "protagonist_name": "忒",
    "protagonist_level": 1,
    "protagonist_class": "游牧民",
    "play_time_seconds": 180,
    "turn_count": 3,
    "timestamp": "2026-11-01 12:00",
    "difficulty": "普通",
    "party": [],
    "convoy": []
  }
  ```
- **核心接口约定**：
  - `get_slot_meta(slot_id: int) -> Dictionary`：快速读取槽位元数据（若文件不存在返回 `{"is_empty": true}`）。
  - `save_to_slot(slot_id: int, data: Dictionary) -> bool`：全量序列化并写入磁盘。
  - `load_from_slot(slot_id: int) -> Dictionary`：读取并反序列化指定槽位数据。
  - `delete_slot(slot_id: int) -> bool`：安全删除指定槽位 json 文件。
  - `current_slot: int`：记录当前游玩会话所属槽位 ID。

### 2. 界面布局与卡片规范（复刻 GBA 同人/原作精细排版）
- **视口规格**：240×160，顶部标题栏“记录”（`80, 4, 160, 22`）。
- **三槽位竖向卡片**：
  - **Slot 1**：Y = 27 ~ 58
  - **Slot 2**：Y = 65 ~ 96
  - **Slot 3**：Y = 103 ~ 134
  - **底部操作提示**：`Z 确定    X 返回`（靠左排布，Y = 142）
- **卡片内容呈现（去拥挤化）**：
  - **无档案状态**：底图为 [save_slot_empty.png](file:///E:/Dream/Lost/assets/graphics/UI/save_slot_empty.png)，中央单行置灰居中显示 `-- 没有档案 --`。
  - **已有档案状态**：底图为 [save_slot_active.png](file:///E:/Dream/Lost/assets/graphics/UI/save_slot_active.png)，中央单行白字居中显示章节名称（如 `序章 一寸之遥的呼吸`）。
- **右下角游玩时长框（PLAY-TIME）**：
  - 位于右下角独立 NinePatch 边框（`154, 126, 234, 156`）；
  - 动态响应当前聚焦光标所在的槽位，显示对应存档的 `PLAY-TIME`（如 `02:05` 或 `1:01.05`）；若选中槽位无档案则显示 `--:--`。
- **光标导航**：
  - FE 经典手指光标悬浮在当前选中槽位卡片左侧（`x = 34` 处），随光标上下滚动实时刷新右下角时长。

### 3. 操作状态机与二级菜单
```mermaid
stateDiagram-v2
    [*] --> SLOT_SELECT : 进入存档界面
    SLOT_SELECT --> [*] : 按 X 返回标题界面
    
    SLOT_SELECT --> NEW_GAME_CONFIRM : 选中空档案 + 按 Z
    NEW_GAME_CONFIRM --> LEVEL_0 : 确认新建游戏并选难度
    NEW_GAME_CONFIRM --> SLOT_SELECT : 取消
    
    SLOT_SELECT --> ACTION_MENU : 选中已有档案 + 按 Z
    ACTION_MENU --> SLOT_SELECT : 按 X / 选返回
    
    ACTION_MENU --> LOAD_GAME : 选 [继续游戏]
    LOAD_GAME --> LEVEL_SCENE : 载入关卡
    
    ACTION_MENU --> OVERWRITE_CONFIRM : 选 [新建游戏]
    OVERWRITE_CONFIRM --> LEVEL_0 : 确认覆盖并选难度
    OVERWRITE_CONFIRM --> ACTION_MENU : 取消覆盖
    
    ACTION_MENU --> DELETE_CONFIRM : 选 [删除存档]
    DELETE_CONFIRM --> SLOT_SELECT : 确认删除 (刷新槽位)
    DELETE_CONFIRM --> ACTION_MENU : 取消删除
```

- **二级操作菜单项**：
  1. `继续游戏`：调用 `SaveManager.load_from_slot(slot_id)`，切换至对应关卡场景。
  2. `新建游戏`：弹出二次警示框“覆盖当前档案？”，确认并选择难度后直接切入序章（`res://scene/level/level_0/level_0.tscn`）。
  3. `删除存档`：弹出二次警示框“确定删除此档案？”，确认后删除文件并就地重绘为“没有档案”。
  4. `返回`：退出二级菜单，重回槽位选择。

---

## 六、序章开场流程（已取消独立开场白）

原独立开场白场景（`intro_cutscene.tscn`）与现行剧情基调及主角外观设定位脱节，已在确认新建游戏并选择难度后改为直入 `res://scene/level/level_0/level_0.tscn`，由序章关卡内演出承担开场导入。

---

## 七、关卡系统菜单与进度保存（LevelSystemUI & MapMenu）

对应脚本：`scripts/level_system_ui.gd` 与 `scripts/map_menu.gd`。

### 1. 唤出方式
- **空地点击**：光标停在空地（无单位/非敌人）按 `Z` 键唤出地图系统菜单。
- **菜单快捷键**：按键盘 `Enter` / `Start` 键直接唤出。
- **行动菜单直达**：单位移动后展开的固定项列表中追加了 `[保存]` 与 `[主菜单]`。

### 2. 功能项与执行流
- **结束**：主动终结玩家回合，进入敌方行动阶段。
- **保存**：将当前关卡上下文、回合数、主角数值存入当前槽位，并在屏幕上方弹出 1 秒平滑淡入淡出的浮动提示条（`进度已保存！`）。
- **主菜单**：弹出居中二次确认弹窗（`返回开始界面？[确定] [取消]`），确认后平滑渐黑返回标题画面。

---

## 八、全局平滑转场（SceneTransition）

Autoload 单例：`SceneTransition`（`scripts/scene_transition.gd`）。
- 图层置于 CanvasLayer 128（最顶层）。
- 场景切换采用标准的 `黑屏淡出 (0.25s~0.35s) -> 异步换场并等一帧渲染就绪 -> 黑屏淡入 (0.25s~0.35s)` 流水线。
- 彻底消除标题到存档、选档到打字机、关卡切换时的卡顿、掉帧与画面突变撕裂感。

---

## 九、存档界面升腾白雾与底部发光（FE8 视觉还原）

对应着色器：[save_menu_fog_glow.gdshader](file:///E:/Dream/Lost/data/shader/save_menu_fog_glow.gdshader)。  
对应场景挂载：[save_slot_menu.tscn](file:///E:/Dream/Lost/scene/ui/save_slot_menu.tscn) 中的 `FogGlowOverlay` 节点。

### 1. 视效技术机制
- **层级穿插安全**：位于静态浮雕石板 `BG` 与顶层卡片 `Cards` / `HeaderBar` 之间（`mouse_filter = MOUSE_FILTER_IGNORE`），雾气仅在背景深处涌动，不遮挡卡片与文字。
- **动态上升白雾**：
  - 采用无缝 2 层 FBM 噪波，UV 随时间平滑纵向偏移（`TIME * fog_speed`）并伴随轻微横向正弦波动，模拟源源不断升腾的古老迷雾。
  - 雾气浓度随高度平滑递减（底部浓郁、顶部消散），100% 契合原版 FE8 视觉特征。
- **神圣底部发光**：
  - 利用 $UV.y^{2.3}$ 垂直渐变函数将柔和的圣白/微蓝光晕约束在屏幕底部 35% 区域。
  - 配合低频正弦呼吸波（`breathe_speed = 2.0`），产生若隐若现的古老神殿能量共鸣感。

---

## 十、关卡剧情叙事与全流程生命周期（Chapter Narrative Lifecycle）

对应核心基类：`scene/level/level.gd`。

### 1. 关卡三段式叙事流
```text
[加载关卡]
    │
    ▼
[开场剧情 get_opening_dialogue()]
    │ (对话打字机演出 + 肖像切入 + 镜头对焦)
    ▼
[战场战斗循环 (Battle Loop)]
    │ Turn 1..N (回合横幅、战中增援、邻接人物对话说得 recruit)
    ▼
[全灭敌方 / 达成胜利条件 (victory_achieved)]
    │
    ▼
[战后收尾剧情 get_ending_dialogue()]
    │ (哲思沉淀、同伴加入羁绊、指引下章方向)
    ▼
[自动保存存档进度 (_auto_save_chapter_clear)]
    │ (写入当前 slot_id: 下章 ID、下章标题、游戏时长累加)
    ▼
[平滑转场下一关卡 (SceneTransition.change_scene)]
```

### 2. 序章与第一章剧本流转
- **序章『一寸之遥的呼吸』**（`level_0`）：
  - 开场：荒沙驿站，忒面对末日狂欢山贼，直面虚无与刀锋；
  - 战中：Turn 2 伊萨尔增援，师徒二人对话并肩作战；
  - 战后：伊萨尔递上水壶，“剧烈起伏的一寸呼吸，就是你存在的全部明证”；
  - 转场：自动存档并无缝黑屏切入第一章。
- **第一章『向崖底纵跃之人』**（`level_1`）：
  - 开场：断风隘口，难民遇袭，雷恩高呼“英雄登场”跳崖（自扣半血触发【热血重燃】），薇拉尖叫赶来；
  - 战中：忒与雷恩、忒与薇拉对话，两者转为蓝色我方并加入战斗；
  - 战后：雷恩发表存在主义英雄宣言“既然注定没有大英雄，从今天起我就是我自己的英雄！”；四人结伴前往第二章绿洲花亭。





## 友方通行与三阵营回合补充

移动范围保留可穿过的友军格，光标可以经过这些格子；确认落点时必须通过 `Pathfinder.can_stop_at`，禁止重叠停留。普通移动、再移动、AI 寻路共用阵营通行规则：蓝/绿互为友方，红军与红军同属友方，敌对单位阻路。攻击预览仅从可停留格计算，不能借友军占用格虚增射程。

回合顺序为玩家（phase 0）→敌方（phase 1）→绿色友军（phase 2）→玩家。每轮只在返回玩家时增加一次回合数，并执行玩家回合事件。两个 AI 阶段共用 `ENEMY_TURN` 输入锁定和相机跟随流程；绿色阶段使用现有 Other Phase 横幅。绿色单位按当前地图状态自动移动、攻击，持杖单位优先治疗可达范围内受伤的蓝/绿同伴。无存活且未被携带的绿色单位时跳过绿色阶段。

## 共用商店场景

`scene/ui/shop.tscn`（`ShopPanel`）统一承载武器店、道具店与神秘商店。正式关卡通过 `get_tile_objects()` 为入口格指定店种与商品 ID。商店根据 ID 读取商品模板，使用模板中的图标、描述、价格和次数。肖像与背景沿用场景贴图，也可用 `merchant_portrait`、`background_texture` 覆盖。

地图使用 `open_stock_ids(unit, ids, shop_type)`。独立场景与测试可继续使用 `open(unit, stock, shop_type, wallet, convoy)`。默认使用全军资金与全局运输队。新游戏初始资金为 5000 G，交易后余额纳入战中和跨章存档。货单采用只读模板，普通商店为无限库存。

流程为欢迎对话 → 买入/卖出/离开 → 可滚动物品列表 → 确认交易 → 继续购物。背包满时询问是否寄送运输队；资金不足、仓库满和不可出售均保持资金与物品不变。按剩余使用次数折算半价出售。方向键选择，Z 确认、X 返回，S（`R` 动作）查看说明；对话沿用原有逐字显示与 Start 跳过。

第一章站在 (5, 7) 后可从行动菜单进入武器店。离店时，有成功交易则结束单位行动，未交易则回到行动菜单。面板在关卡中由 `LevelSystemUI` 转发输入，独立场景可自行接收输入。

## UI 音频接入

`AudioManager` 通过 `AudioCatalog` 接受语义键和 `res://` 音频路径。BGM 和 ENV 使用独立音频总线，可淡入淡出。临时音乐用 `push_bgm()` 压栈，结束后用 `pop_bgm()` 恢复。每次成功压栈对应一次出栈。常用音效通过 10 个共用播放节点并发播放。菜单移动、地图光标和对话滴答设有冷却。

| 交互 | 资源编号 |
| --- | --- |
| 标题曲与 Start | BGM `067`，SE `109` |
| 存档光标、成功写入或擦除、无效操作 | `110`、`096`、`114` |
| 地图光标 | `101` |
| 行动、选武器、物品、交换、地图菜单、运输队 | 移动 `102`，确认 `106`，取消 `107`，无效 `108` |
| R 键说明 | 打开 `112`，关闭 `113` |
| 武器店、道具店与神秘商店 | BGM `051`、`050`；成交 SE `185` |
| 对话与奖励弹窗 | 滴答 `741`，翻页或跳过 `106`，获得道具 `090` |

标题曲延续到存档菜单，开始新游戏或读档进入关卡时淡出。商店记下进店前的曲目与进度，关闭或卸载时恢复。资源编号与文件路径可以在 `assets/audio/audio_index.json` 中查询。

### 标题曲与关卡音频

标题与存档界面共用 `067_title_theme.ogg`。ROM 的标题曲有八轨，第八轨使用 127 号鼓组。当前混音静音了该轨，其他轨沿用原曲的音色和时序，并按曲谱的循环标记导出。地图曲 `009`、`008` 和我方进攻曲 `022` 也按原音序静音了独立鼓组，并在导入时沿用曲谱上的循环区间。

关卡的 `LevelAudio` 监听回合开始、胜利和败北。默认蓝军 `009`、红军 `015`、绿军 `008`、胜利 `046`、败北 `059`。进入新回合播放横幅音 `115`，读档同步回合曲目。检查器可用 `phase_bgm_overrides` 按阵营替换曲目，`chapter_env` 指定环境音。第五章灰苇渡设为流水 `083`。

章节对话用 `audio` 字典指定 `bgm`、`env`、`se`。`StoryChapter.play_sections()` 接受可选的 `audio` 参数，`ActionMapAudio` 可加入地图事件动作列表。缺省键保留当前状态，空的 `bgm` 或 `env` 值淡出对应通道。回合切换会按阵营重选 BGM。

地图移动按职业区分步兵 `150–154`、骑兵 `155–159`、重甲 `160–165`、飞兵 `166–167`。破坏村庄用 `171`，击中和击毁墙壁用 `176` 和 `175`，检修门打开用 `177`，开箱和物品提示用 `090`。剧情传送可在实际移动后通过事件动作播放 `180`。
