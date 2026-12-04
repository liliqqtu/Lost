---
name: lost-character-portrait
description: 根据人物描述或用户参考为 Lost 制作原创 128×112 对话肖像图集，包含 96×80 主肖像和闭嘴、半张嘴、张嘴帧。用于人物对话半身像和嘴型素材。
---

# Lost 对话肖像

在 Lost 仓库根目录工作。先看 `docs/assets.md` 的「人物半身像与嘴型图集」。需要布局参考时，查看 `assets/graphics/Class Card/Ross.png` 或 `assets/graphics/Character Portrait/忒.png` 的切片位置。角色造型来自用户的描述或用户指定的原创角色设定。

1. 使用内置 ImageGen 生成一张原创的闭嘴头肩像。保留年龄感、发色、饰物、服装和性格。提示词写明 96×80 逻辑像素（6:5）、头肩布局、三分之四侧向（**统一面向左侧**，与 FE 原版保持一致；若生成稿面向右侧，入库前须水平镜像翻转为朝左）、真正透明背景、硬边色块和清晰的闭嘴唇线。让模型画主肖像，随后用脚本排图集。
2. 检视原稿，以等比采样转为真实 96×80 RGBA。对像素风稿优先使用最近邻，按需降低色数，清理半透明边缘。核对眉眼、饰物和姿态在原生尺寸可读。
3. 让 ImageGen 基于同一原稿分别编辑半张嘴和张嘴。在主肖像上选一个包含嘴的 32×16 区域，记录其左上角 `X Y`。闭嘴块由程序直接裁取；从编辑稿对齐后只取唇口附近像素，合成到闭嘴块上，沿用主帧色板、脸颊、下颌和 Alpha。生成稿有漂移时，复核嘴中心与上下唇位置，不能直接把整张变体人脸缩图当成一帧。
4. 使用 Pillow 和项目脚本打包（若源图面向右侧，添加 `--flip-horizontal` 自动水平翻转为朝左并换算坐标）。三个输入依次为 96×80 闭嘴主肖像、32×16 半张嘴块和 32×16 张嘴块。

   ```powershell
   python tools/scripts/pack_dialogue_portrait.py base.png mouth_half.png mouth_open.png "assets/graphics/Character Portrait/<id>.png" --mouth-origin X Y --motion-preview talking.gif
   ```

5. 检查主像与三块切片的尺寸、透明度和图集位置。循环预览，确认只有嘴部发生变化。按需求再补眨眼及小头像。原稿、提示词、归一后的输入、命令和放大预览存入 `tools/raw_assets/portrait/<id>/`，成品存入 `assets/graphics/Character Portrait/`。角色未指定剧情入口时交付素材和预览。

```text
$lost-character-portrait
人物肖像　约20岁的文静蓝发女孩
造型　头发一侧有发簪，穿类似浴衣的交领服装
表情　自然闭嘴，配半张嘴和张嘴帧
```
