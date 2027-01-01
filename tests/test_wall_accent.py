#!/usr/bin/env python3
"""Unit tests for yasb/scripts/wall_accent.py."""

from __future__ import annotations

import sys
import tempfile
import unittest
from pathlib import Path

SCRIPTS_DIR = Path(__file__).resolve().parent.parent / "yasb" / "scripts"
sys.path.insert(0, str(SCRIPTS_DIR))

import wall_accent  # noqa: E402


class WallAccentTest(unittest.TestCase):
    def test_color_helpers(self) -> None:
        self.assertEqual(wall_accent.darken_hex("#ffffff", 0.5), "#808080")
        self.assertEqual(wall_accent.contrast_fg("#ffffff"), "#000000")
        self.assertEqual(wall_accent.contrast_fg("#111111"), "#ffffff")

    def test_score_pixels_vivid_and_monochrome(self) -> None:
        # Predominantly vivid blue -> picks blue hue
        samples = [(40, 120, 230)] * 40 + [(20, 20, 20)] * 20
        accent, hover, fg = wall_accent.score_pixels(samples)
        r, g, b = wall_accent.hex_to_rgb(accent)
        self.assertGreater(b, r)
        self.assertTrue(hover.startswith("#"))
        self.assertIn(fg, ("#000000", "#ffffff"))

        # Pure greyscale falls back to DEFAULT_ACCENT
        mono = [(128, 128, 128)] * 30 + [(10, 10, 10)] * 10
        accent_m, _, _ = wall_accent.score_pixels(mono)
        self.assertEqual(accent_m, wall_accent.DEFAULT_ACCENT)

    def test_update_glazewm_border_preserves_other_windows(self) -> None:
        sample = (
            "window_effects:\n"
            "  focused_window:\n"
            "    border:\n"
            "      enabled: true\n"
            "      color: '#4c6a92'\n"
            "  other_windows:\n"
            "    border:\n"
            "      enabled: true\n"
            "      color: '#1f2022'\n"
        )
        with tempfile.TemporaryDirectory() as tmp:
            p = Path(tmp) / "config.yaml"
            p.write_text(sample, encoding="utf-8")
            self.assertTrue(wall_accent.update_glazewm_border(p, "#ff6600"))
            out = p.read_text(encoding="utf-8")
            self.assertIn("color: '#ff6600'", out)
            self.assertIn("color: '#1f2022'", out)
            # Second call with same color is a no-op
            self.assertFalse(wall_accent.update_glazewm_border(p, "#ff6600"))

    def test_update_yasb_accent(self) -> None:
        css = (
            ":root {\n"
            "    --yasb-accent: #4cc2ff;\n"
            "    --yasb-accent-hover: #40ace2;\n"
            "    --yasb-accent-fg: #000000;\n"
            "}\n"
        )
        with tempfile.TemporaryDirectory() as tmp:
            p = Path(tmp) / "styles.css"
            p.write_text(css, encoding="utf-8")
            self.assertTrue(wall_accent.update_yasb_accent(p, "#cba6f7", "#b4befe", "#11111b"))
            out = p.read_text(encoding="utf-8")
            self.assertIn("--yasb-accent: #cba6f7;", out)
            self.assertIn("--yasb-accent-hover: #b4befe;", out)
            self.assertIn("--yasb-accent-fg: #11111b;", out)


if __name__ == "__main__":
    unittest.main()
