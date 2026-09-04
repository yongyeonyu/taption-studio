#!/usr/bin/env python3
"""Zero-execution gate for Taption Tests (KPD-151 slice 5 / DEX-153).

A Swift Testing method filter written WITHOUT the trailing "()" — e.g.

    -only-testing:TaptionTests/SomeSuite/testMethod        (matches nothing)

instead of

    -only-testing:TaptionTests/SomeSuite/testMethod()      (runs the test)

matches zero tests, yet xcodebuild still exits 0. The run is therefore a
*false PASS*: it proved nothing but looks green. The identical trap exists for
a beta *device* run whose plan emitted a terminal "completed" event without
executing a single assertion, workflow step, or visual snapshot.

This gate refuses to count such a run as PASS. It answers one question — "did
anything actually execute?" — from either of two inputs, and it FAILS CLOSED
(unknown/unavailable count is not a PASS):

  * xcresult / Swift Testing summary dict:
        PASS iff totalTestCount (or equivalent) >= --min-executed.

  * beta device-test run (run.json manifest + mirrored proof-log JSONL):
        PASS iff the proof log recorded >= --min-executed executed units,
        where an executed unit is:
          - a `beta_device_test_assertion` event, OR
          - a non-terminal `beta_device_test_<stage>_completed` workflow event,
            OR
          - a `beta_device_test_visual_snapshot` event.
        The terminal `beta_device_test_completed` / `_failed` / `_requested`
        lifecycle markers are NEVER counted: they are present even for a
        do-nothing run, so counting them would re-open the exact trap.

The module is importable (functions return dataclass results) and has a CLI
that prints a JSON verdict and exits 0 on PASS / 1 on FAIL. No device, Xcode,
or third-party dependency is required.
"""
from __future__ import annotations

import argparse
import json
from dataclasses import dataclass, field
from pathlib import Path
from typing import Any, Iterable


# Terminal lifecycle markers — present even when the plan did zero work, so
# they must never count as execution.
TERMINAL_LIFECYCLE_EVENTS = frozenset(
    {
        "beta_device_test_requested",
        "beta_device_test_completed",
        "beta_device_test_failed",
    }
)
ASSERTION_EVENT = "beta_device_test_assertion"
VISUAL_SNAPSHOT_EVENT = "beta_device_test_visual_snapshot"
_WORKFLOW_PREFIX = "beta_device_test_"
_WORKFLOW_SUFFIX = "_completed"


def _coerce_int(value: Any) -> int | None:
    """Best-effort int from JSON scalars (xcresult tools stringify counts)."""
    if isinstance(value, bool):
        return None
    if isinstance(value, int):
        return value
    if isinstance(value, float):
        return int(value) if value.is_integer() else None
    if isinstance(value, str):
        try:
            return int(value.strip())
        except ValueError:
            return None
    return None


def is_workflow_completed_event(event: Any) -> bool:
    """True for `beta_device_test_<stage>_completed` but NOT the terminal
    `beta_device_test_completed`."""
    return (
        isinstance(event, str)
        and event.startswith(_WORKFLOW_PREFIX)
        and event.endswith(_WORKFLOW_SUFFIX)
        and event != "beta_device_test_completed"
    )


def is_any_workflow_completed_event(event: Any) -> bool:
    """True for any `beta_device_test_<stage>_completed` event INCLUDING the
    terminal `beta_device_test_completed`. Matches the Mac analyzer's
    `workflow_completed` set (analyze_beta_device_test.py), which is what its
    `workflow_failure_count_N` failure token is counted over."""
    return (
        isinstance(event, str)
        and event.startswith(_WORKFLOW_PREFIX)
        and event.endswith(_WORKFLOW_SUFFIX)
    )


