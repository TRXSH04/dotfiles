#!/usr/bin/env python3
"""Extract a dominant accent color from the current wallpaper and sync GlazeWM/YASB."""

from __future__ import annotations

import argparse
import colorsys
import json
import os
import re
import shutil
import subprocess
import sys
import time
from pathlib import Path

DEFAULT_ACCENT = "#4cc2ff"
HUE_BINS = 24


def rgb_to_hex(r: int, g: int, b: int) -> str:
    return f"#{max(0, min(255, int(r))):02x}{max(0, min(255, int(g))):02x}{max(0, min(255, int(b))):02x}"


def hex_to_rgb(hex_color: str) -> tuple[int, int, int]:
    cleaned = hex_color.strip().lstrip("#")
    if len(cleaned) == 3:
        cleaned = "".join(c * 2 for c in cleaned)
    if len(cleaned) != 6:
        raise ValueError(f"Invalid hex color: {hex_color}")
    return (int(cleaned[0:2], 16), int(cleaned[2:4], 16), int(cleaned[4:6], 16))


def darken_hex(hex_color: str, factor: float = 0.86) -> str:
    r, g, b = hex_to_rgb(hex_color)
    return rgb_to_hex(round(r * factor), round(g * factor), round(b * factor))


def contrast_fg(hex_color: str) -> str:
    """Return #000000 or #ffffff based on WCAG relative luminance."""
    r, g, b = hex_to_rgb(hex_color)

    def _chan(c: int) -> float:
        s = c / 255.0
        return s / 12.92 if s <= 0.03928 else ((s + 0.055) / 1.055) ** 2.4

    lum = 0.2126 * _chan(r) + 0.7152 * _chan(g) + 0.0722 * _chan(b)
    return "#000000" if lum >= 0.42 else "#ffffff"


def score_pixels(rgb_samples: list[tuple[int, int, int]]) -> tuple[str, str, str]:
    """Select the most prominent vivid accent from RGB pixel samples."""
    bins: dict[int, list[float]] = {}
    for r, g, b in rgb_samples:
        h, s, v = colorsys.rgb_to_hsv(r / 255.0, g / 255.0, b / 255.0)
        if s < 0.20 or v < 0.15 or v > 0.95:
            continue
        idx = int(h * HUE_BINS) % HUE_BINS
        weight = s * 0.7 + v * 0.3
        entry = bins.get(idx)
        if entry is None:
            bins[idx] = [weight, r * weight, g * weight, b * weight, 1.0]
        else:
            entry[0] += weight
            entry[1] += r * weight
            entry[2] += g * weight
            entry[3] += b * weight
            entry[4] += 1.0

    if not bins:
        accent = DEFAULT_ACCENT
        return accent, darken_hex(accent, 0.86), contrast_fg(accent)

    best = max(bins.values(), key=lambda e: e[0])
    total_w = best[0]
    avg_r = round(best[1] / total_w)
    avg_g = round(best[2] / total_w)
    avg_b = round(best[3] / total_w)

    # Gently lift very dark colors so window borders remain legible
    h, s, v = colorsys.rgb_to_hsv(avg_r / 255.0, avg_g / 255.0, avg_b / 255.0)
    if v < 0.58:
        v = 0.58
    nr, ng, nb = colorsys.hsv_to_rgb(h, min(0.88, s), min(0.95, v))
    accent = rgb_to_hex(round(nr * 255), round(ng * 255), round(nb * 255))
    return accent, darken_hex(accent, 0.86), contrast_fg(accent)


def extract_dominant_accent(image_path: Path) -> tuple[str, str, str]:
    """Load an image via PyQt6 QImage, downscale to 64x64, and score dominant hue."""
    if not image_path.is_file():
        return DEFAULT_ACCENT, darken_hex(DEFAULT_ACCENT, 0.86), contrast_fg(DEFAULT_ACCENT)

    from PyQt6.QtCore import Qt
    from PyQt6.QtGui import QImage

    img = QImage(str(image_path))
    if img.isNull():
        return DEFAULT_ACCENT, darken_hex(DEFAULT_ACCENT, 0.86), contrast_fg(DEFAULT_ACCENT)

    small = img.scaled(
        64,
        64,
        Qt.AspectRatioMode.IgnoreAspectRatio,
        Qt.TransformationMode.FastTransformation,
    ).convertToFormat(QImage.Format.Format_RGB888)

    samples: list[tuple[int, int, int]] = []
    w = small.width()
    h = small.height()
    for y in range(h):
        for x in range(w):
            c = small.pixelColor(x, y)
            samples.append((c.red(), c.green(), c.blue()))
    return score_pixels(samples)


def get_current_wallpaper() -> Path | None:
    if sys.platform != "win32":
        return None
    try:
        import winreg

        with winreg.OpenKey(winreg.HKEY_CURRENT_USER, r"Control Panel\Desktop") as key:
            value, _ = winreg.QueryValueEx(key, "WallPaper")
        if value:
            p = Path(value)
            if p.is_file():
                return p
    except OSError:
        return None
    return None


