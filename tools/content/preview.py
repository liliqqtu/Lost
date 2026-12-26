#!/usr/bin/env python3
"""Validate and compile one authoring pack, then launch an isolated Godot preview.

Only validated pack and chapter IDs cross the Python/Godot boundary. This
launches the test-only scene in a separate process with temporary user data;
the existing campaign and the player's save slots are never opened.
"""
from __future__ import annotations

import argparse
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tempfile

if __package__:
    from .build import BuildError, OUTPUT_PREFIX, compile_pack
    from .validate import ID_RE, InputError, _path_parts, validate_pack
else:
    from build import BuildError, OUTPUT_PREFIX, compile_pack
    from validate import ID_RE, InputError, _path_parts, validate_pack


P3_SCENE = "res://tests/content/content_experiment_level.tscn"
P4_SCENE = "res://tests/content/content_event_experiment_level.tscn"


def _portable_id(value: str) -> str:
    if not ID_RE.fullmatch(value):
        raise InputError("pack and chapter IDs must be portable lower-case IDs (Windows device names forbidden)")
    _path_parts(value)
    return value


def _require_rout_preview(objective: dict) -> None:
    # The isolated P3/P4 scenes, unlike the campaign runtime, intentionally
    # have no survive/seize lifecycle. Do not report READY for such chapters,
    # including when --check-only or --no-events avoids actual assembly.
    if objective != {"victory": "rout", "defeat": "loss_all_players"}:
        raise BuildError(
            f"single-chapter preview does not support {objective.get('victory', 'unknown')!r}; "
            "preview.py supports only 'rout'. Declare an ordered manifest campaign and use campaign.py."
        )


def prepare_preview(pack_dir: Path, chapter: str, repo_root: Path) -> str:
    """Validate the selection, build and verify byte-for-byte; return pack ID."""
    chapter = _portable_id(chapter)
    capture = {}
    issues = validate_pack(pack_dir, repo_root, capture=capture)
    if issues:
        raise BuildError("\n".join(
            f"{i.code} {i.file}#{i.path or '/'}: {i.message}" for i in issues
        ))
    pack_id = _portable_id(capture["manifest"]["id"])
    if chapter not in capture["registry"]["chapters"]:
        available = ", ".join(sorted(capture["registry"]["chapters"])) or "(none)"
        raise InputError(f"unknown chapter {chapter!r}; available: {available}")
    _require_rout_preview(capture["registry"]["chapters"][chapter]["objectives"])
    output, _, _ = compile_pack(pack_dir, repo_root)
    if output != repo_root / OUTPUT_PREFIX / pack_id:
        raise BuildError("pack changed during preview setup; retry after saving your changes")
    checked_output, _, _ = compile_pack(pack_dir, repo_root, check=True)
    descriptor = output / "chapters" / f"{chapter}.json"
    if checked_output != output or not descriptor.is_file():
        raise BuildError("selected chapter changed during preview setup")
    # Compile/check re-read source data. Recheck the verified descriptor so an
    # intervening author edit from rout to another objective cannot slip by.
    try:
        compiled = json.loads(descriptor.read_text(encoding="utf-8"))
        objective = compiled["objectives"]
        if not isinstance(objective, dict):
            raise ValueError("invalid compiled objective")
    except (OSError, ValueError, KeyError, TypeError) as exc:
        raise BuildError(f"selected chapter descriptor changed during preview setup: {exc}") from exc
    _require_rout_preview(objective)
    return pack_id


def _godot_command(executable: str, repo_root: Path, pack_id: str, chapter: str,
                   *, with_events: bool, headless: bool = False,
                   quit_after: int | None = None) -> list[str]:
    resolved = shutil.which(executable)
    if not resolved:
        raise InputError(f"Godot executable not found or not executable: {executable!r}")
    scene = P4_SCENE if with_events else P3_SCENE
    if not (repo_root / scene.removeprefix("res://")).is_file():
        raise BuildError("event preview not available; try --no-events")
    command = [str(Path(resolved).absolute()), "--path", str(repo_root)]
    if headless:
        command.append("--headless")
    if quit_after is not None:
        command.extend(["--quit-after", str(quit_after)])
    return command + [scene, "--", f"--content-pack={pack_id}", f"--content-chapter={chapter}"]


