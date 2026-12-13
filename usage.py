"""Read local usage counters and optional provider quotas for the Plasma widget."""

import datetime as dt
import fcntl
import getpass
import hashlib
import http.client
import json
import math
import os
import shutil
import sqlite3
import subprocess
import sys
import time
from pathlib import Path

HOME = Path.home()
DATA = Path(os.getenv("XDG_DATA_HOME") or HOME / ".local/share")
CACHE = Path(os.getenv("XDG_CACHE_HOME") or HOME / ".cache") / "ai-usage"
CONFIG = Path(os.getenv("XDG_CONFIG_HOME") or HOME / ".config") / "ai-usage"
NAMES = {
    "codex": "Codex",
    "claude": "Claude Code",
    "agy": "Antigravity",
    "go": "OpenCode Go",
    "cmd": "Command Code GOAT",
}


def read(path):
    try:
        value = json.loads(path.read_bytes())
        return value if isinstance(value, dict) else {}
    except (OSError, ValueError):
        return {}


def write(path, value):
    tmp = path.with_suffix(f".{os.getpid()}.tmp")
    tmp.write_text(json.dumps(value, separators=(",", ":")))
    tmp.replace(path)


def epoch(value):
    if isinstance(value, str):
        return int(dt.datetime.fromisoformat(value).timestamp())
    if not isinstance(value, (int, float)) or not math.isfinite(value):
        raise ValueError("timestamp")
    return int(value / 1000 if value > 1e11 else value)


def meter(label, used, reset=None):
    if not isinstance(used, (int, float)) or not 0 <= used <= 100:
        raise ValueError("percentage")
    return {
        "label": label,
        "used": round(used, 2),
        "reset": epoch(reset) if reset else 0,
    }


def codex_limits(raw):
    if not raw or raw.get("limit_id") not in (None, "codex"):
        return []
    result = []
    for name in ("primary", "secondary"):
        item = raw.get(name)
        if item and item.get("used_percent") is not None:
            minutes = item.get("window_minutes") or 0
            label = {300: "5h", 10080: "7d"}.get(
                minutes, f"{minutes}m" if minutes else name
            )
            result.append(meter(label, item["used_percent"], item.get("resets_at")))
    return result


def claude_status(data):
    limits = data.get("rate_limits") or {}
    meters = [
        meter(label, limits[k]["used_percentage"], limits[k].get("resets_at"))
        for k, label in (("five_hour", "5h"), ("seven_day", "7d"))
        if (limits.get(k) or {}).get("used_percentage") is not None
    ]
    if meters:
        write(CACHE / "claude.json", {"at": int(time.time()), "meters": meters})
    print("  ".join(f"{m['label']} {m['used']:g}%" for m in meters))


def service_limits(key, raw):
    if key == "go":
        windows = raw["usage"]
        return [
            meter(label, windows[k]["percent"], windows[k].get("resetsAt"))
            for k, label in (("rolling", "5h"), ("weekly", "7d"), ("monthly", "月"))
            if windows.get(k)
        ]
    if key == "cmd":
        windows = raw["windowLimits"]
        return [
            meter(label, w["used"] * 100 / w["cap"], w.get("resetAt"))
            for k, label in (("fiveHour", "5h"), ("weekly", "7d"))
            if (w := windows.get(k)) and w.get("cap", 0) > 0
        ]
    return [
        meter(b["id"], 100 * (1 - b["remaining_fraction"]), b.get("reset_time"))
        for group in raw["command"]["data"]["groups"]
        for b in group["buckets"]
        if b.get("remaining_fraction") is not None
    ]


def request_limits(key):
    if key == "agy":
        raw = subprocess.check_output(
            ["agy", "usage", "--json"],
            cwd=HOME,
            timeout=12,
            stdin=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
        )
    else:
        host, url = {
            "go": ("opencode.ai", "/inference/go/v1/usage"),
            "cmd": ("api.commandcode.ai", "/v1/billing/credits"),
        }[key]
        token = (CONFIG / (key + ".key")).read_text().strip()
        if not token:
            raise ValueError("Empty API key")
        connection = http.client.HTTPSConnection(host, timeout=6)
        try:
            connection.request("GET", url, headers={"Authorization": "Bearer " + token})
            response = connection.getresponse()
            if response.status != 200:
                raise ValueError("request failed")
            raw = response.read(1_000_000)
        finally:
            connection.close()
    return service_limits(key, json.loads(raw))


def total(usage, keys):
    if not any(usage.get(key) is not None for key in keys):
        raise ValueError("missing token counters")
    return sum(usage.get(key) or 0 for key in keys)


