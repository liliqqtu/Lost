# Lost

> **发行状态**　自有代码已选 MIT，版权署名和非代码授权待确认。当前完整工程含待核素材。请先看[授权范围](LICENSING.md)、[独立工坊审阅包与发行流程](docs/release/README.md)及[贡献指南](CONTRIBUTING.md)。

**想用 AI 制作自己的战棋？** 在 Windows 双击 [LostCreator.cmd](LostCreator.cmd)，新建战役后即可绘制地图、调整部署、预览增援、[更换美术和音频](docs/content/media.md)、测试或试玩。见[战役工坊入门与环境准备](docs/content/creator.md)。

Lost 是一款使用 **Godot 4.8 和 GDScript** 开发的像素战棋。战斗以《圣魔之光石》（FE8）的回合制规则为基础，角色、章节、关卡目标与故事由项目独立设计。玩家将在战场上营救同伴、分配有限的行动，并承担选择的后果。

---

## 一、核心特色与系统实现

- **战棋核心系统**：
  - 基于 Dijkstra 的移动范围演算与 A* 寻路。
  - 三角相克（物理 剑>斧>枪>剑；魔法 理>光>暗>理）。
  - 攻速计算与追击判定、武器耐久消耗与战中损坏。
  - 经典近景打击动画与魔法三段演出（起手、特效循环、收尾）。
- **进阶战术系统**：
  - **救援系统（Rescue）**：按 Aid 计算的救出、放下、交接。
  - **再移动（Canto / 焕发）**：行动结束后的剩余移动力二次调度。
  - **交换系统（Trade）**：经典双列背包换装与物品整理。
  - **支援系统（Support）**：按章节出战积累、主动升级对话、3 格内属性贡献制加成。
  - **统一技能与武器特技**：勇者武器连击（普攻 2 击 / 追击 4 击）、S 级神器属性增益与战后重动（笃行）、范围光环（公在）。
- **像素界面与操作**：
  - 240×160 逻辑视口，保持 3∶2 画面，支持横屏触控。
  - 人物信息面板（三页循环：角色信息/背包/武器与支援等级）。
  - 运输队面板（仓库取出与背包寄存）。
  - 武器选择菜单与微动属性升降指示箭头（▲ / ▼）。
  - 通用信息查看系统（InfoViewer）：经典“上下避让”排版与手光标跟随。

---

## 二、运行环境与快捷键操作

### 1. 开发环境
- **引擎版本**：Godot Engine 4.8 stable（Windows x86-64）
- **主场景**：`res://scene/ui/title_screen.tscn`

### 2. 默认键盘键位映射
| 键位 | 映射操作 | 说明 |
| :--- | :--- | :--- |
| **方向键 (↑ ↓ ← →)** | 光标移动 / 菜单选择 | 目标选择时在敌人间循环跳转 |
| **Z** | 确认 (Yes) | 选定单位、确认移动、选定菜单项 |
| **X** | 取消 (No) | 撤回移动、关闭各级菜单与面板 |
| **S** | 查看（游戏内 R） | 查看单位、物品或当前条目的说明 |
| **Enter** | 开始（Start） | 地图光标状态唤出系统菜单，对话时跳过 |
| **Z（敌人上）** | 威胁范围 | 显示或取消该敌人的威胁范围 |

键盘映射见 [project.godot](project.godot)。触控布局与 Android 导出见[移动端说明](docs/ui_and_interaction.md#手机横屏与虚拟按键)。

---

## 三、工程结构快速导览

```text
Lost/
├── data/              # 游戏数据模板（.tres 资源：物品、技能、职业、支援）
├── scripts/           # 核心领域逻辑与纯计算模块（BattleCalculator, EnemyAI 等）
├── scene/             # 场景与视图控制
│   ├── ui/            # UI 界面（信息面板、运输队、战斗动画、通用文本框）
│   ├── character/     # 角色实例与职业数据模板
│   └── level/         # 关卡基类、章节场景与事件规则
├── tests/             # Headless 自动化测试集
├── docs/              # 详细架构与领域设计文档（战斗、单位、UI交互）
├── AGENTS.md          # 创作权限、工程约束与验收原则
└── README.md          # 项目门面文档（本文件）
```

---

## 四、文档导航

[AI 内容创作与独立战役模板](docs/content/README.md) · 用 JSON 创作角色、技能、地图和事件，通过校验与编译运行独立战役。当前提供三章原创示例及本地导出流程，公开资源许可仍待核查。

[制作自己的界面主题](docs/ui_themes.md) · 复制 `themes/ember/`，修改配置和图片即可预览。

- [项目总览与改动定位](docs/project_overview.md) · [协作约定](AGENTS.md) · [工作看板](docs/issue.md)
- [战斗规则](docs/combat_system.md) · [单位与物品](docs/unit_and_items.md) · [存档与继承](docs/fixes_and_save_format.md)
- [界面与交互](docs/ui_and_interaction.md) · [美术资源](docs/assets.md) · [关卡场景](docs/level_scene_spec.md)
- [剧情总纲](docs/story/worldstory.md) · [人物卡](docs/story/character/) · [对白迁移与新旧章号](docs/story/worldstory.md#对白迁移)
- [自动化与手动测试](tests/README.md) · [开发工具与发布](tools/README.md)