@dataclass
class ProofWorkflowStatus:
    """Terminal workflow status scanned from beta device-test proof-log rows
    (DEX-175). A run FAILED whenever the proof terminal encodes failure, even
    if it is reported under a `beta_device_test_completed` event name:

      * a `beta_device_test_failed` event appears, OR
      * the terminal `beta_device_test_completed` row's `status` is neither
        "ok" nor an intentional "skipped"
        (missing status counts as failure, matching the analyzer), OR
      * any workflow `_completed` row's `status` != "ok", OR
      * an `anomaly_count` > 0 appears.

    The failure tokens mirror the Mac analyzer's exact tokens
    (`completed_status_failed`, `workflow_failure_count_N`,
    `failed_event_count_N`, plus `anomaly_count_N`) so run.json, the pull
    verdict, and the analyzer all agree.
    """

    saw_terminal_completed: bool = False
    terminal_completed_status: str | None = None
    terminal_failed_count: int = 0
    workflow_failure_count: int = 0
    max_anomaly_count: int = 0

    @property
    def intentional_skip(self) -> bool:
        return (
            self.saw_terminal_completed
            and self.terminal_completed_status == "skipped"
        )

    @property
    def failed(self) -> bool:
        # Match analyze_beta_device_test.py: a terminal `skipped` is an honest
        # condition gate. Pre-skip failed/assertion/workflow rows describe why
        # the plan could not proceed and must not turn that SKIP into FAIL.
        if self.intentional_skip:
            return False
        return (
            self.terminal_failed_count > 0
            or (self.saw_terminal_completed and self.terminal_completed_status != "ok")
            or self.workflow_failure_count > 0
            or self.max_anomaly_count > 0
        )

    def failure_tokens(self) -> list[str]:
        if self.intentional_skip:
            return []
        tokens: list[str] = []
        if self.terminal_failed_count > 0:
            tokens.append(f"failed_event_count_{self.terminal_failed_count}")
        if self.saw_terminal_completed and self.terminal_completed_status != "ok":
            tokens.append(
                f"completed_status_{self.terminal_completed_status or 'missing'}"
            )
        if self.workflow_failure_count > 0:
            tokens.append(f"workflow_failure_count_{self.workflow_failure_count}")
        if self.max_anomaly_count > 0:
            tokens.append(f"anomaly_count_{self.max_anomaly_count}")
        return tokens

    def as_dict(self) -> dict[str, Any]:
        return {
            "saw_terminal_completed": self.saw_terminal_completed,
            "terminal_completed_status": self.terminal_completed_status,
            "terminal_failed_count": self.terminal_failed_count,
            "workflow_failure_count": self.workflow_failure_count,
            "max_anomaly_count": self.max_anomaly_count,
            "intentional_skip": self.intentional_skip,
            "failed": self.failed,
            "failure_tokens": self.failure_tokens(),
        }


def scan_proof_workflow_status(records: Iterable[dict]) -> ProofWorkflowStatus:
    """Scan already-parsed proof-log records for terminal workflow failure."""
    status = ProofWorkflowStatus()
    for record in records:
        if not isinstance(record, dict):
            continue
        event = record.get("event")
        st = record.get("status")
        if is_any_workflow_completed_event(event) and st is not None and st != "ok":
            status.workflow_failure_count += 1
        anomaly = _coerce_int(record.get("anomaly_count"))
        if anomaly is not None and anomaly > status.max_anomaly_count:
            status.max_anomaly_count = anomaly
        if event == "beta_device_test_completed":
            status.saw_terminal_completed = True
            status.terminal_completed_status = st if isinstance(st, str) else None
        elif event == "beta_device_test_failed":
            status.terminal_failed_count += 1
    return status


def scan_proof_workflow_status_in_texts(texts: Iterable[str]) -> ProofWorkflowStatus:
    """Parse JSONL proof-log strings and scan for terminal workflow failure.
    Malformed lines are ignored (they never encode a genuine PASS)."""
    records: list[dict] = []
    for text in texts:
        for line in text.splitlines():
            line = line.strip()
            if not line:
                continue
            try:
                record = json.loads(line)
            except json.JSONDecodeError:
                continue
            if isinstance(record, dict):
                records.append(record)
    return scan_proof_workflow_status(records)


def count_xcresult_executed_tests(summary: Any) -> int | None:
    """Extract the executed-test count from an xcresult / Swift Testing summary.

    Handles the common shapes so the gate does not depend on one xcresulttool
    version:
      * `xcrun xcresulttool get test-results summary`: top-level totalTestCount
        (and passed/failed/skipped/expectedFailures as a fallback sum),
      * legacy ActionsInvocationRecord: metrics.testsCount._value.
    Returns None when no count can be found (caller fails closed).
    """
    if not isinstance(summary, dict):
        return None
    for key in ("totalTestCount", "total_test_count", "testsCount"):
        if key in summary:
            count = _coerce_int(summary[key])
            if count is not None:
                return count
    metrics = summary.get("metrics")
    if isinstance(metrics, dict) and "testsCount" in metrics:
        tests_count = metrics["testsCount"]
        if isinstance(tests_count, dict):
            count = _coerce_int(tests_count.get("_value"))
        else:
            count = _coerce_int(tests_count)
        if count is not None:
            return count
    parts: list[int] = []
    for key in ("passedTests", "failedTests", "skippedTests", "expectedFailures"):
        if key in summary:
            count = _coerce_int(summary[key])
            if count is not None:
                parts.append(count)
    if parts:
        return sum(parts)
    return None


