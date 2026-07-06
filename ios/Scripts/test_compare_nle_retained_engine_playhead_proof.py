#!/usr/bin/env python3
from __future__ import annotations

import json
import subprocess
import tempfile
import unittest
from pathlib import Path


SCRIPT = Path(__file__).with_name("compare_nle_retained_engine_playhead_proof.py")


class CompareNLERetainedEnginePlayheadProofTests(unittest.TestCase):
    def write_summary(self, root: Path, name: str, **fields: object) -> Path:
        path = root / name
        payload = {
            "cpu_p95_percent": 50.0,
            "display_fps_max": 120.0,
            "frame_drop_count": 0,
            "frame_drop_evidence_record_count": 1,
        }
        payload.update(fields)
        path.write_text(json.dumps(payload) + "\n", encoding="utf-8")
        return path

    def run_compare(self, baseline: Path, candidate: Path, *extra: str) -> subprocess.CompletedProcess[str]:
        return subprocess.run(
            [
                "python3",
                str(SCRIPT),
                "--baseline-device-summary",
                str(baseline),
                "--candidate-device-summary",
                str(candidate),
                *extra,
            ],
            check=False,
            text=True,
            capture_output=True,
        )

    def test_accepts_candidate_cpu_equal_to_baseline(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            baseline = self.write_summary(root, "baseline.json", cpu_p95_percent=52.0)
            candidate = self.write_summary(root, "candidate.json", cpu_p95_percent=52.0)
            result = self.run_compare(baseline, candidate)

        self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
        payload = json.loads(result.stdout)
        self.assertEqual(payload["status"], "ok")
        self.assertEqual(payload["candidate_cpu_delta_percent"], 0.0)
        self.assertTrue(payload["proof_boundary"]["requires_flag_off_baseline"])

    def test_rejects_candidate_cpu_above_baseline(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            baseline = self.write_summary(root, "baseline.json", cpu_p95_percent=52.0)
            candidate = self.write_summary(root, "candidate.json", cpu_p95_percent=58.0)
            result = self.run_compare(baseline, candidate)

        self.assertEqual(result.returncode, 5)
        payload = json.loads(result.stdout)
        self.assertIn(
            "candidate_cpu_p95_above_baseline_value_58_baseline_52_tolerance_0",
            payload["failures"],
        )

    def test_reads_json_from_device_analyzer_text_output(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            baseline = self.write_summary(root, "baseline.txt", cpu_p95_percent=49.0)
            candidate = self.write_summary(root, "candidate.txt", cpu_p95_percent=48.0)
            baseline.write_text(
                baseline.read_text(encoding="utf-8") + "nle_device_timeline_summary cpu_p95=49\n",
                encoding="utf-8",
            )
            candidate.write_text(
                candidate.read_text(encoding="utf-8") + "nle_device_timeline_summary cpu_p95=48\n",
                encoding="utf-8",
            )
            result = self.run_compare(baseline, candidate)

        self.assertEqual(result.returncode, 0, result.stderr + result.stdout)

    def test_writes_summary_file(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            baseline = self.write_summary(root, "baseline.json")
            candidate = self.write_summary(root, "candidate.json")
            summary = root / "comparison.json"
            result = self.run_compare(baseline, candidate, "--summary", str(summary))
            self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
            self.assertTrue(summary.exists())


if __name__ == "__main__":
    unittest.main()
