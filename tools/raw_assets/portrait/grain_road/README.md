# 海涅与监交官肖像制作记录

使用内置 ImageGen。原图左侧是海涅，右侧是监交官。

## 闭嘴底稿

```text
One transparent 2-column contact sheet for an original handheld fantasy tactics game. Two separate busts side by side, one in each equal half, centered with large transparent margins between; both in three-quarter profile facing LEFT, visibly closed neutral mouths. Low-res hand-placed chunky pixels, crisp un-antialiased outlines, 96×80 logical pixels for each bust, transparent background outside characters, no frame, no props or text. LEFT: female mountain border lancer commander aged 39, dark chestnut short practical hair with a streak of gray, weathered tan cheek, gray-blue quilted coat and matte pale steel shoulder guards engraved with a restrained spruce bough, burgundy wool scarf, lips settled and quietly attentive. RIGHT: male customs prefect aged 50, brown skin and thinning close-cropped iron gray hair and slight trimmed jaw beard, pale sage high collar and upright weathered brass-backed shoulder flap, sober weary eyes and a narrow crestless bronze clasp flat on his collar. Both silhouettes should end at the chest on approximately the same horizontal baseline, detailed pixel clusters in restrained tones. Original new characters and game assets.
```

## 半张嘴底稿

```text
Edit this exact continuously transparent two-bust side-by-side low-resolution pixel art sheet. Preserve the entire input crop, aspect ratio, head positions, dimensions, and hand-painted outlines. Keep all pixels of each face, hair, eyes, cheek, chin, neck, shoulders, armor, and clothes as close to the source as possible. Change ONLY the lip outlines and the immediately adjacent central pixels to a half-open conversational mouth, barely parted like a single dark line, no teeth, quiet and neutral on both characters. Same tonal palettes. Preserve true alpha outside both silhouettes, no words, no frame, two independent heads looking left in exactly the original grid positions.
```

## 张嘴底稿

```text
Edit this exact continuously transparent two-bust side-by-side low-resolution pixel art sheet. Preserve the entire input crop, aspect ratio, head positions, dimensions, and hand-painted outlines. Keep all pixels of each face, hair, eyes, cheek, chin, neck, shoulders, armor, and clothes as close to the source as possible. Change ONLY the lip outlines and the immediately adjacent central pixels to a small fully open conversational mouth, slightly taller dark opening like saying a, no smile or teeth, restrained on both characters. Same tonal palettes. Preserve true alpha outside both silhouettes, no words, no frame, two independent heads looking left in exactly the original grid positions.
```

按闭嘴原稿的透明边界定出裁切，再以相同尺寸和位置读取两份嘴型底稿。闭嘴主像统一取 96×80，三帧局部使用同一色板和透明轮廓。

```powershell
python tools/raw_assets/portrait/grain_road/pack_portraits.py
```

| 肖像 | 嘴型左上角 | 预览 |
| --- | --- | --- |
| 海涅 | `(18, 31)` | [嘴型预览](haine/talking.gif) |
| 监交官 | `(13, 30)` | [嘴型预览](exchange_officer/talking.gif) |
