#!/usr/bin/env python3
"""YASB CustomWidget helper for monitoring Google Antigravity (agy) usage quotas & tokens."""

from __future__ import annotations

import json
import os
import shutil
import subprocess
import sys
import time
from datetime import datetime, timedelta, timezone
from pathlib import Path
from xml.sax.saxutils import escape as xml_escape

if sys.stdout is not None and hasattr(sys.stdout, "reconfigure"):
    sys.stdout.reconfigure(encoding="utf-8")

CACHE_FILE = Path(__file__).with_name("agy_usage_cache.json")
TOKEN_CACHE_FILE = Path(__file__).with_name("agy_token_cache.json")
NOTIFY_STATE_FILE = Path(__file__).with_name("agy_notify_state.json")
LOW_THRESHOLD = 20
LOCK_FILE = Path(__file__).with_name("agy_fetch.lock")
ACTIVE_COOLDOWN_SECS = 15
IDLE_REFRESH_SECS = 180
ERROR_BACKOFF_SECS = 60
RESET_GRACE_SECS = 5
LOCK_STALE_SECS = 45
BRAIN_ROOTS = (
    Path.home() / ".gemini" / "antigravity" / "brain",
    Path.home() / ".gemini" / "antigravity-cli" / "brain",
    Path.home() / ".gemini" / "antigravity-ide" / "brain",
)

WINDOW_SECS = {
    "5h": 5 * 3600,
    "weekly": 7 * 86400,
}

DAY_ABBR = ("Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun")
TOAST_AUMID = (
    r"{1AC14E77-02E7-4E5D-B744-2EB1AE5198B7}"
    r"\WindowsPowerShell\v1.0\powershell.exe"
)


def find_agy_executable() -> str:
    default_path = Path(os.environ.get("LOCALAPPDATA", "")) / "agy" / "bin" / "agy.exe"
    if default_path.is_file():
        return str(default_path)
    return shutil.which("agy") or "agy"


def _hidden_win_kwargs() -> dict:
    if sys.platform != "win32":
        return {}
    si = subprocess.STARTUPINFO()
    si.dwFlags |= subprocess.STARTF_USESHOWWINDOW
    si.wShowWindow = subprocess.SW_HIDE
    return {
        "startupinfo": si,
        "creationflags": subprocess.CREATE_NO_WINDOW,
    }


def _parse_iso(reset_iso: str | None) -> datetime | None:
    if not reset_iso or reset_iso.startswith("1970-01-01"):
        return None
    try:
        dt = datetime.fromisoformat(reset_iso.replace("Z", "+00:00"))
        if dt.tzinfo is None:
            dt = dt.replace(tzinfo=timezone.utc)
        return dt
    except ValueError:
        return None


def format_duration(delta_secs: float) -> str:
    secs = int(delta_secs)
    if secs <= 0:
        return "Now"

    days, rem = divmod(secs, 86400)
    hours, rem = divmod(rem, 3600)
    minutes = rem // 60

    if days > 0:
        return f"{days}d {hours}h"
    if hours > 0:
        return f"{hours}h {minutes}m"
    if minutes > 0:
        return f"{minutes}m"
    return "<1m"


def format_countdown(reset_iso: str | None) -> str:
    if not reset_iso or reset_iso.startswith("1970-01-01"):
        return "Full"
    reset_dt = _parse_iso(reset_iso)
    if reset_dt is None:
        return "—"
    delta_secs = (reset_dt - datetime.now(timezone.utc)).total_seconds()
    return format_duration(delta_secs)


def format_reset_time(reset_iso: str | None) -> str | None:
    """Return local wall-clock reset time (e.g. '13:48' or 'Sun 08:23')."""
    reset_dt = _parse_iso(reset_iso)
    if reset_dt is None:
        return None
    if (reset_dt - datetime.now(timezone.utc)).total_seconds() <= 0:
        return None
    local_reset = reset_dt.astimezone()
    local_now = datetime.now().astimezone()
    hhmm = local_reset.strftime("%H:%M")
    if local_reset.date() == local_now.date():
        return hhmm
    return f"{DAY_ABBR[local_reset.weekday()]} {hhmm}"


