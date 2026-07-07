#!/usr/bin/env python3

from __future__ import annotations

import os
from pathlib import Path
import subprocess
import tempfile
import textwrap
import unittest


SCRIPT = Path(__file__).with_name("run_project_open_timing_log_gate.sh")


class ProjectOpenTimingLogGateWrapperTests(unittest.TestCase):
    def run_gate(
        self,
        *,
        output_dir: Path,
        collect_script: Path | None = None,
        dry_run: bool = False,
        device_id: str | None = "fixture-device",
        thresholds: bool = True,
    ) -> subprocess.CompletedProcess[str]:
        env = os.environ.copy()
        env["OUTPUT_DIR"] = str(output_dir)
        if device_id is None:
            env.pop("DEVICE_ID", None)
        else:
            env["DEVICE_ID"] = device_id
        if collect_script is not None:
            env["COLLECT_DEVICE_AUTOMATION_LOG_SCRIPT"] = str(collect_script)
        if dry_run:
            env["DRY_RUN"] = "1"
        if thresholds:
            env["MAX_BROWSER_DISMISS_START_MS"] = "150"
            env["MAX_TAP_TO_SHELL_MS"] = "500"
            env["MAX_TAP_TO_FIRST_SUBTITLE_PAINT_MS"] = "1000"
            env["MAX_MEDIA_ATTACH_DURATION_MS"] = "2000"
            env["MAX_TAP_TO_PROJECT_OPEN_COMPLETE_MS"] = "4000"
        return subprocess.run(
            [str(SCRIPT)],
            check=False,
            text=True,
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            env=env,
        )

    def write_collect_script(self, path: Path, body: str) -> Path:
        path.write_text(
            "#!/usr/bin/env bash\n"
            "set -euo pipefail\n"
            "mkdir -p \"$OUTPUT_DIR\"\n"
            f"{body}\n",
            encoding="utf-8",
        )
        path.chmod(0o755)
        return path

    def test_shell_script_has_valid_bash_syntax(self) -> None:
        result = subprocess.run(
            ["bash", "-n", str(SCRIPT)],
            check=False,
            text=True,
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
        )
        self.assertEqual(result.returncode, 0, result.stderr)

    def test_missing_device_id_is_fail_closed(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            result = self.run_gate(output_dir=Path(temp), device_id=None)

        self.assertEqual(result.returncode, 2)
        self.assertIn("DEVICE_ID is not set", result.stderr)

    def test_missing_thresholds_are_fail_closed(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            result = self.run_gate(output_dir=Path(temp), thresholds=False)

        self.assertEqual(result.returncode, 2)
        self.assertIn("MAX_BROWSER_DISMISS_START_MS is required", result.stderr)
        self.assertIn("MAX_TAP_TO_PROJECT_OPEN_COMPLETE_MS is required", result.stderr)

    def test_dry_run_prints_collect_and_thresholded_analyzer_command(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            output_dir = Path(temp) / "automation"
            fake_collect = Path(temp) / "fake_collect.sh"
            result = self.run_gate(
                output_dir=output_dir,
                collect_script=fake_collect,
                dry_run=True,
            )

        self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
        self.assertIn("DRY_RUN=1", result.stdout)
        self.assertIn("STABLE_LOG_COPY=1", result.stdout)
        self.assertIn(str(fake_collect), result.stdout)
        self.assertIn("analyze_project_open_timing.py", result.stdout)
        self.assertIn("--latest-trace", result.stdout)
        self.assertIn("--require-deferred-work-after-shell", result.stdout)
        self.assertIn("--max-tap-to-shell-ms", result.stdout)
        self.assertIn("project-open-timing-proof-latest.jsonl", result.stdout)
        self.assertIn("project-open-timing-proof-input.jsonl", result.stdout)

    def test_successful_project_open_timing_passes_after_collection(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            output_dir = Path(temp) / "automation"
            env_log = Path(temp) / "collector-env.txt"
            collect_script = self.write_collect_script(
                Path(temp) / "collect.sh",
                textwrap.dedent(
                    f"""
                    printf 'DEVICE_ID=%s\\nDEVICE_LABEL=%s\\nSTABLE_LOG_COPY=%s\\n' "$DEVICE_ID" "$DEVICE_LABEL" "$STABLE_LOG_COPY" > {env_log}
                    cat > "$OUTPUT_DIR/20260707-040000-${{DEVICE_LABEL}}-latest.jsonl" <<'JSONL'
                    {{"event":"app_launched","automation_session_id":"launch","timestamp_ms":900}}
                    {{"event":"project_row_touch_down","automation_session_id":"launch","project_open_trace_id":"trace-1","timestamp_ms":1000}}
                    {{"event":"project_browser_dismiss_started","automation_session_id":"launch","project_open_trace_id":"trace-1","timestamp_ms":1020}}
                    {{"event":"project_shell_interactive","automation_session_id":"launch","project_open_trace_id":"trace-1","timestamp_ms":1100}}
                    {{"event":"project_subtitles_first_painted","automation_session_id":"launch","project_open_trace_id":"trace-1","timestamp_ms":1120}}
                    {{"event":"media_attach_started","automation_session_id":"launch","project_open_trace_id":"trace-1","timestamp_ms":1150}}
                    {{"event":"media_attach_ready","automation_session_id":"launch","project_open_trace_id":"trace-1","timestamp_ms":1300}}
                    {{"event":"waveform_deferred_started","automation_session_id":"launch","project_open_trace_id":"trace-1","timestamp_ms":1310}}
                    {{"event":"project_open_complete","automation_session_id":"launch","project_open_trace_id":"trace-1","timestamp_ms":1320}}
                    JSONL
                    : > "$OUTPUT_DIR/20260707-040000-${{DEVICE_LABEL}}-input.jsonl"
                    """
                ).strip(),
            )
            result = self.run_gate(output_dir=output_dir, collect_script=collect_script)

            self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
            self.assertIn("classification: passed_project_open_timing", result.stdout)
            self.assertIn("Analyzer exit status: 0", result.stdout)
            self.assertIn("DEVICE_ID=fixture-device", env_log.read_text(encoding="utf-8"))
            self.assertIn("DEVICE_LABEL=project-open-timing-proof", env_log.read_text(encoding="utf-8"))
            self.assertIn("STABLE_LOG_COPY=1", env_log.read_text(encoding="utf-8"))
            self.assertTrue(
                (output_dir / "20260707-040000-project-open-timing-proof-latest-project-open-timing-analysis.json").exists()
            )

    def test_no_current_project_open_attempt_blocks(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            output_dir = Path(temp) / "automation"
            collect_script = self.write_collect_script(
                Path(temp) / "collect.sh",
                textwrap.dedent(
                    """
                    cat > "$OUTPUT_DIR/20260707-041000-${DEVICE_LABEL}-latest.jsonl" <<'JSONL'
                    {"event":"app_launched","automation_session_id":"launch-only","timestamp_ms":1000,"status":"ok"}
                    JSONL
                    : > "$OUTPUT_DIR/20260707-041000-${DEVICE_LABEL}-input.jsonl"
                    """
                ).strip(),
            )
            result = self.run_gate(output_dir=output_dir, collect_script=collect_script)

        self.assertEqual(result.returncode, 5, result.stderr + result.stdout)
        self.assertIn("blocked_no_current_project_open_attempt", result.stdout + result.stderr)

    def test_threshold_failure_fails_closed(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            output_dir = Path(temp) / "automation"
            collect_script = self.write_collect_script(
                Path(temp) / "collect.sh",
                textwrap.dedent(
                    """
                    cat > "$OUTPUT_DIR/20260707-042000-${DEVICE_LABEL}-latest.jsonl" <<'JSONL'
                    {"event":"project_row_touch_down","automation_session_id":"launch","project_open_trace_id":"trace-1","timestamp_ms":1000}
                    {"event":"project_browser_dismiss_started","automation_session_id":"launch","project_open_trace_id":"trace-1","timestamp_ms":1020}
                    {"event":"project_shell_interactive","automation_session_id":"launch","project_open_trace_id":"trace-1","timestamp_ms":2000}
                    {"event":"project_subtitles_first_painted","automation_session_id":"launch","project_open_trace_id":"trace-1","timestamp_ms":2020}
                    {"event":"media_attach_started","automation_session_id":"launch","project_open_trace_id":"trace-1","timestamp_ms":2100}
                    {"event":"media_attach_ready","automation_session_id":"launch","project_open_trace_id":"trace-1","timestamp_ms":2200}
                    {"event":"waveform_deferred_started","automation_session_id":"launch","project_open_trace_id":"trace-1","timestamp_ms":2210}
                    {"event":"project_open_complete","automation_session_id":"launch","project_open_trace_id":"trace-1","timestamp_ms":2220}
                    JSONL
                    : > "$OUTPUT_DIR/20260707-042000-${DEVICE_LABEL}-input.jsonl"
                    """
                ).strip(),
            )
            result = self.run_gate(output_dir=output_dir, collect_script=collect_script)

        self.assertEqual(result.returncode, 5, result.stderr + result.stdout)
        self.assertIn("failed_tap_to_shell_interactive_ms", result.stdout)

    def test_missing_input_log_fails_closed(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            output_dir = Path(temp) / "automation"
            collect_script = self.write_collect_script(
                Path(temp) / "collect.sh",
                textwrap.dedent(
                    """
                    cat > "$OUTPUT_DIR/20260707-043000-${DEVICE_LABEL}-latest.jsonl" <<'JSONL'
                    {"event":"project_row_touch_down","automation_session_id":"launch","project_open_trace_id":"trace-1","timestamp_ms":1000}
                    JSONL
                    """
                ).strip(),
            )
            result = self.run_gate(output_dir=output_dir, collect_script=collect_script)

        self.assertEqual(result.returncode, 4, result.stderr + result.stdout)
        self.assertIn("No fresh interaction input log", result.stderr)


if __name__ == "__main__":
    unittest.main()
