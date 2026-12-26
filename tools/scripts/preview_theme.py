"""Run the real UI review and build a local, pixel-aligned comparison gallery."""
import argparse
import html
from pathlib import Path
import re
import subprocess

ROOT = Path(__file__).resolve().parents[2]
REVIEW = ROOT / "tests/.runtime_saves/ui_review"


def capture(godot, theme):
    if not re.fullmatch(r"[A-Za-z_][A-Za-z_0-9]*", theme) or not (ROOT / "themes" / theme / "theme.cfg").is_file():
        raise SystemExit(f"找不到主题 themes/{theme}/theme.cfg")
    result = subprocess.run([
        godot, "--path", str(ROOT), "--resolution", "240x160", "--fixed-fps", "60",
        "--audio-driver", "Dummy", "res://tests/ui_review.tscn", "--", f"--ui-theme={theme}",
    ], cwd=ROOT, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, encoding="utf-8", errors="replace", timeout=180)
    print(result.stdout)
    if result.returncode or "UI REVIEW COMPLETE 0" not in result.stdout or "ERROR:" in result.stdout or "WARNING:" in result.stdout:
        raise SystemExit(f"{theme} 验收有错误或警告，请检查日志")
    names = re.findall(r"^UI REVIEW ([a-z_]+)\s*$", result.stdout, re.M)
    if not names or any(not (REVIEW / relative(theme, name)).is_file() for name in names):
        raise SystemExit(f"{theme} 未生成完整截图")
    return names


def relative(theme, name):
    return ("" if theme == "classic" else theme + "/") + f"native/{name}.png"


def gallery(theme, names):
    rows = []
    for name in names:
        shots = "".join(f'<img alt="{pack} {name}" src="{relative(pack, name)}">' for pack in ("classic", theme))
        rows.append(f'<section><h2>{html.escape(name)}</h2>{shots}</section>')
    page = f"""<!doctype html><html lang="zh-CN"><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<title>Lost · {theme}</title><style>
body{{background:#110f1c;color:#fff1e2;max-width:1456px;margin:auto;font:16px system-ui;padding:16px}}
header,section{{display:grid;grid-template-columns:repeat(2,minmax(0,1fr));gap:12px}}
header{{position:sticky;top:0;background:#110f1cf5;padding:14px 0;color:#ffda83}}
h2{{grid-column:1/-1;font:16px monospace;margin:18px 0 0}}img{{width:100%;image-rendering:pixelated}}
@media(min-width:1008px) and (max-width:1488px){{body{{max-width:972px}}}}
</style><header><b>原版 · classic</b><b>主题 · {theme}</b></header>{''.join(rows)}</html>"""
    output = REVIEW / f"compare-{theme}.html"
    output.write_text(page, encoding="utf-8")
    print(output)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("theme")
    parser.add_argument("--godot", default="godot", help="Godot 4.8 控制台程序路径")
    args = parser.parse_args()
    baseline = capture(args.godot, "classic")
    if capture(args.godot, args.theme) != baseline:
        raise SystemExit("两套主题的截图清单不同")
    gallery(args.theme, baseline)
