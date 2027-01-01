#!/usr/bin/env python3
"""Minimal dark PyQt6 popup card for Antigravity usage (resident IPC daemon)."""

from __future__ import annotations

import ctypes
from ctypes import wintypes
import sys
import time
from pathlib import Path

from PyQt6.QtCore import QEvent, QPoint, QRectF, Qt, QThread, QTimer, pyqtSignal
from PyQt6.QtGui import (
    QColor,
    QCursor,
    QFont,
    QGuiApplication,
    QKeySequence,
    QLinearGradient,
    QPainter,
    QPainterPath,
    QPixmap,
    QShortcut,
)
from PyQt6.QtNetwork import QLocalServer, QLocalSocket
from PyQt6.QtWidgets import (
    QApplication,
    QFrame,
    QHBoxLayout,
    QLabel,
    QLayout,
    QPushButton,
    QVBoxLayout,
    QWidget,
)

# Import shared data/cache helpers from sibling agy_usage.py
sys.path.insert(0, str(Path(__file__).resolve().parent))
import agy_usage  # noqa: E402

SOCKET_NAME = "yasb_agy_usage_popup_v1"
BAR_HEIGHT = 32
OFFSET_TOP = 6
RIGHT_OFFSET = 75
POPUP_WIDTH = 328
AUTO_REFRESH_MAX_AGE_SECS = 30
TICK_INTERVAL_MS = 15_000
CACHE_POLL_INTERVAL_MS = 2_000


def apply_win11_effects(hwnd: int) -> None:
    """Apply Windows 11 rounded corners, dark frame, and acrylic blur."""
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


def force_foreground(hwnd: int) -> bool:
    """Ensure the popup receives OS keyboard focus when toggled via hotkey."""
    if sys.platform != "win32":
        return False
    try:
        user32 = ctypes.windll.user32
        kernel32 = ctypes.windll.kernel32

        user32.GetForegroundWindow.restype = wintypes.HWND
        user32.GetWindowThreadProcessId.argtypes = [wintypes.HWND, ctypes.POINTER(wintypes.DWORD)]
        user32.GetWindowThreadProcessId.restype = wintypes.DWORD
        kernel32.GetCurrentThreadId.restype = wintypes.DWORD
        user32.AttachThreadInput.argtypes = [wintypes.DWORD, wintypes.DWORD, wintypes.BOOL]
        user32.AttachThreadInput.restype = wintypes.BOOL
        user32.BringWindowToTop.argtypes = [wintypes.HWND]
        user32.BringWindowToTop.restype = wintypes.BOOL
        user32.SetForegroundWindow.argtypes = [wintypes.HWND]
        user32.SetForegroundWindow.restype = wintypes.BOOL
        user32.SetFocus.argtypes = [wintypes.HWND]
        user32.SetFocus.restype = wintypes.HWND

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
        return user32.GetForegroundWindow() == hwnd
    except Exception:
        return False


def remaining_tier(pct: int | None) -> str:
    """Color tier for % remaining: high (>=50% blue), medium (20-49% amber), low (<20% red)."""
    if pct is None:
        return "muted"
    if pct >= 50:
        return "good"
    if pct >= 20:
        return "warn"
    return "crit"


def _repolish(widget: QWidget) -> None:
    widget.style().unpolish(widget)
    widget.style().polish(widget)


class FetchWorker(QThread):
    finished_data = pyqtSignal(dict)
    failed = pyqtSignal(str)

    def run(self) -> None:
        data, stale, err = agy_usage.fetch_and_update_cache(force=True)
        if err is None and data is not None:
            self.finished_data.emit(data)
        else:
            self.failed.emit(err or "Unable to fetch quota")


