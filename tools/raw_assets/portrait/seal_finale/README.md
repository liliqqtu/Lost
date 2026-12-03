# 回声台终局人物肖像

用内置 ImageGen 生成。原稿从左上、右上、左下、右下依次为达宁、塞勒、王卫统领、魔王。

## 闭嘴底稿

```text
Exactly four separate original busts in a square transparent 2×2 contact sheet, for an original dark fantasy 2000s handheld turn-based tactics game. Even quadrants, no shared pixels between them, every bust fully visible within its own quadrant with alpha margin on all three sides except chest cutoff, character noses all unequivocally pointing left in three-quarter profile. Use crisp hand-placed pixel art look with 96×80 logical pixels per bust and about 24 colors each, distinct outlines, tiny hard stepped pixel clusters, no noise or blur, no scene or border. Neutral tight closed mouth line on each character. TOP LEFT: Daning, forty-three-year-old human sword trainer and former messenger, narrow tired dark eyes, close cropped charcoal hair with a single gray temple, small furrow under brow, black-teal practical high-collar sword jacket with muted silver piping and a bare cord stitch where emblem was cut away, plain and thoughtful. TOP RIGHT: King Seller, fifty-seven-year-old human monarch, strong bony face, warm sand skin, dark hair with gray at sides, carefully kept mustache, long regal thick indigo cloak over hammered old brass battle plates, modest narrow gold circlet, battle-weary determined closed lips. BOTTOM LEFT: commander of human royal guards, forties, square tan face with russet stubble, open-faced steel crested helmet with one small burgundy plume visible, gray-green surcoat over nearly black armor with a square gold guard badge, tense eyes and neutral closed mouth. BOTTOM RIGHT: resurrected Demon King, enormous male humanoid face with basalt skin and ancient weathered jaw, ember-red eyes, short swept horns that resemble a crown but are cracked, deep blue-black armor with dull violet lining and a fragment of gray linen, pale narrow compressed lips still readable, no fangs or glowing particle effects. These are fully original assets. Transparently isolated with no labels.
```

## 半张嘴底稿

```text
Edit the exact square 2-by-2 transparent four-character original pixel art sprite sheet. Preserve layout, scale, proportions, all face positions, cheeks, beards, hair, outfits, shoulders, and alpha contours. Only change the mouth opening on every bust to a half-open neutral speaking shape, a small thin dark slit with no smile, no tongue and no teeth. Preserve each character's current palette and shapes. Keep all four heads where they are, retain true transparency outside every bust and their left-facing three-quarter angle. No added marks or text.
```

## 张嘴底稿

```text
Use the exact input reference as a locked four-face sprite sheet. Keep the facial outlines, silhouette transparency, framing, poses, eyes, noses, chin, and clothes unchanged. On ALL four portraits make their currently barely opened mouth look like sounding 'ah': a slightly larger simple dark open shape with clean black or charcoal inner fill, roughly 2–3 logical pixels tall, around same width or slightly narrower, no teeth, no bright blobs, no noise, no colored artifacts. The upper lip stays where it is, shift only the inner lower lip slightly down. Use their existing skin and dark shadows. No other edits, preserve left-facing pixel-art profiles and image dimensions.
```

张嘴原稿的口腔以透明区域表示。只在嘴型切片内，从对应半张嘴原稿取口腔色填入该区域。各帧保留主像的 Alpha 和色板。

```powershell
python -B tools/raw_assets/portrait/seal_finale/build_atlases.py
```

| 肖像 | 嘴型左上角 | 预览 |
| --- | --- | --- |
| 达宁 | `(21, 28)` | [嘴型预览](daning/talking.gif) |
| 塞勒 | `(18, 29)` | [嘴型预览](seller/talking.gif) |
| 王卫统领 | `(19, 29)` | [嘴型预览](royal_guard_commander/talking.gif) |
| 魔王 | `(17, 27)` | [嘴型预览](demon_king/talking.gif) |
