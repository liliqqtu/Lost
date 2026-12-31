"""Double-click launcher for a single-user local Lost workshop."""
from __future__ import annotations

import argparse
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
import json
import os
from pathlib import Path
import secrets
import subprocess
import sys
import threading
import time
from urllib.parse import unquote
import webbrowser

if getattr(sys, "frozen", False):
    REPO = Path(sys.executable).resolve().parents[1]
    WEB = Path(sys._MEIPASS) / "web"
else:
    REPO = Path(__file__).resolve().parents[2]
    WEB = Path(__file__).parent / "web"
    sys.path.insert(0, str(REPO))

from tools.creator.workshop import Workshop
from tools.creator.editor import StaleDraft, edit
from tools.creator import assets
from tools.content.media import MAX_ARCHIVE

STATIC = {"/": ("index.html", "text/html"), "/style.css": ("style.css", "text/css"),
          "/media.css": ("media.css", "text/css"), "/media.js": ("media.js", "text/javascript"),
          "/seize.js": ("seize.js", "text/javascript"),
          "/editor.css": ("editor.css", "text/css"), "/editor.js": ("editor.js", "text/javascript"),
          "/app.js": ("app.js", "text/javascript"), "/ridge.svg": ("ridge.svg", "image/svg+xml")}


def select_engine():
    if os.name != "nt":
        raise ValueError("请将 GODOT4 环境变量设为 Godot 4.8 路径并重启工坊。")
    from tkinter import Tk, filedialog
    window = Tk()
    window.withdraw()
    try:
        window.attributes("-topmost", True)
        return filedialog.askopenfilename(parent=window, title="选择 Godot 4.8（推荐 console.exe）",
                                          filetypes=[("Godot", "*.exe")])
    finally:
        window.destroy()


class Handler(BaseHTTPRequestHandler):
    def log_message(self, *args):
        pass

    def send_body(self, data, mime="application/json", status=200):
        if mime == "application/json":
            data = json.dumps(data, ensure_ascii=True).encode()
        self.send_response(status)
        self.send_header("Content-Type", mime + "; charset=utf-8")
        self.send_header("Content-Length", str(len(data)))
        self.send_header("Cache-Control", "no-store")
        self.send_header("X-Content-Type-Options", "nosniff")
        self.send_header("Content-Security-Policy", "default-src 'self'; img-src 'self' data: blob:; media-src blob:; frame-ancestors 'none'; object-src 'none'; base-uri 'none'")
        self.end_headers()
        self.wfile.write(data)

    def allowed(self):
        return self.headers.get("Host") == self.server.address

    def do_GET(self):
        if not self.allowed() or self.path not in STATIC:
            return self.send_body({}, status=404)
        filename, mime = STATIC[self.path]
        body = (WEB / filename).read_bytes()
        if self.path == "/":
            body = body.replace(b"__TOKEN__", self.server.token.encode())
        self.send_body(body, mime)

    def do_POST(self):
        binary = self.path == "/upload"
        if (not self.allowed() or self.path not in {"/api", "/upload"}
                or self.headers.get("Origin") != "http://" + self.server.address
                or self.headers.get("X-Lost") != self.server.token
                or self.headers.get_content_type() != ("application/octet-stream" if binary else "application/json")):
            return self.send_body({}, status=403)
        try:
            size = int(self.headers.get("Content-Length", "0"))
            if size < 1 or size > (MAX_ARCHIVE if binary else 3 * 1024 * 1024):
                raise ValueError("请求长度有误")
            data = json.loads(unquote(self.headers["X-Upload"]) if binary else self.rfile.read(size))
            if not isinstance(data, dict) or not all(isinstance(x, str) for x in data.values()):
                raise ValueError("请求格式有误")
            self.server.active = time.monotonic()
            if binary:
                if data["action"] not in {"set_media", "import_media"}:
                    raise ValueError("未知上传类型")
                result = assets.update(self.server.app, data, self.rfile.read(size))
            else:
                result = self.dispatch(data)
        except StaleDraft as exc:
            return self.send_body(dict(error=str(exc), code="stale_map"), status=409)
        except Exception as exc:
            return self.send_body(dict(error=str(exc)), status=400)
        if isinstance(result, bytes):
            return self.send_body(result, "application/octet-stream")
        self.send_body(result)

    def dispatch(self, data):
        app = self.server.app
        action = data["action"]
        folder = data.get("folder", "")
        if action == "list":
            return dict(packs=app.library(), engine=app.engine, root=str(app.repo), job=app.status(),
                        authoring_only=app.authoring_only)
        if action == "status":
            return app.status()
        if action in {"media", "get_media", "reset_media", "export_media"}:
            return assets.update(app, data)
        if action in {"map", "save_map", "merge_map", "read_dialogue"}:
            return edit(app, data)
        if action == "open":
            path = app.source(folder)
            if os.name == "nt":
                os.startfile(path)
            else:
                subprocess.Popen(["open" if sys.platform == "darwin" else "xdg-open", str(path)])
        elif action == "engine":
            if app.authoring_only:
                raise ValueError("独立创作版不需要选择引擎。")
            with self.server.dialog:
                if app.status().get("running"):
                    raise ValueError("请先结束当前任务")
                choice = select_engine()
                if choice:
                    path = Path(choice)
                    console = path.with_name(path.stem + "_console.exe")
                    app.engine = str(console if console.is_file() else path)
        else:
            app.start(action, folder, data.get("title", ""), data.get("key", ""), data.get("chapter", ""))
        return {}


class LocalServer(ThreadingHTTPServer):
    def __init__(self, app):
        super().__init__(("127.0.0.1", 0), Handler)
        self.app = app
        self.address = f"127.0.0.1:{self.server_port}"
        self.token = secrets.token_hex(24)
        self.active = time.monotonic()
        self.dialog = threading.Lock()
        self.timeout = 2


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--no-browser", action="store_true")
    args = parser.parse_args()
    if not (REPO / "project.godot").exists() and not (REPO / "AUTHORING_ONLY").is_file():
        raise ValueError("请从 Lost 项目根目录启动，打包版应放在 game 文件夹中。")
    with LocalServer(Workshop(REPO)) as server:
        url = f"http://{server.address}/"
        if sys.stdout:
            print(url, flush=True)
        if not args.no_browser and not webbrowser.open(url):
            from tkinter import messagebox
            messagebox.showinfo("Lost", f"请在浏览器打开 {url}")
        while True:
            server.handle_request()
            if time.monotonic() - server.active > 180 and not server.dialog.locked() and not server.app.status().get("running"):
                break


if __name__ == "__main__":
    main()