class GradientBar(QWidget):
    """Custom progress bar that masks a full-width AGY rainbow gradient at value%."""

    def __init__(self, height: int = 5, parent: QWidget | None = None) -> None:
        super().__init__(parent)
        self._value = 0.0
        self._muted = True
        self.setFixedHeight(height)

    def set_progress(self, value: float, muted: bool = False) -> None:
        self._value = max(0.0, min(100.0, float(value)))
        self._muted = muted
        self.update()

    def paintEvent(self, event) -> None:
        painter = QPainter(self)
        painter.setRenderHint(QPainter.RenderHint.Antialiasing, True)
        w = float(self.width())
        h = float(self.height())
        radius = h / 2.0

        track = QPainterPath()
        track.addRoundedRect(QRectF(0.0, 0.0, w, h), radius, radius)
        painter.fillPath(track, QColor(255, 255, 255, 23))

        if self._value <= 0:
            painter.end()
            return

        fill_w = max(h, w * (self._value / 100.0))
        painter.setClipPath(track)

        fill_path = QPainterPath()
        fill_path.addRoundedRect(QRectF(0.0, 0.0, fill_w, h), radius, radius)

        if self._muted:
            painter.fillPath(fill_path, QColor(255, 255, 255, 64))
        else:
            grad = QLinearGradient(0.0, 0.0, w, 0.0)
            grad.setColorAt(0.00, QColor("#ea4335"))
            grad.setColorAt(0.35, QColor("#fbbc04"))
            grad.setColorAt(0.68, QColor("#34a853"))
            grad.setColorAt(1.00, QColor("#4285f4"))
            painter.fillPath(fill_path, grad)

        painter.end()


class BucketRow(QWidget):
    """Minimal quota row: label + reset time + % + single-accent bar (pace on warn/hover)."""

    def __init__(self, title: str, window_key: str, parent: QWidget | None = None) -> None:
        super().__init__(parent)
        self._title = title
        self._window_key = window_key
        self._pct: int | None = None
        self._frac: float | None = None
        self._reset_iso: str | None = None

        layout = QVBoxLayout(self)
        layout.setContentsMargins(0, 2, 0, 2)
        layout.setSpacing(6)
        layout.setSizeConstraint(QLayout.SizeConstraint.SetMinimumSize)

        top_row = QHBoxLayout()
        top_row.setContentsMargins(0, 0, 0, 0)
        top_row.setSpacing(6)

        self.title_lbl = QLabel(title)
        self.title_lbl.setObjectName("bucketTitle")

        self.reset_lbl = QLabel("")
        self.reset_lbl.setObjectName("bucketReset")

        self.pct_lbl = QLabel("--%")
        self.pct_lbl.setObjectName("bucketPct")
        self.pct_lbl.setAlignment(Qt.AlignmentFlag.AlignRight | Qt.AlignmentFlag.AlignVCenter)

        top_row.addWidget(self.title_lbl)
        top_row.addStretch(1)
        top_row.addWidget(self.reset_lbl)
        top_row.addWidget(self.pct_lbl)

        self.bar = GradientBar(height=5)

        # Shown inline only when pace is warning/critical; otherwise hover tooltip only
        self.pace_lbl = QLabel("")
        self.pace_lbl.setObjectName("bucketPace")
        self.pace_lbl.setVisible(False)

        layout.addLayout(top_row)
        layout.addWidget(self.bar)
        layout.addWidget(self.pace_lbl)

    def update_bucket(
        self, pct: int | None, frac: float | None, reset_iso: str | None
    ) -> None:
        self._pct = pct
        self._frac = frac if frac is not None else (pct / 100.0 if pct is not None else None)
        self._reset_iso = reset_iso
        self.refresh_labels()

    def refresh_labels(self) -> None:
        pct = self._pct
        val = max(0, min(100, pct)) if pct is not None else 0
        tier = remaining_tier(pct)

        self.pct_lbl.setText(agy_usage.pct_str(pct))
        self.pct_lbl.setProperty("tier", tier)
        _repolish(self.pct_lbl)

        cd = agy_usage.format_countdown(self._reset_iso)
        tip_lines: list[str] = []
        if cd == "Full":
            self.reset_lbl.setText("Full")
            tip_lines.append(f"{self._title}: Full")
        elif cd == "Now":
            self.reset_lbl.setText("Refreshing")
            tip_lines.append(f"{self._title}: Refreshing now")
        elif cd == "—":
            self.reset_lbl.setText("")
        else:
            clock = agy_usage.format_reset_time(self._reset_iso)
            self.reset_lbl.setText(f"{cd} · {clock}" if clock else cd)
            tip_lines.append(
                f"Resets in {cd} ({clock})" if clock else f"Resets in {cd}"
            )

        self.bar.set_progress(val, muted=(pct is None))

        pace = agy_usage.compute_pace(self._frac, self._reset_iso, self._window_key)
        if pace:
            tip_lines.append(pace["tooltip"])
            if pace["tier"] in ("warn", "crit"):
                self.pace_lbl.setText(pace["label"])
                self.pace_lbl.setProperty("tier", pace["tier"])
                _repolish(self.pace_lbl)
                self.pace_lbl.setVisible(True)
            else:
                self.pace_lbl.setVisible(False)
        else:
            self.pace_lbl.setVisible(False)

        self.setToolTip("\n".join(tip_lines))


