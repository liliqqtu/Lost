# 按场景关键词扫描 FE-Repo 的 PNG 和 TMX，列出候选参考地图。

from pathlib import Path

ROOT = Path(r"E:\Dream\资源\FE-Repo-main\FE-Repo-main\Maps")

def search_maps():
    for f in ROOT.rglob("*"):
        if f.is_file() and f.suffix.lower() in [".png", ".tmx"]:
            name = f.name.lower()
            if any(k in name for k in ["chapel", "church", "temple", "village", "fort", "town", "court"]):
                print(f.relative_to(ROOT))

if __name__ == "__main__":
    search_maps()
