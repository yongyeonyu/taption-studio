#!/usr/bin/env python3
from __future__ import annotations

import json
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest


REPO_ROOT = Path(__file__).resolve().parents[2]
SCRIPT = REPO_ROOT / "ios/Scripts/analyze_nle_staged_trim_proof.py"
ARM_FILTER = "TaptionUITests/TaptionUITests/testNLEClipTrimHandleTapArmsStagedStateForcedFixture"


def write_json(path: Path, payload: dict[str, object]) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(payload, indent=2, sort_keys=True) + "\n", encoding="utf-8")


def write_jsonl(path: Path, rows: list[dict[str, object]]) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text("\n".join(json.dumps(row, sort_keys=True) for row in rows) + "\n", encoding="utf-8")


def run_analyzer(report_dir: Path, *extra_args: str) -> subprocess.CompletedProcess[str]:
    return subprocess.run(
        [sys.executable, str(SCRIPT), "--report-dir", str(report_dir), *extra_args],
        check=False,
        text=True,
        stdout=subprocess.PIPE,
        stderr=subprocess.PIPE,
    )


class NLEStagedTrimProofAnalyzerTests(unittest.TestCase):
    def test_tap_to_arm_report_passes_only_arm_gate(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            report_dir = Path(temp)
            result_bundle = report_dir / "xcui-device-test.xcresult"
            result_bundle.mkdir()
            write_json(report_dir / "xcui-device-test.log.json", {
                "exit_status": 0,
                "command_args": ["-only-testing:" + ARM_FILTER],
                "result_bundle_path": str(result_bundle),
            })
            write_jsonl(report_dir / "automation/latest.jsonl", [
                {"event": "nle_multiclip_timeline_updated", "clip_count": 2},
            ])

            result = run_analyzer(report_dir, "--require-tap-to-arm")
            payload = json.loads(result.stdout)

        self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
        self.assertIn("tap_to_arm_physical_xcuitest", payload["accepted_gates"])
        self.assertIn("drag_to_yellow_preview_log", payload["missing_gates"])
        self.assertIn("drag_end_single_commit_log", payload["missing_gates"])
        self.assertEqual(payload["status"], "blocked")

    def test_requiring_missing_drag_preview_fails_closed(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            report_dir = Path(temp)
            result_bundle = report_dir / "xcui-device-test.xcresult"
            result_bundle.mkdir()
            write_json(report_dir / "xcui-device-test.log.json", {
                "exit_status": 0,
                "command_args": ["-only-testing:" + ARM_FILTER],
                "result_bundle_path": str(result_bundle),
            })

            result = run_analyzer(report_dir, "--require-drag-preview")
            payload = json.loads(result.stdout)

        self.assertEqual(result.returncode, 1)
        self.assertIn("drag_to_yellow_preview_log", payload["missing_gates"])

    def test_full_drag_logs_close_all_gates(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            report_dir = Path(temp)
            result_bundle = report_dir / "xcui-device-test.xcresult"
            result_bundle.mkdir()
            write_json(report_dir / "xcui-device-test.log.json", {
                "exit_status": 0,
                "command_args": ["-only-testing:" + ARM_FILTER],
                "result_bundle_path": str(result_bundle),
            })
            write_jsonl(report_dir / "automation/latest.jsonl", [
                {
                    "event": "nle_clip_trim_preview",
                    "phase": "editing_preview",
                    "state": "yellow",
                    "preview_signed_frames": 12,
                },
                {
                    "event": "nle_clip_trim_commit",
                    "phase": "commit",
                    "frame_delta": 12,
                },
                {
                    "event": "nle_clip_trim_touch_to_photon",
                    "touch_event_source": "ui_touch",
                    "touch_down_to_first_preview_ms": 18.0,
                    "swiftui_publish_count_per_drag": 0,
                    "fanout_status": "retained_publish_ok",
                },
            ])

            result = run_analyzer(
                report_dir,
                "--require-tap-to-arm",
                "--require-drag-preview",
                "--require-single-commit",
                "--require-touch-to-photon",
            )
            payload = json.loads(result.stdout)

        self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
        self.assertEqual(payload["missing_gates"], [])
        self.assertEqual(payload["commit_record_count"], 1)
        self.assertEqual(payload["status"], "passed")

    def test_two_commit_rows_fail_single_commit_gate(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            report_dir = Path(temp)
            result_bundle = report_dir / "xcui-device-test.xcresult"
            result_bundle.mkdir()
            write_json(report_dir / "xcui-device-test.log.json", {
                "exit_status": 0,
                "command_args": ["-only-testing:" + ARM_FILTER],
                "result_bundle_path": str(result_bundle),
            })
            write_jsonl(report_dir / "automation/latest.jsonl", [
                {"event": "nle_clip_trim_commit", "phase": "commit"},
                {"event": "nle_clip_trim_commit", "phase": "commit"},
            ])

            result = run_analyzer(report_dir, "--require-single-commit")
            payload = json.loads(result.stdout)

        self.assertEqual(result.returncode, 1)
        self.assertEqual(payload["commit_record_count"], 2)
        self.assertIn("drag_end_single_commit_log", payload["missing_gates"])


if __name__ == "__main__":
    unittest.main()
