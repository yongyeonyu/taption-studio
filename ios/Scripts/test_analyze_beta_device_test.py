#!/usr/bin/env python3
from __future__ import annotations

import json
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest


SCRIPT = Path(__file__).with_name("analyze_beta_device_test.py")


class AnalyzeBetaDeviceTestTests(unittest.TestCase):
    def run_analyzer(self, records: list[dict]) -> subprocess.CompletedProcess[str]:
        with tempfile.TemporaryDirectory() as temp:
            log_path = Path(temp) / "proof.jsonl"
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
                    "--require-ok",
                ],
                check=False,
                text=True,
                capture_output=True,
            )

    def test_speech_recognition_requires_blank_subtitle_assertion(self) -> None:
        result = self.run_analyzer([
            {
                "event": "beta_device_test_requested",
                "test_plan": "speech_recognition",
                "status": "started",
            },
            {
                "event": "beta_device_test_completed",
                "status": "ok",
            },
        ])

        self.assertEqual(result.returncode, 1)
        payload = json.loads(result.stdout)
        self.assertIn(
            "missing_assertion_speech_recognition_blank_subtitle_state_before_generation",
            payload["failures"],
        )

    def test_stt_menu_blank_subtitle_assertion_requires_paired_close_fields(self) -> None:
        result = self.run_analyzer([
            {
                "event": "beta_device_test_requested",
                "test_plan": "stt_menu_actions",
                "status": "started",
            },
            {
                "assertion": "stt_menu_pair_subtitles_closed_before_generation",
                "blank_state_status": "blank_state_ready",
                "close_required": True,
                "event": "beta_device_test_assertion",
                "status": "ok",
                "subtitle_count_after_close": 0,
                "subtitle_count_before_close": 4,
                "used_paired_subtitle": True,
                "video_still_loaded": True,
            },
            {
                "event": "beta_device_test_completed",
                "status": "ok",
            },
        ])

        self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
        payload = json.loads(result.stdout)
        self.assertEqual(payload["required_blank_state_assertions"], [
            "stt_menu_pair_subtitles_closed_before_generation",
        ])
        self.assertTrue(payload["blank_state_required_passed"])


if __name__ == "__main__":
    unittest.main(verbosity=2)
