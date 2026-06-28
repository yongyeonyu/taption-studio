#!/usr/bin/env python3
from __future__ import annotations

import json
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest


SCRIPT = Path(__file__).with_name("analyze_whisper_progressive_proof.py")


class AnalyzeWhisperProgressiveProofTests(unittest.TestCase):
    def run_analyzer(self, records: list[dict], *args: str) -> subprocess.CompletedProcess[str]:
        with tempfile.TemporaryDirectory() as temp:
            log_path = Path(temp) / "whisper-progressive-proof.jsonl"
            summary_path = Path(temp) / "summary.json"
            log_path.write_text(
                "".join(json.dumps(record, sort_keys=True) + "\n" for record in records),
                encoding="utf-8",
            )
            return subprocess.run(
                [
                    sys.executable,
                    str(SCRIPT),
                    "--log",
                    str(log_path),
                    "--summary",
                    str(summary_path),
                    *args,
                ],
                check=False,
                text=True,
                capture_output=True,
            )

    def proof_records(self) -> list[dict]:
        return [
            {
                "event": "whisper_progressive_proof_requested",
                "simulate_user_edit": True,
                "status": "started",
            },
            {
                "event": "whisper_progressive_proof_user_edit_simulated",
                "protected_row_count": 1,
                "recognition_stream_active": True,
                "status": "ok",
                "window_sequence": 1,
            },
            {
                "event": "whisper_progressive_review_snapshot",
                "is_final": False,
                "one_line_violation_count": 0,
                "progress_visible": True,
                "protected_row_count": 1,
                "status": "ok",
                "subtitle_count": 2,
                "window_sequence": 2,
            },
            {
                "event": "whisper_progressive_review_snapshot",
                "is_final": True,
                "one_line_violation_count": 0,
                "progress_visible": True,
                "protected_row_count": 1,
                "status": "ok",
                "subtitle_count": 2,
                "window_sequence": 3,
            },
            {
                "event": "whisper_progressive_proof_completed",
                "one_line_violation_count": 0,
                "progress_visible": True,
                "progressive_update_count": 2,
                "protected_row_count": 1,
                "snapshot_count": 2,
                "status": "ok",
                "subtitle_count": 2,
                "visible_draft_snapshot_count": 2,
            },
        ]

    def strict_args(self) -> list[str]:
        return [
            "--require-ok",
            "--require-user-edit-simulated",
            "--require-edit-during-active-stream",
            "--require-later-protected-snapshot",
            "--require-final-protected-row",
            "--require-progress-visible",
            "--require-one-line-clean",
            "--min-snapshot-count",
            "2",
            "--min-progressive-update-count",
            "1",
        ]

    def test_strict_user_edit_protection_gate_passes(self) -> None:
        result = self.run_analyzer(self.proof_records(), *self.strict_args())

        self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
        payload = json.loads(result.stdout)
        self.assertEqual(payload["failures"], [])
        self.assertEqual(payload["matching_user_edit_simulated_count"], 1)
        self.assertEqual(payload["edit_during_active_stream_count"], 1)
        self.assertEqual(payload["later_protected_snapshot_count"], 2)
        self.assertTrue(payload["final_snapshot_protected"])

    def test_rejects_missing_user_edit(self) -> None:
        records = [
            record
            for record in self.proof_records()
            if record["event"] != "whisper_progressive_proof_user_edit_simulated"
        ]

        result = self.run_analyzer(records, *self.strict_args())

        self.assertEqual(result.returncode, 5)
        payload = json.loads(result.stdout)
        self.assertIn("missing_whisper_progressive_proof_user_edit_simulated", payload["failures"])

    def test_rejects_edit_after_stream_is_inactive(self) -> None:
        records = self.proof_records()
        records[1]["recognition_stream_active"] = False

        result = self.run_analyzer(records, *self.strict_args())

        self.assertEqual(result.returncode, 5)
        payload = json.loads(result.stdout)
        self.assertIn("missing_user_edit_during_active_stream", payload["failures"])

    def test_rejects_missing_later_protected_snapshot(self) -> None:
        records = self.proof_records()
        records[2]["protected_row_count"] = 0
        records[3]["protected_row_count"] = 0

        result = self.run_analyzer(records, *self.strict_args())

        self.assertEqual(result.returncode, 5)
        payload = json.loads(result.stdout)
        self.assertIn("missing_later_protected_snapshot", payload["failures"])

    def test_rejects_missing_final_protected_row(self) -> None:
        records = self.proof_records()
        records[3]["protected_row_count"] = 0
        records[4]["protected_row_count"] = 0

        result = self.run_analyzer(records, *self.strict_args())

        self.assertEqual(result.returncode, 5)
        payload = json.loads(result.stdout)
        self.assertIn("missing_final_protected_row", payload["failures"])

    def test_rejects_one_line_violation(self) -> None:
        records = self.proof_records()
        records[2]["one_line_violation_count"] = 1

        result = self.run_analyzer(records, *self.strict_args())

        self.assertEqual(result.returncode, 5)
        payload = json.loads(result.stdout)
        self.assertIn("one_line_violation_count_1.0", payload["failures"])

    def test_rejects_missing_progress_visible(self) -> None:
        records = self.proof_records()
        records[2]["progress_visible"] = False
        records[3]["progress_visible"] = False
        records[4]["progress_visible"] = False

        result = self.run_analyzer(records, *self.strict_args())

        self.assertEqual(result.returncode, 5)
        payload = json.loads(result.stdout)
        self.assertIn("missing_progress_visible", payload["failures"])


if __name__ == "__main__":
    unittest.main()
