"""Rebuild chapter 2-6 maps from authored layouts and chapter-specific tile art.

Only the terrain resource reference and painted cells of each scene are replaced.
Story nodes, unit definitions, objective cells and chapter state are preserved.
"""
import base64
import json
import re
import struct
from pathlib import Path
from PIL import Image, ImageDraw
from story_map_layouts import BUILDERS
from story_map_tiles import Palette, NAMES

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "tests/.runtime_saves/map_redesign"
ANCHORS = {2:[(8,11),(8,12),(7,13),(10,13)],
           3:[(5,7),(4,9),(5,6),(13,3),(2,13)],
           4:[(16,3),(13,7)], 5:[(6,5),(11,11),(10,11)],
           6:[(19,14),(20,14)]}


def spawn_cells(chapter):
    text=(ROOT/"scene/level/chapter_layouts.gd").read_text(encoding="utf-8")
    section=re.search(r"\n\s*"+str(chapter)+r": \[(.*?)(?=\n\s*\],)",text,re.S)[1]
    return [(int(x),int(y)) for x,y in re.findall(r'\["[^"\n]+", (\d+), (\d+), [012]',section)]


def main():
    OUT.mkdir(parents=True,exist_ok=True)
    previews=[]
    report={}
    for chapter,build in BUILDERS.items():
        board=build()
        palette=Palette(chapter)
        for cell in spawn_cells(chapter)+ANCHORS[chapter]:
            kind=board.cells[cell]
            if kind in ("wall","side","peak","mountain","trees","column") or isinstance(kind,tuple):
                raise ValueError(f"Blocked authored spawn/event in chapter {chapter}: {cell} {kind}")
        # Register event replacement tiles even when not used at initial deployment.
        for kind in ("floor","wall"):
            source,x,y=palette.choices[kind]
            palette.used[source,x,y,0]=NAMES[kind]
        payload=bytearray(b"\x00\x00")
        refs={}
        for y in range(board.height):
            for x in range(board.width):
                entry=palette.entry(board,(x,y));refs[x,y]=entry
                source,tx,ty,alt=entry
                payload+=struct.pack("<6h",x,y,source,tx,ty,alt)
        resource=ROOT/f"data/terrain/chapter_{chapter}_tileset.tres"
        palette.write(ROOT,resource)
        path=ROOT/f"scene/level/level_{chapter}/level_{chapter}.tscn"
        text=path.read_text(encoding="utf-8")
        backup=OUT/f"level_{chapter}_before.tscn"
        if not backup.exists(): backup.write_text(text,encoding="utf-8")
        text=re.sub(r'path="res://data/terrain/chapter(?:_\d+)?_tileset.tres"',
                    f'path="res://data/terrain/chapter_{chapter}_tileset.tres"',text)
        text=re.sub(r'tile_map_data = PackedByteArray\("[^"\n]*"\)',
                    'tile_map_data = PackedByteArray("'+base64.b64encode(payload).decode()+'")',text,count=1)
        path.write_text(text,encoding="utf-8")
        textures=[Image.open(ROOT/"assets/graphics/Tilesets"/name).convert("RGB") for name in palette.textures]
        image=Image.new("RGB",(board.width*16,board.height*16))
        for (x,y),(source,tx,ty,_) in refs.items():
            image.paste(textures[source].crop((tx*16,ty*16,(tx+1)*16,(ty+1)*16)),(x*16,y*16))
        image.save(OUT/f"level_{chapter}.png")
        image.resize((board.width*64,board.height*64),Image.Resampling.NEAREST).save(OUT/f"level_{chapter}_4x.png")
        previews.append((chapter,image))
        report[str(chapter)]={"size":[board.width,board.height],"textures":palette.textures,
                              "spawns":spawn_cells(chapter),"events":ANCHORS[chapter]}
    overview=Image.new("RGB",(1400,1800),"#202630")
    d=ImageDraw.Draw(overview)
    labels={2:"Flower chapel / courtyard + ward",3:"Ruined shrine / annex + mountain gate",
            4:"White gate / market + service alley",5:"Reed ferry / banks + landing",
            6:"Fir fortress / stores + escape slope"}
    for i,(chapter,image) in enumerate(previews):
        x=(i%2)*700+15;y=(i//2)*600+16
        d.text((x,y),str(chapter)+"  "+labels[chapter],fill="#f1e0b5")
        overview.paste(image.resize((image.width*2,image.height*2),Image.Resampling.NEAREST),(x,y+25))
    overview.save(OUT/"overview.png")
    (OUT/"report.json").write_text(json.dumps(report,indent=2),encoding="utf-8")
    print("Redrew chapters 2-6; authored spawns and event cells are passable.")


if __name__ == "__main__":
    main()
