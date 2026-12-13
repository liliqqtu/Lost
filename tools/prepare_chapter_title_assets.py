"""Process codex-imagegen raw artworks into crisp GBA-resolution chapter title UI assets."""
from pathlib import Path
import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parents[1]
RAW_DIR = ROOT / "tools" / "raw_assets" / "chapter_title"
OUT_DIR = ROOT / "assets" / "graphics" / "UI" / "chapter_title"


def make_seamless_mural(src_path: Path, out_path: Path, width: int = 240, height: int = 160) -> None:
    img = Image.open(src_path).convert("RGB")
    # Crop slightly inside outer side frames so only the stone wall & arches remain
    w, h = img.size
    cropped = img.crop((int(w * 0.04), int(h * 0.02), int(w * 0.96), int(h * 0.98)))
    # Downscale to 240x160 then slightly quantize for cohesive 16-bit stone tone
    small = cropped.resize((width, height), Image.Resampling.BILINEAR)
    arr = np.asarray(small, dtype=np.float32)

    # Make horizontally seamless with a 20px wrap cross-fade
    seam = 20
    shifted = np.roll(arr, width // 2, axis=1)
    # Feather edges on the original image using shifted half
    blend = arr.copy()
    for x in range(seam):
        t = (x + 0.5) / seam
        # left edge blends toward right edge value
        blend[:, x] = arr[:, x] * (0.5 + 0.5 * t) + arr[:, width - seam + x] * (0.5 - 0.5 * t)
        blend[:, width - 1 - x] = arr[:, width - 1 - x] * (0.5 + 0.5 * t) + arr[:, seam - 1 - x] * (0.5 - 0.5 * t)

    # Slight GBA contrast compression & palette quantization
    out_img = Image.fromarray(np.clip(blend, 0, 255).astype(np.uint8))
    out_img = out_img.quantize(colors=48, method=Image.Quantize.MEDIANCUT, dither=Image.Dither.NONE).convert("RGB")
    out_img.save(out_path)


def make_banner_ornament(src_path: Path, out_path: Path, width: int = 240, height: int = 52) -> None:
    img = Image.open(src_path).convert("RGBA")
    bbox = img.getchannel("A").point(lambda a: 255 if a > 24 else 0).getbbox()
    if bbox:
        img = img.crop(bbox)
    small = img.resize((width, height), Image.Resampling.BILINEAR)
    arr = np.asarray(small, dtype=np.uint8).copy()
    # Hard alpha edge for crisp GBA pixels
    arr[:, :, 3] = np.where(arr[:, :, 3] >= 96, 255, 0)
    # Symmetrize left/right so mirror ornament is razor-clean
    half = width // 2
    arr[:, half:] = arr[:, :half][:, ::-1]
    Image.fromarray(arr).save(out_path)


def make_rune_strip(src_path: Path, out_path: Path, width: int = 240, height: int = 28) -> None:
    img = Image.open(src_path).convert("RGBA")
    # Crop vertically to the two rows & horizontally to one clean period (left half up to mid dot)
    arr_full = np.asarray(img)
    alpha_mask = arr_full[:, :, 3] > 32
    ys = np.where(alpha_mask.any(axis=1))[0]
    xs = np.where(alpha_mask.any(axis=0))[0]
    y0, y1 = int(ys[0]), int(ys[-1]) + 1
    x0, x1 = int(xs[0]), int(xs[-1]) + 1
    cropped = img.crop((x0, y0, x1, y1))
    # One full cycle is approximately half the width (since the 7 glyphs repeat twice)
    cw, ch = cropped.size
    # Take the first half period cleanly
    period = cropped.crop((0, 0, cw // 2, ch))
    small = period.resize((width, height), Image.Resampling.BILINEAR)
    arr = np.asarray(small, dtype=np.uint8).copy()
    arr[:, :, 3] = np.where(arr[:, :, 3] >= 75, 210, 0)
    Image.fromarray(arr).save(out_path)


def make_orb(out_path: Path, halo_rgb: tuple[int, int, int], size: int = 32) -> None:
    arr = np.zeros((size, size, 4), dtype=np.uint8)
    cx = cy = (size - 1) / 2.0
    for y in range(size):
        for x in range(size):
            dx = x - cx
            dy = y - cy
            dist = (dx * dx + dy * dy) ** 0.5
            # Round luminous GBA orb core + vivid halo + subtle thin diagonal flare
            core = max(0.0, 1.0 - dist / 5.4) ** 1.4
            halo = max(0.0, 1.0 - dist / 10.6) ** 1.65
            diag = max(0.0, 1.0 - abs(abs(dx) - abs(dy)) / 0.85) * max(0.0, 1.0 - dist / 13.5) * 0.45
            cardinal = max(0.0, 1.0 - min(abs(dx), abs(dy)) / 0.75) * max(0.0, 1.0 - dist / 11.5) * 0.35
            val = min(1.0, core * 1.1 + halo * 1.05 + diag + cardinal)
            if val < 0.05:
                continue
            white_mix = min(1.0, core * 1.25)
            r = int(halo_rgb[0] * (1.0 - white_mix) + 255 * white_mix)
            g = int(halo_rgb[1] * (1.0 - white_mix) + 255 * white_mix)
            b = int(halo_rgb[2] * (1.0 - white_mix) + 255 * white_mix)
            arr[y, x] = [r, g, b, int(min(255, val * 255))]
    Image.fromarray(arr).save(out_path)


def make_sparkle(out_path: Path, size: int = 8) -> None:
    arr = np.zeros((size, size, 4), dtype=np.uint8)
    c = (size - 1) / 2.0
    for y in range(size):
        for x in range(size):
            d = abs(x - c) + abs(y - c)
            if d <= 2.6:
                a = 255 if d <= 1.2 else 155
                arr[y, x] = [255, 250, 240, a]
    Image.fromarray(arr).save(out_path)


def main() -> None:
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    make_seamless_mural(RAW_DIR / "mural_raw.png", OUT_DIR / "chapter_title_mural.png")
    make_banner_ornament(RAW_DIR / "banner_ornament_raw.png", OUT_DIR / "chapter_title_banner.png")
    make_rune_strip(RAW_DIR / "rune_strip_raw.png", OUT_DIR / "chapter_title_runes.png")
    make_orb(OUT_DIR / "chapter_title_orb_cyan.png", (65, 255, 210))
    make_orb(OUT_DIR / "chapter_title_orb_magenta.png", (255, 60, 245))
    make_sparkle(OUT_DIR / "chapter_title_sparkle.png")
    print("Prepared all chapter title assets in:", OUT_DIR)


if __name__ == "__main__":
    main()
