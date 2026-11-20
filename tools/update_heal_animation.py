import os
import shutil
from PIL import Image

src_img_path = r"E:\Dream\TBS_GoDot-master\assets\units\cleric\Heal Restore.png"
out_dir = r"E:\Dream\Lost\assets\battle_animations\Staff\Heal"
tres_path = r"E:\Dream\Lost\data\battle_animation_tres\Magic_frames.tres"

print(f"Loading source: {src_img_path}")
im = Image.open(src_img_path).convert("RGBA")

# 清理目标目录旧的贴图和 import 文件
if os.path.exists(out_dir):
    for f in os.listdir(out_dir):
        file_path = os.path.join(out_dir, f)
        if os.path.isfile(file_path):
            os.remove(file_path)
else:
    os.makedirs(out_dir, exist_ok=True)

# 提取 44 帧
cols = 5
rows = 9
frame_names = []

frame_count = 0
for r in range(rows):
    for c in range(cols):
        if r == 8 and c == 4:
            break
        frame_count += 1
        x0 = 2 + c * 241
        y0 = 2 + r * 161
        x1 = x0 + 240
        y1 = y0 + 160
        crop = im.crop((x0, y0, x1, y1))
        fname = f"Spell_b_{frame_count:03d}.png"
        crop.save(os.path.join(out_dir, fname), "PNG")
        frame_names.append(fname)

print(f"Extracted and saved {len(frame_names)} frames to {out_dir}")

# 读取 Magic_frames.tres
with open(tres_path, "r", encoding="utf-8") as f:
    lines = f.readlines()

# 1. 移除旧的 heal ext_resource
new_lines = []
in_ext = False
inserted_ext = False
for line in lines:
    if '[ext_resource type="Texture2D" path="res://assets/battle_animations/Staff/Heal/' in line:
        if not inserted_ext:
            for i, fname in enumerate(frame_names):
                ext_id = f"{228 + i}_heal_{fname.replace('.', '_')}"
                new_lines.append(f'[ext_resource type="Texture2D" path="res://assets/battle_animations/Staff/Heal/{fname}" id="{ext_id}"]\n')
            inserted_ext = True
        continue
    new_lines.append(line)

# 2. 替换 heal 的 animation 块
final_lines = []
skip_heal_block = False
for line in new_lines:
    if '"name": &"heal"' in line:
        # 我们已经到了 heal block
        pass
    final_lines.append(line)

# 让我们精确重构 heal 动画轨道
# 查找 heal 动画的起始和结束
heal_start_idx = -1
for i, line in enumerate(final_lines):
    if '"name": &"heal"' in line:
        # 回溯找到包含它的动画字典开头 "{"
        for k in range(i, -1, -1):
            if final_lines[k].strip() == "{":
                heal_start_idx = k
                break
        break

if heal_start_idx != -1:
    # 找到该字典闭合 "}"
    heal_end_idx = -1
    for i in range(heal_start_idx, len(final_lines)):
        if final_lines[i].strip() == "}":
            heal_end_idx = i
            break
    
    if heal_end_idx != -1:
        heal_block = ["{\n", '"frames": [\n']
        for i, fname in enumerate(frame_names):
            ext_id = f"{228 + i}_heal_{fname.replace('.', '_')}"
            comma = "," if i < len(frame_names) - 1 else ""
            heal_block.append(f'{{"duration": 1.0, "texture": ExtResource("{ext_id}")}}{comma}\n')
        heal_block.append('],\n"loop": false,\n"name": &"heal",\n"speed": 60.0\n}\n')
        
        final_lines = final_lines[:heal_start_idx] + heal_block + final_lines[heal_end_idx+1:]
        print("Replaced heal animation block in tres.")

with open(tres_path, "w", encoding="utf-8") as f:
    f.writelines(final_lines)

print("Updated Magic_frames.tres successfully.")
