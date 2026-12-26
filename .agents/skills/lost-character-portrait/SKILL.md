---
name: lost-character-portrait
description: 为 Lost 绘制或修改原创 GBA 战棋风人物肖像。根据角色场景与剧情选取 FE06～08 参数库和放大参考，用 ImageGen 生成 96×80 头像及三种口型，打包 128×112 对话图集。适用于角色试画、职业卡和对话肖像替换。
---

# Lost 人物肖像

在项目根目录执行命令。先读 `docs/assets.md` 的「人物半身像与嘴型图集」。下文的 `<id>` 为角色 ID，`<work>` 为 `tools/raw_assets/portrait/<id>/<版本>`，新方案分目录保存。成品放在 `assets/graphics/Character Portrait/`。

## 1. 确定形象和参考

- 以用户要求为先。从指定场景查 `unit_id`、`info`、`class_data` 与战斗帧，读 `docs/story/character/<id>.md` 和出场对白。查看现有职业卡与对话图，区分占位素材和已确定的造型。选一个能体现性格的眼神或嘴角动作。保持发色、衣领或饰物等关键识别点，设计原创脸型与轮廓。
- 读 [参数与参考选取](references/calibration.md)。从库中选相近组，查个体色板和标注，放大一两张参考并实际查看。记录所选组、参考名、取用的实测值与调整理由。没有完全对应的类型时，结合近似组和单图判断。
- 先看原生大小，再看整数倍图。忒 B 的清淡眉眼可参照 `te_study_b.png`。伊萨尔 A 的银鬓和眼角细纹展示了如何拉开年龄。试画稿不自动成为定稿。

## 2. 用内置 ImageGen 绘制

1. 以放大图为像素密度、色块与头肩比例参考。提供实测的头宽高、瞳孔间距和眼线、下巴、肩领、色板与角色特征。使用 [提示词骨架](references/calibration.md#主像提示词) 按人物改写。请求单人、三分之四朝左、闭嘴、透明背景、6:5、96×80 逻辑像素。保留原稿为 `base_raw.png`。模型只画人物，程序负责排图集。
2. 检查主像，尤其是眉毛与上眼睑能否分开、眼睛高光、嘴线、下巴到领口的距离和肩膀截断。造型或年龄不合适时回到主像生成。小尺度线条在缩图时消失可按原稿中心重采样。不要用粗黑眉强行强化男性特征。
3. 做对话图集时，从同一张闭嘴原稿独立编辑半张和张嘴两张，分别存为 `half_raw.png` 与 `open_raw.png`。限定在嘴唇周围，半张为细缝，张嘴有较明显口腔与舌面。保持表情、透明度、画幅和其他部位一致。检查三张原稿的嘴心与下唇位置。只需主像或草案时可在主像预览处交付。

## 3. 缩图和打包

- 用 Pillow、NumPy 与 [采样配置说明](references/sampling.md) 将原稿转为同色板的原生图。先运行 `python .agents/skills/lost-character-portrait/scripts/prepare_portrait.py <work> --base-only`，检查预览后去掉 `--base-only` 输出完整切片。按原稿确定参数，保留配置。目标为清晰的大片明暗、单像素轮廓、约 15 种可见色和二值 Alpha。优先保住角色辨识度。
- 以闭嘴主像为底，变体只采嘴唇局部，脸颊、下颌和透明轮廓保持一致。设 32×16 嘴块左上角为 X Y。打包器自动从主像取闭嘴块，输出路径需空闲。

```powershell
python tools/scripts/pack_dialogue_portrait.py <work>/base.png <work>/half.png <work>/open.png "assets/graphics/Character Portrait/<id>.png" --mouth-origin X Y --motion-preview <work>/talking.gif
```

- 源图朝右时在打包命令加 `--flip-horizontal`，最终嘴块原点为 (64−X, Y)。按最终朝向复核。检查主像位于 (0,0) 至 (95,79)，张、半、闭块分别从 (0,80)、(32,80)、(64,80) 开始。扩展区未制作时透明。核对闭嘴切片与主像对应区域相同，播放闭→半→张→半，只有嘴部变化。
- 归档原稿、最终提示词、参数来源、采样配置、命令、原生与放大预览和 GIF。交付时并排展示新图与同队角色，注明文件、嘴块原点、验证结果及是否接入。

## 4. 用户要求采用或替换时

从场景实际引用查职业资源，确认是否多角色共用。使用 `AtlasTexture` 取 (0,0,96,80)，检查场景预览、支援和 UI 中的旧引用。同步 `scripts/chapter_dialogue.gd` 的 `PORTRAITS` 和 `MOUTH_ORIGINS`，键为新图文件名去掉扩展名。存在居中 `SpeakingSprite2D` 时位置为 (X+16,Y+8)。保留原素材，不复用旧图 UID。

用 Godot 导入，加载实际角色和剧情贴图，验证职业卡、支援、三种嘴型及左右朝向。导入可能填充全透明像素的 RGB，比较 Alpha 与可见颜色。试画和仅绘制请求保留现有游戏绑定。
