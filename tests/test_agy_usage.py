#!/usr/bin/env python3
"""Unit tests for yasb/scripts/agy_usage.py."""

from __future__ import annotations

import json
import sys
import tempfile
import unittest
from datetime import datetime, timedelta, timezone
from pathlib import Path
from unittest import mock

SCRIPTS_DIR = Path(__file__).resolve().parent.parent / "yasb" / "scripts"
sys.path.insert(0, str(SCRIPTS_DIR))

import agy_usage  # noqa: E402


class FormatHelpersTest(unittest.TestCase):
    def test_format_duration(self) -> None:
        self.assertEqual(agy_usage.format_duration(0), "Now")
        self.assertEqual(agy_usage.format_duration(-5), "Now")
        self.assertEqual(agy_usage.format_duration(30), "<1m")
        self.assertEqual(agy_usage.format_duration(15 * 60), "15m")
        self.assertEqual(agy_usage.format_duration(2 * 3600 + 10 * 60), "2h 10m")
        self.assertEqual(agy_usage.format_duration(2 * 86400 + 3 * 3600), "2d 3h")

    def test_format_tokens(self) -> None:
        self.assertEqual(agy_usage.format_tokens(500), "500")
        self.assertEqual(agy_usage.format_tokens(1_250), "1.2K")
        self.assertEqual(agy_usage.format_tokens(45_000), "45K")
        self.assertEqual(agy_usage.format_tokens(2_340_000), "2.3M")
        self.assertEqual(agy_usage.format_tokens(120_000_000), "120M")
        self.assertEqual(agy_usage.format_tokens(1_500_000_000), "1.50B")


class ParseAndPaceTest(unittest.TestCase):
    def test_parse_usage_payload(self) -> None:
        payload = {
            "command": {
                "data": {
                    "groups": [
                        {
                            "buckets": [
                                {
                                    "id": "gemini-5h",
                                    "remaining_fraction": 0.746,
                                    "reset_time": "2099-01-01T12:00:00Z",
                                },
                                {
                                    "id": "gemini-weekly",
                                    "remaining_fraction": 0.123,
                                    "reset_time": "2099-01-05T12:00:00Z",
                                },
                            ]
                        }
                    ]
                }
            }
        }
        with mock.patch.object(
            agy_usage,
            "scan_token_usage",
            return_value={"today": {"total": 0}, "week": {"total": 0}, "all": {"total": 0}},
        ):
            parsed = agy_usage.parse_usage_payload(payload)
        self.assertEqual(parsed["g5_pct"], 75)
        self.assertAlmostEqual(parsed["g5_frac"], 0.746)
        self.assertEqual(parsed["g5_reset_iso"], "2099-01-01T12:00:00Z")
        self.assertEqual(parsed["gw_pct"], 12)
        self.assertAlmostEqual(parsed["gw_frac"], 0.123)

    def test_compute_pace_states(self) -> None:
        now = datetime(2026, 6, 1, 12, 0, 0, tzinfo=timezone.utc)
        # 2.5h remaining out of 5h -> 50% elapsed
        reset_mid = (now + timedelta(hours=2, minutes=30)).isoformat()
        # 10 min elapsed -> too early
        reset_early = (now + timedelta(hours=4, minutes=59)).isoformat()

        depleted = agy_usage.compute_pace(0.0, reset_mid, "5h", now_utc=now)
        self.assertEqual(depleted["tier"], "crit")
        self.assertEqual(depleted["label"], "Depleted")

        self.assertIsNone(agy_usage.compute_pace(0.95, reset_early, "5h", now_utc=now))

        under = agy_usage.compute_pace(0.75, reset_mid, "5h", now_utc=now)
        self.assertEqual(under["tier"], "good")

        on_pace = agy_usage.compute_pace(0.50, reset_mid, "5h", now_utc=now)
        self.assertEqual(on_pace["tier"], "muted")
        self.assertEqual(on_pace["label"], "On pace")

        slightly_fast = agy_usage.compute_pace(0.44, reset_mid, "5h", now_utc=now)
        self.assertEqual(slightly_fast["tier"], "warn")
        self.assertIn("Slightly fast", slightly_fast["label"])

        fast_warn = agy_usage.compute_pace(0.30, reset_mid, "5h", now_utc=now)
        self.assertIn(fast_warn["tier"], ("warn", "crit"))
        self.assertIn("Fast", fast_warn["label"])

        fast_crit = agy_usage.compute_pace(0.10, reset_mid, "5h", now_utc=now)
        self.assertEqual(fast_crit["tier"], "crit")


