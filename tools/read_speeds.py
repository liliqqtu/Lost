# 从法术 SpriteFrames 文件打印动作名称与播放速度，方便检查导入结果。

with open(r"E:\Dream\Lost\data\battle_animation_tres\Magic_frames.tres", "r", encoding="utf-8") as f:
    for line in f:
        line = line.strip()
        if '"name":' in line or '"speed":' in line:
            print(line)
