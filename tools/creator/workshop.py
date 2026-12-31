"""Local creator workflows shared by the web UI and automated tests."""
from __future__ import annotations

import contextlib
import os
from pathlib import Path
import re
import secrets
import shutil
import subprocess
import sys
import tempfile
import threading
import time

from tools.content import campaign, media
from tools.content.new import create_pack
from tools.creator.sources import duplicate_campaign
from tools.content.preview import _isolated_env
from tools.content.validate import ID_RE, _read_json, _safe_file, validate_pack

PROCESSES = dict(encoding="utf-8", errors="replace", stdout=subprocess.PIPE,
                 stderr=subprocess.STDOUT, creationflags=getattr(subprocess, "CREATE_NO_WINDOW", 0))
SMOKE = "res://tests/content/test_creator_smoke.tscn"
TRIAL = "res://addons/lost_creator/chapter_preview.tscn"


def directory(path):
    return path.is_dir() and not path.is_symlink() and not getattr(path.lstat(), "st_file_attributes", 0) & 0x400


def metadata(pack):
    info = dict(folder=pack.name, name=pack.name, id="", chapters=[], characters=0, skills=0)
    try:
        doc = _read_json(_safe_file(pack, "manifest.json", suffix=".json"))
        if not isinstance(doc, dict) or not isinstance(doc.get("id"), str) or not ID_RE.fullmatch(doc["id"]):
            raise ValueError("manifest.json 缺少合法的战役 ID")
        info["id"] = doc["id"]
        if isinstance(doc.get("name"), str):
            info["name"] = doc["name"]
        if "campaign" not in doc:
            info["template"] = True
            return info
        data = doc["content"]
        for key in ("characters", "skills"):
            info[key] = len(data[key])
        chapters = {}
        for filename in data["chapters"]:
            chapter = _read_json(_safe_file(pack, filename, suffix=".json", prefix=("chapters",)))
            chapters[chapter["id"]] = dict(id=chapter["id"], name=chapter["name"], goal=chapter["objectives"]["victory"])
        info["chapters"] = [chapters[key] for key in doc["campaign"]["chapters"]]
    except (ValueError, OSError, KeyError, AttributeError, TypeError) as exc:
        info["warning"] = f"无法读取完整信息，请运行测试查看详情。{exc}"
    return info


def find_engine(repo):
    configured = os.environ.get("GODOT4")
    if configured:
        return shutil.which(configured) or ""
    paths = [shutil.which(name) for name in ("godot4", "godot")]
    if sys.platform == "win32":
        for drive in dict.fromkeys([repo.anchor, Path.home().anchor]):
            base = Path(drive) / "Godot"
            for pattern in ("Godot*4.8*/*console.exe", "Godot*4.8*/Godot*.exe", "Godot*4.8*.exe"):
                paths.extend(str(p) for p in sorted(base.glob(pattern)) if p.is_file())
    return next(filter(None, paths), "")


@contextlib.contextmanager
def isolated_session(repo, pack_id, bundle, chapter=""):
    """Keep the slot and OS user paths alive only for this child process."""
    with tempfile.TemporaryDirectory(prefix="p8_", dir=repo / "tests/.runtime_saves") as temp:
        env = media.environment(bundle, _isolated_env(Path(temp)))
        env.update(LOST_CREATOR_SLOT=Path(temp).name, LOST_CREATOR_PACK=pack_id, LOST_CREATOR_CHAPTER=chapter)
        yield env


def smoke(repo, engine, pack_id, bundle="", *, chapter=""):
    with isolated_session(repo, pack_id, bundle, chapter) as env:
        result = subprocess.run([engine, "--headless", "--path", str(repo), "--fixed-fps", "60",
                                 "--quit-after", "60000", SMOKE], cwd=repo, env=env,
                                timeout=240, **PROCESSES)
    # Require both the engine's title marker and the final restore assertion.
    result.stderr = ""
    if (not campaign.smoke_ok(result, pack_id) or f"CREATOR SMOKE PASSED: {pack_id}" not in result.stdout.splitlines()
            or (bundle and f"CONTENT MEDIA READY: {pack_id}" not in result.stdout.splitlines())):
        name = chapter or "首章"
        raise RuntimeError(f"{name} 测试未通过。请检查是否能进入玩家回合并保存。\n" + result.stdout[-12000:])
    return result.stdout