def add(days, timestamp, count, start):
    if timestamp >= start and isinstance(count, int) and count >= 0:
        date = dt.date.fromtimestamp(timestamp).isoformat()
        days[date] = days.get(date, 0) + count


def scan(key, stream, start, seen):
    days, latest, failed = {}, {}, False
    marker = {"codex": b'"token_count"', "agy": b"PLANNER_RESPONSE"}.get(
        key, b'"usage"'
    )
    last = 0
    with stream:
        for line in stream:
            if marker not in line:
                continue
            try:
                row = json.loads(line)
                if key == "codex":
                    event = row.get("payload")
                    if (
                        row.get("type") != "event_msg"
                        or event.get("type") != "token_count"
                    ):
                        continue
                    stamp = epoch(row["timestamp"])
                    info = event.get("info") or {}
                    usage = (info.get("total_token_usage") or {}).get("total_tokens")
                    if usage is not None:
                        # Codex repeats the cumulative counter on rate-limit updates.
                        delta = usage - last if usage >= last else usage
                        last = usage
                        add(days, stamp, delta, start)
                    limits = codex_limits(event.get("rate_limits"))
                    if limits and stamp >= latest.get("at", 0):
                        latest = {"at": stamp, "meters": limits}
                    continue
                if key == "agy":
                    if (row.get("type") or row.get("event")) != "PLANNER_RESPONSE":
                        continue
                    if (
                        row.get("input_tokens") is not None
                        or row.get("output_tokens") is not None
                    ):
                        count = total(
                            row, ("input_tokens", "output_tokens", "cache_read_tokens")
                        )
                        add(days, epoch(row["created_at"]), count, start)
                    continue
                msg = row.get("message") or {}
                if msg.get("role") != "assistant":
                    continue
                stamp = epoch(row["timestamp"])
                if key == "claude":
                    usage = msg["usage"]
                    identity = (msg.get("id"), row.get("requestId"))
                    if identity[0]:
                        if identity in seen:
                            continue
                        seen.add(identity)
                    count = total(
                        usage,
                        (
                            "input_tokens",
                            "output_tokens",
                            "cache_creation_input_tokens",
                            "cache_read_input_tokens",
                        ),
                    )
                else:
                    usage = row["usage"]
                    count = total(
                        usage,
                        (
                            "inputTokens",
                            "outputTokens",
                            "cacheReadTokens",
                            "cacheWriteTokens",
                        ),
                    )
                add(days, stamp, count, start)
            except (ValueError, TypeError, KeyError, AttributeError, OverflowError):
                # An interrupted write is retried on the next scan.
                failed = True
    return days, latest, failed


def transcripts(key, folder, start):
    days, seen, latest = {}, set(), {}
    failed = False
    pattern = "transcript.jsonl" if key == "agy" else "*.jsonl"
    # Index immutable counters by file identity, never save file names or messages.
    # Claude request IDs must instead be deduplicated across files in memory.
    cache = CACHE / (
        key + "-" + hashlib.sha256(bytes(folder)).hexdigest()[:12] + ".json"
    )
    previous = read(cache) if key != "claude" else {}
    current = {}
    for path in folder.rglob(pattern):
        if path.name.endswith((".checkpoints.jsonl", ".prompts.jsonl")):
            continue
        try:
            stat = path.stat()
            if stat.st_mtime < start:
                continue
            signature = (
                f"{start}-{stat.st_dev}-{stat.st_ino}-{stat.st_size}-{stat.st_mtime_ns}"
            )
            if signature in current:
                continue
            if signature in previous:
                record = previous[signature]
            else:
                record = scan(key, path.open("rb"), start, seen)
            counts, snapshot, partial = record
            failed |= partial
            if key != "claude":
                current[signature] = record
            for day, count in counts.items():
                days[day] = days.get(day, 0) + count
            if snapshot.get("at", 0) > latest.get("at", 0):
                latest = snapshot
        except OSError:
            failed = True
    if current.keys() != previous.keys():
        write(cache, current)
    return days, latest, failed


