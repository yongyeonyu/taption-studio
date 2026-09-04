#!/usr/bin/env python3
"""Tests for the Taption Tests zero-execution gate (KPD-151 slice 5).

The gate exists so a method-filter-0-execution run — a Swift Testing filter
missing its trailing "()" that matches nothing yet exits 0, or a device run
that "completed" without executing anything — can never be reported as PASS.
These tests pin that contract. No device or Xcode is required.
"""
from __future__ import annotations

import json
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest

sys.path.insert(0, str(Path(__file__).parent))
from taption_tests_zero_execution_gate import (  # noqa: E402
    ProofLogExecution,
    ProofWorkflowStatus,
    count_proof_log_execution,
    count_proof_log_execution_in_text,
    count_xcresult_executed_tests,
    evaluate_proof_log_texts,
    evaluate_run_dir,
    evaluate_xcresult_summary,
    is_any_workflow_completed_event,
    is_workflow_completed_event,
    scan_proof_workflow_status,
    scan_proof_workflow_status_in_texts,
)

SCRIPT = Path(__file__).with_name("taption_tests_zero_execution_gate.py")


def proof_log(*records: dict) -> str:
    return "".join(json.dumps(r, sort_keys=True) + "\n" for r in records)


class WorkflowEventClassificationTests(unittest.TestCase):
    def test_non_terminal_workflow_completed_counts(self) -> None:
        self.assertTrue(
            is_workflow_completed_event("beta_device_test_basic_features_completed")
        )
        self.assertTrue(
            is_workflow_completed_event(
                "beta_device_test_stt_model_lifecycle_relaunch_completed"
            )
        )

    def test_terminal_completed_does_not_count(self) -> None:
        self.assertFalse(is_workflow_completed_event("beta_device_test_completed"))

    def test_unrelated_events_do_not_count(self) -> None:
        self.assertFalse(is_workflow_completed_event("beta_device_test_requested"))
        self.assertFalse(is_workflow_completed_event("waveform_loaded"))
        self.assertFalse(is_workflow_completed_event(None))


class ProofLogExecutionCountTests(unittest.TestCase):
    def test_terminal_only_run_has_zero_executed_units(self) -> None:
        execution = count_proof_log_execution(
            [
                {"event": "beta_device_test_requested"},
                {"event": "beta_device_test_completed", "status": "ok"},
            ]
        )
        self.assertEqual(execution.executed_unit_count, 0)
        self.assertEqual(execution.terminal_completed_count, 1)

    def test_assertions_and_snapshots_and_workflows_count(self) -> None:
        execution = count_proof_log_execution(
            [
                {"event": "beta_device_test_requested"},
                {"event": "beta_device_test_assertion", "assertion": "a1"},
                {"event": "beta_device_test_assertion", "assertion": "a2"},
                {"event": "beta_device_test_visual_snapshot", "label": "x"},
                {"event": "beta_device_test_basic_features_completed"},
                {"event": "beta_device_test_completed", "status": "ok"},
            ]
        )
        self.assertEqual(execution.assertion_count, 2)
        self.assertEqual(execution.visual_snapshot_count, 1)
        self.assertEqual(execution.workflow_completed_count, 1)
        self.assertEqual(execution.executed_unit_count, 4)

    def test_malformed_lines_are_counted_not_executed(self) -> None:
        text = "not json\n" + proof_log({"event": "beta_device_test_assertion"})
        execution = count_proof_log_execution_in_text(text)
        self.assertEqual(execution.malformed_line_count, 1)
        self.assertEqual(execution.executed_unit_count, 1)

    def test_merge_sums_tallies(self) -> None:
        a = ProofLogExecution(assertion_count=1)
        b = ProofLogExecution(visual_snapshot_count=2)
        merged = a.merge(b)
        self.assertEqual(merged.executed_unit_count, 3)


