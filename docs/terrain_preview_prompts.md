# 地形面板背景生成提示词

使用内置 ImageGen 分三次生成。每份提示词由共用段和对应图集段组成。
从每张原图裁出九格，缩放为 64×40，并各自量化为 48 色后合回图集。

## 共用段

```text
Generate an image asset for an original tactics game. EXACTLY 3 columns × 3 rows of equal landscape panels (9 total), in a landscape sheet of aspect ratio as close to 8:5 as possible. Every picture extends fully to its assigned exact third of the sheet with straight aligned edges, ZERO gutters or borders and no content crossing between panels. Each panel is a background for a very small 64×40 pixel game HUD. Original 16-bit era pixel cluster scenery with a restrained palette, chunky readable silhouettes, gentle vignette from the existing palette, atmospheric landscape with detailed subject center/upper right and quieter darker left and lower areas under white UI text. Unified art direction with softly subdued contrast. No lettering, no logos, no icons, no UI, no people, no tile grids, no 3D render, no imitation of specific commercial game assets. Panel order top-left to bottom-right is mandatory.
```

## `outdoor.png`

```text
Outdoor landscapes. Row 1: rolling open grassy plains and horizon; pale dirt road winding toward the distance through dry grass; dense deep green forest with large evergreen tree silhouette. Row 2: low rounded grassy mountain of modest relief with a few grey rocks (must read as lower navigable hillside); much TALLER steep jagged grey peaks with sharp summit and exposed faces; narrow blue river winding between distinct green banks. Row 3: broad still blue lake with opposite shore and sky reflections; wooden plank bridge over stream seen at an oblique angle with distinct rail; mossy ruined arches and fallen weathered stones in wild grass.
```

## `interior.png`

```text
Interior and points of interest. Row 1: unobstructed even cool grey flagstone castle floor with a receding perspective; round stone column with foot and capital inside a gothic hall; continuous ashlar stone wall with large undamaged rectangular masonry. Row 2: grey stone wall with conspicuous diagonal cracked crumbling masonry and rubble; staircase ascending away into shadow, visible steps; shut oak door with iron hinges set in smooth grey stone arch. Row 3: escape passage, dark passage with distant outdoor sunlight framed by arch and stone path; single closed iron-banded wooden treasure chest in shaded room; empty regal throne on small dais, muted wine-colored drapes in background.
```

## `settlement.png`

```text
Settlement and special terrain. Row 1: a single small stucco and timber thatched cottage, humble outdoors; cluster of small village houses with a lane and mountains on horizon, reads as whole village; large solid unmarked blue-grey roof of building viewed obliquely, focus on roof footprint. Row 2: medieval armory interior with blades and a shield on visible racks, no people; vendor stall with earthen jars, satchels and folded cloth beneath dusty warm ochre awning; arena with broad sandy oval floor surrounded by stone terraces. Row 3: fortified stone bastion exterior with crenellations; ancient ruined temple wall with carved violet-grey relief and overgrown moss, distinct from plain castle masonry; ancient ruined temple floor of muted teal-violet patterned tile with ancient stone inlays and moss, distinct from plain castle flagstones.
```
