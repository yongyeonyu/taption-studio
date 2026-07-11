#!/usr/bin/env python3
from __future__ import annotations

import json
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest


SCRIPT = Path(__file__).with_name("analyze_playhead_motion.py")


def motion_row(frames: list[int]) -> dict:
    return {
        "event": "playhead_motion_series",
        "test": "testPlaybackPlayheadAdvancesAndUIResponsive",
        "unit": "frame",
        "samples": [{"t": round(i * 0.2, 3), "frame": frame} for i, frame in enumerate(frames)],
    }


class AnalyzePlayheadMotionTests(unittest.TestCase):
    def write_log(self, directory: Path, name: str, records: list[dict]) -> Path:
        path = directory / name
        path.write_text(
            "".join(json.dumps(record, sort_keys=True) + "\n" for record in records),
            encoding="utf-8",
        )
        return path

    def run_analyzer(self, log: Path, *args: str) -> subprocess.CompletedProcess[str]:
        return subprocess.run(
            [sys.executable, str(SCRIPT), "--log", str(log), *args],
            check=False,
            text=True,
            capture_output=True,
        )

    def test_moving_series_passes(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            log = self.write_log(
                root,
                "latest.jsonl",
                [motion_row([10, 22, 35, 47, 60, 72, 85, 98, 110, 123, 135, 148])],
            )
            result = self.run_analyzer(log)
            self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
            payload = json.loads(result.stdout)
            self.assertEqual(payload["status"], "ok")
            self.assertEqual(payload["verdict"], "moving")
            self.assertEqual(payload["failures"], [])
            self.assertTrue(payload["series"][0]["strictly_increasing"])
            self.assertGreater(payload["series"][0]["total_travel"], 0)

    def test_frozen_series_fails(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            log = self.write_log(
                root,
                "latest.jsonl",
                [motion_row([42, 42, 42, 42, 42, 42, 42, 42])],
            )
            result = self.run_analyzer(log)
            self.assertNotEqual(result.returncode, 0)
            payload = json.loads(result.stdout)
            self.assertEqual(payload["status"], "failed")
            self.assertEqual(payload["verdict"], "frozen")
            self.assertIn("playhead_frozen_no_advance", payload["failures"])

    def test_stalled_series_is_flagged(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            # Advances, then a long no-advance gap (5 samples), then advances again.
            log = self.write_log(
                root,
                "latest.jsonl",
                [motion_row([10, 20, 30, 30, 30, 30, 30, 30, 45, 60])],
            )
            result = self.run_analyzer(log, "--max-stall-samples", "3")
            self.assertNotEqual(result.returncode, 0)
            payload = json.loads(result.stdout)
            self.assertEqual(payload["verdict"], "stalled")
            self.assertEqual(payload["series"][0]["max_stall_gap"], 5)
            self.assertTrue(
                any(f.startswith("playhead_stalled_gap_") for f in payload["failures"]),
                payload["failures"],
            )

    def test_backward_series_fails_monotonic(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            log = self.write_log(
                root,
                "latest.jsonl",
                [motion_row([10, 20, 15, 30, 40])],
            )
            result = self.run_analyzer(log)
            self.assertNotEqual(result.returncode, 0)
            payload = json.loads(result.stdout)
            self.assertIn("playhead_went_backward", payload["failures"])
            self.assertFalse(payload["series"][0]["monotonic"])

    def test_missing_series_fails_closed(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            log = self.write_log(
                root,
                "latest.jsonl",
                [{"event": "some_other_event", "value": 1}],
            )
            result = self.run_analyzer(log)
            self.assertNotEqual(result.returncode, 0)
            payload = json.loads(result.stdout)
            self.assertEqual(payload["verdict"], "frozen")
            self.assertIn("missing_playhead_motion_series", payload["failures"])


if __name__ == "__main__":
    unittest.main()
