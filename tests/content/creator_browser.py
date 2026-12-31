"""Optional real-browser regression. Run from the repo root with Playwright and Chrome."""
from pathlib import Path
import argparse
import json
import sys
import tempfile
import threading

from playwright.sync_api import expect, sync_playwright

sys.path.insert(0, str(Path(__file__).resolve().parents[2]))
from tools.creator.app import LocalServer
from tools.creator.workshop import Workshop
from tools.release.kit import sources


def exercise(browser, url, repo):
    errors = []
    pages = []
    for _ in range(2):
        page = browser.new_page(viewport={"width": 1280, "height": 800})
        pages.append(page)
        page.on("pageerror", lambda error: errors.append(str(error)))
        page.goto(url)
        page.locator("#edit").click()
        expect(page.locator("#saveState")).to_have_text("已同步")
    left, right = pages
    expect(left.locator(".trialButton")).to_have_count(0)

    def paint(page, x):
        page.locator('[data-id="fe8_fort_00_08"]').click()
        canvas = page.locator("#map")
        size = canvas.bounding_box()["width"] / 5
        canvas.click(position={"x": (x + 0.5) * size, "y": 0.5 * size})

    def save(page):
        page.locator("#save").click()
        expect(page.locator("#saveState")).to_have_text("已同步")

    def merge():
        right.locator("#save").click()
        right.get_by_role("button", name="合并到草稿").click()

    def change_turn(page, value):
        page.locator('[data-mode="events"]').click()
        turn = page.get_by_label("触发回合 watch_reinforcement")
        turn.fill(str(value))
        turn.press("Tab")

    path = repo / "examples/content/demo/maps/roadside.json"
    left.locator('[data-mode="events"]').click()
    left.locator(".dialogue summary").click()
    expect(left.locator(".dialogue")).to_contain_text("旁白")
    expect(left.locator(".dialogue")).to_contain_text("别慌，守住这条路。")
    left.locator("#grid").click()
    left.locator("#pieces").click()
    left.locator('[data-speaker="lin_1"]').click()
    expect(left.locator("#pieces")).to_have_attribute("aria-pressed", "true")
    expect(left.locator("#hint")).to_contain_text("林 [0,2] · lin_1")
    expect(left.locator("#save")).to_be_disabled()
    # Check the overlay against the actual saved palette, then undo both
    # operations. A full-height wall separates the two sides of this map.
    left.get_by_label("胜利条件").select_option("seize")
    expect(left.locator(".routeInfo")).to_contain_text("地面 4 格")
    left.locator("#routeToggle").click()
    left.locator('[data-mode="paint"]').click()
    left.locator("#filter").select_option("all")
    left.locator('[data-id="fe8_fort_03_13"]').click()
    rect = left.locator("#map").bounding_box()
    size = rect["width"] / 5
    left.mouse.move(rect["x"] + 2.5 * size, rect["y"] + 0.5 * size)
    left.mouse.down()
    left.mouse.move(rect["x"] + 2.5 * size, rect["y"] + 4.5 * size)
    left.mouse.up()
    expect(left.locator(".routeInfo")).to_contain_text("不连通")
    left.locator("#undo").click()
    expect(left.locator(".routeInfo")).to_contain_text("地面 4 格")
    left.locator("#undo").click()
    expect(left.locator(".routeInfo")).to_have_count(0)
    expect(left.locator("#save")).to_be_disabled()
    paint(left, 0)
    paint(right, 1)
    save(left)
    disk = path.read_bytes()
    merge()
    expect(right.locator("#saveState")).to_have_text("● 未保存")
    expect(right.locator("#toast")).to_contain_text("已合并到草稿")
    right.locator("#undo").click()
    expect(right.locator("#saveState")).to_have_text("已同步")
    expect(right.locator("#undo")).to_be_disabled()
    right.locator("#redo").click()
    assert path.read_bytes() == disk
    save(right)
    assert json.loads(path.read_bytes())["rows"][0][:2] == ["fe8_fort_00_08"] * 2

    left.locator("#reload").click()
    expect(left.locator("#saveState")).to_have_text("已同步")
    change_turn(left, 3)
    change_turn(right, 4)
    save(left)
    merge()
    expect(right.locator("#notice")).to_contain_text("事件 watch_reinforcement 的回合")
    expect(right.get_by_label("触发回合 watch_reinforcement")).to_have_value("4")
    event = repo / "examples/content/demo/events/watch_reinforcement.json"
    assert json.loads(event.read_bytes())["trigger"]["turn"] == 3
    left.locator("#back").click()
    left.locator("#clone").click()
    expect(left.locator("#new h2")).to_have_text("复制为新战役")
    left.locator('input[name="title"]').fill("渡口副本")
    left.locator('input[name="key"]').fill("demo_copy")
    left.locator("#new .primary").click()
    expect(left.locator("#key")).to_have_text("demo_copy", timeout=15000)
    expect(left.locator("h1")).to_have_text("渡口副本")
    expect(left.locator("#status")).to_have_text("复制战役 · 完成")
    assert (repo / "examples/content/demo_copy/events/watch_reinforcement.json").read_bytes() == event.read_bytes()
    left.locator("#create").click()
    expect(left.locator("#new h2")).to_have_text("新建战役")
    expect(left.locator('input[name="title"]')).to_have_value("")
    left.locator("#new .cancel").click()
    assert not errors, errors
    print("CREATOR BROWSER PASSED: dialogue, terrain connectivity, merge, undo/redo, conflict, clone")


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--channel", default="chrome")
    args = parser.parse_args()
    with tempfile.TemporaryDirectory(prefix="lost-creator-ui-") as temp:
        repo = Path(temp)
        for name, data in sources().items():
            dest = repo / name
            dest.parent.mkdir(parents=True, exist_ok=True)
            dest.write_bytes(data)
        with LocalServer(Workshop(repo)) as server, sync_playwright() as playwright:
            thread = threading.Thread(target=server.serve_forever, daemon=True)
            thread.start()
            try:
                browser = playwright.chromium.launch(channel=args.channel)
                try:
                    exercise(browser, f"http://{server.address}/", repo)
                finally:
                    browser.close()
            finally:
                server.shutdown()
                thread.join()


if __name__ == "__main__":
    main()