def opencode(path, start):
    days = {}
    if path.is_file():
        db = sqlite3.connect(path.as_uri() + "?mode=ro", uri=True, timeout=1)
        try:
            rows = db.execute(
                """
                SELECT time_created, json_extract(data, '$.tokens') FROM message
                WHERE time_created >= ? AND json_extract(data, '$.role') = 'assistant'
                  AND json_extract(data, '$.providerID') = 'opencode-go'
            """,
                (start * 1000,),
            )
            for stamp, raw in rows:
                if not raw:
                    continue
                usage = json.loads(raw)
                count = usage.get("total")
                if count is None:
                    count = total(usage, ("input", "output", "reasoning"))
                    if usage.get("cache"):
                        count += total(usage["cache"], ("read", "write"))
                add(days, stamp // 1000, count, start)
        finally:
            db.close()
    return days


def collect(now, *, force=False):
    today = dt.date.fromtimestamp(now)
    dates = [(today - dt.timedelta(days=i)).isoformat() for i in reversed(range(30))]
    start = int(dt.datetime.fromisoformat(dates[0]).timestamp())
    folders = {
        "codex": Path(os.getenv("CODEX_HOME") or HOME / ".codex"),
        "claude": Path(os.getenv("CLAUDE_CONFIG_DIR") or HOME / ".claude") / "projects",
        "cmd": HOME / ".commandcode/projects",
        "agy": HOME / ".gemini/antigravity-cli/brain",
    }
    results = []
    for key, name in NAMES.items():
        days, quota, notice = {}, {}, ""
        try:
            if key in folders:
                roots = [folders[key]]
                if key == "codex":
                    roots = [roots[0] / d for d in ("sessions", "archived_sessions")]
                if key == "agy":
                    roots.append(HOME / ".gemini/antigravity/brain")
                for folder in roots:
                    counts, snapshot, failed = transcripts(key, folder, start)
                    for day, count in counts.items():
                        days[day] = days.get(day, 0) + count
                    if snapshot.get("at", 0) > quota.get("at", 0):
                        quota = snapshot
                    if failed:
                        notice = "一部の記録をスキップ"
            elif key == "go":
                days = opencode(DATA / "opencode/opencode.db", start)
        except (sqlite3.Error, ValueError, OSError, TypeError, AttributeError):
            notice = "履歴の読み取りエラー"

        if key == "claude":
            quota = read(CACHE / "claude.json")
        if key in ("go", "cmd", "agy"):
            enabled = (
                shutil.which("agy")
                if key == "agy"
                else (CONFIG / (key + ".key")).is_file()
            )
            if enabled:
                file = CACHE / (key + ".json")
                quota = read(file)
                if force or now - quota.get("checked", 0) >= 300:
                    try:
                        meters = request_limits(key)
                        if not meters:
                            raise ValueError()
                        quota = {"at": now, "meters": meters}
                    except (
                        OSError,
                        subprocess.SubprocessError,
                        ValueError,
                        KeyError,
                        TypeError,
                        AttributeError,
                        http.client.HTTPException,
                    ):
                        quota["error"] = True
                    quota["checked"] = now
                    write(file, quota)
                if quota.get("error"):
                    notice = "上限の更新に失敗"
        meters = [
            m
            for m in quota.get("meters", [])
            if m["reset"] > now or (not m["reset"] and now - quota["at"] < 900)
        ]
        results.append(
            {
                "id": key,
                "name": name,
                "days": [days.get(day, 0) for day in dates] if days else [],
                "meters": meters,
                "at": quota.get("at", 0),
                "notice": notice,
            }
        )
    return {"at": now, "dates": dates, "services": results}


def main():
    os.umask(0o077)
    CACHE.mkdir(parents=True, exist_ok=True)
    if sys.argv[1:] in (["connect", "go"], ["connect", "cmd"]):
        CONFIG.mkdir(parents=True, exist_ok=True)
        key = sys.argv[2]
        token = getpass.getpass(f"{NAMES[key]} API key: ").strip()
        if not token:
            raise SystemExit("No key supplied")
        file = CONFIG / (key + ".key")
        tmp = file.with_suffix(f".{os.getpid()}.tmp")
        tmp.write_text(token)
        tmp.replace(file)
        (CACHE / (key + ".json")).unlink(missing_ok=True)
        print("Saved", file)
        return
    if sys.argv[1:] == ["claude-status"]:
        claude_status(json.load(sys.stdin))
        return
    if sys.argv[1:] not in ([], ["--refresh"]):
        raise SystemExit(
            "ai-usage [--refresh | claude-status | connect go | connect cmd]"
        )
    print(json.dumps(summary(force="--refresh" in sys.argv)))


def slot(timestamp):
    local = dt.datetime.fromtimestamp(timestamp)
    return local.date(), local.hour // 6


def summary(*, force=False):
    # All panels share the first successful scan in each local six-hour slot.
    with (CACHE / "lock").open("w") as lock:
        fcntl.flock(lock, fcntl.LOCK_EX)
        now = int(time.time())
        path = CACHE / "summary.json"
        data = read(path)
        at = data.get("at", 0)
        if force or not at or at > now or slot(now) != slot(at):
            data = collect(now, force=force)
            write(path, data)
        return data


if __name__ == "__main__":
    main()
