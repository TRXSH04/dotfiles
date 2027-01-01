#!/usr/bin/env python3
"""Live searchable PyQt6 keybind cheatsheet HUD (resident IPC daemon)."""

from __future__ import annotations

import ctypes
from ctypes import wintypes
import json
import re
import sys
import time
from pathlib import Path

SOCKET_NAME = "yasb_keybinds_hud_v1"
MUTEX_NAME = "Local\\YASB_KEYBINDS_HUD_MUTEX"
BAR_HEIGHT = 32
POPUP_WIDTH = 560
POPUP_HEIGHT = 500


def normalize_shortcut(shortcut: str) -> str:
    """Normalize a hotkey string (e.g. 'Ctrl + Alt + G' -> 'alt+ctrl+g')."""
    s = shortcut.strip().lower()
    s = s.replace("oem_2", "/").replace("slash", "/")
    s = s.replace("spacebar", "space").replace("escape", "esc")
    s = s.replace("control", "ctrl")
    parts = [p.strip() for p in re.split(r"\+", s) if p.strip()]
    if not parts:
        return s
    mods = {"alt", "ctrl", "shift", "win", "meta", "super"}
    found_mods = sorted(p for p in parts if p in mods)
    keys = [p for p in parts if p not in mods]
    return "+".join(found_mods + keys)


def _split_yaml_list(raw: str) -> list[str]:
    """Parse a simple inline YAML list like ['a', 'b'] without PyYAML."""
    inner = raw.strip()
    if inner.startswith("[") and inner.endswith("]"):
        inner = inner[1:-1]
    items: list[str] = []
    for match in re.finditer(r"""(?:'([^']*)'|"([^"]*)"|([^,]+))""", inner):
        val = (match.group(1) or match.group(2) or match.group(3) or "").strip()
        if val:
            items.append(val)
    return items


def parse_glazewm_keybindings(text: str) -> list[dict]:
    """Extract GlazeWM keybindings and binding_modes without PyYAML."""
    entries: list[dict] = []
    lines = text.splitlines()
    section = ""
    mode_name = ""
    pending_comment = ""
    pending_commands: list[str] = []

    for raw in lines:
        stripped = raw.strip()
        if not stripped:
            pending_comment = ""
            continue
        if stripped.startswith("#"):
            pending_comment = stripped.lstrip("#").strip()
            continue

        indent = len(raw) - len(raw.lstrip(" "))
        if indent == 0 and re.match(r"^[a-zA-Z_]+:", stripped):
            section = stripped.split(":", 1)[0].strip()
            mode_name = ""
            pending_commands = []
            pending_comment = ""
            continue

        if section == "binding_modes":
            m_mode = re.match(r"^\s*-\s*name:\s*['\"]?([^'\"]+)['\"]?", raw)
            if m_mode:
                mode_name = m_mode.group(1).strip()
                pending_comment = ""
                pending_commands = []
                continue

        if section in ("keybindings", "binding_modes"):
            m_cmd = re.match(r"^\s*-\s*commands:\s*(\[[^\]]*\])", raw)
            if m_cmd:
                pending_commands = _split_yaml_list(m_cmd.group(1))
                continue
            m_bind = re.match(r"^\s*bindings:\s*(\[[^\]]*\])", raw)
            if m_bind and pending_commands:
                bindings = _split_yaml_list(m_bind.group(1))
                cmd_text = ", ".join(pending_commands)
                desc = pending_comment or cmd_text
                app_label = f"GlazeWM ({mode_name})" if mode_name else "GlazeWM"
                scope = "GlazeWM" if not mode_name else f"GlazeWM:{mode_name}"
                entries.append(
                    {
                        "app": "GlazeWM",
                        "scope": scope,
                        "keys": bindings,
                        "desc": desc if not mode_name else f"[{mode_name}] {desc}",
                        "cmd": cmd_text,
                        "source": app_label,
                    }
                )
                pending_commands = []
                pending_comment = ""
    return entries


def parse_yasb_keybindings(text: str) -> list[dict]:
    """Extract YASB widget keybindings without PyYAML."""
    entries: list[dict] = []
    cur_keys = ""
    for raw in text.splitlines():
        stripped = raw.strip()
        m_keys = re.match(r"""^-\s*keys:\s*['"]?([^'"]+)['"]?$""", stripped)
        if m_keys:
            cur_keys = m_keys.group(1).strip()
            continue
        m_act = re.match(r"""^action:\s*['"]?([^'"]+)['"]?$""", stripped)
        if m_act and cur_keys:
            action = m_act.group(1).strip()
            desc = action.replace("_", " ").title()
            entries.append(
                {
                    "app": "YASB",
                    "scope": "YASB",
                    "keys": [cur_keys],
                    "desc": desc,
                    "cmd": action,
                    "source": "YASB",
                }
            )
            cur_keys = ""
    return entries


