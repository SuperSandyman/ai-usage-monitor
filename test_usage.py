import datetime as dt
import json
import os
import sqlite3
import tempfile
import time
import unittest
from pathlib import Path
from unittest.mock import patch

import usage


class UsageTest(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.root = Path(temp.name)
        self.now = int(time.time())
        changes = patch.multiple(
            usage, HOME=self.root, CACHE=self.root, CONFIG=self.root, DATA=self.root
        )
        changes.start()
        self.addCleanup(changes.stop)
        env = patch.dict(
            os.environ,
            {"CODEX_HOME": str(self.root), "CLAUDE_CONFIG_DIR": str(self.root)},
        )
        env.start()
        self.addCleanup(env.stop)

    def rows(self, path, *records):
        dest = self.root / path
        dest.parent.mkdir(parents=True, exist_ok=True)
        with dest.open("a") as file:
            for row in records:
                print(json.dumps(row), file=file)
        return dest

    def report(self):
        with patch("usage.shutil.which", return_value=None):
            return {s["id"]: s for s in usage.collect(self.now)["services"]}

    def test_codex_midnight_duplicates_cache_and_expiry(self):
        midnight = int(
            dt.datetime.fromisoformat(dt.date.today().isoformat()).timestamp()
        )

        def event(stamp, n):
            return {
                "timestamp": stamp,
                "type": "event_msg",
                "payload": {
                    "type": "token_count",
                    "info": {"total_token_usage": {"total_tokens": n}},
                    "rate_limits": {
                        "primary": {
                            "used_percent": 42,
                            "window_minutes": 300,
                            "resets_at": self.now + 30,
                        },
                        "secondary": {
                            "used_percent": 15,
                            "window_minutes": 10080,
                            "resets_at": self.now - 2,
                        },
                    },
                },
            }

        file = "sessions/x.jsonl"
        self.rows(
            file, event(midnight - 2, 50), event(midnight, 50), event(midnight + 1, 110)
        )
        result = self.report()["codex"]
        self.assertEqual(result["days"][-2:], [50, 60])
        self.assertEqual([x["label"] for x in result["meters"]], ["5h"])
        with patch("usage.scan", side_effect=AssertionError):
            self.assertEqual(self.report()["codex"], result)
        self.rows(file, event(midnight + 2, 115))
        self.assertEqual(self.report()["codex"]["days"][-1], 65)

    def test_claude_dedupe_and_command_code(self):
        msg = {
            "timestamp": self.now,
            "message": {
                "role": "assistant",
                "id": "x",
                "usage": {
                    "input_tokens": 1,
                    "output_tokens": 2,
                    "cache_creation_input_tokens": 3,
                    "cache_read_input_tokens": 4,
                },
            },
        }
        self.rows("projects/a.jsonl", msg, msg)
        self.rows("projects/b.jsonl", msg)
        self.rows(
            ".commandcode/projects/c.jsonl",
            {
                "timestamp": self.now * 1000,
                "message": {"role": "assistant"},
                "usage": {"inputTokens": 10, "outputTokens": 5, "cacheReadTokens": 3},
            },
        )
        data = self.report()
        self.assertEqual(sum(data["claude"]["days"]), 10)
        self.assertEqual(sum(data["cmd"]["days"]), 18)

    def test_agy_transcript_incomplete_line_and_no_estimate(self):
        path = self.rows(
            ".gemini/antigravity/brain/a/transcript.jsonl",
            {
                "type": "PLANNER_RESPONSE",
                "created_at": self.now,
                "input_tokens": 70,
                "cache_read_tokens": 3,
                "output_tokens": 9,
            },
            {"type": "PLANNER_RESPONSE", "created_at": self.now},
        )
        with path.open("a") as f:
            f.write('{"type":"PLANNER_RESPONSE"')
        data = self.report()
        self.assertEqual(sum(data["agy"]["days"]), 82)
        self.assertTrue(data["agy"]["notice"])
        self.assertEqual(data["go"]["days"], [])

    def test_opencode_excludes_other_providers(self):
        path = self.root / "opencode/opencode.db"
        path.parent.mkdir()
        db = sqlite3.connect(path)
        db.execute("CREATE TABLE message (time_created INTEGER, data TEXT)")
        for provider in ("opencode-go", "opencode"):
            for tokens in (
                {"total": 13, "input": 9},
                {"input": 3, "output": 4, "reasoning": 1, "cache": {"read": 2}},
            ):
                db.execute(
                    "INSERT INTO message VALUES (?,?)",
                    (
                        self.now * 1000,
                        json.dumps(
                            {
                                "providerID": provider,
                                "role": "assistant",
                                "tokens": tokens,
                            }
                        ),
                    ),
                )
        db.commit()
        db.close()
        self.assertEqual(sum(self.report()["go"]["days"]), 23)

    def test_quota_units(self):
        agy = {
            "command": {
                "data": {
                    "groups": [
                        {
                            "buckets": [
                                {
                                    "id": "gemini-5h",
                                    "remaining_fraction": 0.45,
                                    "reset_time": "1970-01-01T00:00:00Z",
                                }
                            ]
                        }
                    ]
                }
            }
        }
        self.assertEqual(usage.service_limits("agy", agy)[0]["used"], 55)
        cmd = {"windowLimits": {"weekly": {"used": 7, "cap": 35}}}
        self.assertEqual(usage.service_limits("cmd", cmd)[0]["used"], 20)
        go = {"usage": {"rolling": {"percent": 0}, "monthly": {"percent": 90}}}
        self.assertEqual([m["used"] for m in usage.service_limits("go", go)], [0, 90])

    def test_outage_does_not_erase_unexpired_readings(self):
        (self.root / "go.key").touch()
        usage.write(
            self.root / "go.json",
            {
                "at": self.now - 400,
                "checked": self.now - 400,
                "meters": [usage.meter("5h", 10, self.now + 100)],
            },
        )
        with patch("usage.request_limits", side_effect=TimeoutError) as req:
            for _ in range(2):
                data = self.report()["go"]
                self.assertTrue(data["notice"])
                self.assertEqual(data["meters"][0]["used"], 10)
            req.assert_called_once()

    def test_daily_slots_shared_between_panels_and_manual_override(self):
        midnight = int(dt.datetime.combine(dt.date.today(), dt.time()).timestamp())
        with patch("usage.time.time") as clock, patch("usage.collect") as collect:
            collect.side_effect = lambda now, force: {"at": now}
            for hour in [0, 6, 12, 18, 24]:
                clock.return_value = midnight + hour * 3600
                first = usage.summary()
                clock.return_value += 59
                self.assertEqual(usage.summary(), first)
            self.assertEqual(collect.call_count, 5)
            self.assertNotEqual(usage.summary(force=True), first)
            collect.assert_called_with(clock.return_value, force=True)

    def test_manual_refresh_rechecks_even_recent_limits(self):
        (self.root / "go.key").touch()
        with patch("usage.shutil.which", return_value=None), patch(
            "usage.request_limits", return_value=[usage.meter("5h", 30)]
        ) as req:
            usage.collect(self.now)
            usage.collect(self.now + 1, force=True)
            self.assertEqual(req.call_count, 2)
