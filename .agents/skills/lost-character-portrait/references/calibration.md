# 选择比例与配色

从根目录读取 `tools/raw_assets/portrait/reference_stats/`。该目录在 Git 忽略范围内。缺失时运行下面第一条命令重建，外部素材在其他位置时传入 `--repo "你的 Portrait Repository 路径"`。后两条示范如何单独导出参考并查询标注和颜色。

```powershell
python tools/scripts/portrait_reference_stats.py
python tools/scripts/portrait_reference_stats.py --reference 7/Raven --dest tests/.runtime_saves/refs
python -c "import json,pathlib; p=pathlib.Path('tools/raw_assets/portrait/reference_stats'); read=lambda n:json.loads((p/n).read_text(encoding='utf8')); print(read('groups.json')['青年男性']); print(read('portraits.json')['7/Raven'])"
```

导出仅裁左上 96×80，按最近邻放大 12 倍至 1152×960，保留原来的四周留白。用图像查看工具检查导出的 `FE07_Raven.png` 等文件，再作为 ImageGen 参考。避免把整张含嘴块的图集当主像。没有外部库时可按下表和本项目已有图集左上区域进行，说明实际使用的参考。

## 七组标注中位数

| 组别 | 头宽 | 头高 | 眼线 Y | 眼距 | 下巴 Y | 肩差 | 顶部留白 | 样本 |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | --- |
| 山贼 | 45 | 50 | 32 | 11.5 | 57 | -3 | 8 | 6/Damas、7/Batta The Beast、8/Bazba |
| 少女 | 48 | 48 | 43 | 14 | 62 | 0 | 14 | 6/Lilina、7/Florina、8/Amelia |
| 老人 | 40 | 52.5 | 32 | 12 | 57.5 | -11.5 | 4 | 6/Marcus、7/Athos、8/Mansel |
| 骑士 | 49 | 51 | 30 | 12 | 52 | -6 | 1 | 6/Perceval、7/Harken、8/Seth |
| 青年男性 | 51 | 51 | 35 | 13 | 55 | -3 | 4 | 6/Roy、7/Eliwood、7/Rath、7/Raven、8/Ephraim |
| 成年壮汉 | 48 | 54 | 30 | 13.5 | 54 | -4 | 1 | 7/Bartre、7/Geitz、8/Garcia |
| 成年女性 | 48 | 48 | 33 | 14.5 | 53 | 2 | 8 | 7/Ninian、8/Selena、8/Syrene |

坐标原点在主像左上，Y 向下。头部含发顶，排除飘带、长发尾和长须。眼距为瞳孔中心的水平距离。肩差为肩领 Y 减下巴 Y，负数代表领口已高于下巴。按人物服饰选肩线，避免把脖子拉长。各列独立统计，遮挡不计，组合使用时检查数值能否同时成立。

`groups.json` 给出各项有效样本数、范围与中位数，每组仅 3～5 张人工标注。其余图只统计画面数据。`portraits.json` 按作品编号和文件名记录四边留白、轮廓众数、可见色面积。标注图额外提供头发与肤色候选值，注意发带和饰物可能混入。若新增标注，以重建的库为准。

## 主像提示词

按目标人物填入下列关键信息，像素坐标使用原生尺寸。放大便于观察像素排列，输出仍需缩图复核。

```text
One original [name], [age, role, temperament, gaze and expression].
[Distinct facial structure, hair silhouette and palette, clothes, signature motif].
Use the provided enlarged sprites as references for pixel scale, simple shading
and framing. Design a distinct face and silhouette. Left-facing three-quarter
bust, level head, eyes open, thin clearly closed mouth. 6:5 transparent canvas,
96 by 80 logical pixels enlarged 12x nearest neighbor. Hair crown y=[...],
head [...] by [...], pupil centers x=[...] and [...] at y=[...], chin y=[...],
collar y=[...]. Shoulders reach the bottom edge. Palette [selected colors].
Large connected solid clusters, single-pixel contours, stepped shadows,
no gradients, grain, typography, frames, extra figures or sprite sheet.
```

忒 B 使用青年男性组、深梅紫轮廓 #584060、暖肤色 #F8F8C8 / #F8E078 / #F0A850 / #C87038。适合相近肤色的角色。伊萨尔 A 用同一暖色体系，靠银鬓、眼下短线和高领区分年龄。两次的原始提示词分别在 `tools/raw_assets/portrait/te/study/generation.txt` 和 `tools/raw_assets/portrait/isar/generation.txt`。