def format_tokens(count: int) -> str:
    if count >= 1_000_000_000:
        return f"{count / 1_000_000_000:.2f}B"
    if count >= 100_000_000:
        return f"{count / 1_000_000:.0f}M"
    if count >= 1_000_000:
        return f"{count / 1_000_000:.1f}M"
    if count >= 10_000:
        return f"{count / 1_000:.0f}K"
    if count >= 1_000:
        return f"{count / 1_000:.1f}K"
    return str(count)


def compute_pace(
    frac: float | None,
    reset_iso: str | None,
    window_key: str,
    now_utc: datetime | None = None,
) -> dict | None:
    """Compare quota used vs window elapsed to indicate burn pace & ETA to 0%."""
    window_secs = WINDOW_SECS.get(window_key)
    if frac is None or window_secs is None:
        return None
    reset_dt = _parse_iso(reset_iso)
    if reset_dt is None:
        return None

    now = now_utc or datetime.now(timezone.utc)
    delta_secs = (reset_dt - now).total_seconds()
    if delta_secs <= 0 or delta_secs > window_secs + 60:
        return None

    frac_val = max(0.0, min(1.0, float(frac)))
    used = 1.0 - frac_val
    elapsed = max(0.0, window_secs - delta_secs)

    if frac_val <= 0.0:
        return {
            "label": "Depleted",
            "tier": "crit",
            "ratio": float("inf"),
            "tooltip": "Quota exhausted for the current window.",
        }

    min_elapsed = 300 if window_key == "5h" else 1800
    if used < 0.005 or elapsed < min_elapsed:
        return None

    expected_used = max(1e-6, elapsed / window_secs)
    ratio = used / expected_used
    rate_per_sec = used / elapsed
    tte_secs = frac_val / rate_per_sec if rate_per_sec > 0 else float("inf")
    proj_remaining = max(0, min(100, round((1.0 - rate_per_sec * window_secs) * 100)))

    tooltip = (
        f"Used {used * 100:.0f}% with {expected_used * 100:.0f}% of window elapsed "
        f"({ratio:.2f}× linear pace). Projected remaining at reset: {proj_remaining}%."
    )

    if ratio >= 1.15 and tte_secs < delta_secs:
        tier = "crit" if tte_secs < delta_secs * 0.5 else "warn"
        label = f"Fast · ~{format_duration(tte_secs)} to 0%"
    elif ratio >= 1.10:
        tier = "warn"
        label = f"Slightly fast · {ratio:.1f}×"
    elif ratio <= 0.80:
        tier = "good"
        label = f"Under pace · {ratio:.1f}×"
    else:
        tier = "muted"
        label = "On pace"

    return {
        "label": label,
        "tier": tier,
        "ratio": ratio,
        "tooltip": tooltip,
    }


def _load_json(path: Path) -> dict:
    if not path.is_file():
        return {}
    try:
        return json.loads(path.read_text(encoding="utf-8"))
    except Exception:
        return {}


def _save_json(path: Path, data: dict, compact: bool = False) -> None:
    tmp_path = path.with_name(f".{path.name}.{os.getpid()}.{time.time_ns()}.tmp")
    try:
        text = (
            json.dumps(data, ensure_ascii=False, separators=(",", ":"))
            if compact
            else json.dumps(data, ensure_ascii=False)
        )
        path.parent.mkdir(parents=True, exist_ok=True)
        tmp_path.write_text(text, encoding="utf-8")
        os.replace(tmp_path, path)
    except Exception:
        try:
            if tmp_path.exists():
                tmp_path.unlink()
        except OSError:
            pass