def _isolated_env(root: Path) -> dict[str, str]:
    """Give Godot a fresh OS user-data/config/cache location."""
    environment = os.environ.copy()
    for key, name in (
        ("XDG_DATA_HOME", "data"), ("XDG_CONFIG_HOME", "config"),
        ("XDG_CACHE_HOME", "cache"), ("APPDATA", "appdata"),
        ("LOCALAPPDATA", "localappdata"),
    ):
        path = root / name
        path.mkdir()
        environment[key] = str(path)
    # macOS uses HOME/Library for Godot's application data.
    if sys.platform == "darwin":
        home = root / "home"
        home.mkdir()
        environment["HOME"] = str(home)
    return environment


def _print_stream(text: str, stream) -> None:
    # Avoid a second error from a non-UTF-8 terminal on Windows.
    encoding = stream.encoding
    if encoding:
        text = text.encode(encoding, errors="backslashreplace").decode(encoding)
    print(text, file=stream, end="")


def _headless_ok(result, pack_id: str, chapter: str) -> bool:
    # Engine exit-by-frame is not an acceptance marker. Require successful
    # native scene assembly and no unexpected engine errors. Forced exit
    # while a dialogue is active may emit the known resource cleanup error.
    marker = rf"^CONTENT PREVIEW LOADED: {re.escape(pack_id)}/{re.escape(chapter)} [1-9][0-9]*x[1-9][0-9]* visible=[1-9][0-9]*$"
    output = result.stdout + "\n" + result.stderr
    errors = [line for line in output.splitlines()
              if ("SCRIPT ERROR" in line or line.startswith("ERROR:"))
              and not re.fullmatch(r"ERROR: [0-9]+ resources? still in use at exit(?: \(run with --verbose for details\))?\.", line)]
    return result.returncode == 0 and re.search(marker, output, re.MULTILINE) is not None and not errors


def main(argv=None) -> int:
    repo_root = Path(__file__).resolve().parents[2]
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("pack", type=Path, help="authoring pack directory")
    parser.add_argument("chapter", help="chapter ID registered in the pack")
    parser.add_argument("--godot", required=True, help="Godot 4.8 executable name or path")
    parser.add_argument("--no-events", action="store_true", help="use the P3 visible-only rout preview")
    parser.add_argument("--headless", action="store_true", help="run without a visible window (smoke check)")
    parser.add_argument("--quit-after", type=int, metavar="FRAMES",
                        help="exit after this many frames (requires --headless)")
    parser.add_argument("--check-only", action="store_true", help="validate, build, and check without launching Godot")
    args = parser.parse_args(argv)
    if args.quit_after is not None and (not args.headless or args.quit_after < 1):
        parser.error("--quit-after requires --headless and a positive frame count")
    if args.headless and args.quit_after is None and not args.check_only:
        parser.error("--headless requires --quit-after for bounded execution")
    try:
        pack_id = prepare_preview(args.pack, args.chapter, repo_root)
        command = _godot_command(args.godot, repo_root, pack_id, args.chapter,
                                 with_events=not args.no_events, headless=args.headless,
                                 quit_after=args.quit_after)
        print(f"CONTENT PREVIEW READY: {pack_id}/{args.chapter}", flush=True)
        if args.check_only:
            return 0
        with tempfile.TemporaryDirectory(prefix="lost-content-preview-") as temporary:
            environment = _isolated_env(Path(temporary))
            if args.headless:
                result = subprocess.run(command, check=False, cwd=repo_root,
                                        env=environment, capture_output=True,
                                        text=True, encoding="utf-8", errors="replace", timeout=120)
                _print_stream(result.stdout, sys.stdout)
                _print_stream(result.stderr, sys.stderr)
                if not _headless_ok(result, pack_id, args.chapter):
                    raise BuildError("headless preview did not reach verified native assembly or reported a runtime error")
            else:
                result = subprocess.run(command, check=False, cwd=repo_root, env=environment)
        return result.returncode
    except (BuildError, InputError, OSError, UnicodeError, subprocess.TimeoutExpired) as exc:
        _print_stream(f"CONTENT PREVIEW FAILED: {exc}\n", sys.stderr)
        return 1


if __name__ == "__main__":
    if __package__:
        from .cli_io import configure_cli_streams
    else:
        from cli_io import configure_cli_streams

    configure_cli_streams()
    raise SystemExit(main())
