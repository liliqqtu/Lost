# 固槛

内置 ImageGen 提示词

```text
Create one opaque fantasy game skill icon on a 16x16 logical pixel grid, nearest-neighbor upscale. Central 12x12 silhouette of a pale stone gate jamb and a reinforced iron bar set into it, with a small strongly shaped warm amber impact glint on the outer edge. Use navy flat background that reaches every edge, only 5 strong contrasting colors, no frame, no letters or border, no gradations, aggressively grouped chunky pixels, crisp low-resolution handheld fantasy tactics look.
```

```powershell
$env:PYTHONUTF8 = '1'
python tools/scripts/prepare_skill_icon.py 'tools/raw_assets/skill/hold_pass/source.png' 'assets/graphics/skill/固槛.png' --padding 0 --preview 'tools/raw_assets/skill/hold_pass/preview.png'
```

[成品预览](preview.png)
