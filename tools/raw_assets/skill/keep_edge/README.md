# 存锋

内置 ImageGen 提示词

```text
One opaque 16×16 logical pixel art icon for a fantasy tactics game, shown nearest-neighbor enlarged. A short bright pale-steel blade crossing diagonally upward, fencing off a single small bronze-orange incoming point that stops on the sword's edge. Silhouette of one dark slate forearm with steel crossing, centered in the middle 12×12, simple large hard pixel clusters; visually signifies an active sword parry, not centered on a shield. Solid dark ink blue background all the way to the outside, palette of deep navy, cool steel, light cyan-white and bronze. No frame, border, text, numbers or gradients.
```

```powershell
$env:PYTHONUTF8 = '1'
python -B tools/scripts/prepare_skill_icon.py 'tools/raw_assets/skill/keep_edge/source.png' 'assets/graphics/skill/存锋.png' --padding 0 --preview 'tools/raw_assets/skill/keep_edge/preview.png'
```

[成品预览](preview.png)
