import re

tres_path = r"E:\Dream\Lost\data\battle_animation_tres\Magic_frames.tres"
with open(tres_path, "r", encoding="utf-8") as f:
    text = f.read()

exts = re.findall(r'\[ext_resource .*?Staff/Heal/(Spell_b_\d+\.png).*?id="([^"]+)"\]', text)
print(f"Total Staff/Heal ext_resources: {len(exts)}")
print("First:", exts[0])
print("Last:", exts[-1])

frames = re.findall(r'"texture": ExtResource\("(\d+_heal_[^"]+)"\)', text)
print(f"Total heal frames: {len(frames)}")
print("First frame:", frames[0])
print("Last frame:", frames[-1])

# 检查文件是否都存在
import os
heal_dir = r"E:\Dream\Lost\assets\battle_animations\Staff\Heal"
files = [f for f in os.listdir(heal_dir) if f.endswith(".png")]
print(f"Total png files in Heal dir: {len(files)}")
assert len(exts) == 44
assert len(frames) == 44
assert len(files) == 44
print("ALL CHECKS PASSED!")