@contextlib.contextmanager
def exclusive(repo):
    # Two separate double clicks can create two services. Serialize writes and
    # keep compiled resources stable while a launched game is using them.
    scratch = repo / "tests/.runtime_saves"
    scratch.mkdir(parents=True, exist_ok=True)
    if not directory(scratch):
        raise ValueError("测试目录不能是链接")
    with (scratch / "creator.lock").open("a+b") as lock:
        try:
            if os.name == "nt":
                import msvcrt
                lock.seek(0)
                msvcrt.locking(lock.fileno(), msvcrt.LK_NBLCK, 1)
            else:
                import fcntl
                fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
        except OSError as exc:
            raise ValueError("另一窗口正在创建、测试或游戏中，请先结束该任务。") from exc
        yield


class Workshop:
    def __init__(self, repo):
        self.repo = repo
        self.root = repo / "examples/content"
        self.authoring_only = (repo / "AUTHORING_ONLY").is_file()
        self.engine = "" if self.authoring_only else find_engine(repo)
        self.lock = threading.Lock()
        self.job = {}

    def library(self, include_templates=False):
        if not directory(self.root):
            raise ValueError("找不到 examples/content 创作目录")
        packs = [metadata(p) for p in sorted(self.root.iterdir())
                 if not p.name.startswith(".") and directory(p) and (p / "manifest.json").exists()]
        return [p for p in packs if include_templates or not p.get("template")]

    def source(self, folder):
        if not any(p["folder"] == folder for p in self.library()):
            raise ValueError("找不到所选战役，请刷新列表。")
        return self.root / folder

    def create(self, title, key, *, copy_from=None):
        key = key or "campaign_" + secrets.token_hex(4)
        if not ID_RE.fullmatch(key):
            raise ValueError("ID 须以小写英文字母开头，仅使用小写字母、数字和下划线，最多 64 位，避开系统保留名。")
        if not 1 <= len(title.strip()) <= 120 or any(not c.isprintable() and c != "　" for c in title):
            raise ValueError("请输入 1 到 120 个可见字符作为战役名称。")
        if any(key in (p["folder"], p["id"]) for p in self.library(True)) or (self.repo / "content_runtime" / key).exists():
            raise ValueError("这个 ID 已存在，请换一个或留空自动生成。")
        if copy_from is not None:
            return duplicate_campaign(self.repo, self.source(copy_from), key, title.strip())
        return create_pack(self.repo, self.root, key, title.strip())

    def status(self):
        with self.lock:
            return self.job.copy()

    def update(self, **changes):
        with self.lock:
            self.job.update(changes)

    def start(self, op, folder="", title="", key="", chapter=""):
        if self.authoring_only and op in {"play", "trial"}:
            raise ValueError("独立创作版不含游戏引擎，请在完整工程试玩。")
        if op not in {"play", "test", "create", "trial", "clone"}:
            raise ValueError("未知操作")
        if op == "trial" and not ID_RE.fullmatch(chapter):
            raise ValueError("请选择要试玩的章节。")
        if op != "trial" and chapter:
            raise ValueError("只有临时试玩可以指定章节。")
        with self.lock:
            if self.job.get("running"):
                raise ValueError("请等待当前任务结束或退出游戏。")
            self.job = dict(op=op, folder=folder, chapter=chapter, running=True, stage=0, log="", start=time.time())
        threading.Thread(target=self._run, args=(op, folder, title, key, chapter), daemon=True).start()

    def _run(self, op, folder, title, key, chapter=""):
        try:
            with exclusive(self.repo):
                if op in {"create", "clone"}:
                    new = self.create(title, key, copy_from=folder if op == "clone" else None)
                    self.update(folder=new.name, log=f"已创建 {new}")
                elif self.authoring_only:
                    issues = validate_pack(self.source(folder), self.repo)
                    if issues:
                        raise ValueError("\n".join(f"{i.code} {i.file}#{i.path or '/'}: {i.message}" for i in issues))
                    self.update(log="内容校验通过。独立创作版未运行 Godot、战斗或存读档。")
                else:
                    self._launch(op, folder, chapter)
            self.update(ok=True, running=False, end=time.time())
        except Exception as exc:
            self.update(ok=False, running=False, live=False, end=time.time(),
                        error=str(exc)[:16000] or type(exc).__name__)

    def _ensure_imported(self):
        # Godot creates both imported/ and the script class cache *before* it
        # processes thousands of textures. Remember an interrupted Creator run
        # even if this was an incremental import with an older UID cache.
        cache = self.repo / ".godot"
        pending = self.repo / "tests/.runtime_saves/creator-import.pending"

        def ready():
            return ((cache / "global_script_class_cache.cfg").is_file() and
                    (cache / "uid_cache.bin").is_file() and (cache / "imported").is_dir())

        fresh = not ready()
        if not pending.exists() and not fresh:
            return
        self.update(detail="正在继续导入项目资源" if pending.exists() else "正在导入项目资源",
                    importing=True)
        if not pending.exists():
            pending.touch(exist_ok=False)
        for attempt in range(2):
            try:
                result = subprocess.run([self.engine, "--headless", "--path", str(self.repo), "--import"],
                                        cwd=self.repo, timeout=1200, **PROCESSES)
            except subprocess.TimeoutExpired as exc:
                raise RuntimeError("资源导入超过 20 分钟。请确认 Godot 已退出，再重试以继续导入。") from exc
            # A clean checkout can report preload errors before processing
            # assets. Require a separate clean import before running the game.
            output = re.sub(r"\x1b\[[0-9;]*m", "", result.stdout)
            error = re.search(r"^(?:SCRIPT ERROR|ERROR):", output, re.MULTILINE)
            if not result.returncode and ready() and not error:
                pending.unlink()
                return
            details = output[error.start():error.start() + 8000] if error else output[-8000:]
            if attempt or not fresh or not ready() or result.returncode or not error:
                raise RuntimeError("资源导入未完成。请检查日志后重试，工坊会继续导入。\n" + details)
            self.update(detail="缓存已生成，正在重新检查首次导入的错误",
                        log=self.status().get("log", "") + "首次导入异常，自动复查一次。\n" + details[:1200] + "\n")

    def _launch(self, op, folder, chapter=""):
        source = self.source(folder)
        info = metadata(source)
        key = info["id"]
        if op == "trial" and chapter not in [c["id"] for c in info["chapters"]]:
            raise ValueError("找不到试玩章节，请刷新战役列表。")
        if key and any(p["folder"] != folder and p["id"] == key for p in self.library(True)):
            raise ValueError("战役 ID 重复，会共用存档。请修改 manifest.json 的 id。")
        pack_id = campaign.prepare(source, self.repo)
        self.update(stage=1, log=f"已校验并复核 content_runtime/{pack_id}\n")
        if not self.engine:
            raise ValueError("未找到 Godot 4.8。请在左下角选择引擎后重试。")
        version = subprocess.run([self.engine, "--version"], cwd=self.repo, timeout=15, **PROCESSES)
        if version.returncode or not version.stdout.strip().startswith("4.8."):
            raise ValueError("请选择 Godot 4.8 可执行文件。\n" + version.stdout[:200])
        self._ensure_imported()
        self.update(stage=2, importing=False, detail="", log=self.status()["log"] + version.stdout)
        with media.staged(source, self.repo, pack_id) as bundle:
            if op == "trial":
                if not (self.repo / TRIAL.removeprefix("res://")).is_file():
                    raise ValueError("缺少工坊章节试玩场景。")
                with isolated_session(self.repo, pack_id, bundle, chapter) as env:
                    cmd = [self.engine, "--path", str(self.repo), TRIAL]
                    self._play(cmd, env, f"CONTENT CAMPAIGN LOADED: {pack_id}/{chapter} ", trial=True)
                self.update(detail="临时试玩已结束，进度已清除。")
            else:
                self._run_engine(op, pack_id, bundle)

    def _run_engine(self, op, pack_id, bundle):
        if op == "test":
            self.update(log=self.status()["log"] + smoke(self.repo, self.engine, pack_id, bundle))
            return
        cmd = campaign.command(self.engine, self.repo, pack_id, presentation=bool(bundle))
        self._play(cmd, media.environment(bundle), "CONTENT CAMPAIGN TITLE: " + pack_id)

    def _play(self, cmd, env, marker, *, trial=False):
        cmd[1:1] = ["--resolution", "960x640"]
        detail = "临时试玩中。关闭游戏后清除进度。" if trial else "游戏运行中，退出游戏后可重新测试。"
        with subprocess.Popen(cmd, cwd=self.repo, env=env, **PROCESSES) as child:
            ready = False
            for line in child.stdout:
                if (line.startswith(marker) if trial else line.strip() == marker):
                    ready = True
                    self.update(detail=detail, live=True)
                self.update(log=(self.status()["log"] + line)[-16000:])
            if child.wait() or not ready:
                raise RuntimeError("游戏未正常启动或退出，请查看日志。")
            self.update(detail="", live=False)
