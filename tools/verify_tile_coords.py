"""
Extract and verify specific tile coordinates from FE8 Village and FE8 Temple.
Output sample images to visually verify each chosen piece.
"""
from PIL import Image
from pathlib import Path

ROOT = Path("assets/graphics/Tilesets")
OUT = Path("tests/.runtime_saves/chosen_tiles")
OUT.mkdir(parents=True, exist_ok=True)

v_img = Image.open(ROOT / "FE8 - Village - 0e000f10.png").convert("RGBA")
t_img = Image.open(ROOT / "FE8 - Temple - 8800898a.png").convert("RGBA")

def save_tile(img, tx, ty, name, source_name):
    tile = img.crop((tx*16, ty*16, (tx+1)*16, (ty+1)*16))
    tile.resize((64, 64), Image.Resampling.NEAREST).save(OUT / f"{source_name}_{tx}_{ty}_{name}.png")

def inspect_known_pieces():
    # In Village:
    # 1. Plain grass variants
    save_tile(v_img, 4, 14, "grass_plain", "village")
    save_tile(v_img, 4, 15, "grass_var1", "village")
    save_tile(v_img, 4, 16, "grass_var2", "village")
    save_tile(v_img, 6, 16, "grass_var3", "village")
    
    # 2. Cobblestone / road
    save_tile(v_img, 0, 4, "stone_road_h", "village")
    save_tile(v_img, 1, 4, "stone_road_center", "village")
    save_tile(v_img, 9, 18, "dirt_road_v", "village")
    save_tile(v_img, 10, 18, "dirt_road_h", "village")
    save_tile(v_img, 6, 13, "dirt_road_edge", "village")
    
    # 3. Flowers & Plants
    save_tile(v_img, 11, 5, "flower_yellow", "village")
    save_tile(v_img, 15, 8, "flower_white", "village")
    save_tile(v_img, 16, 8, "flower_red", "village")
    save_tile(v_img, 17, 6, "small_bush", "village")
    
    # 4. Water basin / Well / Trough (Stone trough for Elaine washing cups!)
    save_tile(v_img, 9, 29, "trough_top_left", "village")
    save_tile(v_img, 10, 29, "trough_top_mid", "village")
    save_tile(v_img, 11, 29, "trough_top_right", "village")
    save_tile(v_img, 9, 30, "trough_bot_left", "village")
    save_tile(v_img, 10, 30, "trough_bot_mid", "village")
    save_tile(v_img, 11, 30, "trough_bot_right", "village")
    
    # 5. Wooden fences / benches
    save_tile(v_img, 10, 17, "fence_post", "village")
    save_tile(v_img, 0, 7, "fence_h", "village")
    
    # 6. Roofs & Walls (Red roof chapel)
    # Roof ridge
    save_tile(v_img, 13, 27, "roof_ridge", "village")
    save_tile(v_img, 12, 25, "roof_slope_l", "village")
    save_tile(v_img, 13, 25, "roof_slope_r", "village")
    save_tile(v_img, 15, 28, "roof_eave", "village")
    save_tile(v_img, 16, 28, "roof_eave_l", "village")
    save_tile(v_img, 14, 28, "roof_eave_r", "village")
    
    # Walls
    save_tile(v_img, 11, 21, "wall_stone_top", "village")
    save_tile(v_img, 11, 22, "wall_stone_mid", "village")
    save_tile(v_img, 10, 22, "wall_stone_shadow", "village")
    save_tile(v_img, 16, 30, "wall_pillar_l", "village")
    save_tile(v_img, 17, 30, "wall_pillar_r", "village")
    save_tile(v_img, 23, 30, "door_closed", "village")
    save_tile(v_img, 26, 16, "floor_wood", "village")
    save_tile(v_img, 27, 16, "floor_stone", "village")

    # In Temple:
    # 7. Temple columns / pillars
    save_tile(t_img, 14, 3, "temple_pillar_top", "temple")
    save_tile(t_img, 14, 4, "temple_pillar_mid", "temple")
    save_tile(t_img, 14, 5, "temple_pillar_base", "temple")
    save_tile(t_img, 6, 0, "temple_marble_floor", "temple")
    save_tile(t_img, 19, 10, "temple_stone_floor", "temple")
    save_tile(t_img, 11, 1, "temple_carpet_center", "temple")

if __name__ == "__main__":
    inspect_known_pieces()
    print("Tiles extracted successfully.")
