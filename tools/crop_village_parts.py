from PIL import Image
from pathlib import Path

ROOT = Path("assets/graphics/Tilesets")
v_img = Image.open(ROOT / "FE8 - Village - 0e000f10.png")
OUT = Path("tests/.runtime_saves/village_parts")
OUT.mkdir(parents=True, exist_ok=True)

# Let's crop typical buildings seen in Town 6 and Town 4:
# 1. Red roof house with door
# 2. Large manor/chapel with roof, wall, entrance
# 3. Wells / water troughs
# 4. Trees, flowers, fences, paths

# In Town 4:
# (0,27)..(2,28) is a 3x2 small building (red roof, stone wall, door)
v_img.crop((0*16, 27*16, 3*16, 29*16)).resize((3*32, 2*32), Image.Resampling.NEAREST).save(OUT / "small_house_red.png")

# (0,21)..(3,23) is another building
v_img.crop((0*16, 21*16, 3*16, 23*16)).resize((3*32, 2*32), Image.Resampling.NEAREST).save(OUT / "small_house_blue.png")

# (9,29)..(12,31) is a 3x2 building with wooden door
v_img.crop((9*16, 29*16, 12*16, 31*16)).resize((3*32, 2*32), Image.Resampling.NEAREST).save(OUT / "building_door.png")

# Castle/chapel wall pieces:
# Roofs: (12,25)..(14,28)
# Walls: (11,21)..(12,22), (16,30)..(17,30)
# Floors: (26,14)..(27,16) -> multiple variations of interior wooden/stone floor!
v_img.crop((26*16, 14*16, 28*16, 17*16)).resize((2*32, 3*32), Image.Resampling.NEAREST).save(OUT / "interior_floors.png")

print("Exported village parts")