def _parse_transcript_lines(
    lines,
    prune_ts: float,
    recent_out: list[list[int]],
) -> tuple[int, int, int]:
    """Parse transcript JSONL lines and return (in, cache, out) deltas."""
    d_in = 0
    d_cache = 0
    d_out = 0
    for raw_line in lines:
        line = (
            raw_line.decode("utf-8", errors="ignore")
            if isinstance(raw_line, (bytes, bytearray))
            else raw_line
        )
        if '"input_tokens"' not in line:
            continue
        try:
            obj = json.loads(line)
        except ValueError:
            continue
        inp = int(obj.get("input_tokens") or 0)
        cac = int(obj.get("cache_read_tokens") or 0)
        out = int(obj.get("output_tokens") or 0)
        if not (inp or cac or out):
            continue

        d_in += inp
        d_cache += cac
        d_out += out

        dt = _parse_iso(obj.get("created_at"))
        if dt is not None:
            ts_int = int(dt.timestamp())
            if ts_int >= prune_ts:
                recent_out.append([ts_int, inp, cac, out])
    return d_in, d_cache, d_out


def scan_token_usage() -> dict:
    """Scan local Antigravity App & CLI transcripts incrementally for token totals."""
    now_utc = datetime.now(timezone.utc)
    today_start_ts = (
        datetime.now()
        .astimezone()
        .replace(hour=0, minute=0, second=0, microsecond=0)
        .astimezone(timezone.utc)
        .timestamp()
    )
    week_start_ts = (now_utc - timedelta(days=7)).timestamp()
    prune_ts = (now_utc - timedelta(days=8)).timestamp()

    transcript_files: list[Path] = []
    for root in BRAIN_ROOTS:
        if root.is_dir():
            transcript_files.extend(root.glob("*/.system_generated/logs/transcript.jsonl"))

    file_cache = _load_json(TOKEN_CACHE_FILE)
    cache_dirty = False
    seen_keys: set[str] = set()

    today = {"in": 0, "cache": 0, "out": 0}
    week = {"in": 0, "cache": 0, "out": 0}
    total = {"in": 0, "cache": 0, "out": 0}

    def tally_recent(recent_entries: list[list[int]]) -> None:
        for entry in recent_entries:
            if not isinstance(entry, list) or len(entry) != 4:
                continue
            ts_val, inp, cac, out = entry
            if ts_val >= week_start_ts:
                week["in"] += inp
                week["cache"] += cac
                week["out"] += out
            if ts_val >= today_start_ts:
                today["in"] += inp
                today["cache"] += cac
                today["out"] += out

    for path in transcript_files:
        key = str(path)
        seen_keys.add(key)
        try:
            st = path.stat()
        except OSError:
            continue

        mtime = st.st_mtime
        size = st.st_size
        cached = file_cache.get(key)
        is_v2 = isinstance(cached, dict) and cached.get("v") == 2

        # Fast path: unchanged v2 entry requires zero file I/O
        if is_v2 and cached.get("mtime") == mtime and cached.get("size") == size:
            raw_recent = cached.get("recent")
            recent = (
                [e for e in raw_recent if isinstance(e, list) and len(e) == 4 and e[0] >= prune_ts]
                if isinstance(raw_recent, list)
                else []
            )
            total["in"] += int(cached.get("in") or 0)
            total["cache"] += int(cached.get("cache") or 0)
            total["out"] += int(cached.get("out") or 0)
            tally_recent(recent)
            if isinstance(raw_recent, list) and len(recent) != len(raw_recent):
                cached["recent"] = recent
                cache_dirty = True
            continue

        # Incremental append path: read only newly appended bytes
        cached_size = int(cached.get("size") or 0) if is_v2 else 0
        if is_v2 and size > cached_size:
            raw_recent = cached.get("recent")
            recent = (
                [e for e in raw_recent if isinstance(e, list) and len(e) == 4 and e[0] >= prune_ts]
                if isinstance(raw_recent, list)
                else []
            )
            f_in = int(cached.get("in") or 0)
            f_cache = int(cached.get("cache") or 0)
            f_out = int(cached.get("out") or 0)
            try:
                with path.open("rb") as fh:
                    fh.seek(cached_size)
                    d_in, d_cache, d_out = _parse_transcript_lines(fh, prune_ts, recent)
            except OSError:
                continue
            f_in += d_in
            f_cache += d_cache
            f_out += d_out
        else:
            # Full parse fallback for new, truncated, or v1 cache entries
            recent = []
            try:
                with path.open("rb") as fh:
                    f_in, f_cache, f_out = _parse_transcript_lines(fh, prune_ts, recent)
            except OSError:
                continue

        total["in"] += f_in
        total["cache"] += f_cache
        total["out"] += f_out
        tally_recent(recent)

        file_cache[key] = {
            "v": 2,
            "mtime": mtime,
            "size": size,
            "in": f_in,
            "cache": f_cache,
            "out": f_out,
            "recent": recent,
        }
        cache_dirty = True

    stale_keys = [k for k in file_cache if k not in seen_keys]
    if stale_keys:
        for k in stale_keys:
            del file_cache[k]
        cache_dirty = True

    if cache_dirty:
        _save_json(TOKEN_CACHE_FILE, file_cache, compact=True)

    def summarize(bucket: dict) -> dict:
        return {
            "in": bucket["in"],
            "cache": bucket["cache"],
            "out": bucket["out"],
            "total": bucket["in"] + bucket["cache"] + bucket["out"],
        }

    return {
        "today": summarize(today),
        "week": summarize(week),
        "all": summarize(total),
    }


