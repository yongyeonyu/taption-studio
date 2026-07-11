#!/usr/bin/env python3
from __future__ import annotations

import json
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest


SCRIPT = Path(__file__).with_name("analyze_cut_boundary_drag.py")


def drag_row(
    before: int,
    after: int,
    *,
    pin_count_before: int | None = None,
    pin_count_after: int | None = None,
    added: bool | None = None,
) -> dict:
    row: dict = {
        "event": "cut_boundary_drag_series",
        "test": "testCutBoundaryPinRealDragMovesBoundaryAndLongPressAdds",
        "owner_pain": "cut_boundary_pin_drag",
        "unit": "frame",
        "before_frame": before,
        "after_frame": after,
        "moved": after != before,
    }
    if pin_count_before is not None:
        row["pin_count_before"] = pin_count_before
    if pin_count_after is not None:
        row["pin_count_after"] = pin_count_after
    if added is not None:
        row["added"] = added
    return row


class AnalyzeCutBoundaryDragTests(unittest.TestCase):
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

    def test_moved_series_passes(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            log = self.write_log(
                root,
                "cut_boundary_drag_series.jsonl",
                [drag_row(120, 168, pin_count_before=1, pin_count_after=2, added=True)],
            )
            result = self.run_analyzer(log)
            self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
            payload = json.loads(result.stdout)
            self.assertEqual(payload["status"], "ok")
            self.assertEqual(payload["verdict"], "moved")
            self.assertEqual(payload["failures"], [])
            self.assertEqual(payload["series"][0]["delta"], 48)
            self.assertTrue(payload["series"][0]["added"])

    def test_unchanged_series_fails(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            log = self.write_log(
                root,
                "cut_boundary_drag_series.jsonl",
                [drag_row(150, 150)],
            )
            result = self.run_analyzer(log)
            self.assertNotEqual(result.returncode, 0)
            payload = json.loads(result.stdout)
            self.assertEqual(payload["status"], "failed")
            self.assertEqual(payload["verdict"], "unchanged")
            self.assertIn("cut_boundary_did_not_move", payload["failures"])

    def test_add_reported_but_count_flat_fails(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            log = self.write_log(
                root,
                "cut_boundary_drag_series.jsonl",
                [drag_row(120, 168, pin_count_before=2, pin_count_after=2, added=True)],
            )
            result = self.run_analyzer(log)
            self.assertNotEqual(result.returncode, 0)
            payload = json.loads(result.stdout)
            self.assertIn(
                "cut_boundary_add_reported_but_pin_count_did_not_increase",
                payload["failures"],
            )

    def test_missing_series_fails_closed(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            log = self.write_log(
                root,
                "cut_boundary_drag_series.jsonl",
                [{"event": "some_other_event", "value": 1}],
            )
            result = self.run_analyzer(log)
            self.assertNotEqual(result.returncode, 0)
            payload = json.loads(result.stdout)
            self.assertEqual(payload["verdict"], "unchanged")
            self.assertIn("missing_cut_boundary_drag_series", payload["failures"])

    def test_malformed_row_fails_closed(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            log = self.write_log(
                root,
                "cut_boundary_drag_series.jsonl",
                [{"event": "cut_boundary_drag_series", "before_frame": "x"}],
            )
            result = self.run_analyzer(log)
            self.assertNotEqual(result.returncode, 0)
            payload = json.loads(result.stdout)
            self.assertIn("malformed_cut_boundary_drag_series", payload["failures"])


if __name__ == "__main__":
    unittest.main()