@dataclass
class ProofLogExecution:
    """Executed-unit tallies scanned from beta device-test proof-log rows."""

    assertion_count: int = 0
    workflow_completed_count: int = 0
    visual_snapshot_count: int = 0
    terminal_completed_count: int = 0
    terminal_failed_count: int = 0
    record_count: int = 0
    malformed_line_count: int = 0

    @property
    def executed_unit_count(self) -> int:
        return (
            self.assertion_count
            + self.workflow_completed_count
            + self.visual_snapshot_count
        )

    def merge(self, other: "ProofLogExecution") -> "ProofLogExecution":
        return ProofLogExecution(
            assertion_count=self.assertion_count + other.assertion_count,
            workflow_completed_count=self.workflow_completed_count
            + other.workflow_completed_count,
            visual_snapshot_count=self.visual_snapshot_count
            + other.visual_snapshot_count,
            terminal_completed_count=self.terminal_completed_count
            + other.terminal_completed_count,
            terminal_failed_count=self.terminal_failed_count
            + other.terminal_failed_count,
            record_count=self.record_count + other.record_count,
            malformed_line_count=self.malformed_line_count
            + other.malformed_line_count,
        )

    def as_dict(self) -> dict[str, int]:
        return {
            "assertion_count": self.assertion_count,
            "workflow_completed_count": self.workflow_completed_count,
            "visual_snapshot_count": self.visual_snapshot_count,
            "terminal_completed_count": self.terminal_completed_count,
            "terminal_failed_count": self.terminal_failed_count,
            "executed_unit_count": self.executed_unit_count,
            "record_count": self.record_count,
            "malformed_line_count": self.malformed_line_count,
        }


def count_proof_log_execution(records: Iterable[dict]) -> ProofLogExecution:
    """Tally executed units from already-parsed proof-log records."""
    execution = ProofLogExecution()
    for record in records:
        if not isinstance(record, dict):
            continue
        execution.record_count += 1
        event = record.get("event")
        if event == ASSERTION_EVENT:
            execution.assertion_count += 1
        elif event == VISUAL_SNAPSHOT_EVENT:
            execution.visual_snapshot_count += 1
        elif event == "beta_device_test_completed":
            execution.terminal_completed_count += 1
        elif event == "beta_device_test_failed":
            execution.terminal_failed_count += 1
        elif is_workflow_completed_event(event):
            execution.workflow_completed_count += 1
    return execution


def count_proof_log_execution_in_text(text: str) -> ProofLogExecution:
    """Parse a JSONL proof-log string and tally executed units. Malformed
    lines are counted but otherwise ignored (they never satisfy the gate)."""
    execution = ProofLogExecution()
    for line in text.splitlines():
        line = line.strip()
        if not line:
            continue
        try:
            record = json.loads(line)
        except json.JSONDecodeError:
            execution.malformed_line_count += 1
            continue
        execution = execution.merge(count_proof_log_execution([record]))
    return execution


@dataclass
class ZeroExecutionGateResult:
    passed: bool
    source: str
    executed_unit_count: int
    min_executed: int
    reason: str = ""
    detail: dict[str, Any] = field(default_factory=dict)

    def as_dict(self) -> dict[str, Any]:
        return {
            "gate": "zero_execution",
            "passed": self.passed,
            "source": self.source,
            "executed_unit_count": self.executed_unit_count,
            "min_executed": self.min_executed,
            "reason": self.reason,
            "detail": self.detail,
        }


def evaluate_xcresult_summary(
    summary: Any, *, min_executed: int = 1
) -> ZeroExecutionGateResult:
    count = count_xcresult_executed_tests(summary)
    if count is None:
        return ZeroExecutionGateResult(
            passed=False,
            source="xcresult",
            executed_unit_count=0,
            min_executed=min_executed,
            reason="xcresult_total_test_count_unavailable",
            detail={"total_test_count": None},
        )
    passed = count >= min_executed
    reason = ""
    if not passed:
        reason = (
            "zero_execution_xcresult_total_test_count_0"
            if count == 0
            else f"xcresult_total_test_count_below_min_{count}_lt_{min_executed}"
        )
    return ZeroExecutionGateResult(
        passed=passed,
        source="xcresult",
        executed_unit_count=count,
        min_executed=min_executed,
        reason=reason,
        detail={"total_test_count": count},
    )


def evaluate_proof_log_execution(
    execution: ProofLogExecution, *, min_executed: int = 1
) -> ZeroExecutionGateResult:
    count = execution.executed_unit_count
    passed = count >= min_executed
    reason = ""
    if not passed:
        reason = (
            "zero_execution_no_assertions_or_workflow_or_snapshot"
            if count == 0
            else f"executed_unit_count_below_min_{count}_lt_{min_executed}"
        )
    return ZeroExecutionGateResult(
        passed=passed,
        source="device_proof_log",
        executed_unit_count=count,
        min_executed=min_executed,
        reason=reason,
        detail=execution.as_dict(),
    )


