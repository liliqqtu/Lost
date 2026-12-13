# 解码 Godot 场景里的 TileMapLayer 序列，输出地图格与图集索引以便排查布局。

import base64
import struct
import re

def inspect_scene(path):
    text = open(path, 'r', encoding='utf-8').read()
    m = re.search(r'tile_map_data = PackedByteArray\("([^"]+)"\)', text)
    if not m:
        print("No tile_map_data found in", path)
        return
    raw = base64.b64decode(m.group(1))
    cells = {}
    for i in range(2, len(raw), 12):
        x, y, src, ax, ay, alt = struct.unpack('<6h', raw[i:i+12])
        cells[(x, y)] = (src, ax, ay, alt)
    min_x = min(x for x, y in cells)
    max_x = max(x for x, y in cells)
    min_y = min(y for x, y in cells)
    max_y = max(y for x, y in cells)
    print(f"Map {path}:")
    print(f"Size: {max_x - min_x + 1} x {max_y - min_y + 1}, x: {min_x}..{max_x}, y: {min_y}..{max_y}")
    for y in range(min_y, max_y + 1):
        row = []
        for x in range(min_x, max_x + 1):
            if (x, y) not in cells:
                row.append("  ")
                continue
            src, ax, ay, alt = cells[(x, y)]
            if src == 0:
                if (ax, ay) in [(10, 13), (8, 15)]: row.append("##")
                elif (ax, ay) in [(24, 20), (25, 20)]: row.append("..")
                elif (ax, ay) == (4, 17): row.append("OO")
                elif (ax, ay) == (5, 14): row.append("EE")
                else: row.append(f"{ax:02d}")
            elif src == 1:
                if (ax, ay) in [(6, 0), (6, 1), (2, 2)]: row.append(",,")
                elif (ax, ay) == (18, 9): row.append("==")
                elif (ax, ay) == (13, 25): row.append("TT")
                elif (ax, ay) == (15, 25): row.append("**")
                else: row.append("??")
            else:
                row.append(f"s{src}")
        print(f"{y:2d}: " + "".join(row))

if __name__ == '__main__':
    inspect_scene('scene/level/level_2/level_2.tscn')