class TokenStatCell(QWidget):
    """Single compact token cell for the 3-column summary row."""

    def __init__(self, label: str, muted: bool = False, parent: QWidget | None = None) -> None:
        super().__init__(parent)
        self._label = label

        layout = QVBoxLayout(self)
        layout.setContentsMargins(0, 2, 0, 2)
        layout.setSpacing(1)

        self.value_lbl = QLabel("—")
        self.value_lbl.setObjectName("statValueMuted" if muted else "statValue")
        self.value_lbl.setAlignment(Qt.AlignmentFlag.AlignCenter)

        self.name_lbl = QLabel(label)
        self.name_lbl.setObjectName("statLabel")
        self.name_lbl.setAlignment(Qt.AlignmentFlag.AlignCenter)

        layout.addWidget(self.value_lbl)
        layout.addWidget(self.name_lbl)

    def update_tokens(self, stats: dict | None) -> None:
        if not stats:
            self.value_lbl.setText("—")
            self.setToolTip("")
            return
        total = agy_usage.format_tokens(stats.get("total", 0))
        t_in = agy_usage.format_tokens(stats.get("in", 0))
        t_cache = agy_usage.format_tokens(stats.get("cache", 0))
        t_out = agy_usage.format_tokens(stats.get("out", 0))
        self.value_lbl.setText(total)
        self.setToolTip(f"{self._label}: {total} tokens\n{t_in} in · {t_cache} cache · {t_out} out")


