#!/usr/bin/env python3
from __future__ import annotations

from pathlib import Path
import re
import subprocess
import unittest


REPO_ROOT = Path(__file__).resolve().parents[2]
SCRIPT = REPO_ROOT / "ios/Scripts/run_nle_retained_engine_playhead_probe.sh"
BETA_DEVICE_SCRIPT = REPO_ROOT / "ios/Scripts/run_beta_device_test.sh"


def current_project_version() -> tuple[str, str]:
    text = (REPO_ROOT / "ios/taption.xcodeproj/project.pbxproj").read_text(encoding="utf-8")
    version = re.search(r"\bMARKETING_VERSION = ([^;]+);", text)
    build = re.search(r"\bCURRENT_PROJECT_VERSION = ([^;]+);", text)
    assert version is not None
    assert build is not None
    return version.group(1).strip(), build.group(1).strip()


class NLERetainedEnginePlayheadProbeTests(unittest.TestCase):
    def test_script_has_valid_bash_syntax(self) -> None:
        result = subprocess.run(
            ["bash", "-n", str(SCRIPT)],
            check=False,
            text=True,
            capture_output=True,
        )

        self.assertEqual(result.returncode, 0, result.stderr)

    def test_dry_run_plans_flag_off_and_flag_on_device_comparison(self) -> None:
        result = subprocess.run(
            [
                "env",
                "DRY_RUN=1",
                "DEVICE_ID=test-ipad",
                "RUN_ID=nle-retained-engine-dry-run",
                str(SCRIPT),
            ],
            cwd=REPO_ROOT,
            check=False,
            text=True,
            capture_output=True,
        )

        self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
        expected_version, expected_build = current_project_version()
        self.assertIn("RUN_ID=nle-retained-engine-dry-run-flag-off", result.stdout)
        self.assertIn("RUN_ID=nle-retained-engine-dry-run-flag-on", result.stdout)
        self.assertIn("AISS_NLE_RENDER_SPINE=0", result.stdout)
        self.assertIn("AISS_NLE_RENDER_SPINE=1", result.stdout)
        self.assertIn("ANALYZE_NLE_TIMELINE_LOG=1", result.stdout)
        self.assertIn("AUTOMATION_LOG_COPY_TIMEOUT_SECONDS=60", result.stdout)
        self.assertIn("AUTOMATION_LOG_COPY_RETRIES=3", result.stdout)
        self.assertIn("AUTOMATION_LOG_STABLE_COPY=1", result.stdout)
        self.assertIn("SCHEME=Taption Tests", result.stdout)
        self.assertIn("BUNDLE_ID=com.taption.studio.tests", result.stdout)
        self.assertIn("TEST_PLAN=nle_playback", result.stdout)
        self.assertIn("STAGE_DENSE_SUBTITLE=1", result.stdout)
        self.assertIn("TEXT_VISIBLE_PLAYBACK_ZOOM_SCALE=100", result.stdout)
        self.assertIn("run_beta_device_test.sh", result.stdout)
        self.assertIn("--require-fresh", result.stdout)
        self.assertIn(f"--expected-version {expected_version}", result.stdout)
        self.assertIn(f"--expected-build {expected_build}", result.stdout)
        self.assertIn("--min-display-fps 119", result.stdout)
        self.assertIn("--max-frame-drop-count 0", result.stdout)
        self.assertIn("--max-cpu-p95 80", result.stdout)
        self.assertIn("analyze_nle_perceived_delay.py", result.stdout)
        self.assertIn("--gate-profile legacy-c1xx-v1", result.stdout)
        self.assertIn("--gate-profile retained-engine-v1", result.stdout)
        self.assertNotIn("--max-frame-time-p95-ms", result.stdout)
        self.assertIn("automation-current-session.jsonl", result.stdout)
        self.assertIn("retained-engine-playhead-analysis.json", result.stdout)
        self.assertIn("compare_nle_retained_engine_playhead_proof.py", result.stdout)
        self.assertIn("--baseline-device-summary", result.stdout)
        self.assertIn("--candidate-device-summary", result.stdout)
        self.assertIn("--cpu-tolerance-percent 0", result.stdout)
        self.assertIn("retained-engine-playhead-comparison.json", result.stdout)
        flag_off_command = next(
            line for line in result.stdout.splitlines() if "RUN_ID=nle-retained-engine-dry-run-flag-off" in line
        )
        flag_on_command = next(
            line for line in result.stdout.splitlines() if "RUN_ID=nle-retained-engine-dry-run-flag-on" in line
        )
        self.assertNotIn("--require-observer-source-bound", flag_off_command)
        self.assertNotIn("--require-display-observer-decoupled", flag_off_command)
        self.assertNotIn("--max-cpu-p95 80", flag_off_command)
        self.assertIn("--require-observer-source-bound", flag_on_command)
        self.assertIn("--require-display-observer-decoupled", flag_on_command)
        self.assertIn("--max-cpu-p95 80", flag_on_command)

    def test_dry_run_can_plan_legacy_single_flag_on_probe(self) -> None:
        result = subprocess.run(
            [
                "env",
                "DRY_RUN=1",
                "DEVICE_ID=test-ipad",
                "RUN_FLAG_OFF_BASELINE=0",
                "RUN_ID=nle-retained-engine-single",
                str(SCRIPT),
            ],
            cwd=REPO_ROOT,
            check=False,
            text=True,
            capture_output=True,
        )

        self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
        self.assertIn("RUN_ID=nle-retained-engine-single", result.stdout)
        self.assertIn("AISS_NLE_RENDER_SPINE=1", result.stdout)
        self.assertNotIn("AISS_NLE_RENDER_SPINE=0", result.stdout)
        self.assertNotIn("compare_nle_retained_engine_playhead_proof.py", result.stdout)

    def test_dry_run_honors_threshold_overrides(self) -> None:
        result = subprocess.run(
            [
                "env",
                "DRY_RUN=1",
                "DEVICE_ID=test-ipad",
                "RETAINED_ENGINE_MIN_DISPLAY_FPS=120",
                "RETAINED_ENGINE_CPU_P95_MAX=64",
                "RETAINED_ENGINE_FRAME_TIME_P95_MAX_MS=12.5",
                "RETAINED_ENGINE_CPU_BASELINE_TOLERANCE_PERCENT=1.5",
                str(SCRIPT),
            ],
            cwd=REPO_ROOT,
            check=False,
            text=True,
            capture_output=True,
        )

        self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
        self.assertIn("--min-display-fps 120", result.stdout)
        self.assertIn("--max-cpu-p95 64", result.stdout)
        self.assertIn("--max-frame-time-p95-ms 12.5", result.stdout)
        self.assertIn("--cpu-tolerance-percent 1.5", result.stdout)

    def test_dry_run_honors_gate_profile_overrides(self) -> None:
        result = subprocess.run(
            [
                "env",
                "DRY_RUN=1",
                "DEVICE_ID=test-ipad",
                "RETAINED_ENGINE_BASELINE_GATE_PROFILE=legacy-c1xx-v2",
                "RETAINED_ENGINE_CANDIDATE_GATE_PROFILE=retained-engine-v2",
                str(SCRIPT),
            ],
            cwd=REPO_ROOT,
            check=False,
            text=True,
            capture_output=True,
        )

        self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
        self.assertIn("--gate-profile legacy-c1xx-v2", result.stdout)
        self.assertIn("--gate-profile retained-engine-v2", result.stdout)

    def test_device_id_is_required_without_dry_run(self) -> None:
        result = subprocess.run(
            [str(SCRIPT)],
            cwd=REPO_ROOT,
            check=False,
            text=True,
            capture_output=True,
        )

        self.assertEqual(result.returncode, 2)
        self.assertIn("DEVICE_ID is required unless DRY_RUN=1", result.stderr)

    def test_beta_device_runner_forwards_render_spine_flag_to_app_launch(self) -> None:
        text = BETA_DEVICE_SCRIPT.read_text(encoding="utf-8")

        self.assertIn('NLE_RENDER_SPINE="${AISS_NLE_RENDER_SPINE:-1}"', text)
        self.assertIn('"AISS_NLE_RENDER_SPINE":"%s"', text)
        self.assertIn('"$NLE_RENDER_SPINE"', text)

    def test_beta_device_runner_retries_non_empty_automation_log_copy(self) -> None:
        text = BETA_DEVICE_SCRIPT.read_text(encoding="utf-8")

        self.assertIn('AUTOMATION_LOG_COPY_TIMEOUT_SECONDS="${AUTOMATION_LOG_COPY_TIMEOUT_SECONDS:-60}"', text)
        self.assertIn('AUTOMATION_LOG_COPY_RETRIES="${AUTOMATION_LOG_COPY_RETRIES:-3}"', text)
        self.assertIn('AUTOMATION_LOG_STABLE_COPY="${AUTOMATION_LOG_STABLE_COPY:-0}"', text)
        self.assertIn("while (( attempt <= AUTOMATION_LOG_COPY_RETRIES )); do", text)
        self.assertIn('--timeout "$AUTOMATION_LOG_COPY_TIMEOUT_SECONDS"', text)
        self.assertIn("jsonl_file_is_readable", text)
        self.assertIn("exited nonzero but produced readable JSONL", text)
        self.assertIn("produced an empty file", text)


if __name__ == "__main__":
    unittest.main()