def evaluate_proof_log_texts(
    texts: Iterable[str], *, min_executed: int = 1
) -> ZeroExecutionGateResult:
    total = ProofLogExecution()
    for text in texts:
        total = total.merge(count_proof_log_execution_in_text(text))
    return evaluate_proof_log_execution(total, min_executed=min_executed)


def proof_log_paths_from_manifest(run_dir: Path, manifest: dict) -> list[Path]:
    """Resolve the mirrored `.jsonl` proof-log files a manifest lists. Only
    files inside `run_dir` are returned (path-traversal safe)."""
    run_root = run_dir.resolve()
    paths: list[Path] = []
    files = manifest.get("files") if isinstance(manifest, dict) else None
    if not isinstance(files, list):
        return paths
    for entry in files:
        if not isinstance(entry, dict):
            continue
        rel = entry.get("path")
        if not isinstance(rel, str) or not rel.endswith(".jsonl"):
            continue
        resolved = (run_dir / rel).resolve()
        try:
            resolved.relative_to(run_root)
        except ValueError:
            continue
        if resolved.is_file():
            paths.append(resolved)
    return paths


def evaluate_run_dir(
    run_dir: Path, manifest: dict, *, min_executed: int = 1
) -> ZeroExecutionGateResult:
    """Gate a pulled run directory: scan its manifest-listed proof-log JSONL
    files for executed units."""
    proof_log_paths = proof_log_paths_from_manifest(run_dir, manifest)
    texts: list[str] = []
    for path in proof_log_paths:
        try:
            texts.append(path.read_text(encoding="utf-8"))
        except OSError:
            continue
    result = evaluate_proof_log_texts(texts, min_executed=min_executed)
    result.detail["proof_log_files"] = [
        str(path.relative_to(run_dir.resolve())) for path in proof_log_paths
    ]
    if not proof_log_paths and result.executed_unit_count == 0:
        result.reason = "zero_execution_no_proof_log_in_manifest"
    return result


def _load_json(path: Path) -> Any:
    return json.loads(path.read_text(encoding="utf-8"))


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(
        description=(
            "Zero-execution gate: fail a run that executed 0 tests/assertions "
            "so a method-filter-0-execution can never be reported as PASS."
        )
    )
    source = parser.add_mutually_exclusive_group(required=True)
    source.add_argument(
        "--run-dir",
        type=Path,
        help="pulled run directory containing run.json + mirrored proof logs",
    )
    source.add_argument(
        "--proof-log",
        type=Path,
        action="append",
        default=[],
        help="beta device-test proof-log JSONL file (may repeat)",
    )
    source.add_argument(
        "--xcresult-summary",
        type=Path,
        help="JSON summary from `xcrun xcresulttool ... summary`",
    )
    parser.add_argument("--run-json", type=Path, help="explicit run.json for --run-dir")
    parser.add_argument("--min-executed", type=int, default=1)
    parser.add_argument("--summary", type=Path, help="write the JSON verdict here")
    args = parser.parse_args(argv)

    if args.min_executed < 1:
        parser.error("--min-executed must be >= 1")

    if args.xcresult_summary is not None:
        try:
            summary = _load_json(args.xcresult_summary)
        except (OSError, json.JSONDecodeError) as exc:
            print(
                json.dumps(
                    {
                        "gate": "zero_execution",
                        "passed": False,
                        "source": "xcresult",
                        "reason": f"xcresult_summary_unreadable:{exc}",
                    }
                )
            )
            return 1
        result = evaluate_xcresult_summary(summary, min_executed=args.min_executed)
    elif args.run_dir is not None:
        manifest_path = args.run_json or (args.run_dir / "run.json")
        try:
            manifest = _load_json(manifest_path)
        except (OSError, json.JSONDecodeError) as exc:
            print(
                json.dumps(
                    {
                        "gate": "zero_execution",
                        "passed": False,
                        "source": "device_proof_log",
                        "reason": f"run_json_unreadable:{exc}",
                    }
                )
            )
            return 1
        result = evaluate_run_dir(
            args.run_dir, manifest, min_executed=args.min_executed
        )
    else:
        texts: list[str] = []
        for path in args.proof_log:
            try:
                texts.append(path.read_text(encoding="utf-8"))
            except OSError as exc:
                print(
                    json.dumps(
                        {
                            "gate": "zero_execution",
                            "passed": False,
                            "source": "device_proof_log",
                            "reason": f"proof_log_unreadable:{exc}",
                        }
                    )
                )
                return 1
        result = evaluate_proof_log_texts(texts, min_executed=args.min_executed)

    text = json.dumps(result.as_dict(), ensure_ascii=False, indent=2, sort_keys=True)
    print(text)
    if args.summary:
        args.summary.write_text(text + "\n", encoding="utf-8")
    return 0 if result.passed else 1


if __name__ == "__main__":
    raise SystemExit(main())
