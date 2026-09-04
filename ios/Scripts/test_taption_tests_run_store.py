#!/usr/bin/env python3
"""Tests for the Taption Tests run-store client (KPD-151 slice 5).

Covers index.jsonl parsing / run-id resolution and the run.json integrity
verifier (md5 recompute — KPD-149 convention — with tamper, duplicate,
missing, and bytes-mismatch failure modes) plus the zero-execution gate
wiring. No device or Xcode is required.
"""
from __future__ import annotations

import hashlib
import json
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest

sys.path.insert(0, str(Path(__file__).parent))
from taption_tests_run_store import (  # noqa: E402
    parse_index_text,
    resolve_run_ids,
    verify_run,
)

SCRIPT = Path(__file__).with_name("taption_tests_run_store.py")


def md5_hex(data: bytes) -> str:
    return hashlib.md5(data).hexdigest()


def index_line(**fields) -> str:
    return json.dumps(fields, sort_keys=True)


PROOF_EXEC = "\n".join(
    [
        json.dumps({"event": "beta_device_test_requested", "status": "started"}),
        json.dumps({"event": "beta_device_test_assertion", "assertion": "a1", "status": "ok"}),
        json.dumps({"event": "beta_device_test_completed", "status": "ok"}),
    ]
).encode("utf-8")
PROOF_ZERO = "\n".join(
    [
        json.dumps({"event": "beta_device_test_requested", "status": "started"}),
        json.dumps({"event": "beta_device_test_completed", "status": "ok"}),
    ]
).encode("utf-8")
# DEX-192 assertion-plan shape: custom proof rows the gate does NOT count, plus
# the standard `beta_device_test_<workflow>_completed` workflow row (counted) and
# the terminal. A full verdict must PASS: integrity + gate + workflow status.
PROOF_ASSERTION_PLAN = "\n".join(
    [
        json.dumps({"event": "beta_device_test_requested", "status": "started"}),
        json.dumps({"event": "cut_boundary_move_committed", "sub_case": "move",
                    "status": "moved"}),
        json.dumps({"event": "beta_device_test_cut_boundary_adjustment_assertions_completed",
                    "status": "ok"}),
        json.dumps({"event": "beta_device_test_completed", "status": "ok"}),
    ]
).encode("utf-8")
# DEX-175 build-141 shape: work executed (so the zero-execution gate PASSES),
# but the terminal `beta_device_test_completed` row encodes FAILURE via its
# status field == "failed" (anomaly_count>0, workflow row failed). run.json
# still (wrongly) claims outcome=completed; the verdict must FAIL anyway.
PROOF_COMPLETED_STATUS_FAILED = "\n".join(
    [
        json.dumps({"event": "beta_device_test_requested", "status": "started"}),
        json.dumps({"event": "beta_device_test_assertion", "assertion": "a1", "status": "ok"}),
        json.dumps({"event": "beta_device_test_basic_features_completed",
                    "status": "failed", "anomaly_count": 16}),
        json.dumps({"event": "beta_device_test_completed",
                    "status": "failed", "anomaly_count": 16}),
    ]
).encode("utf-8")
PROOF_INTENTIONAL_SKIP = "\n".join(
    [
        json.dumps({"event": "beta_device_test_requested", "status": "started"}),
        json.dumps({"event": "beta_device_test_assertion", "assertion": "a1",
                    "status": "failed"}),
        json.dumps({"event": "beta_device_test_basic_features_completed",
                    "status": "skipped", "reason": "needs_editor_front_surface"}),
        json.dumps({"event": "beta_device_test_completed",
                    "status": "skipped", "reason": "needs_editor_front_surface"}),
    ]
).encode("utf-8")


