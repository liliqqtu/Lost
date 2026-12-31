---
name: lost-content-authoring
description: 用 Lost 的 JSON 内容规范创建或修改原创战棋角色、职业、技能、地图、章节、回合事件与对白，运行离线校验、原生资源编译和隔离 Godot 预览。不用于重写现有引擎或迁移主线剧情。
---

# Lost 内容创作

在项目根目录执行。先看 [内容创作入口](../../../docs/content/README.md) 和 [AI 创作流程](../../../docs/content/ai_authoring.md)，按任务只读相应七类 Schema 与专题文档。可运行 `python tools/content/new.py <id> --name "<标题>"` 创建新战役起步包；`examples/content/second_pack/` 是独立原创关卡样例，`examples/content/nameless_banner/` 是完整三章战役样例。

- 新包使用独立 ID、manifest 和角色模板 ID；关卡实例 ID 与模板 ID 分开。同一模板可重复实例化。武器/物品使用清单中的精确现有资源别名，不能根据显示名或原生 item_id 猜测路径。
- 只编辑对应内容包 JSON，保持旧 `.tscn` 预摆坐标、`data/story/` 及运行时存档不变。技能遵循当前可表达的原生能力，职业成长/上限与角色初始属性分开；明确填写飞行、骑兵等职业标签。事件只用已经支持的条件和动作。
- 每次修改运行：

  ```sh
  python tools/content/validate.py <pack-dir>
  python tools/content/build.py <pack-dir>
  python tools/content/build.py <pack-dir> --check
  ```

  修复实际诊断而不是放宽 Schema 或删掉验证。生成目录 `tests/.runtime_saves/content_build/<pack-id>/` 不是创作源。
- 战役可用[美术与音频资源包](../../../docs/content/media.md)。工坊转换素材后，绑定写入包内 `media/pack.json`。修改章节、角色或图集别名时同步核对绑定。通过战役工坊或 `campaign.py` 验证实际表现。
- 若需在 Godot 4.8 中实际验证，使用 `python tools/content/preview.py <pack-dir> <chapter-id> --godot <可执行程序>`，打开独立预览。实际操作关卡并检查胜负、事件时序、回合及资源隔离；测试结果区分加载、模拟、通关及未验证事项。不可把只通过格式检查说成通关。
- 单章预览无存档；多章使用 `python tools/content/campaign.py <pack-dir> --godot <可执行程序>`。阅读战役格式，保持跨章稳定实例 ID；仅支持已声明的目标、回合和定向招募事件。章中及章首独立存档、通关记录已经支持，但任意剧情分支、通用职业转职、完整原创美术和可公开再分发素材尚未实现。遇到未支持机制，提出新引擎能力与测试要求；不要编造可用字段、静默跳过或不经许可改写旧游戏。
- 内容创作需原创或使用明确可授权的素材；本地测试引用既有仓库资源不代表有权再分发。
