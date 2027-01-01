#!/usr/bin/env python3
"""Unit tests for yasb/scripts/keybinds_hud.py."""

from __future__ import annotations

import json
import sys
import unittest
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parent.parent
SCRIPTS_DIR = REPO_ROOT / "yasb" / "scripts"
sys.path.insert(0, str(SCRIPTS_DIR))

import keybinds_hud  # noqa: E402


class KeybindsHudTest(unittest.TestCase):
    def test_normalize_shortcut(self) -> None:
        self.assertEqual(keybinds_hud.normalize_shortcut("Ctrl + Alt + G"), "alt+ctrl+g")
        self.assertEqual(keybinds_hud.normalize_shortcut("alt+oem_2"), "alt+/")
        self.assertEqual(keybinds_hud.normalize_shortcut("Alt + Shift + D"), "alt+shift+d")

    def test_parse_repo_configs_have_zero_global_collisions(self) -> None:
        glaze_text = (REPO_ROOT / "glazewm" / "config.yaml").read_text(encoding="utf-8")
        yasb_text = (REPO_ROOT / "yasb" / "config.yaml").read_text(encoding="utf-8")
        flow_data = json.loads((REPO_ROOT / "flow-launcher" / "Settings" / "Settings.json").read_text(encoding="utf-8"))
        wt_data = json.loads((REPO_ROOT / "windows-terminal" / "settings.json").read_text(encoding="utf-8"))

        glaze_entries = keybinds_hud.parse_glazewm_keybindings(glaze_text)
        yasb_entries = keybinds_hud.parse_yasb_keybindings(yasb_text)
        flow_entries = keybinds_hud.parse_flow_keybindings(flow_data)
        wt_entries = keybinds_hud.parse_wt_keybindings(wt_data)

        self.assertGreaterEqual(len(glaze_entries), 30)
        self.assertGreaterEqual(len(yasb_entries), 1)
        self.assertGreaterEqual(len(flow_entries), 2)
        self.assertGreaterEqual(len(wt_entries), 3)

        all_entries = glaze_entries + yasb_entries + flow_entries + wt_entries
        collisions = keybinds_hud.detect_collisions(all_entries)
        self.assertEqual(collisions, set(), f"Unexpected keybind collisions: {collisions}")

    def test_detect_collisions_catches_duplicates(self) -> None:
        entries = [
            {"app": "GlazeWM", "scope": "GlazeWM", "keys": ["alt+g"]},
            {"app": "Flow", "scope": "Flow", "keys": ["Alt + G"]},
            {"app": "Terminal", "scope": "Terminal:local", "keys": ["alt+g"]},
        ]
        self.assertEqual(keybinds_hud.detect_collisions(entries), {"alt+g"})


if __name__ == "__main__":
    unittest.main()
