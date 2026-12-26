"""Measure vanilla portrait sheets and summarize manually marked reference groups."""
import argparse
import json
from collections import Counter, defaultdict
from pathlib import Path
from statistics import median

from PIL import Image

ROOT = Path(__file__).resolve().parents[2]
DEFAULT_REPO = Path("E:/Dream/资源/FE-Repo-main/FE-Repo-main/Portrait Repository")
OUTPUT = ROOT / "tools/raw_assets/portrait/reference_stats"
SERIES = {
    "6": "FE06, 07 Mugs (Binding Blade, Blazing Sword)/Vanilla FE06",
    "7": "FE06, 07 Mugs (Binding Blade, Blazing Sword)/Vanilla FE07",
    "8": "FE08 Mugs (Sacred Stones)/Vanilla",
}

# Visual landmarks on the 96x80 crop. Inclusive skull/hair bounds exclude tails,
# long side locks and beards. The shoulder landmark is the upper visible shoulder
# or high collar beside the neck. An obscured second pupil has no spacing value.
# group, head left/right, first/second pupil x, eye y, chin y, shoulder y, hair ROI
MARKS = {
    "7/Rath": ("青年男性",19,65,28,41,31,53,55,(23,24,32,42)),
    "7/Raven": ("青年男性",17,65,33,47,36,56,50,(25,12,56,28)),
    "7/Eliwood": ("青年男性",18,69,34,48,35,55,52,(27,14,59,26)),
    "6/Roy": ("青年男性",17,67,33,46,41,60,57,(29,15,55,29)),
    "8/Ephraim": ("青年男性",18,72,35,47,34,53,51,(27,11,62,24)),
    "7/Geitz": ("成年壮汉",20,69,33,47,33,55,50,(27,11,61,22)),
    "7/Bartre": ("成年壮汉",17,62,26,39,30,53,49,(26,6,56,16)),
    "8/Garcia": ("成年壮汉",26,73,44,None,30,54,58,(36,12,65,22)),
    "6/Lilina": ("少女",19,65,33,47,43,62,59,(25,25,55,37)),
    "7/Florina": ("少女",18,65,29,43,47,65,65,(30,24,59,38)),
    "8/Amelia": ("少女",22,69,35,50,42,61,61,(29,20,59,34)),
    "7/Ninian": ("成年女性",24,71,36,52,45,64,68,(32,22,64,38)),
    "8/Selena": ("成年女性",25,72,47,None,32,53,51,(30,14,66,25)),
    "8/Syrene": ("成年女性",18,66,29,42,33,53,55,(29,12,63,21)),
    "6/Marcus": ("老人",25,64,30,41,32,58,45,(30,12,60,21)),
    "7/Athos": ("老人",25,65,30,43,27,None,49,(30,8,60,19)),
    "8/Mansel": ("老人",28,67,33,45,33,57,47,(57,21,66,36)),
    "6/Damas": ("山贼",22,66,26,39,32,57,54,(25,10,59,17)),
    "7/Batta The Beast": ("山贼",23,68,30,40,32,54,56,(30,10,61,17)),
    "8/Bazba": ("山贼",20,64,33,None,34,57,54,(27,16,58,26)),
    "6/Perceval": ("骑士",16,63,26,38,30,52,48,(24,9,58,23)),
    "7/Harken": ("骑士",17,65,30,43,30,52,46,(24,9,55,22)),
    "8/Seth": ("骑士",18,67,28,38,28,49,42,(27,9,59,19)),
}


def palette(pixels):
    """Return visible colors by frequency, with exact RGB values."""
    counts = Counter(bytes(px[:3]).hex().upper() for px in pixels if px[3])
    return {"#" + key: n for key, n in counts.most_common()}


def measure(path, key):
    """Measure the main bust only, using the top-left color for opaque sheets."""
    with Image.open(path) as sheet:
        if sheet.size != (128, 112):
            raise ValueError(f"Unexpected sheet size: {path}")
        bust = sheet.convert("RGBA").crop((0, 0, 96, 80))
    bg = bust.getpixel((0, 0))
    if bg[3]:
        bust.putdata([px if px != bg else (0, 0, 0, 0) for px in bust.getdata()])
    box = bust.getbbox()
    if not box:
        return {"empty": True}
    left, top, right, bottom = box
    colors = palette(bust.getdata())
    # Count the visible silhouette edge, excluding the cropped bottom edge.
    edge = []
    for y in range(top, min(bottom, 79)):
        for x in range(left, right):
            pixel = bust.getpixel((x, y))
            if pixel[3] and (x in (0, 95) or y == 0 or any(
                not bust.getpixel(neighbor)[3]
                for neighbor in ((x-1,y), (x+1,y), (x,y-1), (x,y+1))
            )):
                edge.append(pixel)
    row = {"margins_ltrb": [left, top, 96-right, 80-bottom],
           "colors": len(colors), "palette": colors,
           "outline": next(iter(palette(edge)), None)}
    if key not in MARKS:
        return row
    group, x0, x1, eye1, eye2, eye_y, chin, shoulder, roi = MARKS[key]
    row.update(group=group, head_width=x1-x0+1, eye_y=eye_y, shoulder_y=shoulder,
               head_width_ratio=round((x1-x0+1)/96, 3), top=top,
               eye_x=[eye1, eye2], chin_y=chin)
    if eye2 is not None:
        row["eye_gap"] = eye2-eye1
    if chin is not None:
        row.update(head_height=chin-top+1, chin_to_shoulder=shoulder-chin,
                   head_height_ratio=round((chin-top+1)/80, 3))
    # Sample hair and cheeks separately. Small mixed regions can include accessories.
    hair = palette(bust.crop(roi).getdata())
    center = eye2 if eye2 is not None else eye1
    cheek = bust.crop((center-6, eye_y+3, center+8, eye_y+15))
    skin = palette(px for px in cheek.getdata() if px[0] > px[2] and px[0] >= px[1])
    row.update(hair_candidates=[c for c in hair if c != row["outline"]][:3],
               skin_candidates=list(skin)[:4])
    return row


