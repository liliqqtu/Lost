# P6 源码模板与本地发行检查

> P11 起请按[独立工坊发行流程](../release/README.md)制作审阅包。下方 stage.py 用于完整工程本地测试，会复制旧资源。它没有集成 P10 自定义媒体包的独立分发流程。

本分支不把原 Lost 主场景改成内容战役，不直接合并旧作品或发布资产。普通创作者只需修改新内容包的 JSON；生成的资源在 `content_runtime/<pack_id>/`，不提交这些生成文件。

## 从新模板开始

在仓库根目录（Python 3.11+，Godot 4.8）：

```sh
python -m pip install -r tools/content/requirements.txt
python tools/content/new.py my_campaign --name "我的战棋"
python tools/content/campaign.py examples/content/my_campaign --check-only
python tools/content/campaign.py examples/content/my_campaign --godot godot
```

默认新包复制一个只有原创文本和数据的最小可运行章节；也可加 `--empty` 创建空 manifest，填完角色/地图/章节及有序 campaign 清单后再编译。此命令不覆盖同名目录。以三章原创例子 `examples/content/nameless_banner` 验收完整战役。项目内技能 `lost-content-authoring` 和 [战役格式](campaign_format.md) 说明可表达能力。

- 只想单独试玩某章仍可使用旧 `preview.py`（不持久化）。
- 独立战役用 `campaign.py`，在独立标题开始/继续，内容档使用专属目录，不使用旧 Lost 战役的槽位。
- 编译内容若修改，哈希标识不再相同；保留旧版内容和存档或确认开新游戏。不能偷偷把旧存档解释成另一版数据。
- Godot 初次打开项目时需完成资源导入。外部 Godot 可执行程序路径按本机替换。

## 本地导出阶段

`stage.py` 会生成一个新的独立 Godot 项目目录，将选中内容包构建产物放进新的项目并设置战役标题入口。它保留原项目所有现有自有/第三方运行资源作为**本地兼容测试**，没有授权分类自动裁剪能力，不是可公开发布的干净资源集。

```sh
python tools/content/stage.py examples/content/nameless_banner /path/to/new-local-stage --acknowledge-local-assets
godot --headless --path /path/to/new-local-stage --editor --import --quit
godot --headless --path /path/to/new-local-stage --export-release "Content Windows" /path/to/private-output/NamelessBanner.exe
```

Linux 桌面预设名为 `Content Linux`。需要安装与引擎完全匹配的导出模板，或给 stage 提供对应的 `--windows-template`、`--linux-template`。不能强制覆盖已有目录。Windows 和 Linux 导出预设保留 text resource 并显式把生成描述 JSON 加入 PCK；实际导出后必须验证启动、资源完整性和存档，而不是仅凭导出命令退出码。Android 仍需独立 Android SDK/JDK、签名身份、应用包名和触控/保存路径验证；本阶段不把桌面检查冒充 Android 构建。

## 授权必须分开

当前仓库没有覆盖全项目的根 LICENSE 文件。以下依据项目内资源说明，不是对第三方版权的法律结论：

| 类别 | 证据与处理 |
|---|---|
| 引擎/新增工具和原创剧情 | 自有代码已选择 MIT，署名待确认。核查作者、贡献记录与依赖，剧情另行授权。见[授权范围](../../LICENSING.md)。 |
| FE8 原版图标 | `docs/fe8_item_catalog.md` 说明从本地用户 ROM 提取了原版 16×16 图标；未分发 ROM 不等于图标可再分发。正式模板替换或取得许可。 |
| 战斗帧、地图/职业外观 | `docs/assets.md` 记录原版和社区素材处理；部分动画有独立 CREDITS，不等于许可自动覆盖全包。逐项保存来源和允许用途。 |
| 音效与音乐 | 现有 `assets/audio`；发布前需核查每个文件的来源和许可，本内容编译器未生成或下载第三方音乐。不要将现有音乐/音效无差别装入公开发布包。 |
| 字体 | `assets/fonts/fusion/LICENSES` 中有多个字体许可文本；保留各自必要通知，仍核对合成字体和发行范围。 |

完整游戏发行前需清点并替换未获授权的资源。禁止把临时导出测试的 EXE/PCK/项目副本当成可自由分发的模板。旧 Lost 资源和主线暂未全量迁移，迁移应逐章、保留单一坐标权威和兼容档案。