class IndexParsingTests(unittest.TestCase):
    def test_parses_entries_and_skips_blank_lines(self) -> None:
        text = (
            index_line(run_id="a", plan="p1", started_at="2026-01-01T00:00:00.000Z",
                       ended_at="", outcome="completed", artifact_count=2)
            + "\n\n"
            + index_line(run_id="b", plan="p2", started_at="2026-01-02T00:00:00.000Z",
                         ended_at="", outcome="aborted", artifact_count=0)
            + "\n"
        )
        parsed = parse_index_text(text)
        self.assertEqual(parsed.run_ids(), ["a", "b"])
        self.assertEqual(parsed.entries[0].artifact_count, 2)

    def test_malformed_and_missing_run_id_lines_are_counted(self) -> None:
        text = (
            "not json\n"
            + json.dumps({"plan": "no_run_id"})
            + "\n"
            + index_line(run_id="ok", plan="p", started_at="t", ended_at="",
                         outcome="completed", artifact_count=1)
            + "\n"
        )
        parsed = parse_index_text(text)
        self.assertEqual(parsed.malformed_line_count, 2)
        self.assertEqual(parsed.run_ids(), ["ok"])

    def test_run_ids_dedupes_preserving_order(self) -> None:
        text = "\n".join(
            index_line(run_id=r, plan="p", started_at="t", ended_at="",
                       outcome="completed", artifact_count=0)
            for r in ("a", "b", "a", "c")
        )
        parsed = parse_index_text(text)
        self.assertEqual(parsed.run_ids(), ["a", "b", "c"])

    def test_latest_by_started_at(self) -> None:
        text = "\n".join(
            [
                index_line(run_id="old", plan="p", started_at="2026-07-11T03:00:00.000Z",
                           ended_at="", outcome="completed", artifact_count=0),
                index_line(run_id="newest", plan="p", started_at="2026-07-11T09:00:00.000Z",
                           ended_at="", outcome="completed", artifact_count=0),
                index_line(run_id="mid", plan="p", started_at="2026-07-11T06:00:00.000Z",
                           ended_at="", outcome="completed", artifact_count=0),
            ]
        )
        parsed = parse_index_text(text)
        self.assertEqual(parsed.latest_run_id(), "newest")
        self.assertEqual(resolve_run_ids(parsed, "latest", None), ["newest"])

    def test_resolve_all_and_one(self) -> None:
        parsed = parse_index_text(
            index_line(run_id="a", plan="p", started_at="t", ended_at="",
                       outcome="completed", artifact_count=0)
        )
        self.assertEqual(resolve_run_ids(parsed, "all", None), ["a"])
        # --run-id is honored verbatim even if absent from a stale index.
        self.assertEqual(resolve_run_ids(parsed, "one", "zzz"), ["zzz"])