def export_reference(repo, key, destination):
    """Enlarge a named reference on its original canvas for visual analysis."""
    game, name = key.split("/", 1)
    if Path(name).name != name:
        raise ValueError("Expected one filename stem")
    with Image.open(repo / SERIES[game] / f"{name}.png") as sheet:
        bust = sheet.convert("RGBA").crop((0, 0, 96, 80))
    bg = bust.getpixel((0, 0))
    if bg[3]:
        bust.putdata([px if px != bg else (0, 0, 0, 0) for px in bust.getdata()])
    destination.mkdir(parents=True, exist_ok=True)
    bust.resize((1152, 960), Image.Resampling.NEAREST).save(destination / f"FE0{game}_{name}.png")


def write_guide(summary):
    """Publish median measurements with their sample sizes and known limitations."""
    lines = [
        "# 肖像参考参数",
        "",
        "以 96×80 主像左上角为 (0, 0)，向下为正。下表为人工标注样本的中位数，单位为像素。",
        "头部含发顶，排除飘带、长发尾和长须。肩线取颈侧可见的肩或高领上缘。",
        "肩差为肩线 Y 减下巴 Y，负数表示肩领高于下巴。眼距为两瞳孔中心的水平距离。",
        "遮挡项不参与对应统计。标注位置是目测近似值，组别供造型选择，每组仅 3 至 5 张。",
        "",
        "| 组别 | 头宽 | 头高 | 眼线 Y | 眼距 | 下巴 Y | 肩差 | 顶部留白 | 样本 |",
        "| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | --- |",
    ]
    fields = ("head_width", "head_height", "eye_y", "eye_gap", "chin_y", "chin_to_shoulder", "top")
    for group, stats in summary.items():
        values = [str(stats[field]["median"]) for field in fields]
        lines.append("| " + " | ".join([group, *values, "、".join(stats["examples"])]) + " |")
    lines.extend([
        "",
        "groups.json 记录各项有效样本数、范围、中位数和头部占比。portraits.json 按作品编号和文件名索引，包含各图可见色面积、四边留白（左上右下）和轮廓众数。不同表情分别计入。",
        "人工标注样本另有脸颊和发区的高频候选色，按面积排序。耳饰、头巾及皮肤可能混入发区，使用前应目检。",
        "从项目根目录运行 python tools/scripts/portrait_reference_stats.py 重新统计。",
        "例如用 --reference 7/Rath --dest tests/.runtime_saves/refs 单独生成一张 12 倍最近邻分析图。",
    ])
    (OUTPUT / "README.md").write_text("\n".join(lines) + "\n", encoding="utf-8")


def build(repo):
    """Keep every sheet indexed, but compute anatomy only on the marked sample."""
    rows = {}
    groups = defaultdict(list)
    for game, folder in SERIES.items():
        files = sorted((repo / folder).glob("*.png"))
        if not files:
            raise FileNotFoundError(repo / folder)
        for path in files:
            key = f"{game}/{path.stem}"
            rows[key] = measure(path, key)
            if key in MARKS:
                groups[rows[key]["group"]].append(key)
    if missing := MARKS.keys() - rows.keys():
        raise ValueError(f"Missing landmarks: {sorted(missing)}")
    summary = {}
    for group, keys in groups.items():
        stats = {"examples": keys}
        for field in ("head_width", "head_height", "head_width_ratio", "head_height_ratio",
                      "eye_y", "eye_gap", "chin_y", "shoulder_y", "chin_to_shoulder",
                      "top", "colors"):
            values = [rows[k][field] for k in keys if rows[k].get(field) is not None]
            stats[field] = dict(n=len(values), low=min(values), median=median(values), high=max(values))
        summary[group] = stats
    OUTPUT.mkdir(parents=True, exist_ok=True)
    write_guide(summary)
    for name, data in (("portraits", rows), ("groups", summary)):
        (OUTPUT / f"{name}.json").write_text(
            json.dumps(data, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print(f"{len(rows)} sheets, {len(MARKS)} annotated portraits, {len(groups)} groups")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--repo", type=Path, default=DEFAULT_REPO)
    parser.add_argument("--reference", help="Export a 12x reference, e.g. 7/Rath")
    parser.add_argument("--dest", type=Path, default=ROOT / "tests/.runtime_saves/refs")
    args = parser.parse_args()
    if args.reference:
        export_reference(args.repo, args.reference, args.dest)
    else:
        build(args.repo)
