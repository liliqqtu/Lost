# 同潮

内置 ImageGen 提示词

```text
One original icon for a handheld 16x16 pixel art fantasy tactics game. 16x16 logical grid shown upscaled nearest neighbor so each block is true pixel art. Occupy central 12 by 12, flat dark navy background extends all the way to every edge. Turquoise two short nesting ripple curves immediately below a pale luminous water drop. The wave tips spread left and right like a protective mantle. Single clear silhouette at actual 16x16 size. Use only dark navy, blue-green mid tone, cyan, and a pale cyan highlight. Filled background, crisp blocks, no border, no lettering, no numbers, no glow gradient. This is a protective water aura job skill icon.
```

```powershell
$env:PYTHONUTF8 = '1'
python tools/scripts/prepare_skill_icon.py 'tools/raw_assets/skill/tideward/source.png' 'assets/graphics/skill/同潮.png' --padding 0 --preview 'tools/raw_assets/skill/tideward/preview.png'
```

[16×16 技能图标放大图](preview.png)
