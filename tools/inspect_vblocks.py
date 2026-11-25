from PIL import Image
from pathlib import Path

ROOT = Path("assets/graphics/Tilesets")
v_img = Image.open(ROOT / "FE8 - Village - 0e000f10.png").convert("RGBA")

# Let's inspect coordinates in Village:
# Col 0..7, Row 0..7 (r0_c0):
# Col 8..15, Row 0..7 (r0_c1):
# Col 16..23, Row 0..7 (r0_c2):
# Col 24..31, Row 0..7 (r0_c3):
# Col 0..7, Row 8..15 (r1_c0):
# Col 8..15, Row 8..15 (r1_c1):
# Col 16..23, Row 8..15 (r1_c2):
# Col 24..31, Row 8..15 (r1_c3):
# Col 0..7, Row 16..23 (r2_c0):
# Col 8..15, Row 16..23 (r2_c1):
# Col 16..23, Row 16..23 (r2_c2):
# Col 24..31, Row 16..23 (r2_c3):
# Col 0..7, Row 24..31 (r3_c0):
# Col 8..15, Row 24..31 (r3_c1):
# Col 16..23, Row 24..31 (r3_c2):
# Col 24..31, Row 24..31 (r3_c3):

print("Looking at known village tiles:")
# Let's check well/water trough:
# In FE8 Village: (9, 29) to (11, 30) or (0, 16) to (2, 17)
print("Check done.")