class ProofWorkflowStatusTests(unittest.TestCase):
    """DEX-175: a FAILED workflow encoded under a `beta_device_test_completed`
    event name (status field == "failed" / anomaly_count>0 / workflow row
    status != "ok") must be detected as failed."""

    def test_clean_completed_run_not_failed(self) -> None:
        status = scan_proof_workflow_status(
            [
                {"event": "beta_device_test_assertion", "assertion": "a1", "status": "ok"},
                {"event": "beta_device_test_basic_features_completed", "status": "ok"},
                {"event": "beta_device_test_completed", "status": "ok"},
            ]
        )
        self.assertFalse(status.failed)
        self.assertEqual(status.failure_tokens(), [])

    def test_completed_event_status_failed_is_failure(self) -> None:
        # The build-141 shape: terminal completed row status == failed with
        # anomaly_count>0 and a failed workflow row.
        status = scan_proof_workflow_status(
            [
                {"event": "beta_device_test_basic_features_completed",
                 "status": "failed", "anomaly_count": 16},
                {"event": "beta_device_test_completed",
                 "status": "failed", "anomaly_count": 16},
            ]
        )
        self.assertTrue(status.failed)
        tokens = status.failure_tokens()
        self.assertIn("completed_status_failed", tokens)
        self.assertIn("workflow_failure_count_2", tokens)
        self.assertIn("anomaly_count_16", tokens)

    def test_terminal_skipped_is_honest_skip_not_failure(self) -> None:
        status = scan_proof_workflow_status(
            [
                {"event": "beta_device_test_failed", "status": "failed"},
                {"event": "beta_device_test_basic_features_completed",
                 "status": "skipped"},
                {"event": "beta_device_test_completed", "status": "skipped"},
            ]
        )
        self.assertTrue(status.intentional_skip)
        self.assertFalse(status.failed)
        self.assertEqual(status.failure_tokens(), [])

    def test_anomaly_count_alone_is_failure(self) -> None:
        status = scan_proof_workflow_status(
            [{"event": "beta_device_test_completed", "status": "ok", "anomaly_count": 3}]
        )
        self.assertTrue(status.failed)
        self.assertIn("anomaly_count_3", status.failure_tokens())

    def test_missing_terminal_status_is_failure(self) -> None:
        status = scan_proof_workflow_status(
            [{"event": "beta_device_test_completed"}]
        )
        self.assertTrue(status.failed)
        self.assertIn("completed_status_missing", status.failure_tokens())

    def test_failed_event_is_failure(self) -> None:
        status = scan_proof_workflow_status(
            [{"event": "beta_device_test_failed", "status": "failed"}]
        )
        self.assertTrue(status.failed)
        self.assertIn("failed_event_count_1", status.failure_tokens())

    def test_scan_in_texts_ignores_malformed(self) -> None:
        text = "not json\n" + proof_log(
            {"event": "beta_device_test_completed", "status": "failed"}
        )
        status = scan_proof_workflow_status_in_texts([text])
        self.assertTrue(status.failed)

    def test_is_any_workflow_completed_includes_terminal(self) -> None:
        self.assertTrue(is_any_workflow_completed_event("beta_device_test_completed"))
        self.assertTrue(
            is_any_workflow_completed_event("beta_device_test_basic_features_completed")
        )
        self.assertFalse(is_any_workflow_completed_event("beta_device_test_requested"))


class XcresultCountTests(unittest.TestCase):
    def test_total_test_count_top_level(self) -> None:
        self.assertEqual(count_xcresult_executed_tests({"totalTestCount": 12}), 12)

    def test_total_test_count_zero(self) -> None:
        self.assertEqual(count_xcresult_executed_tests({"totalTestCount": 0}), 0)

    def test_legacy_metrics_shape(self) -> None:
        summary = {"metrics": {"testsCount": {"_value": "5"}}}
        self.assertEqual(count_xcresult_executed_tests(summary), 5)

    def test_sum_of_pass_fail_skip(self) -> None:
        summary = {"passedTests": 3, "failedTests": 1, "skippedTests": 2}
        self.assertEqual(count_xcresult_executed_tests(summary), 6)

    def test_unknown_shape_returns_none(self) -> None:
        self.assertIsNone(count_xcresult_executed_tests({"nope": True}))