def parse_flow_keybindings(data: dict) -> list[dict]:
    """Extract key Flow Launcher shortcuts from Settings.json."""
    mapping = (
        ("Hotkey", "Open Flow Launcher"),
        ("DialogJumpHotkey", "Dialog Jump"),
        ("PreviewHotkey", "Preview Result"),
        ("SettingWindowHotkey", "Open Flow Settings"),
        ("OpenContextMenuHotkey", "Result Context Menu"),
        ("OpenHistoryHotkey", "Search History"),
    )
    entries: list[dict] = []
    for field, desc in mapping:
        val = str(data.get(field) or "").strip()
        if not val:
            continue
        # Only main Hotkey & DialogJumpHotkey are global OS hotkeys
        scope = "Flow" if field in ("Hotkey", "DialogJumpHotkey") else "Flow:local"
        entries.append(
            {
                "app": "Flow",
                "scope": scope,
                "keys": [val],
                "desc": desc,
                "cmd": field,
                "source": "Flow Launcher",
            }
        )
    return entries


def parse_wt_keybindings(data: dict) -> list[dict]:
    """Extract Windows Terminal keybindings from settings.json."""
    entries: list[dict] = []
    for item in data.get("keybindings", []):
        if not isinstance(item, dict):
            continue
        keys = str(item.get("keys") or "").strip()
        action_id = item.get("id")
        if isinstance(action_id, dict):
            cmd = str(action_id.get("action") or "action")
        else:
            cmd = str(action_id or "")
        if not keys or not cmd:
            continue
        desc = cmd.replace("Terminal.", "").replace("User.", "")
        entries.append(
            {
                "app": "Terminal",
                "scope": "Terminal:local",
                "keys": [keys],
                "desc": desc,
                "cmd": cmd,
                "source": "Windows Terminal",
            }
        )
    return entries


def detect_collisions(entries: list[dict]) -> set[str]:
    """Return normalized shortcuts bound in more than one global/distinct app scope."""
    seen: dict[str, set[str]] = {}
    for ent in entries:
        scope = ent.get("scope", ent.get("app", ""))
        # Skip sub-modes and app-local shortcuts like Ctrl+C / Ctrl+V
        if ":" in scope:
            continue
        for key in ent.get("keys", []):
            norm = normalize_shortcut(key)
            if not norm:
                continue
            seen.setdefault(norm, set()).add(ent.get("app", ""))
    return {k for k, apps in seen.items() if len(apps) > 1}


def load_live_keybindings(home: Path | None = None) -> list[dict]:
    """Load keybindings from the current user's live config files."""
    base = home or Path.home()
    entries: list[dict] = []

    glaze_path = base / ".glzr" / "glazewm" / "config.yaml"
    if glaze_path.is_file():
        entries.extend(parse_glazewm_keybindings(glaze_path.read_text(encoding="utf-8", errors="ignore")))

    yasb_path = base / ".config" / "yasb" / "config.yaml"
    if yasb_path.is_file():
        entries.extend(parse_yasb_keybindings(yasb_path.read_text(encoding="utf-8", errors="ignore")))

    flow_path = base / "AppData" / "Roaming" / "FlowLauncher" / "Settings" / "Settings.json"
    if flow_path.is_file():
        try:
            entries.extend(parse_flow_keybindings(json.loads(flow_path.read_text(encoding="utf-8"))))
        except Exception:
            pass

    wt_path = (
        base
        / "AppData"
        / "Local"
        / "Packages"
        / "Microsoft.WindowsTerminal_8wekyb3d8bbwe"
        / "LocalState"
        / "settings.json"
    )
    if wt_path.is_file():
        try:
            entries.extend(parse_wt_keybindings(json.loads(wt_path.read_text(encoding="utf-8"))))
        except Exception:
            pass

    return entries