def parse_usage_payload(payload: dict) -> dict:
    groups = payload.get("command", {}).get("data", {}).get("groups", [])
    buckets: dict[str, dict] = {}

    for group in groups:
        for bucket in group.get("buckets", []):
            bucket_id = bucket.get("id")
            if bucket_id:
                buckets[bucket_id] = bucket

    def extract(bucket_id: str) -> tuple[int | None, float | None, str | None]:
        b = buckets.get(bucket_id)
        if not b:
            return None, None, None
        raw_frac = b.get("remaining_fraction")
        frac = float(raw_frac) if raw_frac is not None else None
        pct = round(frac * 100) if frac is not None else None
        return pct, frac, b.get("reset_time")

    g5_pct, g5_frac, g5_reset = extract("gemini-5h")
    gw_pct, gw_frac, gw_reset = extract("gemini-weekly")

    return {
        "g5_pct": g5_pct,
        "g5_frac": g5_frac,
        "g5_reset_iso": g5_reset,
        "gw_pct": gw_pct,
        "gw_frac": gw_frac,
        "gw_reset_iso": gw_reset,
        "tokens": scan_token_usage(),
        "updated_at": datetime.now().strftime("%H:%M"),
        "updated_ts": time.time(),
    }


def evaluate_notifications(data: dict, state: dict) -> tuple[list[tuple[str, str]], dict]:
    """Compare current usage against previous notification state.

    Returns (events, new_state) where events is a list of (title, body) tuples.
    First run (no prior bucket state) initializes baseline silently without firing.
    """
    prev_buckets = state.get("buckets") if isinstance(state.get("buckets"), dict) else {}
    new_buckets: dict[str, dict] = {}
    events: list[tuple[str, str]] = []

    tracked = (
        ("gemini-5h", "5-Hour Limit", data.get("g5_pct"), data.get("g5_reset_iso")),
        ("gemini-weekly", "Weekly Limit", data.get("gw_pct"), data.get("gw_reset_iso")),
    )

    for bucket_id, label, pct, reset_iso in tracked:
        if pct is None:
            continue
        prev = prev_buckets.get(bucket_id)
        low_notified_reset = prev.get("low_notified_reset") if isinstance(prev, dict) else None
        reset_key = reset_iso or "none"

        if isinstance(prev, dict):
            prev_pct = prev.get("pct")
            prev_reset = prev.get("reset_iso")

            # Reset notification
            if prev_pct is not None:
                refreshed = (
                    (prev_pct <= 90 and pct >= 99 and prev_reset != reset_iso)
                    or (prev_pct < LOW_THRESHOLD and pct >= 95)
                    or (
                        bool(prev_reset)
                        and bool(reset_iso)
                        and prev_reset != reset_iso
                        and pct >= prev_pct + 20
                    )
                )
                if refreshed:
                    events.append(
                        ("Antigravity Quota Reset", f"{label} has refreshed to {pct}%.")
                    )
                    low_notified_reset = None

            # Low-quota notification (once per reset cycle)
            if pct < LOW_THRESHOLD and low_notified_reset != reset_key:
                cd = format_countdown(reset_iso)
                clock = format_reset_time(reset_iso)
                when = (
                    f"resets in {cd} ({clock})"
                    if clock
                    else f"resets in {cd}" if cd not in ("Full", "—", "Now") else cd
                )
                events.append(
                    ("Antigravity Quota Low", f"{label} is down to {pct}% ({when}).")
                )
                low_notified_reset = reset_key
            elif pct >= LOW_THRESHOLD:
                low_notified_reset = None
        else:
            # First run: seed state silently; suppress immediate alert on already-low bucket
            low_notified_reset = reset_key if pct < LOW_THRESHOLD else None

        new_buckets[bucket_id] = {
            "pct": pct,
            "reset_iso": reset_iso,
            "low_notified_reset": low_notified_reset,
        }

    return events, {"buckets": new_buckets}


