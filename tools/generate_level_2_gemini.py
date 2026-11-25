"""
Generator for level_2_gemini:
"风缘花亭·花亭礼拜堂"
Implements rich, authentic GBA Fire Emblem map visuals.
"""
import struct
import base64
import json
from pathlib import Path
from PIL import Image

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "tests/.runtime_saves/level_2_gemini"
OUT.mkdir(parents=True, exist_ok=True)

# We use two authentic FE8 Tileset textures:
# Source 0: FE8 - Village - 0e000f10.png (Nature, courtyard, flower garden, house roofs, walls, gates, wood floor)
# Source 1: FE8 - Temple - 8800898a.png (Chapel pillars, marble sanctuary floor, altar, sacred decor)
TEX0_NAME = "FE8 - Village - 0e000f10.png"
TEX1_NAME = "FE8 - Temple - 8800898a.png"

WIDTH = 18
HEIGHT = 16

class TileDef:
    def __init__(self, source, tx, ty, name, terrain_id, rule="正常", fly=True):
        self.source = source
        self.tx = tx
        self.ty = ty
        self.name = name
        self.terrain_id = terrain_id
        self.rule = rule
        self.fly = fly

print("Level 2 Gemini generator initialized.")
