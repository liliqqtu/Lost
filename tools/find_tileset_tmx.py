# 查找引用指定神殿或要塞图集 ID 的参考 TMX 文件。

from pathlib import Path

MAPS_DIR = Path(r"E:\Dream\资源\FE-Repo-main\FE-Repo-main\Maps")
for f in MAPS_DIR.rglob("*.tmx"):
    try:
        text = f.read_text(encoding="utf-8", errors="ignore")
        if "8800898a" in text.lower():
            print("Temple 8800898a:", f.relative_to(MAPS_DIR))
        if "3c003d3e" in text.lower():
            print("Fort 3c003d3e:", f.relative_to(MAPS_DIR))
    except Exception:
        pass
