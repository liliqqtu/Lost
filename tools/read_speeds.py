with open(r"E:\Dream\Lost\data\battle_animation_tres\Magic_frames.tres", "r", encoding="utf-8") as f:
    for line in f:
        line = line.strip()
        if '"name":' in line or '"speed":' in line:
            print(line)
