#!/usr/bin/env python3
"""Validate, compile, and launch the independent Lost content campaign title."""
from __future__ import annotations

import argparse
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tempfile

if __package__:
    from . import media
    from .build import compile_pack, BuildError
    from .validate import validate_pack, InputError, ID_RE, _path_parts
    from .preview import _isolated_env, _print_stream
else:
    import media
    from build import compile_pack, BuildError
    from validate import validate_pack, InputError, ID_RE, _path_parts
    from preview import _isolated_env, _print_stream

SCENE = "res://scene/content/content_campaign.tscn"
RUNTIME_ROOT = Path("content_runtime")


def prepare(pack: Path, repo: Path) -> str:
    capture = {}
    issues = validate_pack(pack, repo, capture=capture)
    if issues:
        raise BuildError("\n".join(f"{i.code} {i.file}#{i.path or '/'}: {i.message}" for i in issues))
    manifest = capture["manifest"]
    pack_id = manifest["id"]
    if not ID_RE.fullmatch(pack_id) or not manifest.get("campaign"):
        raise InputError("pack must declare an ordered campaign; single chapter preview still uses preview.py")
    _path_parts(pack_id)
    output, _, _ = compile_pack(pack, repo, runtime=True)
    if output != repo / RUNTIME_ROOT / pack_id:
        raise BuildError("pack changed during campaign compilation")
    check_output, _, _ = compile_pack(pack, repo, check=True, runtime=True)
    if output != check_output or not (output / "campaign.json").is_file():
        raise BuildError("compiled campaign identity changed during build")
    return pack_id


def command(godot: str, repo: Path, pack_id: str, *, smoke_frames: int | None = None, presentation=False) -> list[str]:
    exe = shutil.which(godot)
    if not exe:
        raise InputError(f"Godot executable not found: {godot!r}")
    if not ID_RE.fullmatch(pack_id):
        raise InputError("invalid compiled campaign pack id")
    _path_parts(pack_id)
    scene = media.SCENE if presentation else SCENE
    if not (repo / scene.removeprefix("res://")).is_file():
        raise BuildError("content campaign scene is not installed")
    cmd = [str(Path(exe).absolute()), "--path", str(repo)]
    if smoke_frames is not None:
        if not 1 <= smoke_frames <= 10000:
            raise InputError("smoke frames must be between 1 and 10000")
        # The title now verifies dependencies in a worker. A global
        # --quit-after counter may expire before it is ready on a slow
        # disk. The scene exits after N verified-title frames; the
        # subprocess timeout still bounds a stuck or failed startup.
        cmd.append("--headless")
    cmd += [scene, "--", f"--content-pack={pack_id}"]
    if smoke_frames is not None:
        cmd.append(f"--content-smoke-frames={smoke_frames}")
    return cmd


def smoke_ok(result, pack_id: str) -> bool:
    output = result.stdout + "\n" + result.stderr
    marker = rf"^CONTENT CAMPAIGN TITLE: {re.escape(pack_id)}$"
    errors = [line for line in output.splitlines()
              if ("SCRIPT ERROR" in line or line.startswith("ERROR:"))
              and not re.fullmatch(r"ERROR: [0-9]+ resources? still in use at exit(?: \(run with --verbose for details\))?\.", line)]
    return result.returncode == 0 and bool(re.search(marker, output, re.MULTILINE)) and not errors


def main(argv=None) -> int:
    repo = Path(__file__).resolve().parents[2]
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("pack", type=Path)
    parser.add_argument("--godot", default="godot", help="Godot 4.8 executable path or name")
    parser.add_argument("--check-only", action="store_true", help="validate/build/check without launching Godot")
    parser.add_argument("--smoke-frames", type=int, metavar="N",
                        help="bounded headless title load using isolated temporary user data")
    args = parser.parse_args(argv)
    if args.smoke_frames is not None and not 1 <= args.smoke_frames <= 10000:
        parser.error("--smoke-frames must be between 1 and 10000")
    try:
        pack_id = prepare(args.pack, repo)
        with media.staged(args.pack, repo, pack_id) as bundle:
            print(f"CONTENT CAMPAIGN READY: {pack_id}", flush=True)
            if args.check_only:
                return 0
            cmd = command(args.godot, repo, pack_id, smoke_frames=args.smoke_frames, presentation=bool(bundle))
            if args.smoke_frames is None:
                return subprocess.run(cmd, cwd=repo, env=media.environment(bundle), check=False).returncode
            with tempfile.TemporaryDirectory(prefix="lost-campaign-smoke-") as temp:
                result = subprocess.run(cmd, cwd=repo, env=media.environment(bundle, _isolated_env(Path(temp))),
                                        capture_output=True, text=True, encoding="utf-8",
                                        errors="replace", timeout=120, check=False)
        _print_stream(result.stdout, sys.stdout)
        _print_stream(result.stderr, sys.stderr)
        if not smoke_ok(result, pack_id):
            raise BuildError("campaign title smoke did not reach verified native title")
        return 0
    except (BuildError, InputError, OSError, ValueError, subprocess.TimeoutExpired) as exc:
        _print_stream(f"CONTENT CAMPAIGN FAILED: {exc}\n", sys.stderr)
        return 1


if __name__ == "__main__":
    if __package__:
        from .cli_io import configure_cli_streams
    else:
        from cli_io import configure_cli_streams

    configure_cli_streams()
    raise SystemExit(main())
