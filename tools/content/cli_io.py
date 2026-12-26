"""Shared text output contract for the content tool command-line entrypoints."""
from __future__ import annotations

import sys


def configure_cli_streams() -> None:
    """Use UTF-8 for redirected stdout/stderr; preserve real terminal encoding.

    Python on Windows may otherwise write CP936/another ANSI code page when
    stdout or stderr is a pipe, even if a subprocess consumer decodes UTF-8.
    Configure the CLI at its entrypoint rather than importing side effects or
    requiring the caller to set PYTHONUTF8/PYTHONIOENCODING. Backslash-escaping
    unrepresentable characters keeps diagnostics safe even on legacy consoles.
    """
    for stream in (sys.stdout, sys.stderr):
        if stream is None or not hasattr(stream, "reconfigure"):
            continue
        if stream.isatty():
            stream.reconfigure(errors="backslashreplace")
        else:
            stream.reconfigure(encoding="utf-8", errors="backslashreplace")