class EvaluateXcresultTests(unittest.TestCase):
    def test_zero_total_fails(self) -> None:
        result = evaluate_xcresult_summary({"totalTestCount": 0})
        self.assertFalse(result.passed)
        self.assertEqual(result.reason, "zero_execution_xcresult_total_test_count_0")

    def test_positive_total_passes(self) -> None:
        result = evaluate_xcresult_summary({"totalTestCount": 1})
        self.assertTrue(result.passed)
        self.assertEqual(result.reason, "")

    def test_unavailable_fails_closed(self) -> None:
        result = evaluate_xcresult_summary({"unrelated": 1})
        self.assertFalse(result.passed)
        self.assertEqual(result.reason, "xcresult_total_test_count_unavailable")

    def test_below_min_fails(self) -> None:
        result = evaluate_xcresult_summary({"totalTestCount": 2}, min_executed=5)
        self.assertFalse(result.passed)
        self.assertIn("below_min", result.reason)


class EvaluateProofLogTests(unittest.TestCase):
    def test_zero_execution_fails(self) -> None:
        text = proof_log(
            {"event": "beta_device_test_requested"},
            {"event": "beta_device_test_completed", "status": "ok"},
        )
        result = evaluate_proof_log_texts([text])
        self.assertFalse(result.passed)
        self.assertEqual(
            result.reason, "zero_execution_no_assertions_or_workflow_or_snapshot"
        )

    def test_one_assertion_passes(self) -> None:
        text = proof_log(
            {"event": "beta_device_test_assertion", "assertion": "a1"},
            {"event": "beta_device_test_completed", "status": "ok"},
        )
        result = evaluate_proof_log_texts([text])
        self.assertTrue(result.passed)
        self.assertEqual(result.executed_unit_count, 1)


class AssertionPlanExecutionTests(unittest.TestCase):
    """DEX-192: the owner-free assertion plans (`cut_boundary_adjustment_assertions`,
    `nle_clip_editing_assertions`, `model_storage_delete_unused_assertions`,
    `voice_panel_assertions`, `touch_keyboard_fixture`) emit custom proof rows
    that the gate does NOT count, plus a terminal `beta_device_test_completed`.
    They now ALSO emit the standard `beta_device_test_<workflow>_completed`
    workflow row (matching editor_workflow), which the gate counts — so an
    assertion plan that ran counts as executed, while an empty run still fails."""

    def test_cut_boundary_assertion_plan_counts_as_executed(self) -> None:
        text = proof_log(
            {"event": "cut_boundary_move_committed", "sub_case": "move", "status": "moved"},
            {"event": "cut_boundary_delete_committed", "sub_case": "delete", "status": "deleted"},
            {"event": "cut_boundary_add_committed", "sub_case": "add", "status": "added"},
            {"event": "beta_device_test_cut_boundary_adjustment_assertions_completed",
             "status": "ok"},
            {"event": "beta_device_test_completed", "status": "ok"},
        )
        result = evaluate_proof_log_texts([text])
        self.assertTrue(result.passed)
        # Exactly one executed unit: the standard workflow-completed row. The
        # three custom `*_committed` rows and the terminal are not counted.
        self.assertEqual(result.executed_unit_count, 1)

    def test_touch_keyboard_fixture_ready_row_alone_is_not_counted(self) -> None:
        # The custom `_ready` row (ends in `_ready`, not `_completed`) plus the
        # terminal is a zero-execution run — the trap DEX-192 fixes.
        text = proof_log(
            {"event": "beta_device_test_touch_keyboard_fixture_ready", "status": "ok"},
            {"event": "beta_device_test_completed", "status": "ok"},
        )
        result = evaluate_proof_log_texts([text])
        self.assertFalse(result.passed)
        self.assertEqual(result.executed_unit_count, 0)

    def test_touch_keyboard_fixture_completed_row_counts(self) -> None:
        text = proof_log(
            {"event": "beta_device_test_touch_keyboard_fixture_ready", "status": "ok"},
            {"event": "beta_device_test_touch_keyboard_fixture_completed", "status": "ok"},
            {"event": "beta_device_test_completed", "status": "ok"},
        )
        result = evaluate_proof_log_texts([text])
        self.assertTrue(result.passed)
        self.assertEqual(result.executed_unit_count, 1)

    def test_assertion_plan_with_only_custom_rows_still_fails(self) -> None:
        # A plan that emitted its custom proof rows but NO standard
        # workflow-completed row (e.g. the pre-DEX-192 shape) still fails: the
        # gate is not weakened for genuinely-uncounted output.
        text = proof_log(
            {"event": "voice_panel_speech_transcript_applied", "status": "ok"},
            {"event": "beta_device_test_completed", "status": "ok"},
        )
        result = evaluate_proof_log_texts([text])
        self.assertFalse(result.passed)
        self.assertEqual(result.executed_unit_count, 0)