def _atomic_write_text(path: Path, text: str) -> None:
    tmp_path = path.with_name(f".{path.name}.{os.getpid()}.{time.time_ns()}.tmp")
    try:
        path.parent.mkdir(parents=True, exist_ok=True)
        tmp_path.write_text(text, encoding="utf-8")
        os.replace(tmp_path, path)
    except Exception:
        try:
            if tmp_path.exists():
                tmp_path.unlink()
        except OSError:
            pass
        raise


def update_glazewm_border(config_path: Path, accent_hex: str) -> bool:
    """Update only focused_window.border.color in GlazeWM config.yaml."""
    if not config_path.is_file():
        return False
    original = config_path.read_text(encoding="utf-8")
    pattern = re.compile(
        r"(focused_window:.*?border:\s*\r?\n(?:\s*enabled:[^\r\n]*\r?\n)?\s*color:\s*['\"]?)#[0-9a-fA-F]{3,8}(['\"]?)",
        re.DOTALL,
    )
    updated, count = pattern.subn(rf"\g<1>{accent_hex}\g<2>", original, count=1)
    if count == 0 or updated == original:
        return False
    _atomic_write_text(config_path, updated)
    return True


def update_yasb_accent(css_path: Path, accent_hex: str, hover_hex: str, fg_hex: str) -> bool:
    """Update --yasb-accent, --yasb-accent-hover, and --yasb-accent-fg in styles.css."""
    if not css_path.is_file():
        return False
    original = css_path.read_text(encoding="utf-8")
    updated = original
    replacements = (
        (r"(--yasb-accent\s*:\s*)#[0-9a-fA-F]{3,8}", accent_hex),
        (r"(--yasb-accent-hover\s*:\s*)#[0-9a-fA-F]{3,8}", hover_hex),
        (r"(--yasb-accent-fg\s*:\s*)#[0-9a-fA-F]{3,8}", fg_hex),
    )
    for pat, val in replacements:
        updated = re.sub(pat, rf"\g<1>{val}", updated, count=1)
    if updated == original:
        return False
    _atomic_write_text(css_path, updated)
    return True


def reload_glazewm() -> None:
    if sys.platform != "win32":
        return
    exe = shutil.which("glazewm.exe") or shutil.which("glazewm")
    if not exe:
        pf = Path(os.environ.get("ProgramFiles", r"C:\Program Files")) / "glzr.io" / "GlazeWM" / "glazewm.exe"
        if pf.is_file():
            exe = str(pf)
    if not exe:
        return
    try:
        subprocess.run(
            [exe, "command", "wm-reload-config"],
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
            creationflags=getattr(subprocess, "CREATE_NO_WINDOW", 0),
            timeout=5,
        )
    except Exception:
        pass


def apply_accent(
    accent_hex: str,
    hover_hex: str,
    fg_hex: str,
    glaze_config: Path | None = None,
    yasb_css: Path | None = None,
) -> dict:
    home = Path.home()
    glaze_path = glaze_config or (home / ".glzr" / "glazewm" / "config.yaml")
    css_path = yasb_css or (home / ".config" / "yasb" / "styles.css")
    glaze_changed = update_glazewm_border(glaze_path, accent_hex)
    yasb_changed = update_yasb_accent(css_path, accent_hex, hover_hex, fg_hex)
    if glaze_changed:
        reload_glazewm()
    return {
        "accent": accent_hex,
        "hover": hover_hex,
        "fg": fg_hex,
        "glazewmUpdated": glaze_changed,
        "yasbUpdated": yasb_changed,
    }


def main() -> int:
    parser = argparse.ArgumentParser(description="Sync GlazeWM/YASB accents to wallpaper.")
    parser.add_argument("--once", nargs="?", const="", metavar="PATH", help="Apply once from wallpaper path (or current).")
    parser.add_argument("--watch", action="store_true", help="Watch desktop wallpaper changes every 2s.")
    parser.add_argument("--json", action="store_true", help="Print JSON output.")
    args = parser.parse_args()

    if args.watch:
        last_sig: tuple[str, float] | None = None
        while True:
            wp = get_current_wallpaper()
            if wp is not None:
                try:
                    sig = (str(wp), wp.stat().st_mtime)
                except OSError:
                    sig = None
                if sig is not None and sig != last_sig:
                    accent, hover, fg = extract_dominant_accent(wp)
                    apply_accent(accent, hover, fg)
                    last_sig = sig
            time.sleep(2.0)

    target = Path(args.once) if args.once else get_current_wallpaper()
    if target is None or not target.is_file():
        if args.json:
            print(json.dumps({"error": "No wallpaper found"}))
        else:
            print("No wallpaper found.", file=sys.stderr)
        return 1

    accent, hover, fg = extract_dominant_accent(target)
    res = apply_accent(accent, hover, fg)
    res["wallpaper"] = str(target)
    if args.json:
        print(json.dumps(res))
    else:
        print(f"Applied wallpaper accent {accent} (hover {hover}, fg {fg}) from {target.name}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
