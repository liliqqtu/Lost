# 打印指定城镇和神殿 TMX 的文件开头，查看图层和图集定义。

from pathlib import Path

MAPS_DIR = Path(r"E:\Dream\资源\FE-Repo-main\FE-Repo-main\Maps")
for tmx in [
    r"Crap a Snap Pack v3.1 {Aura Wolf} (76)\Tiled Maps\FE8\Town 6 (19x16; 0E 00 72 10).tmx",
    r"Crap a Snap Pack v3.1 {Aura Wolf} (76)\Tiled Maps\FE8\Temple 1 (18x14; 5F 00 60 61).tmx"
]:
    p = MAPS_DIR / tmx
    if p.exists():
        print(f"=== {p.name} ===")
        lines = p.read_text(encoding="utf-8", errors="ignore").splitlines()[:30]
        print("\n".join(lines))
