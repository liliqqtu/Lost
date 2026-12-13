"""Generate remaining auxiliary textures (selection pill & scrollbar) for Preparations UI.
All window frames now reuse res://scene/ui/itemsbox.tscn (物品栏.png).
"""

from pathlib import Path
from PIL import Image

OUT_DIR = Path("e:/Dream/Lost/assets/graphics/UI/preparations")
OUT_DIR.mkdir(parents=True, exist_ok=True)


def make_highlight_pill(path: Path) -> None:
    w, h = 64, 12
    img = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    px = img.load()
    for y in range(h):
        for x in range(w):
            if (x == 0 or x == w - 1) and (y == 0 or y == h - 1):
                continue
            alpha = int(185 * (1.0 - max(0.0, (x - w * 0.65) / (w * 0.35))))
            px[x, y] = (116, 144, 224, max(40, alpha))
    img.save(path)


def make_scroll_track(path: Path) -> None:
    w, h = 8, 24
    img = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    px = img.load()
    for y in range(h):
        for x in range(w):
            if x in (0, w - 1) or y in (0, h - 1):
                px[x, y] = (32, 40, 56, 255)
            elif x in (1, w - 2):
                px[x, y] = (160, 144, 108, 255)
            else:
                px[x, y] = (88, 96, 112, 255)
    img.save(path)


if __name__ == "__main__":
    make_highlight_pill(OUT_DIR / "prep_highlight_pill.png")
    make_scroll_track(OUT_DIR / "prep_scroll_track.png")
    print("Generated auxiliary prep UI textures in", OUT_DIR)
