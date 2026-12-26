#!/usr/bin/env python3
"""Ultra-fast stdlib-only toggle launcher for the resident agy_popup.py daemon."""

from __future__ import annotations

import ctypes
from ctypes import wintypes
import subprocess
import sys
from pathlib import Path

PIPE_PATH = r"\\.\pipe\yasb_agy_usage_popup_v1"
ASFW_ANY = 0xFFFFFFFF


def _allow_foreground() -> None:
    try:
        fn = ctypes.windll.user32.AllowSetForegroundWindow
        fn.argtypes = [wintypes.DWORD]
        fn.restype = wintypes.BOOL
        fn(ASFW_ANY)
    except Exception:
        pass


def main() -> None:
    _allow_foreground()
    try:
        with open(PIPE_PATH, "wb", buffering=0) as pipe:
            pipe.write(b"TOGGLE")
        return
    except OSError:
        pass

    # Daemon isn't running yet: launch it (starts resident and opens immediately)
    popup_script = Path(__file__).with_name("agy_popup.py")
    pythonw = Path(sys.executable).with_name("pythonw.exe")
    exe = str(pythonw if pythonw.is_file() else sys.executable)
    flags = getattr(subprocess, "CREATE_NO_WINDOW", 0) | getattr(subprocess, "DETACHED_PROCESS", 0)
    subprocess.Popen([exe, str(popup_script)], creationflags=flags)


if __name__ == "__main__":
    main()
