#!/usr/bin/env python3
"""Locks the console/os_log capture gate in analyze_beta_device_test.py.

The app-container JSONL proof log never carries SwiftUI runtime warnings
("Modifying state during view update") because nothing in the app process
intercepts them (VALIDATION.md "Console / runtime-warning capture"). Before
this gate existed, a run with no console capture at all and a run with a
confirmed capture showing zero warnings both reported the same
`explicit_..._warning_count: 0`, which made a real pass indistinguishable
from "we never looked". These tests fix that a capture-less run reports a
status other than "captured" and a `None` count, never `0`.
"""
from __future__ import annotations

import json
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest

SCRIPT = Path(__file__).with_name("analyze_beta_device_test.py")

MINIMAL_COMPLETED_RECORD = {"event": "beta_device_test_completed", "status": "ok"}

CONSOLE_SESSION_MARKERS_ONLY = (
    "Launched application with com.taption.studio bundle identifier.\n"
    "Waiting for the application to terminate...\n"
    "App terminated due to signal 15.\n"
)

CONSOLE_SESSION_WITH_TWO_WARNINGS = (
    "Launched application with com.taption.studio bundle identifier.\n"
    "Waiting for the application to terminate...\n"
    "2026-07-29 19:37:29.417 Taption[851:63624] Modifying state during view "
    "update, this will cause undefined behavior.\n"
    "2026-07-29 19:37:30.001 Taption[851:63624] Publishing changes from "
    "within view updates is not allowed, this will cause undefined behavior.\n"
    "App terminated due to signal 15.\n"
)


class AnalyzeConsoleCaptureTests(unittest.TestCase):
    def run_analyzer(
        self,
        *,
        console_log_text: "str | None",
        console_log_path_arg: "str | None" = "__default__",
        extra_args: tuple[str, ...] = (),
    ) -> dict:
        with tempfile.TemporaryDirectory() as temp:
            log_path = Path(temp) / "proof.jsonl"
            log_path.write_text(
                json.dumps(MINIMAL_COMPLETED_RECORD, sort_keys=True) + "\n",
                encoding="utf-8",
            )
            args = [sys.executable, str(SCRIPT), "--log", str(log_path)]
            if console_log_path_arg == "__default__":
                if console_log_text is not None:
                    console_log_path = Path(temp) / "console-stream.log"
                    console_log_path.write_text(console_log_text, encoding="utf-8")
                    args += ["--console-log", str(console_log_path)]
            elif console_log_path_arg is not None:
                args += ["--console-log", console_log_path_arg]
            args += list(extra_args)
            completed = subprocess.run(
                args, check=False, text=True, capture_output=True
            )
            return json.loads(completed.stdout), completed.returncode

    def test_no_console_log_argument_is_unmeasured_not_zero(self) -> None:
        summary, returncode = self.run_analyzer(
            console_log_text=None, console_log_path_arg=None
        )
        self.assertEqual(returncode, 0)
        self.assertEqual(summary["console_capture_status"], "no_capture_path_provided")
        self.assertIsNone(summary["console_swiftui_view_update_warning_count"])

    def test_missing_console_log_file_is_unmeasured_not_zero(self) -> None:
        summary, returncode = self.run_analyzer(
            console_log_text=None,
            console_log_path_arg="/nonexistent/console-stream.log",
        )
        self.assertEqual(returncode, 0)
        self.assertEqual(summary["console_capture_status"], "capture_file_missing")
        self.assertIsNone(summary["console_swiftui_view_update_warning_count"])

    def test_file_without_session_markers_is_unconfirmed_not_zero(self) -> None:
        summary, returncode = self.run_analyzer(console_log_text="some unrelated noise\n")
        self.assertEqual(returncode, 0)
        self.assertEqual(summary["console_capture_status"], "capture_unconfirmed")
        self.assertIsNone(summary["console_swiftui_view_update_warning_count"])

    def test_confirmed_capture_with_zero_warnings_is_a_real_measurement(self) -> None:
        summary, returncode = self.run_analyzer(
            console_log_text=CONSOLE_SESSION_MARKERS_ONLY
        )
        self.assertEqual(returncode, 0)
        self.assertEqual(summary["console_capture_status"], "captured")
        self.assertEqual(summary["console_swiftui_view_update_warning_count"], 0)
        self.assertEqual(summary["console_swiftui_view_update_warning_lines"], [])

    def test_confirmed_capture_counts_both_known_warning_signatures(self) -> None:
        summary, returncode = self.run_analyzer(
            console_log_text=CONSOLE_SESSION_WITH_TWO_WARNINGS
        )
        self.assertEqual(returncode, 0)
        self.assertEqual(summary["console_capture_status"], "captured")
        self.assertEqual(summary["console_swiftui_view_update_warning_count"], 2)
        self.assertEqual(len(summary["console_swiftui_view_update_warning_lines"]), 2)

    def test_unmeasured_and_measured_zero_are_different_values(self) -> None:
        """The core regression this gate exists to prevent: "no capture" and
        "captured, zero warnings" must never collapse to the same number."""
        unmeasured, _ = self.run_analyzer(
            console_log_text=None, console_log_path_arg=None
        )
        measured_zero, _ = self.run_analyzer(
            console_log_text=CONSOLE_SESSION_MARKERS_ONLY
        )
        self.assertNotEqual(
            unmeasured["console_swiftui_view_update_warning_count"],
            measured_zero["console_swiftui_view_update_warning_count"],
        )
        self.assertIsNone(unmeasured["console_swiftui_view_update_warning_count"])
        self.assertEqual(measured_zero["console_swiftui_view_update_warning_count"], 0)

    def test_require_console_capture_fails_without_a_confirmed_capture(self) -> None:
        _, returncode = self.run_analyzer(
            console_log_text=None,
            console_log_path_arg=None,
            extra_args=("--require-console-capture", "--require-ok"),
        )
        self.assertEqual(returncode, 1)

    def test_require_console_capture_passes_with_a_confirmed_capture(self) -> None:
        _, returncode = self.run_analyzer(
            console_log_text=CONSOLE_SESSION_MARKERS_ONLY,
            extra_args=("--require-console-capture", "--require-ok"),
        )
        self.assertEqual(returncode, 0)

    def test_max_warning_count_gate_fails_when_exceeded(self) -> None:
        _, returncode = self.run_analyzer(
            console_log_text=CONSOLE_SESSION_WITH_TWO_WARNINGS,
            extra_args=(
                "--max-console-swiftui-view-update-warning-count",
                "0",
                "--require-ok",
            ),
        )
        self.assertEqual(returncode, 1)

    def test_max_warning_count_gate_passes_at_the_boundary(self) -> None:
        _, returncode = self.run_analyzer(
            console_log_text=CONSOLE_SESSION_WITH_TWO_WARNINGS,
            extra_args=(
                "--max-console-swiftui-view-update-warning-count",
                "2",
                "--require-ok",
            ),
        )
        self.assertEqual(returncode, 0)

    def test_max_warning_count_gate_is_inert_without_a_confirmed_capture(self) -> None:
        """An unmeasured run must not be able to satisfy a numeric ceiling —
        `None` is never `<= 0`, so this only passes because the gate itself
        was not requested to also require a confirmed capture."""
        summary, returncode = self.run_analyzer(
            console_log_text=None,
            console_log_path_arg=None,
            extra_args=(
                "--max-console-swiftui-view-update-warning-count",
                "0",
                "--require-ok",
            ),
        )
        self.assertEqual(returncode, 0)
        self.assertIsNone(summary["console_swiftui_view_update_warning_count"])


if __name__ == "__main__":
    unittest.main()
