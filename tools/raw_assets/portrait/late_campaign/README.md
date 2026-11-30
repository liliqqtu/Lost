# 第七至九章肖像制作记录

三张原稿用内置 ImageGen 生成。每张图从左上、右上、左下、右下依次是莉汀、维铎、灰侯、赫珀。

## 闭嘴原稿

```text
Create one square transparent four-portrait contact sheet for an ORIGINAL fantasy tactics game. Exactly a 2 by 2 even grid of four independent sprite busts, each fully contained within its own quadrant with generous transparent margin from all quadrant borders, and all at the same relative size and position. No visible subdivisions, frame, words, decoration or shadows outside the sprite. Each bust is in 96x80 logical pixels, transparent alpha outside silhouette, three quarter head angle with nose pointing LEFT towards viewer's left side of image; clearly defined closed thin mouth/lip line, typical side-looking head and upper shoulders. Crisp hand-placed 2000s handheld 2D fantasy pixel art, small cohesive 16–24-color palettes, distinct robust outlines, block clusters and never airbrush or antialias. These are new characters with original design. TOP LEFT: Chinese fantasy sluice keeper woman age 24, tan skin, short dark teal hair mostly beneath a practical waxed pale moss-green scarf, one copper scarf clasp and faded teal linen cape, intent expression. TOP RIGHT: stern lean male officer age 40 with light brown skin, cropped chestnut hair, trimmed mustache, slate blue brigandine plated lapels and a russet kerchief, narrower nose. BOTTOM LEFT: ancient spectral military commander, humanoid face of cold slate, faint pale cyan eyes, dark rusted steel and river-silt gray plate, jagged iron crown with three teeth, humanoid gray stern closed lips visible. BOTTOM RIGHT: human ritual keeper man age 55, pale, silver-black swept-back hair, sunken vigilant brown eyes, unhooded muted violet robe, high bone-white stiff collar and thin gold brooch. No existing character recreation.
```

## 半张嘴原稿

```text
Edit the four-character pixel-art portrait sprite sheet. The four characters remain EXACTLY on the same 2-by-2 quadrants in the same positions and with the same head size, poses, silhouettes, colors, scarf, armor, clothes, eyes and jaw lines. Change only the closed lips of each character to a small HALF-OPEN conversational mouth, a subtle 1–2 logical-pixel-high dark slit without smile or teeth, existing palette. Maintain true transparency outside the portraits, keep the full source sheet framing, no titles, no other change.
```

## 张嘴原稿

```text
Edit the four-character pixel-art portrait sprite sheet. The four characters remain EXACTLY on the same 2-by-2 quadrants in the same positions and with the same head size, poses, silhouettes, colors, scarf, armor, clothes, eyes and jaw lines. Change only the closed lips of each character to an OPEN conversational mouth, a small 3–4 logical-pixel-high dark opening with lower lip accent in the existing colors and neutral expression. Maintain true transparency outside the portraits, keep the full source sheet framing, no titles, no other change.
```

## 打包

脚本按闭嘴原稿裁切和最近邻采样，透明边缘二值化。半张嘴、张嘴原稿用相同的裁切，局部颜色映射回各自闭嘴主像的色板。每张图集及预览写到新路径，重新生成前先移开旧输出。

```powershell
python tools/raw_assets/portrait/late_campaign/pack_portraits.py
```

| 人物 | 成品文件 | 嘴型左上角 | 动画预览 |
| --- | --- | --- | --- |
| 莉汀 | `liting.png` | `(19, 34)` | [预览](liting/talking.gif) |
| 维铎 | `vidor.png` | `(16, 34)` | [预览](vidor/talking.gif) |
| 灰侯 | `gray_marquis.png` | `(22, 34)` | [预览](gray_marquis/talking.gif) |
| 赫珀 | `herpo.png` | `(21, 35)` | [预览](herpo/talking.gif) |