def apply_win11_effects(hwnd: int) -> None:
    try:
        dwmapi = ctypes.windll.dwmapi
        dwmapi.DwmSetWindowAttribute.argtypes = [
            wintypes.HWND,
            wintypes.DWORD,
            ctypes.c_void_p,
            wintypes.DWORD,
        ]
        dwmapi.DwmSetWindowAttribute.restype = ctypes.c_long
        dark = ctypes.c_int(1)
        dwmapi.DwmSetWindowAttribute(hwnd, 20, ctypes.byref(dark), ctypes.sizeof(dark))
        corner = ctypes.c_int(2)
        dwmapi.DwmSetWindowAttribute(hwnd, 33, ctypes.byref(corner), ctypes.sizeof(corner))
        backdrop = ctypes.c_int(3)
        dwmapi.DwmSetWindowAttribute(hwnd, 38, ctypes.byref(backdrop), ctypes.sizeof(backdrop))
    except Exception:
        pass


def force_foreground(hwnd: int) -> None:
    if sys.platform != "win32":
        return
    try:
        user32 = ctypes.windll.user32
        kernel32 = ctypes.windll.kernel32
        fg_hwnd = user32.GetForegroundWindow()
        cur_tid = kernel32.GetCurrentThreadId()
        fg_tid = user32.GetWindowThreadProcessId(fg_hwnd, None) if fg_hwnd else 0
        attached = False
        try:
            if fg_tid and fg_tid != cur_tid:
                attached = bool(user32.AttachThreadInput(cur_tid, fg_tid, True))
            user32.BringWindowToTop(hwnd)
            user32.SetForegroundWindow(hwnd)
            user32.SetFocus(hwnd)
        finally:
            if attached:
                user32.AttachThreadInput(cur_tid, fg_tid, False)
    except Exception:
        pass


def acquire_single_instance_mutex():
    kernel32 = ctypes.WinDLL("kernel32", use_last_error=True)
    kernel32.CreateMutexW.argtypes = [ctypes.c_void_p, wintypes.BOOL, wintypes.LPCWSTR]
    kernel32.CreateMutexW.restype = wintypes.HANDLE
    kernel32.CloseHandle.argtypes = [wintypes.HANDLE]
    kernel32.CloseHandle.restype = wintypes.BOOL
    handle = kernel32.CreateMutexW(None, False, MUTEX_NAME)
    if ctypes.get_last_error() == 183:
        if handle:
            kernel32.CloseHandle(handle)
        return None
    return handle