def send_toast(title: str, body: str) -> None:
    """Fire a non-blocking Windows toast notification without external packages."""
    if sys.platform != "win32" or os.environ.get("AGY_DISABLE_TOASTS") == "1":
        return

    safe_title = xml_escape(title, {"'": "&apos;"})
    safe_body = xml_escape(body, {"'": "&apos;"})
    ps_script = (
        "[Windows.UI.Notifications.ToastNotificationManager, "
        "Windows.UI.Notifications, ContentType = WindowsRuntime] | Out-Null; "
        "[Windows.Data.Xml.Dom.XmlDocument, Windows.Data.Xml.Dom.XmlDocument, "
        "ContentType = WindowsRuntime] | Out-Null; "
        f"$xml = New-Object Windows.Data.Xml.Dom.XmlDocument; "
        f"$xml.LoadXml('<toast><visual><binding template=\"ToastGeneric\">"
        f"<text>{safe_title}</text><text>{safe_body}</text>"
        f"</binding></visual></toast>'); "
        "$toast = [Windows.UI.Notifications.ToastNotification]::new($xml); "
        f"[Windows.UI.Notifications.ToastNotificationManager]::CreateToastNotifier('{TOAST_AUMID}').Show($toast)"
    )

    kwargs = _hidden_win_kwargs()
    try:
        subprocess.Popen(
            ["powershell", "-NoProfile", "-NonInteractive", "-Command", ps_script],
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
            stdin=subprocess.DEVNULL,
            **kwargs,
        )
    except Exception:
        pass


def check_and_notify(data: dict) -> None:
    state = _load_json(NOTIFY_STATE_FILE)
    events, new_state = evaluate_notifications(data, state)
    if new_state != state:
        _save_json(NOTIFY_STATE_FILE, new_state)
    for title, body in events:
        send_toast(title, body)


def get_latest_transcript_mtime() -> float:
    """Return the newest transcript.jsonl mtime across Antigravity brain roots."""
    latest = 0.0
    for root in BRAIN_ROOTS:
        if not root.is_dir():
            continue
        try:
            with os.scandir(root) as entries:
                for entry in entries:
                    try:
                        if not entry.is_dir(follow_symlinks=False):
                            continue
                        transcript_path = os.path.join(
                            entry.path, ".system_generated", "logs", "transcript.jsonl"
                        )
                        mtime = os.stat(transcript_path).st_mtime
                        if mtime > latest:
                            latest = mtime
                    except OSError:
                        continue
        except OSError:
            continue
    return latest


def _is_fetch_locked(now: float | None = None) -> bool:
    cur = time.time() if now is None else now
    try:
        return (cur - LOCK_FILE.stat().st_mtime) < LOCK_STALE_SECS
    except OSError:
        return False