class VerifyRunTests(unittest.TestCase):
    def setUp(self) -> None:
        self._tmp = tempfile.TemporaryDirectory()
        self.root = Path(self._tmp.name)

    def tearDown(self) -> None:
        self._tmp.cleanup()

    def _make_run(
        self,
        name: str = "run",
        *,
        proof: bytes = PROOF_EXEC,
        png: bytes = b"PNGDATA",
        tamper: bool = False,
        duplicate: bool = False,
        missing: bool = False,
        bad_bytes: bool = False,
    ) -> Path:
        run_dir = self.root / name
        run_dir.mkdir(parents=True, exist_ok=True)
        (run_dir / "beta-device-test.jsonl").write_bytes(proof)
        (run_dir / "shot.png").write_bytes(png)
        files = [
            {"path": "beta-device-test.jsonl", "bytes": len(proof), "md5": md5_hex(proof)},
            {"path": "shot.png", "bytes": len(png), "md5": md5_hex(png)},
        ]
        if duplicate:
            (run_dir / "shot_copy.png").write_bytes(png)
            files.append({"path": "shot_copy.png", "bytes": len(png), "md5": md5_hex(png)})
        manifest = {
            "schema_version": 1,
            "run_id": name,
            "plan": "nle_playback",
            "started_at": "2026-07-11T04:55:00.000Z",
            "ended_at": "2026-07-11T05:00:00.000Z",
            "app_version": "01.01.06",
            "app_build": "140",
            "commit_sha": "abc1234",
            "build_tag": "KPD-151 slice 5",
            "automation_session_id": "sess-1",
            "outcome": {"status": "completed"},
            "files": files,
            "skipped_files": [],
        }
        if bad_bytes:
            manifest["files"][1]["bytes"] = 999
        if tamper:
            (run_dir / "shot.png").write_bytes(png + b"EXTRA")
        if missing:
            (run_dir / "shot.png").unlink()
        (run_dir / "run.json").write_text(json.dumps(manifest, sort_keys=True))
        return run_dir

    def test_good_run_passes(self) -> None:
        result = verify_run(self._make_run())
        self.assertTrue(result.passed)
        self.assertTrue(result.integrity_passed)
        self.assertTrue(result.gate_passed)
        self.assertEqual(result.build_tag, "KPD-151 slice 5")
        self.assertEqual(result.commit_sha, "abc1234")
        self.assertEqual(result.file_count, 2)

    def test_tampered_file_fails_md5(self) -> None:
        result = verify_run(self._make_run(tamper=True))
        self.assertFalse(result.passed)
        self.assertTrue(any(f.startswith("md5_mismatch:shot.png") for f in result.integrity_failures))

    def test_duplicate_md5_group_fails(self) -> None:
        result = verify_run(self._make_run(duplicate=True))
        self.assertFalse(result.passed)
        self.assertEqual(len(result.duplicate_md5_groups), 1)
        self.assertTrue(any(f.startswith("duplicate_md5_group:") for f in result.integrity_failures))

    def test_missing_file_fails(self) -> None:
        result = verify_run(self._make_run(missing=True))
        self.assertFalse(result.passed)
        self.assertIn("missing_file:shot.png", result.integrity_failures)

    def test_bytes_mismatch_fails(self) -> None:
        result = verify_run(self._make_run(bad_bytes=True))
        self.assertFalse(result.passed)
        self.assertTrue(any(f.startswith("bytes_mismatch:shot.png") for f in result.integrity_failures))

    def test_zero_execution_run_fails_gate_even_when_intact(self) -> None:
        result = verify_run(self._make_run(proof=PROOF_ZERO))
        self.assertTrue(result.integrity_passed)
        self.assertFalse(result.gate_passed)
        self.assertFalse(result.passed)

    def test_assertion_plan_run_passes_full_verdict(self) -> None:
        # DEX-192: the assertion-plan shape now counts as executed (via its
        # standard workflow-completed row) and passes integrity + gate +
        # workflow status, so the full verdict is PASS.
        result = verify_run(self._make_run(proof=PROOF_ASSERTION_PLAN))
        self.assertTrue(result.integrity_passed)
        self.assertTrue(result.gate_passed)
        self.assertEqual(result.gate.executed_unit_count, 1)
        self.assertTrue(result.workflow_status_passed)
        self.assertTrue(result.passed)

    def test_good_run_verdict_workflow_status_passes(self) -> None:
        # A genuinely-successful completed run keeps a PASS verdict.
        result = verify_run(self._make_run())
        self.assertTrue(result.workflow_status_passed)
        self.assertEqual(result.workflow_failures, [])

    def test_completed_status_failed_fails_verdict_despite_run_json(self) -> None:
        # The DEX-175 false PASS: run.json outcome=completed, gate PASS, but the
        # proof terminal is a failed workflow. Verdict MUST be FAIL.
        result = verify_run(self._make_run(proof=PROOF_COMPLETED_STATUS_FAILED))
        self.assertTrue(result.integrity_passed)
        self.assertTrue(result.gate_passed)
        self.assertFalse(result.workflow_status_passed)
        self.assertFalse(result.passed)
        self.assertTrue(
            any("completed_status_failed" in f for f in result.workflow_failures)
        )
        self.assertIn("workflow_failure_count_2", result.workflow_failures)
        self.assertIn("run_json_outcome_contradicts_proof", result.workflow_failures)

    def test_intentional_skip_is_valid_but_not_reported_as_pass(self) -> None:
        result = verify_run(self._make_run(proof=PROOF_INTENTIONAL_SKIP))
        self.assertTrue(result.integrity_passed)
        self.assertTrue(result.gate_passed)
        self.assertTrue(result.workflow_status_passed)
        self.assertTrue(result.intentional_skip)
        self.assertTrue(result.passed)
        self.assertEqual(result.verdict_label, "SKIP")
        self.assertEqual(result.summary_dict()["verdict"], "SKIP")
        self.assertIn("workflow_status=SKIP", result.concise_lines())
        self.assertIn("verdict=SKIP", result.concise_lines())

    def test_missing_manifest_fails(self) -> None:
        empty = self.root / "empty"
        empty.mkdir()
        result = verify_run(empty)
        self.assertFalse(result.passed)
        self.assertIn("manifest_missing", result.integrity_failures)

    def test_invalid_manifest_json_fails(self) -> None:
        run_dir = self.root / "bad"
        run_dir.mkdir()
        (run_dir / "run.json").write_text("{ this is not json")
        result = verify_run(run_dir)
        self.assertFalse(result.passed)
        self.assertTrue(any(f.startswith("manifest_invalid_json") for f in result.integrity_failures))

    def test_min_executed_floor_forwarded_to_gate(self) -> None:
        # A run with exactly one assertion fails when 2 are required.
        result = verify_run(self._make_run(), min_executed=2)
        self.assertTrue(result.integrity_passed)
        self.assertFalse(result.gate_passed)


