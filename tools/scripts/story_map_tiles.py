"""Chapter-specific source palettes; temple masonry never aliases fort masonry."""
import json
from pathlib import Path

ART = "res://assets/graphics/Tilesets/"
THEMES = {2: "FE8 - Fort - 3c003d3e.png", 3: "FE8 - Temple - 8800898a.png",
          4: "FE8 - Village - 0e000f10.png", 5: "FE8 - Village - 0e000f10.png",
          6: "FE8 - Fort - 3c003d3e.png"}
NAMES = {"grass": "平原", "road": "道路", "floor": "地板", "stone": "地板",
         "wall": "墙壁", "side": "墙壁", "exit": "逃脱口", "column": "柱子",
         "river": "河流", "river_edge_w": "河流", "river_edge_e": "河流",
         "trees": "森林", "reeds": "森林", "flowers": "平原", "peak": "高山",
         "mountain": "山地", "bridge": "桥梁", "pier": "桥梁", "mosaic": "地板",
         "timber": "地板", "rubble": "遗迹", "building": "建筑"}
IDS = {"平原":"plains", "道路":"road", "地板":"floor", "墙壁":"wall", "逃脱口":"escape",
       "柱子":"pillar", "河流":"river", "森林":"forest", "高山":"peak", "山地":"mountain",
       "桥梁":"bridge", "遗迹":"ruins", "建筑":"building"}


class Palette:
    def __init__(self, chapter):
        self.chapter = chapter
        outside = "FE8 - Mountainous - 6c006d6e.png" if chapter == 3 else "FE8 - Plains - 2e002f30.png"
        self.textures = [THEMES[chapter], outside]
        self.used = {}
        self.choices = {
            "grass": (1,6,0), "road": (1,18,9), "trees": (1,13,25),
            "flowers": (1,15,25), "peak": (1,8,17), "mountain": (1,13,21),
            "river": (1,21,6), "river_edge_w": (1,28,18), "river_edge_e": (1,29,18),
            "bridge": (1,2,0), "pier": (1,2,1), "reeds": (1,13,25),
        }
        if chapter == 3:
            self.choices.update(floor=(0,6,0), stone=(0,19,10), wall=(0,8,4),
                                column=(0,14,3), mosaic=(0,17,8), rubble=(0,20,15),
                                timber=(0,19,10), exit=(0,10,3), road=(1,29,28), trees=(1,5,6))
        elif chapter in (2,6):
            self.choices.update(floor=(0,24,20), stone=(0,25,20), wall=(0,10,13),
                                column=(0,4,17), mosaic=(0,17,23), rubble=(0,10,16),
                                timber=(0,17,22), exit=(0,5,14))
        else:
            self.choices.update(floor=(0,6,13), stone=(0,7,13), wall=(0,13,19),
                                column=(0,5,11), mosaic=(0,7,13), rubble=(0,7,15),
                                timber=(0,14,16), exit=(0,7,13))
            if chapter == 5:
                self.choices.update(river=(0,26,25), river_edge_w=(0,24,25),
                                    river_edge_e=(0,28,24), bridge=(0,13,16), pier=(0,13,16))
        self.choices["side"] = self.choices["wall"]

    def entry(self, board, cell):
        x,y = cell
        kind = board.cells[cell]
        if isinstance(kind, tuple):
            source,tx,ty,kind = kind
        else:
            source,tx,ty = self.choices[kind]
            # Subtle grass/floor variation, never unrelated decorative fragments.
            if kind == "grass" and self.chapter != 3:
                tx,ty = [(6,0),(6,1),(2,2)][(x*7+y*11)%3]
            if kind == "floor" and self.chapter in (2,6):
                tx,ty = 24+(x%2),20
            if kind == "wall":
                def wall(dx,dy):
                    return board.cells.get((x+dx,y+dy)) in ("wall","side")
                if self.chapter == 3:
                    if wall(0,1) and not wall(-1,0) and not wall(1,0): tx,ty=9,6
                    elif wall(1,0) and not wall(-1,0): tx,ty=7,4
                    elif wall(-1,0) and not wall(1,0): tx,ty=9,4
                elif self.chapter in (2,6):
                    if wall(0,1) or wall(0,-1): tx,ty=8,15
                else:
                    if wall(0,1) or wall(0,-1): tx,ty=12,21
        name = NAMES[kind]
        key=(source,tx,ty)
        if key in self.used and self.used[key] != name:
            # Identical pixels with distinct semantics receive an alternative tile.
            alternative = list(IDS).index(name)+1
        else:
            alternative=0
            self.used[key]=name
        self.used[source,tx,ty,alternative]=name
        return source,tx,ty,alternative

    def write(self, root, path):
        catalog=json.loads((root/"data/terrain/tileset_catalog.json").read_text(encoding="utf-8"))
        parts=['[gd_resource type="TileSet" format=3]\n']
        for i,texture in enumerate(self.textures):
            parts.append(f'[ext_resource type="Texture2D" path="{ART+texture}" id="tex{i}"]\n')
        for source in range(len(self.textures)):
            parts.append(f'\n[sub_resource type="TileSetAtlasSource" id="Atlas{source}"]\ntexture = ExtResource("tex{source}")\n')
            entries={key:value for key,value in self.used.items() if len(key)==4 and key[0]==source}
            bases=set()
            for (_,x,y,alt),name in sorted(entries.items()):
                if (x,y) not in bases and alt != 0:
                    parts.append(f'{x}:{y}/0 = 0\n')
                bases.add((x,y))
                parts.append(f'{x}:{y}/{alt} = 0\n')
                rule="禁止" if name in ("墙壁","建筑") else "按兵种" if name in ("高山","山地","河流") else "正常"
                values=[name,IDS[name],f'ch{self.chapter}_{source}_{x}_{y}_{alt}',"","",rule,name!="墙壁"]
                for i,value in enumerate(values):
                    parts.append(f'{x}:{y}/{alt}/custom_data_{i} = {json.dumps(value,ensure_ascii=False)}\n')
        parts.append('\n[resource]\n')
        for i,field in enumerate(catalog["fields"]):
            parts.append(f'custom_data_layer_{i}/name = "{field["name"]}"\ncustom_data_layer_{i}/type = {field["godot_variant_type"]}\n')
        for i in range(len(self.textures)):
            parts.append(f'sources/{i} = SubResource("Atlas{i}")\n')
        for name in ("floor","wall"):
            source,x,y=self.choices[name]
            parts.append(f'metadata/story_{name} = Vector3i({source}, {x}, {y})\n')
        path.write_text("".join(parts),encoding="utf-8")