class EvaluateRunDirTests(unittest.TestCase):
    def setUp(self) -> None:
        self._tmp = tempfile.TemporaryDirectory()
        self.run_dir = Path(self._tmp.name)

    def tearDown(self) -> None:
        self._tmp.cleanup()

    def _write(self, name: str, text: str) -> None:
        (self.run_dir / name).write_text(text, encoding="utf-8")

    def test_scans_manifest_listed_jsonl(self) -> None:
        self._write(
            "beta-device-test.jsonl",
            proof_log({"event": "beta_device_test_assertion", "assertion": "a1"}),
        )
        manifest = {"files": [{"path": "beta-device-test.jsonl", "bytes": 1, "md5": "x"}]}
        result = evaluate_run_dir(self.run_dir, manifest)
        self.assertTrue(result.passed)
        self.assertEqual(result.executed_unit_count, 1)

    def test_no_proof_log_in_manifest_fails(self) -> None:
        manifest = {"files": [{"path": "shot.png", "bytes": 1, "md5": "x"}]}
        result = evaluate_run_dir(self.run_dir, manifest)
        self.assertFalse(result.passed)
        self.assertEqual(result.reason, "zero_execution_no_proof_log_in_manifest")

    def test_path_traversal_ignored(self) -> None:
        manifest = {"files": [{"path": "../evil.jsonl", "bytes": 1, "md5": "x"}]}
        result = evaluate_run_dir(self.run_dir, manifest)
        self.assertFalse(result.passed)


class CliContractTests(unittest.TestCase):
    def run_cli(self, *args: str) -> subprocess.CompletedProcess[str]:
        return subprocess.run(
            [sys.executable, str(SCRIPT), *args],
            check=False,
            text=True,
            capture_output=True,
        )

    def test_xcresult_zero_exits_nonzero(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            path = Path(tmp) / "summary.json"
            path.write_text(json.dumps({"totalTestCount": 0}), encoding="utf-8")
            result = self.run_cli("--xcresult-summary", str(path))
        self.assertEqual(result.returncode, 1)
        self.assertFalse(json.loads(result.stdout)["passed"])

    def test_xcresult_positive_exits_zero(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            path = Path(tmp) / "summary.json"
            path.write_text(json.dumps({"totalTestCount": 9}), encoding="utf-8")
            result = self.run_cli("--xcresult-summary", str(path))
        self.assertEqual(result.returncode, 0)
        self.assertTrue(json.loads(result.stdout)["passed"])

    def test_proof_log_zero_exits_nonzero(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            path = Path(tmp) / "proof.jsonl"
            path.write_text(
                proof_log({"event": "beta_device_test_completed", "status": "ok"}),
                encoding="utf-8",
            )
            result = self.run_cli("--proof-log", str(path))
        self.assertEqual(result.returncode, 1)

    def test_min_executed_below_one_rejected(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            path = Path(tmp) / "summary.json"
            path.write_text(json.dumps({"totalTestCount": 9}), encoding="utf-8")
            result = self.run_cli(
                "--xcresult-summary", str(path), "--min-executed", "0"
            )
        self.assertEqual(result.returncode, 2)


if __name__ == "__main__":
    unittest.main()