class CliTests(unittest.TestCase):
    def run_cli(self, *args: str) -> subprocess.CompletedProcess[str]:
        return subprocess.run(
            [sys.executable, str(SCRIPT), *args],
            check=False,
            text=True,
            capture_output=True,
        )

    def test_list_run_ids_missing_index_is_empty_exit_zero(self) -> None:
        result = self.run_cli("list-run-ids", "--index", "/no/such/index.jsonl", "--select", "all")
        self.assertEqual(result.returncode, 0)
        self.assertEqual(result.stdout.strip(), "")

    def test_verify_cli_pass_and_summary(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            run_dir = Path(tmp) / "run"
            run_dir.mkdir()
            (run_dir / "beta-device-test.jsonl").write_bytes(PROOF_EXEC)
            manifest = {
                "schema_version": 1, "run_id": "run", "plan": "p",
                "started_at": "t", "ended_at": "t2",
                "app_version": "1", "app_build": "1", "commit_sha": "c",
                "build_tag": "bt", "automation_session_id": "s",
                "outcome": {"status": "completed"},
                "files": [
                    {"path": "beta-device-test.jsonl", "bytes": len(PROOF_EXEC),
                     "md5": md5_hex(PROOF_EXEC)}
                ],
                "skipped_files": [],
            }
            (run_dir / "run.json").write_text(json.dumps(manifest, sort_keys=True))
            summary = Path(tmp) / "summary.json"
            result = self.run_cli(
                "verify", "--run-dir", str(run_dir), "--summary", str(summary)
            )
            self.assertEqual(result.returncode, 0)
            self.assertIn("verdict=PASS", result.stdout)
            payload = json.loads(summary.read_text())
            self.assertTrue(payload["passed"])
            self.assertTrue(payload["integrity_passed"])

    def test_verify_cli_zero_execution_exits_nonzero(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            run_dir = Path(tmp) / "run"
            run_dir.mkdir()
            (run_dir / "beta-device-test.jsonl").write_bytes(PROOF_ZERO)
            manifest = {
                "schema_version": 1, "run_id": "run", "plan": "p",
                "started_at": "t", "ended_at": "t2",
                "app_version": "1", "app_build": "1", "commit_sha": "c",
                "build_tag": "bt", "automation_session_id": "s",
                "outcome": {"status": "completed"},
                "files": [
                    {"path": "beta-device-test.jsonl", "bytes": len(PROOF_ZERO),
                     "md5": md5_hex(PROOF_ZERO)}
                ],
                "skipped_files": [],
            }
            (run_dir / "run.json").write_text(json.dumps(manifest, sort_keys=True))
            result = self.run_cli("verify", "--run-dir", str(run_dir))
        self.assertEqual(result.returncode, 1)
        self.assertIn("zero_execution_gate=FAIL", result.stdout)


if __name__ == "__main__":
    unittest.main()