def _try_acquire_fetch_lock() -> bool:
    LOCK_FILE.parent.mkdir(parents=True, exist_ok=True)
    for attempt in range(2):
        try:
            fd = os.open(str(LOCK_FILE), os.O_CREAT | os.O_EXCL | os.O_WRONLY)
            try:
                os.write(fd, f"{os.getpid()}:{time.time():.3f}\n".encode("ascii"))
            finally:
                os.close(fd)
            return True
        except FileExistsError:
            if attempt == 0:
                try:
                    age = time.time() - LOCK_FILE.stat().st_mtime
                except OSError:
                    continue
                if age >= LOCK_STALE_SECS:
                    try:
                        LOCK_FILE.unlink()
                    except OSError:
                        pass
                    continue
            return False
        except OSError:
            return False
    return False


def _release_fetch_lock() -> None:
    try:
        LOCK_FILE.unlink()
    except OSError:
        pass


def should_trigger_fetch(cached: dict | None, now: float | None = None) -> bool:
    """Return True when a live agy usage fetch should run."""
    cur = time.time() if now is None else now
    if not isinstance(cached, dict) or not cached:
        return True

    updated_ts = float(cached.get("updated_ts") or 0.0)
    last_attempt_ts = float(cached.get("last_attempt_ts") or updated_ts)

    if cached.get("stale"):
        return (cur - last_attempt_ts) >= ERROR_BACKOFF_SECS

    if (cur - last_attempt_ts) < ACTIVE_COOLDOWN_SECS:
        return False

    if (cur - updated_ts) >= IDLE_REFRESH_SECS:
        return True

    for key in ("g5_reset_iso", "gw_reset_iso"):
        reset_dt = _parse_iso(cached.get(key))
        if reset_dt is not None:
            reset_ts = reset_dt.timestamp()
            if cur >= reset_ts + RESET_GRACE_SECS and updated_ts < reset_ts + RESET_GRACE_SECS:
                return True

    if get_latest_transcript_mtime() > updated_ts:
        return True

    return False


def fetch_and_update_cache(force: bool = False) -> tuple[dict | None, bool, str | None]:
    """Fetch live usage under a single-flight lock and persist the cache."""
    acquired = _try_acquire_fetch_lock()
    if not acquired and force:
        deadline = time.monotonic() + 3.0
        while not acquired and time.monotonic() < deadline:
            time.sleep(0.2)
            acquired = _try_acquire_fetch_lock()
    if not acquired:
        return load_cache(), False, None

    try:
        if not force:
            cached = load_cache()
            if cached and not should_trigger_fetch(cached):
                return cached, bool(cached.get("stale", False)), cached.get("last_error")

        try:
            data = fetch_live_usage()
            now = time.time()
            data["stale"] = False
            data["last_error"] = None
            data["last_attempt_ts"] = now
            save_cache(data)
            check_and_notify(data)
            return data, False, None
        except Exception as exc:
            err = str(exc)
            cached = load_cache()
            if isinstance(cached, dict):
                cached["stale"] = True
                cached["last_error"] = err
                cached["last_attempt_ts"] = time.time()
                save_cache(cached)
            return cached, True, err
    finally:
        _release_fetch_lock()


def spawn_background_fetch(force: bool = False) -> None:
    """Launch a detached hidden --fetch worker if none is already running."""
    if not force and _is_fetch_locked():
        return

    pythonw = Path(sys.executable).with_name("pythonw.exe")
    exe = str(pythonw if pythonw.is_file() else sys.executable)
    cmd = [exe, str(Path(__file__).resolve()), "--fetch"]
    if force:
        cmd.append("--force")

    kwargs = _hidden_win_kwargs()
    if sys.platform == "win32":
        kwargs["creationflags"] = kwargs.get("creationflags", 0) | getattr(
            subprocess, "DETACHED_PROCESS", 0
        )

    try:
        subprocess.Popen(
            cmd,
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
            stdin=subprocess.DEVNULL,
            **kwargs,
        )
    except Exception:
        pass