class NotificationsTest(unittest.TestCase):
    def test_first_run_silent_baseline(self) -> None:
        data = {
            "g5_pct": 10,
            "g5_reset_iso": "2099-01-01T05:00:00Z",
            "gw_pct": 80,
            "gw_reset_iso": "2099-01-07T00:00:00Z",
        }
        events, new_state = agy_usage.evaluate_notifications(data, {})
        self.assertEqual(events, [])
        self.assertEqual(
            new_state["buckets"]["gemini-5h"]["low_notified_reset"],
            "2099-01-01T05:00:00Z",
        )
        self.assertIsNone(new_state["buckets"]["gemini-weekly"]["low_notified_reset"])

    def test_low_once_per_cycle_and_reset(self) -> None:
        reset_1 = "2099-01-01T05:00:00Z"
        reset_2 = "2099-01-01T10:00:00Z"

        # Baseline healthy
        events, state = agy_usage.evaluate_notifications(
            {"g5_pct": 60, "g5_reset_iso": reset_1}, {}
        )
        self.assertEqual(events, [])

        # Drops below LOW_THRESHOLD -> notifies once
        events, state = agy_usage.evaluate_notifications(
            {"g5_pct": 15, "g5_reset_iso": reset_1}, state
        )
        self.assertEqual(len(events), 1)
        self.assertEqual(events[0][0], "Antigravity Quota Low")

        # Repeated poll in same cycle -> no duplicate notification
        events, state = agy_usage.evaluate_notifications(
            {"g5_pct": 12, "g5_reset_iso": reset_1}, state
        )
        self.assertEqual(events, [])

        # Quota refreshes -> reset notification & clears low flag
        events, state = agy_usage.evaluate_notifications(
            {"g5_pct": 100, "g5_reset_iso": reset_2}, state
        )
        self.assertEqual(len(events), 1)
        self.assertEqual(events[0][0], "Antigravity Quota Reset")
        self.assertIsNone(state["buckets"]["gemini-5h"]["low_notified_reset"])


class StorageAndTokenCacheTest(unittest.TestCase):
    def test_save_json_atomic_no_tmp_leftover(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            target = Path(tmp) / "nested" / "cache.json"
            agy_usage._save_json(target, {"ok": True, "n": 42}, compact=True)
            self.assertTrue(target.is_file())
            self.assertEqual(json.loads(target.read_text(encoding="utf-8")), {"ok": True, "n": 42})
            self.assertEqual(list(target.parent.glob("*.tmp")), [])

    def test_scan_token_usage_v2_incremental_and_prune(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            home = Path(tmp)
            conv_dir = home / ".gemini" / "antigravity" / "brain" / "conv-1" / ".system_generated" / "logs"
            conv_dir.mkdir(parents=True)
            transcript = conv_dir / "transcript.jsonl"
            cache_file = home / "agy_token_cache.json"

            now = datetime.now(timezone.utc)
            old_ts = (now - timedelta(days=30)).isoformat()
            week_ts = (now - timedelta(days=2)).isoformat()
            today_ts = now.isoformat()

            lines = [
                json.dumps({"input_tokens": 100, "cache_read_tokens": 50, "output_tokens": 25, "created_at": old_ts}),
                json.dumps({"input_tokens": 200, "cache_read_tokens": 100, "output_tokens": 50, "created_at": week_ts}),
            ]
            transcript.write_text("\n".join(lines) + "\n", encoding="utf-8")

            brain_roots = (
                home / ".gemini" / "antigravity" / "brain",
                home / ".gemini" / "antigravity-cli" / "brain",
                home / ".gemini" / "antigravity-ide" / "brain",
            )
            with mock.patch.object(agy_usage, "BRAIN_ROOTS", brain_roots), mock.patch.object(
                agy_usage, "TOKEN_CACHE_FILE", cache_file
            ):
                # 1. Initial scan
                r1 = agy_usage.scan_token_usage()
                self.assertEqual(r1["all"]["total"], 525)
                self.assertEqual(r1["week"]["total"], 350)
                self.assertEqual(r1["today"]["total"], 0)
                c1 = json.loads(cache_file.read_text(encoding="utf-8"))
                self.assertEqual(c1[str(transcript)]["v"], 2)

                # 2. Unchanged fast-path cache hit (zero transcript reads)
                real_open = Path.open

                def guarded_open(self_path, *args, **kwargs):
                    if self_path == transcript:
                        raise AssertionError("should not reopen unchanged transcript")
                    return real_open(self_path, *args, **kwargs)

                with mock.patch.object(Path, "open", autospec=True, side_effect=guarded_open):
                    r2 = agy_usage.scan_token_usage()
                self.assertEqual(r2, r1)

                # 3. Incremental append updates today/week/all accurately
                with transcript.open("a", encoding="utf-8") as fh:
                    fh.write(
                        json.dumps(
                            {
                                "input_tokens": 400,
                                "cache_read_tokens": 0,
                                "output_tokens": 100,
                                "created_at": today_ts,
                            }
                        )
                        + "\n"
                    )
                r3 = agy_usage.scan_token_usage()
                self.assertEqual(r3["all"]["total"], 1025)
                self.assertEqual(r3["week"]["total"], 850)
                self.assertEqual(r3["today"]["total"], 500)

                # 4. Deleted transcript is pruned from cache
                transcript.unlink()
                r4 = agy_usage.scan_token_usage()
                self.assertEqual(r4["all"]["total"], 0)
                c4 = json.loads(cache_file.read_text(encoding="utf-8"))
                self.assertEqual(c4, {})


if __name__ == "__main__":
    unittest.main()
