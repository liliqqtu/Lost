"""Optional full-project browser test using Chrome and a real Godot chapter.

Run from the project root after importing resources. The engine uses dummy
audio and quits automatically. Only the temporary slot may be written.
"""
from pathlib import Path
import sys
import threading

from playwright.sync_api import expect, sync_playwright

sys.path.insert(0, str(Path(__file__).resolve().parents[2]))
from tools.creator.app import LocalServer
from tools.creator.workshop import Workshop


class TimedWorkshop(Workshop):
    trial_root = None

    def _play(self, cmd, env, marker, *, trial=False):
        assert trial and env["LOST_CREATOR_CHAPTER"] == "chain"
        self.trial_root = Path(env["APPDATA"]).parent
        # No physical keyboard events or permanent progress. Use the same
        # chapter scene as a normal trial with an automatic close for QA.
        cmd[1:1] = ["--position", "20000,20000", "--audio-driver", "Dummy", "--max-fps", "60",
                    "--rendering-method", "gl_compatibility", "--quit-after", "1800"]
        super()._play(cmd, env, marker, trial=trial)


def exercise(browser, server):
    page = browser.new_page(viewport={"width": 1280, "height": 800})
    errors = []
    page.on("pageerror", lambda error: errors.append(str(error)))
    page.goto("http://" + server.address + "/")
    page.locator("nav button").filter(has_text="frost_bell").click()
    choice = page.locator(".trialButton").nth(1)
    choice.click()
    expect(page.locator("#trialChapter")).to_contain_text("末笔的钩")
    page.locator("#trial .cancel").click()
    assert server.app.trial_root is None
    choice.click()
    page.locator("#trialStart").click()
    expect(page.locator("#status")).to_have_text("章节试玩 · 运行中", timeout=180000)
    expect(page.locator("#play")).to_be_disabled()
    root = server.app.trial_root
    assert root and root.parent == server.app.repo / "tests/.runtime_saves"
    assert (root / "frost_bell/slot_1.json").is_file()
    expect(page.locator("#status")).to_have_text("章节试玩 · 完成", timeout=120000)
    expect(page.locator("#play")).to_be_enabled()
    assert not root.exists()
    log = server.app.status()["log"]
    assert "CONTENT CAMPAIGN LOADED: frost_bell/chain " in log and "ERROR:" not in log, log
    assert not errors, errors
    print("CREATOR TRIAL BROWSER PASSED: chapter 2, temporary save, cleanup")


def main():
    app = TimedWorkshop(Path(__file__).resolve().parents[2])
    with LocalServer(app) as server, sync_playwright() as playwright:
        thread = threading.Thread(target=server.serve_forever, daemon=True)
        thread.start()
        try:
            browser = playwright.chromium.launch(channel="chrome")
            try:
                exercise(browser, server)
            finally:
                browser.close()
        finally:
            server.shutdown()
            thread.join()


if __name__ == "__main__":
    main()