def fetch_live_usage() -> dict:
    agy_exe = find_agy_executable()
    env = os.environ.copy()
    # Prevent agy.exe from spawning its detached background auto-updater on
    # periodic widget polls — on Windows with a delegated default terminal,
    # that updater spawns a console that briefly pops up and steals focus.
    # Must be "true" (not "1").
    env["AGY_CLI_DISABLE_AUTO_UPDATE"] = "true"

    proc = subprocess.run(
        [agy_exe, "usage", "--json"],
        capture_output=True,
        text=True,
        encoding="utf-8",
        timeout=20,
        env=env,
        **_hidden_win_kwargs(),
    )
    if proc.returncode != 0:
        raise RuntimeError(proc.stderr.strip() or f"agy exited with {proc.returncode}")

    payload = json.loads(proc.stdout)
    if payload.get("status") != "SUCCESS":
        raise RuntimeError(f"Unexpected status: {payload.get('status')}")

    return parse_usage_payload(payload)


def load_cache() -> dict | None:
    if not CACHE_FILE.is_file():
        return None
    try:
        return json.loads(CACHE_FILE.read_text(encoding="utf-8"))
    except Exception:
        return None


def save_cache(data: dict) -> None:
    _save_json(CACHE_FILE, data)


def pct_str(val: int | None) -> str:
    return f"{val}%" if val is not None else "--%"


def reset_clause(reset_iso: str | None) -> str:
    cd = format_countdown(reset_iso)
    if cd in ("Full", "—"):
        return f"({cd})"
    if cd == "Now":
        return "(refreshing)"
    clock = format_reset_time(reset_iso)
    if clock:
        return f"(resets in {cd} · {clock})"
    return f"(resets in {cd})"


def build_output(raw: dict | None, stale: bool, error: str | None = None) -> dict:
    if raw is None:
        return {
            "icon": "⚠",
            "main": "~--% · --%",
            "alt": "~Offline",
            "tooltip": f"Antigravity Usage (Offline)\n{error or 'Unable to fetch quota'}",
            "stale": True,
            "low": False,
        }

    g5 = raw.get("g5_pct")
    gw = raw.get("gw_pct")
    g5_reset = raw.get("g5_reset_iso")
    gw_reset = raw.get("gw_reset_iso")

    tokens = raw.get("tokens") or {
        "today": {"total": 0},
        "week": {"total": 0},
        "all": {"total": 0},
    }
    t_today = format_tokens(tokens["today"]["total"])
    t_week = format_tokens(tokens["week"]["total"])
    t_all = format_tokens(tokens["all"]["total"])

    pcts = [p for p in (g5, gw) if p is not None]
    is_low = bool(pcts) and min(pcts) < LOW_THRESHOLD

    prefix = "~" if stale else ""
    warn = "⚠ " if is_low else ""
    icon = "⚠" if is_low else "✦"

    main_text = f"{warn}{prefix}{pct_str(g5)} · {pct_str(gw)}"
    alt_text = f"{warn}{prefix}{t_today} today · {t_week} 7d"

    updated = raw.get("updated_at", "--:--")
    header = (
        f"Antigravity Usage (Cached {updated} · offline)"
        if stale
        else f"Antigravity Usage (Updated {updated})"
    )
    lines = [
        header,
        f"5-Hour Limit:  {pct_str(g5):>4}  {reset_clause(g5_reset)}",
        f"Weekly Limit:  {pct_str(gw):>4}  {reset_clause(gw_reset)}",
        f"Tokens Today:  {t_today}",
        f"Tokens 7d:     {t_week}  (Total: {t_all})",
    ]

    return {
        "icon": icon,
        "main": main_text,
        "alt": alt_text,
        "tooltip": "\n".join(lines),
        "stale": stale,
        "low": is_low,
    }


def main() -> None:
    args = sys.argv[1:]
    if "--fetch" in args:
        data, stale, err = fetch_and_update_cache(force=("--force" in args))
        if "--print" in args:
            print(json.dumps(build_output(data, stale=stale, error=err), ensure_ascii=False))
        return

    cached = load_cache()
    if cached is None:
        data, stale, err = fetch_and_update_cache(force=True)
        output = build_output(data, stale=stale, error=err)
    else:
        if should_trigger_fetch(cached):
            spawn_background_fetch(force=False)
        output = build_output(
            cached,
            stale=bool(cached.get("stale", False)),
            error=cached.get("last_error"),
        )

    print(json.dumps(output, ensure_ascii=False))


if __name__ == "__main__":
    main()