class AgyUsagePopup(QWidget):
    def __init__(self) -> None:
        super().__init__()
        self._worker: FetchWorker | None = None
        self._current_data: dict | None = None
        self._ready_to_blur_close = False
        self._last_hide_ts = 0.0
        self._win11_applied = False
        self._last_cache_mtime_ns = 0

        self._tick_timer = QTimer(self)
        self._tick_timer.setInterval(TICK_INTERVAL_MS)
        self._tick_timer.timeout.connect(self._render_dynamic_labels)

        self._cache_poll_timer = QTimer(self)
        self._cache_poll_timer.setInterval(CACHE_POLL_INTERVAL_MS)
        self._cache_poll_timer.timeout.connect(self._poll_cache_file)

        self.setWindowFlags(
            Qt.WindowType.FramelessWindowHint
            | Qt.WindowType.WindowStaysOnTopHint
            | Qt.WindowType.Tool
        )
        self.setAttribute(Qt.WidgetAttribute.WA_TranslucentBackground, True)
        self.setFixedWidth(POPUP_WIDTH)
        self.setFocusPolicy(Qt.FocusPolicy.StrongFocus)

        self._setup_ui()
        self._apply_styles()
        self._setup_shortcuts()
        self._setup_ipc()

    def _setup_shortcuts(self) -> None:
        esc = QShortcut(QKeySequence(Qt.Key.Key_Escape), self)
        esc.setContext(Qt.ShortcutContext.WindowShortcut)
        esc.activated.connect(self.hide_popup)

        for key in (Qt.Key.Key_R, Qt.Key.Key_F5):
            sc = QShortcut(QKeySequence(key), self)
            sc.setContext(Qt.ShortcutContext.WindowShortcut)
            sc.activated.connect(self._refresh_live)

    def _setup_ui(self) -> None:
        outer = QVBoxLayout(self)
        outer.setContentsMargins(0, 0, 0, 0)

        self.card = QFrame()
        self.card.setObjectName("card")
        outer.addWidget(self.card)

        root = QVBoxLayout(self.card)
        root.setContentsMargins(16, 14, 16, 14)
        root.setSpacing(12)

        # --- Header ---
        header = QHBoxLayout()
        header.setContentsMargins(0, 0, 0, 0)
        header.setSpacing(8)

        icon_lbl = QLabel()
        icon_lbl.setObjectName("headerIcon")
        logo_path = Path(__file__).resolve().parent.parent / "assets" / "agy_logo.png"
        if logo_path.is_file():
            dpr = max(1.0, float(self.devicePixelRatioF()))
            px = round(16 * dpr)
            pm = QPixmap(str(logo_path)).scaled(
                px,
                px,
                Qt.AspectRatioMode.KeepAspectRatio,
                Qt.TransformationMode.SmoothTransformation,
            )
            pm.setDevicePixelRatio(dpr)
            icon_lbl.setPixmap(pm)
            icon_lbl.setFixedSize(16, 16)
        else:
            icon_lbl.setText("✦")

        title_lbl = QLabel("Antigravity")
        title_lbl.setObjectName("headerTitle")

        self.refresh_btn = QPushButton("↻")
        self.refresh_btn.setObjectName("iconBtn")
        self.refresh_btn.setToolTip("Refresh (R / F5)")
        self.refresh_btn.setFixedSize(26, 26)
        self.refresh_btn.setCursor(Qt.CursorShape.PointingHandCursor)
        self.refresh_btn.setFocusPolicy(Qt.FocusPolicy.NoFocus)
        self.refresh_btn.clicked.connect(self._refresh_live)

        header.addWidget(icon_lbl)
        header.addWidget(title_lbl)
        header.addStretch(1)
        header.addWidget(self.refresh_btn)
        root.addLayout(header)

        # --- Gemini Quotas ---
        quotas_box = QVBoxLayout()
        quotas_box.setContentsMargins(0, 0, 0, 0)
        quotas_box.setSpacing(11)
        self.row_g5 = BucketRow("5-Hour Limit", window_key="5h")
        self.row_gw = BucketRow("Weekly Limit", window_key="weekly")
        quotas_box.addWidget(self.row_g5)
        quotas_box.addWidget(self.row_gw)
        root.addLayout(quotas_box)

        # --- Compact 3-column Token Usage ---
        root.addWidget(self._make_hdivider())

        tok_box = QVBoxLayout()
        tok_box.setContentsMargins(0, 0, 0, 0)
        tok_box.setSpacing(6)

        tok_title = QLabel("Token Usage")
        tok_title.setObjectName("sectionLabel")
        tok_box.addWidget(tok_title)

        tok_row = QHBoxLayout()
        tok_row.setContentsMargins(0, 0, 0, 0)
        tok_row.setSpacing(0)

        self.tok_today = TokenStatCell("Today")
        self.tok_week = TokenStatCell("7 days")
        self.tok_all = TokenStatCell("All time", muted=True)

        tok_row.addWidget(self.tok_today, 1)
        tok_row.addWidget(self._make_vdivider())
        tok_row.addWidget(self.tok_week, 1)
        tok_row.addWidget(self._make_vdivider())
        tok_row.addWidget(self.tok_all, 1)
        tok_box.addLayout(tok_row)
        root.addLayout(tok_box)

    def _make_hdivider(self) -> QFrame:
        line = QFrame()
        line.setObjectName("divider")
        line.setFrameShape(QFrame.Shape.HLine)
        line.setFixedHeight(1)
        return line

    def _make_vdivider(self) -> QFrame:
        line = QFrame()
        line.setObjectName("vDivider")
        line.setFrameShape(QFrame.Shape.VLine)
        line.setFixedWidth(1)
        return line

    def _apply_styles(self) -> None:
        self.setStyleSheet(
            """
            QWidget {
                font-family: "Segoe UI Variable", "Segoe UI", sans-serif;
                color: #f3f4f6;
            }
            #card {
                background-color: rgba(18, 19, 23, 0.94);
                border: 1px solid rgba(255, 255, 255, 0.09);
                border-radius: 12px;
            }
            #headerIcon {
                color: #60a5fa;
                font-size: 14px;
                font-weight: 600;
            }
            #headerTitle {
                font-size: 13px;
                font-weight: 600;
                color: #f3f4f6;
            }
            #divider {
                background-color: rgba(255, 255, 255, 0.07);
                border: none;
            }
            #vDivider {
                background-color: rgba(255, 255, 255, 0.06);
                border: none;
                margin: 4px 0px;
            }
            #sectionLabel {
                font-size: 10px;
                font-weight: 600;
                color: rgba(255, 255, 255, 0.45);
            }
            #bucketTitle {
                font-size: 12px;
                font-weight: 500;
                color: rgba(255, 255, 255, 0.84);
            }
            #bucketReset {
                font-size: 11px;
                color: rgba(255, 255, 255, 0.42);
                padding-right: 4px;
            }
            #bucketPct {
                font-size: 12px;
                font-weight: 600;
                min-width: 32px;
            }
            #bucketPct[tier="good"] { color: #60a5fa; }
            #bucketPct[tier="warn"] { color: #f59e0b; }
            #bucketPct[tier="crit"] { color: #ef4444; }
            #bucketPct[tier="muted"] { color: rgba(255, 255, 255, 0.45); }

            #bucketPace {
                font-size: 10px;
                font-weight: 500;
            }
            #bucketPace[tier="warn"] { color: #f59e0b; }
            #bucketPace[tier="crit"] { color: #ef4444; }

            #statValue {
                font-size: 14px;
                font-weight: 600;
                color: #f3f4f6;
            }
            #statValueMuted {
                font-size: 14px;
                font-weight: 600;
                color: rgba(255, 255, 255, 0.62);
            }
            #statLabel {
                font-size: 10px;
                color: rgba(255, 255, 255, 0.42);
            }

            #iconBtn {
                background-color: rgba(255, 255, 255, 0.06);
                border: 1px solid rgba(255, 255, 255, 0.08);
                border-radius: 6px;
                color: rgba(255, 255, 255, 0.85);
                font-size: 13px;
                font-weight: 600;
            }
            #iconBtn:hover {
                background-color: rgba(76, 194, 255, 0.18);
                border-color: rgba(76, 194, 255, 0.45);
                color: #4cc2ff;
            }
            #iconBtn:disabled {
                color: rgba(255, 255, 255, 0.3);
            }
            QToolTip {
                background-color: #181a1f;
                color: #e6e8ec;
                border: 1px solid rgba(255, 255, 255, 0.14);
                padding: 5px 7px;
                font-size: 11px;
            }
            """
        )

    def _setup_ipc(self) -> None:
        QLocalServer.removeServer(SOCKET_NAME)
        self._server = QLocalServer(self)
        self._server.listen(SOCKET_NAME)
        self._server.newConnection.connect(self._on_ipc_connection)

    def _on_ipc_connection(self) -> None:
        while (conn := self._server.nextPendingConnection()) is not None:
            if conn.bytesAvailable() == 0:
                conn.waitForReadyRead(100)
            msg = bytes(conn.readAll())
            conn.disconnectFromServer()
            conn.deleteLater()
            if b"QUIT" in msg:
                QApplication.quit()
            elif b"TOGGLE" in msg:
                self.toggle_popup()

    def _get_cache_mtime_ns(self) -> int:
        try:
            return agy_usage.CACHE_FILE.stat().st_mtime_ns
        except OSError:
            return 0

    def _poll_cache_file(self) -> None:
        if not self.isVisible():
            return
        mtime_ns = self._get_cache_mtime_ns()
        if mtime_ns and mtime_ns != self._last_cache_mtime_ns:
            cached = agy_usage.load_cache()
            if cached:
                self._last_cache_mtime_ns = mtime_ns
                self._apply_data(cached)

    def _cache_needs_refresh(self, cached: dict | None) -> bool:
        if not cached or not agy_usage.CACHE_FILE.is_file():
            return True
        if cached.get("stale"):
            return True
        updated_ts = float(cached.get("updated_ts") or 0.0)
        if updated_ts <= 0.0:
            try:
                updated_ts = agy_usage.CACHE_FILE.stat().st_mtime
            except OSError:
                return True
        return (time.time() - updated_ts) > AUTO_REFRESH_MAX_AGE_SECS

    def open_popup(self) -> None:
        self._ready_to_blur_close = False

        cached = agy_usage.load_cache()
        if cached:
            self._apply_data(cached)
        self._last_cache_mtime_ns = self._get_cache_mtime_ns()

        self.position_near_cursor()
        self.show()
        self.raise_()
        self.activateWindow()
        focused = force_foreground(int(self.winId()))
        self.setFocus(Qt.FocusReason.PopupFocusReason)
        if not focused:
            QTimer.singleShot(50, self._retry_foreground)
        self._tick_timer.start()
        self._cache_poll_timer.start()

        if self._cache_needs_refresh(cached):
            self._refresh_live()

        QTimer.singleShot(200, self._arm_blur_close)

    def _retry_foreground(self) -> None:
        if self.isVisible() and not self.isActiveWindow():
            force_foreground(int(self.winId()))
            self.activateWindow()
            self.setFocus(Qt.FocusReason.PopupFocusReason)

    def hide_popup(self) -> None:
        self._ready_to_blur_close = False
        self._last_hide_ts = time.monotonic()
        self._tick_timer.stop()
        self._cache_poll_timer.stop()
        self.hide()

    def toggle_popup(self) -> None:
        if self.isVisible():
            self.hide_popup()
        elif time.monotonic() - self._last_hide_ts < 0.30:
            return
        else:
            self.open_popup()

    def _arm_blur_close(self) -> None:
        if self.isVisible():
            self._ready_to_blur_close = True

    def _render_dynamic_labels(self) -> None:
        if not self._current_data:
            return
        self.row_g5.refresh_labels()
        self.row_gw.refresh_labels()

    def _apply_data(self, data: dict) -> None:
        self._current_data = data
        self.row_g5.update_bucket(
            data.get("g5_pct"), data.get("g5_frac"), data.get("g5_reset_iso")
        )
        self.row_gw.update_bucket(
            data.get("gw_pct"), data.get("gw_frac"), data.get("gw_reset_iso")
        )

        tokens = data.get("tokens")
        if tokens:
            self.tok_today.update_tokens(tokens.get("today"))
            self.tok_week.update_tokens(tokens.get("week"))
            self.tok_all.update_tokens(tokens.get("all"))

        self._sync_height()
        QTimer.singleShot(0, self._sync_height)

    def _sync_height(self) -> None:
        if self.card.layout():
            self.card.layout().invalidate()
        if self.layout():
            self.layout().activate()
        self.adjustSize()

    def _refresh_live(self) -> None:
        if self._worker is not None and self._worker.isRunning():
            return
        self.refresh_btn.setEnabled(False)
        worker = FetchWorker(self)
        self._worker = worker
        worker.finished_data.connect(self._on_fetch_ok)
        worker.failed.connect(self._on_fetch_err)
        worker.finished.connect(lambda w=worker: self._on_worker_finished(w))
        worker.start()

    def _on_worker_finished(self, worker: FetchWorker) -> None:
        if self._worker is worker:
            self._worker = None
        worker.deleteLater()

    def _cleanup_before_quit(self) -> None:
        self._tick_timer.stop()
        self._cache_poll_timer.stop()
        if self._server is not None:
            self._server.close()
        if self._worker is not None and self._worker.isRunning():
            self._worker.wait(2000)

    def _on_fetch_ok(self, data: dict) -> None:
        self.refresh_btn.setEnabled(True)
        self._last_cache_mtime_ns = self._get_cache_mtime_ns()
        self._apply_data(data)

    def _on_fetch_err(self, err: str) -> None:
        self.refresh_btn.setEnabled(True)
        self._last_cache_mtime_ns = self._get_cache_mtime_ns()
        cached = agy_usage.load_cache()
        if cached:
            self._apply_data(cached)

    def position_near_cursor(self) -> None:
        self.adjustSize()
        cursor = QCursor.pos()
        screen = QGuiApplication.screenAt(cursor) or QGuiApplication.primaryScreen()
        geo = screen.geometry()

        if cursor.y() <= geo.top() + BAR_HEIGHT + 40:
            x = cursor.x() - (self.width() // 2)
        else:
            x = geo.right() - self.width() - RIGHT_OFFSET
        x = max(geo.left() + 10, min(x, geo.right() - self.width() - 10))
        y = geo.top() + BAR_HEIGHT + OFFSET_TOP
        y = max(geo.top() + 10, min(y, geo.bottom() - self.height() - 10))
        self.move(QPoint(x, y))

    def showEvent(self, event) -> None:
        super().showEvent(event)
        if not self._win11_applied:
            apply_win11_effects(int(self.winId()))
            self._win11_applied = True

    def changeEvent(self, event) -> None:
        super().changeEvent(event)
        if (
            self._ready_to_blur_close
            and event.type() == QEvent.Type.ActivationChange
            and not self.isActiveWindow()
        ):
            self.hide_popup()


def send_ipc(cmd: bytes) -> bool:
    sock = QLocalSocket()
    sock.connectToServer(SOCKET_NAME)
    if sock.waitForConnected(100):
        sock.write(cmd)
        sock.waitForBytesWritten(100)
        sock.disconnectFromServer()
        return True
    return False


MUTEX_NAME = "Local\\YASB_AGY_USAGE_POPUP_MUTEX"


def acquire_single_instance_mutex():
    """Ensure only one agy_popup.py daemon can ever run at a time."""
    kernel32 = ctypes.WinDLL("kernel32", use_last_error=True)
    kernel32.CreateMutexW.argtypes = [ctypes.c_void_p, wintypes.BOOL, wintypes.LPCWSTR]
    kernel32.CreateMutexW.restype = wintypes.HANDLE
    kernel32.CloseHandle.argtypes = [wintypes.HANDLE]
    kernel32.CloseHandle.restype = wintypes.BOOL
    handle = kernel32.CreateMutexW(None, False, MUTEX_NAME)
    if ctypes.get_last_error() == 183:  # ERROR_ALREADY_EXISTS
        if handle:
            kernel32.CloseHandle(handle)
        return None
    return handle


def main() -> None:
    app = QApplication(sys.argv)
    app.setQuitOnLastWindowClosed(False)
    app.setFont(QFont("Segoe UI Variable", 10))

    if "--quit" in sys.argv:
        send_ipc(b"QUIT")
        sys.exit(0)

    if send_ipc(b"TOGGLE"):
        sys.exit(0)

    mutex = acquire_single_instance_mutex()
    if mutex is None:
        sys.exit(0)

    popup = AgyUsagePopup()
    app.aboutToQuit.connect(popup._cleanup_before_quit)
    if "--daemon" not in sys.argv:
        popup.open_popup()
    sys.exit(app.exec())


if __name__ == "__main__":
    main()