def _run_daemon() -> int:
    from PyQt6.QtCore import QEvent, QPoint, Qt, QTimer
    from PyQt6.QtGui import QCursor, QFont, QGuiApplication, QKeySequence, QShortcut
    from PyQt6.QtNetwork import QLocalServer, QLocalSocket
    from PyQt6.QtWidgets import (
        QApplication,
        QFrame,
        QHBoxLayout,
        QLabel,
        QLineEdit,
        QPushButton,
        QScrollArea,
        QVBoxLayout,
        QWidget,
    )

    class KeybindsHud(QWidget):
        def __init__(self) -> None:
            super().__init__()
            self._entries: list[dict] = []
            self._collisions: set[str] = set()
            self._active_filter = "All"
            self._ready_to_blur = False
            self._last_hide = 0.0
            self._win11_done = False

            self.setWindowFlags(
                Qt.WindowType.FramelessWindowHint
                | Qt.WindowType.WindowStaysOnTopHint
                | Qt.WindowType.Tool
            )
            self.setAttribute(Qt.WidgetAttribute.WA_TranslucentBackground, True)
            self.setFixedSize(POPUP_WIDTH, POPUP_HEIGHT)

            self._build_ui()
            self._apply_styles()

            esc = QShortcut(QKeySequence(Qt.Key.Key_Escape), self)
            esc.activated.connect(self.hide_hud)

            QLocalServer.removeServer(SOCKET_NAME)
            self._server = QLocalServer(self)
            self._server.listen(SOCKET_NAME)
            self._server.newConnection.connect(self._on_ipc)

        def _build_ui(self) -> None:
            outer = QVBoxLayout(self)
            outer.setContentsMargins(0, 0, 0, 0)

            card = QFrame()
            card.setObjectName("card")
            outer.addWidget(card)

            root = QVBoxLayout(card)
            root.setContentsMargins(16, 14, 16, 14)
            root.setSpacing(10)

            hdr = QHBoxLayout()
            title = QLabel("Keybinds")
            title.setObjectName("title")
            self.collision_lbl = QLabel("")
            self.collision_lbl.setObjectName("collisionBadge")
            self.collision_lbl.setVisible(False)
            self.count_lbl = QLabel("")
            self.count_lbl.setObjectName("countLabel")
            hdr.addWidget(title)
            hdr.addWidget(self.collision_lbl)
            hdr.addStretch(1)
            hdr.addWidget(self.count_lbl)
            root.addLayout(hdr)

            self.search = QLineEdit()
            self.search.setObjectName("searchBox")
            self.search.setPlaceholderText("Search shortcut, action, or app...")
            self.search.textChanged.connect(self._render_rows)
            root.addWidget(self.search)

            chips_row = QHBoxLayout()
            chips_row.setSpacing(6)
            self._chips: dict[str, QPushButton] = {}
            for label in ("All", "GlazeWM", "YASB", "Flow", "Terminal"):
                btn = QPushButton(label)
                btn.setObjectName("chip")
                btn.setCheckable(True)
                btn.setChecked(label == "All")
                btn.setCursor(Qt.CursorShape.PointingHandCursor)
                btn.clicked.connect(lambda _=False, lbl=label: self._set_filter(lbl))
                self._chips[label] = btn
                chips_row.addWidget(btn)
            chips_row.addStretch(1)
            root.addLayout(chips_row)

            self.scroll = QScrollArea()
            self.scroll.setObjectName("scrollArea")
            self.scroll.setWidgetResizable(True)
            self.scroll.setFrameShape(QFrame.Shape.NoFrame)

            self.list_host = QWidget()
            self.list_layout = QVBoxLayout(self.list_host)
            self.list_layout.setContentsMargins(0, 0, 4, 0)
            self.list_layout.setSpacing(6)
            self.list_layout.addStretch(1)
            self.scroll.setWidget(self.list_host)
            root.addWidget(self.scroll, 1)

        def _apply_styles(self) -> None:
            self.setStyleSheet(
                """
                QWidget { font-family: "Segoe UI Variable", "Segoe UI", sans-serif; color: #f3f4f6; }
                #card {
                    background-color: rgba(18, 19, 23, 0.94);
                    border: 1px solid rgba(255, 255, 255, 0.10);
                    border-radius: 12px;
                }
                #title { font-size: 14px; font-weight: 600; }
                #countLabel { font-size: 11px; color: rgba(255, 255, 255, 0.45); }
                #collisionBadge {
                    background-color: rgba(239, 68, 68, 0.18);
                    color: #fca5a5;
                    border: 1px solid rgba(239, 68, 68, 0.45);
                    border-radius: 6px;
                    padding: 1px 7px;
                    font-size: 10px;
                    font-weight: 600;
                    margin-left: 6px;
                }
                #searchBox {
                    background-color: rgba(255, 255, 255, 0.06);
                    border: 1px solid rgba(255, 255, 255, 0.12);
                    border-radius: 8px;
                    padding: 7px 10px;
                    font-size: 12px;
                    color: #f3f4f6;
                }
                #searchBox:focus { border-color: #4cc2ff; }
                #chip {
                    background-color: rgba(255, 255, 255, 0.05);
                    border: 1px solid rgba(255, 255, 255, 0.09);
                    border-radius: 10px;
                    padding: 3px 10px;
                    font-size: 11px;
                    color: rgba(255, 255, 255, 0.72);
                }
                #chip:checked {
                    background-color: rgba(76, 194, 255, 0.22);
                    border-color: #4cc2ff;
                    color: #ffffff;
                    font-weight: 600;
                }
                #scrollArea, #scrollArea QWidget { background: transparent; }
                #row {
                    background-color: rgba(255, 255, 255, 0.04);
                    border: 1px solid rgba(255, 255, 255, 0.06);
                    border-radius: 8px;
                }
                #rowConflict {
                    background-color: rgba(239, 68, 68, 0.10);
                    border: 1px solid rgba(239, 68, 68, 0.40);
                    border-radius: 8px;
                }
                #keyBadge {
                    background-color: rgba(255, 255, 255, 0.09);
                    border: 1px solid rgba(255, 255, 255, 0.14);
                    border-radius: 5px;
                    padding: 2px 7px;
                    font-family: "JetBrainsMono Nerd Font Mono", "Consolas", monospace;
                    font-size: 11px;
                    color: #7dcfff;
                }
                #descLbl { font-size: 12px; color: rgba(255, 255, 255, 0.90); }
                #appLbl { font-size: 10px; color: rgba(255, 255, 255, 0.42); }
                QScrollBar:vertical { width: 6px; background: transparent; }
                QScrollBar::handle:vertical { background: rgba(255, 255, 255, 0.16); border-radius: 3px; }
                QScrollBar::add-line:vertical, QScrollBar::sub-line:vertical { height: 0; }
                """
            )

        def _set_filter(self, label: str) -> None:
            self._active_filter = label
            for name, btn in self._chips.items():
                btn.setChecked(name == label)
            self._render_rows()

        def _render_rows(self) -> None:
            while self.list_layout.count() > 1:
                item = self.list_layout.takeAt(0)
                if item.widget():
                    item.widget().deleteLater()

            q = self.search.text().strip().lower()
            shown = 0
            for ent in self._entries:
                if self._active_filter != "All" and ent["app"] != self._active_filter:
                    continue
                hay = f"{' '.join(ent['keys'])} {ent['desc']} {ent['cmd']} {ent['source']}".lower()
                if q and q not in hay:
                    continue
                conflict = ":" not in ent.get("scope", "") and any(
                    normalize_shortcut(k) in self._collisions for k in ent["keys"]
                )
                row = QFrame()
                row.setObjectName("rowConflict" if conflict else "row")
                rl = QHBoxLayout(row)
                rl.setContentsMargins(10, 7, 10, 7)
                rl.setSpacing(8)

                left = QVBoxLayout()
                left.setSpacing(1)
                desc_lbl = QLabel(ent["desc"])
                desc_lbl.setObjectName("descLbl")
                app_lbl = QLabel(ent["source"] + ("  (conflict)" if conflict else ""))
                app_lbl.setObjectName("appLbl")
                left.addWidget(desc_lbl)
                left.addWidget(app_lbl)
                rl.addLayout(left, 1)

                key_lbl = QLabel(" / ".join(ent["keys"]))
                key_lbl.setObjectName("keyBadge")
                rl.addWidget(key_lbl)

                self.list_layout.insertWidget(self.list_layout.count() - 1, row)
                shown += 1

            self.count_lbl.setText(f"{shown} / {len(self._entries)}")

        def open_hud(self) -> None:
            self._ready_to_blur = False
            self._entries = load_live_keybindings()
            self._collisions = detect_collisions(self._entries)
            if self._collisions:
                self.collision_lbl.setText(f"{len(self._collisions)} conflict(s)")
                self.collision_lbl.setVisible(True)
            else:
                self.collision_lbl.setVisible(False)
            self._render_rows()

            cursor = QCursor.pos()
            screen = QGuiApplication.screenAt(cursor) or QGuiApplication.primaryScreen()
            geo = screen.geometry()
            x = geo.center().x() - self.width() // 2
            y = geo.top() + BAR_HEIGHT + 36
            self.move(QPoint(x, y))
            self.show()
            self.raise_()
            self.activateWindow()
            force_foreground(int(self.winId()))
            self.search.setFocus()
            self.search.selectAll()
            QTimer.singleShot(200, lambda: setattr(self, "_ready_to_blur", self.isVisible()))

        def hide_hud(self) -> None:
            self._ready_to_blur = False
            self._last_hide = time.monotonic()
            self.hide()

        def toggle_hud(self) -> None:
            if self.isVisible():
                self.hide_hud()
            elif time.monotonic() - self._last_hide >= 0.30:
                self.open_hud()

        def _on_ipc(self) -> None:
            while (conn := self._server.nextPendingConnection()) is not None:
                if conn.bytesAvailable() == 0:
                    conn.waitForReadyRead(100)
                msg = bytes(conn.readAll())
                conn.disconnectFromServer()
                conn.deleteLater()
                if b"QUIT" in msg:
                    QApplication.quit()
                elif b"TOGGLE" in msg:
                    self.toggle_hud()

        def showEvent(self, event) -> None:
            super().showEvent(event)
            if not self._win11_done:
                apply_win11_effects(int(self.winId()))
                self._win11_done = True

        def changeEvent(self, event) -> None:
            super().changeEvent(event)
            if (
                self._ready_to_blur
                and event.type() == QEvent.Type.ActivationChange
                and not self.isActiveWindow()
            ):
                self.hide_hud()

    app = QApplication(sys.argv)
    app.setQuitOnLastWindowClosed(False)
    app.setFont(QFont("Segoe UI Variable", 10))

    def send_ipc(cmd: bytes) -> bool:
        sock = QLocalSocket()
        sock.connectToServer(SOCKET_NAME)
        if sock.waitForConnected(100):
            sock.write(cmd)
            sock.waitForBytesWritten(100)
            sock.disconnectFromServer()
            return True
        return False

    if "--quit" in sys.argv:
        send_ipc(b"QUIT")
        return 0
    if send_ipc(b"TOGGLE"):
        return 0
    mutex = acquire_single_instance_mutex()
    if mutex is None:
        return 0

    hud = KeybindsHud()
    if "--daemon" not in sys.argv:
        hud.open_hud()
    return app.exec()


if __name__ == "__main__":
    raise SystemExit(_run_daemon())
