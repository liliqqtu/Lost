# 为 Lost 制作界面主题

游戏启动时读取一个主题。原版 `classic` 保留蓝色菜单与旧标题，示例 [ember](../themes/ember/theme.cfg) 使用晚霞、梅紫底板、菱形切角与文字标题。主题随游戏工程分发，存档不记录主题。每次修改后重新启动游戏。

## 十分钟做第一版

1. 在项目根目录复制 `themes/ember` 为 `themes/my_game`。目录名用英文字母、数字、下划线，首字符不能是数字。保留 [classic/theme.cfg](../themes/classic/theme.cfg) 作为全局默认表。
2. 打开新目录里的 `theme.cfg`。先改标题、底板、正文、选中和强调色。可以删去暂时不需要覆盖的色名。配置用 UTF-8 纯文本，色值写成带引号的 `"#RRGGBB"` 或 `"#RRGGBBAA"`，末两位是透明度。
3. 用 Godot 4.8 打开一次工程，等图片和字体导入完毕。用下方命令预览。将 `$godot` 换成本机 Godot 控制台程序路径。
4. 确认后在 [project.godot](../project.godot) 的 `[gui]` 段把 `skin/active="classic"` 改为 `skin/active="my_game"`。也可在项目设置中搜索 `gui/skin/active`。命令行参数只对本次启动生效。

```powershell
$godot = 'E:/Godot/Godot_v4.8-stable_win64/Godot_v4.8-stable_win64_console.exe'
& $godot --path . -- --ui-theme=my_game
# 自动操作两套界面，在 tests/.runtime_saves/ui_review/ 生成 compare-my_game.html
python tools/scripts/preview_theme.py my_game --godot $godot
```

### 最小示例

```ini
[style]
title="雾港"
corners="diamond"

[colors]
ink="#09181e"
panel="#123238"
rim="#67a496"
paper="#fff6dc"
light="#ffde89"
ice="#91f2d4"
highlight="#255968"
highlight_edge="#568988"
```

| 位置 | 色名与用途 |
| --- | --- |
| 文字 | `paper` 正文、`light` 焦点与标题、`muted` 次要信息、`ice` 数字、`green` 有利、`red` 风险、`shadow` 字影 |
| 窗口 | `ink` 轮廓、`panel` 底色、`rim` 边、`brass` 装饰、`glint` 亮点、`header` 标头和姓名牌、`row` 与 `stripe` 隔行色 |
| 选择 | `highlight` 与 `highlight_edge` 选中条、`selected` 物品高亮、`held` 交换中、`disabled` 禁用、`hard` 困难档、`empty` 空档 |
| 战斗 | `ally` 与 `enemy` 预报两侧、`hud` 特写数值、`duel_*` 转场、`hp_*` 地图血条、`damage` 与 `critical` 伤害浮字 |
| 其他 | `sky_*` 天空从上至下六段色阶，其后是星月、山脊与城堡。触控用 `pad_*`，转职用 `promote_*`。所有可用名称见默认表。 |

`corners` 支持 `brass` 和 `diamond`。填写 `title` 后，游戏用主题背景和像素字体排出标题，保留确认键和过场。建议短标题。要使用完整的标题画，删去 `title` 并提供下表的两张图。

## 可选美术资源

文件放在 `themes/my_game/` 内。小图按整数像素绘制，导入时关闭有损压缩和 mipmap。缺图沿用原图或程序绘制，尺寸错误会警告并回退。程序绘制的选中、困难、人物、姓名牌仍按各自语义色生成，以免同一张图盖掉状态差异。

| 文件 | 规格与使用位置 |
| --- | --- |
| `skyline.png` | 240×160，存档、整备和文字标题。上方 36 像素留给标题，底部 20 像素留给按键提示 |
| `frame.png`、`frame_accent.png` | 15×15 普通框和强调框，四边各保留 6 像素，中央 3×3 会拉伸。强调框用于对白、预报、帮助等 |
| `highlight.png` | 32×13，按行宽拉伸。保留透明区域，检查最短和最长菜单 |
| `font_8.otf`、`font_10.otf`、`font_12.otf` | 替换共用字阶，未提供时沿用 Fusion Pixel。注意汉字覆盖、基线和换行。固定美术字和部分特写字号独立 |
| `art/界面标题.png`、`art/01.png` | 240×160 标题画、80×16 开始提示，提示位于 (80,107)，原闪烁着色器识别棕色文字 |
| `art/item_cursor.png`、`art/00.png` | 16×16 手光标、地图光标，保留透明边与指向位置 |
| `art/battle screen.png` | 256×160 战斗特写底图，沿用原 HUD 的文字和武器图标位置 |
| `art/promotion_select_bg.png`、`art/promotion_ceremony_bg.png` | 240×160 转职选择和仪式。自绘选择底图需包含两个职业栏和底部摘要区域 |
| `art/chapter_title/`、`art/满血条.png` 等 | 对已接入的章节标题、人物、整备、经验条、特写和光标，按 [UI 原图目录](../assets/graphics/UI/) 的相对路径、大小写及尺寸放置 |

主题不修改地图、立绘、职业战斗动画、技能特效和剧本文字。换主题后逻辑视口保持 240×160、3∶2、keep。原版资源仍可能作为回退被引用。发布前核对素材、字体和授权。Windows 与 Android 预设包含 `themes/*/theme.cfg`，自建导出预设也要包含这个非资源过滤项，并导出所需图片和字体。

## 给 AI 的制作要求

> 只修改 themes/my_game/。参考 themes/classic/theme.cfg 的色名和 themes/ember/theme.cfg 的结构，设计一套海港黎明主题。深海绿做底，暖黄色标焦点，浅青色标数据。保持高低成长率、敌我、不可用状态都能辨认。先改配色与文字标题，纹理放第二轮。按 docs/ui_themes.md 运行双主题预览，检查实机图中的长名称、选中行、对白第三行和困难档。列出仍要补画的资源。不要改存档、战斗规则和原图。

## 接入新界面

新控件用 [PixelUI](../scene/ui/skin/pixel_ui.gd) 的 `panel`、`frame`、`caption`、`type_label`、`highlight`。常用色取 `UI.PAPER` 等，专用色取 `UI.PACK.colors.<色名>`。静态场景在准备就绪时对界面根调用 `UI.PACK.apply_art(root)`，运行时赋图用 `UI.PACK.artwork(texture)`。只处理 UI 节点，避免遍历整张地图。新增色名时先补默认表。主题加载、校验和缓存见 [theme_pack.gd](../scene/ui/skin/theme_pack.gd)。

验收时检查菜单末项、手光标、禁用物品、预报双列、转职确认、剧情翻行和 R 键说明。命令行参数也可传给 [UI 验收场景](../tests/README.md)。原版截图保存在 `native/` 或 `after/`，其他主题写入各自的同名子目录。旧截图会在下一次预览同一主题时更新。
