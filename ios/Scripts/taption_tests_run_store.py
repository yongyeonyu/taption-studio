#!/usr/bin/env python3
"""Client-side reader/verifier for the Taption Tests unified run store (KPD-151).

The app mirrors every beta device-test run into a stable, pull-friendly store
(KPD-151 slice 2, see `ios/Taption/test/BetaDeviceTestRunStore.swift`):

    Documents/TaptionTests/Runs/<run_id>/            mirrored artifacts
    Documents/TaptionTests/Runs/<run_id>/run.json    manifest
    Documents/TaptionTests/index.jsonl               one line per run

`pull_taption_tests_runs.sh` retrieves that tree from a connected iPad with
`xcrun devicectl`. This module is the device-free half: it parses the index,
resolves which run(s) to pull, and — after a pull — verifies the manifest's
md5 integrity (the KPD-149 convention: `hashlib.md5(bytes).hexdigest()`,
byte-identical to the app's CryptoKit `Insecure.MD5`), detects duplicate-content
file groups, and runs the zero-execution gate so a 0-assertion run can never be
reported PASS.

Manifest (run.json) keys are snake_case with `ended_at` / `outcome.reason`
omitted when absent. `files[]` entries are `{path, bytes, md5}`; the mirror
excludes staged input media and oversized files (recorded under
`skipped_files[]`), so the manifest's file set is exactly what a puller fetches.

Subcommands:
    list-run-ids  resolve run_id(s) from index.jsonl (--select all|latest|one)
    list-runs     human-readable run listing from index.jsonl
    verify        integrity + zero-execution gate over a pulled run directory
"""
from __future__ import annotations

import argparse
import hashlib
import json
import sys
from dataclasses import dataclass, field
from pathlib import Path
from typing import Any

sys.path.insert(0, str(Path(__file__).resolve().parent))
from taption_tests_zero_execution_gate import (  # noqa: E402
    ZeroExecutionGateResult,
    evaluate_run_dir,
    proof_log_paths_from_manifest,
    scan_proof_workflow_status_in_texts,
)

MANIFEST_FILENAME = "run.json"
INDEX_FILENAME = "index.jsonl"


# ---------------------------------------------------------------------------
# index.jsonl parsing / run-id resolution
# ---------------------------------------------------------------------------


@dataclass
class IndexEntry:
    run_id: str
    plan: str
    started_at: str
    ended_at: str
    outcome: str
    artifact_count: int | None
    line_number: int

    def as_dict(self) -> dict[str, Any]:
        return {
            "run_id": self.run_id,
            "plan": self.plan,
            "started_at": self.started_at,
            "ended_at": self.ended_at,
            "outcome": self.outcome,
            "artifact_count": self.artifact_count,
        }


@dataclass
class ParsedIndex:
    entries: list[IndexEntry] = field(default_factory=list)
    malformed_line_count: int = 0

    def run_ids(self) -> list[str]:
        """All run_ids in file order, de-duplicated (later lines win position
        of first occurrence)."""
        seen: set[str] = set()
        ordered: list[str] = []
        for entry in self.entries:
            if entry.run_id and entry.run_id not in seen:
                seen.add(entry.run_id)
                ordered.append(entry.run_id)
        return ordered

    def latest_run_id(self) -> str | None:
        """The run_id of the entry with the greatest `started_at` (ISO8601
        sorts lexicographically). Ties resolve to the last such line in the
        file, matching finalize/append order."""
        best: IndexEntry | None = None
        for entry in self.entries:
            if not entry.run_id:
                continue
            if best is None:
                best = entry
                continue
            if entry.started_at >= best.started_at:
                best = entry
        return best.run_id if best else None


def parse_index_text(text: str) -> ParsedIndex:
    parsed = ParsedIndex()
    for line_number, raw in enumerate(text.splitlines(), start=1):
        line = raw.strip()
        if not line:
            continue
        try:
            record = json.loads(line)
        except json.JSONDecodeError:
            parsed.malformed_line_count += 1
            continue
        if not isinstance(record, dict):
            parsed.malformed_line_count += 1
            continue
        run_id = record.get("run_id")
        if not isinstance(run_id, str) or not run_id:
            parsed.malformed_line_count += 1
            continue
        artifact_count = record.get("artifact_count")
        if not isinstance(artifact_count, int) or isinstance(artifact_count, bool):
            artifact_count = None
        parsed.entries.append(
            IndexEntry(
                run_id=run_id,
                plan=str(record.get("plan", "")),
                started_at=str(record.get("started_at", "")),
                ended_at=str(record.get("ended_at", "")),
                outcome=str(record.get("outcome", "")),
                artifact_count=artifact_count,
                line_number=line_number,
            )
        )
    return parsed


def parse_index_file(path: Path) -> ParsedIndex:
    try:
        return parse_index_text(path.read_text(encoding="utf-8"))
    except OSError:
        return ParsedIndex()


def resolve_run_ids(parsed: ParsedIndex, select: str, run_id: str | None) -> list[str]:
    """Resolve the pull target list. `select` is 'all', 'latest', or 'one'
    (which uses `run_id` verbatim, even if absent from the index, so an
    explicit --run-id can still be attempted against a stale index)."""
    if select == "one":
        return [run_id] if run_id else []
    if select == "latest":
        latest = parsed.latest_run_id()
        return [latest] if latest else []
    if select == "all":
        return parsed.run_ids()
    raise ValueError(f"unknown select: {select}")


# ---------------------------------------------------------------------------
# Integrity verification (KPD-149) + zero-execution gate wiring
# ---------------------------------------------------------------------------


def md5_hex(data: bytes) -> str:
    """hashlib.md5 hex digest — the KPD-149 convention, byte-identical to the
    app's CryptoKit `Insecure.MD5` output."""
    return hashlib.md5(data).hexdigest()


@dataclass
class VerifyResult:
    run_dir: Path
    run_id: str = ""
    plan: str = ""
    outcome_status: str = ""
    outcome_reason: str = ""
    build_tag: str = ""
    commit_sha: str = ""
    app_version: str = ""
    app_build: str = ""
    automation_session_id: str = ""
    schema_version: Any = None
    file_count: int = 0
    integrity_failures: list[str] = field(default_factory=list)
    duplicate_md5_groups: list[dict[str, Any]] = field(default_factory=list)
    gate: ZeroExecutionGateResult | None = None
    # DEX-175: independent parse of the pulled proof-log terminal row. A verdict
    # can never trust run.json's outcome alone — it must cross-check the proof.
    workflow_failures: list[str] = field(default_factory=list)
    workflow_terminal_status: str = ""
    intentional_skip: bool = False

    @property
    def integrity_passed(self) -> bool:
        return not self.integrity_failures

    @property
    def gate_passed(self) -> bool:
        return self.gate is not None and self.gate.passed

    @property
    def workflow_status_passed(self) -> bool:
        return not self.workflow_failures

    @property
    def passed(self) -> bool:
        # The verifier exits successfully for an intact, non-zero run whose
        # proof terminal is either PASS or an honest SKIP. `verdict_label`
        # preserves that distinction for operators and machine-readable output.
        return self.integrity_passed and self.gate_passed and self.workflow_status_passed

    @property
    def verdict_label(self) -> str:
        if not self.passed:
            return "FAIL"
        return "SKIP" if self.intentional_skip else "PASS"

    def summary_dict(self) -> dict[str, Any]:
        return {
            "run_dir": str(self.run_dir),
            "run_id": self.run_id,
            "plan": self.plan,
            "outcome": self.outcome_status,
            "outcome_reason": self.outcome_reason,
            "build_tag": self.build_tag,
            "commit_sha": self.commit_sha,
            "app_version": self.app_version,
            "app_build": self.app_build,
            "automation_session_id": self.automation_session_id,
            "schema_version": self.schema_version,
            "file_count": self.file_count,
            "integrity_passed": self.integrity_passed,
            "integrity_failures": self.integrity_failures,
            "duplicate_md5_group_count": len(self.duplicate_md5_groups),
            "duplicate_md5_groups": self.duplicate_md5_groups,
            "zero_execution_gate": self.gate.as_dict() if self.gate else None,
            "gate_passed": self.gate_passed,
            "workflow_status_passed": self.workflow_status_passed,
            "workflow_failures": self.workflow_failures,
            "workflow_terminal_status": self.workflow_terminal_status,
            "intentional_skip": self.intentional_skip,
            "verdict": self.verdict_label,
            "passed": self.passed,
        }

    def concise_lines(self) -> list[str]:
        gate_count = self.gate.executed_unit_count if self.gate else 0
        lines = [
            f"run_id={self.run_id}",
            f"plan={self.plan}",
            f"outcome={self.outcome_status}"
            + (f" ({self.outcome_reason})" if self.outcome_reason else ""),
            f"build_tag={self.build_tag}",
            f"commit_sha={self.commit_sha}",
            f"file_count={self.file_count}",
            f"integrity={'PASS' if self.integrity_passed else 'FAIL'}",
            f"zero_execution_gate={'PASS' if self.gate_passed else 'FAIL'} "
            f"(executed_unit_count={gate_count})",
            "workflow_status="
            + (
                "FAIL"
                if not self.workflow_status_passed
                else "SKIP" if self.intentional_skip else "PASS"
            ),
            f"verdict={self.verdict_label}",
        ]
        for token in self.integrity_failures:
            lines.append(f"integrity_failure={token}")
        if self.gate and not self.gate.passed and self.gate.reason:
            lines.append(f"gate_failure={self.gate.reason}")
        for token in self.workflow_failures:
            lines.append(f"workflow_failure={token}")
        return lines


def verify_run(run_dir: Path, *, min_executed: int = 1) -> VerifyResult:
    result = VerifyResult(run_dir=run_dir)
    manifest_path = run_dir / MANIFEST_FILENAME
    if not manifest_path.is_file():
        result.integrity_failures.append("manifest_missing")
        result.gate = evaluate_run_dir(run_dir, {}, min_executed=min_executed)
        return result
    try:
        manifest = json.loads(manifest_path.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError) as exc:
        result.integrity_failures.append(f"manifest_invalid_json:{exc}")
        result.gate = evaluate_run_dir(run_dir, {}, min_executed=min_executed)
        return result
    if not isinstance(manifest, dict):
        result.integrity_failures.append("manifest_not_object")
        result.gate = evaluate_run_dir(run_dir, {}, min_executed=min_executed)
        return result

    result.run_id = str(manifest.get("run_id", ""))
    result.plan = str(manifest.get("plan", ""))
    result.build_tag = str(manifest.get("build_tag", ""))
    result.commit_sha = str(manifest.get("commit_sha", ""))
    result.app_version = str(manifest.get("app_version", ""))
    result.app_build = str(manifest.get("app_build", ""))
    result.automation_session_id = str(manifest.get("automation_session_id", ""))
    result.schema_version = manifest.get("schema_version")
    outcome = manifest.get("outcome")
    if isinstance(outcome, dict):
        result.outcome_status = str(outcome.get("status", ""))
        result.outcome_reason = str(outcome.get("reason") or "")

    files = manifest.get("files")
    if not isinstance(files, list):
        result.integrity_failures.append("manifest_files_not_list")
        files = []
    result.file_count = len(files)

    run_root = run_dir.resolve()
    md5_by_path: dict[str, str] = {}
    for index, entry in enumerate(files):
        if not isinstance(entry, dict):
            result.integrity_failures.append(f"file_entry_not_object_{index}")
            continue
        rel = entry.get("path")
        if not isinstance(rel, str) or not rel:
            result.integrity_failures.append(f"file_entry_missing_path_{index}")
            continue
        resolved = (run_dir / rel).resolve()
        try:
            resolved.relative_to(run_root)
        except ValueError:
            result.integrity_failures.append(f"unsafe_path:{rel}")
            continue
        if not resolved.is_file():
            result.integrity_failures.append(f"missing_file:{rel}")
            continue
        data = resolved.read_bytes()
        actual_md5 = md5_hex(data)
        expected_md5 = entry.get("md5")
        if isinstance(expected_md5, str) and expected_md5 and expected_md5 != actual_md5:
            result.integrity_failures.append(f"md5_mismatch:{rel}")
        expected_bytes = entry.get("bytes")
        if isinstance(expected_bytes, int) and not isinstance(expected_bytes, bool):
            if expected_bytes != len(data):
                result.integrity_failures.append(
                    f"bytes_mismatch:{rel}:expected_{expected_bytes}_actual_{len(data)}"
                )
        md5_by_path[rel] = actual_md5

    # KPD-149 duplicate-content gate: two distinct mirrored files sharing an
    # md5 mean duplicated evidence (a copy race, or a FAIL artifact identical
    # to a PASS baseline). Group by recomputed digest and fail any group > 1.
    paths_by_md5: dict[str, list[str]] = {}
    for rel, digest in md5_by_path.items():
        paths_by_md5.setdefault(digest, []).append(rel)
    for digest, paths in sorted(paths_by_md5.items()):
        if len(paths) > 1:
            result.duplicate_md5_groups.append({"md5": digest, "files": sorted(paths)})
            result.integrity_failures.append(f"duplicate_md5_group:{digest}")

    result.gate = evaluate_run_dir(run_dir, manifest, min_executed=min_executed)

    # DEX-175 verdict cross-check: independently parse the pulled proof-log
    # terminal row(s). Even a wrong run.json (outcome=completed for a failed
    # workflow) cannot make the verdict PASS — the proof is the source of truth.
    proof_paths = proof_log_paths_from_manifest(run_dir, manifest)
    texts: list[str] = []
    for path in proof_paths:
        try:
            texts.append(path.read_text(encoding="utf-8"))
        except OSError:
            continue
    workflow_status = scan_proof_workflow_status_in_texts(texts)
    result.workflow_terminal_status = workflow_status.terminal_completed_status or ""
    result.intentional_skip = workflow_status.intentional_skip
    result.workflow_failures.extend(workflow_status.failure_tokens())
    if workflow_status.failed and result.outcome_status == "completed":
        # run.json disagrees with its own proof — the exact DEX-175 false PASS.
        result.workflow_failures.append("run_json_outcome_contradicts_proof")
    return result


# ---------------------------------------------------------------------------
# CLI
# ---------------------------------------------------------------------------


def _cmd_list_run_ids(args: argparse.Namespace) -> int:
    if args.select == "one":
        run_ids = resolve_run_ids(ParsedIndex(), "one", args.run_id)
        if not args.run_id:
            print("--run-id is required with --select one", file=sys.stderr)
            return 2
        parsed = parse_index_file(args.index) if args.index and args.index.exists() else ParsedIndex()
        if parsed.entries and args.run_id not in parsed.run_ids():
            print(
                f"note: run_id {args.run_id} is not in the index; attempting anyway",
                file=sys.stderr,
            )
    else:
        if not args.index or not args.index.exists():
            # No index → empty store; print nothing, exit 0.
            return 0
        parsed = parse_index_file(args.index)
        run_ids = resolve_run_ids(parsed, args.select, args.run_id)
    for run_id in run_ids:
        print(run_id)
    return 0


def _cmd_list_runs(args: argparse.Namespace) -> int:
    if not args.index or not args.index.exists():
        print("no runs (index.jsonl not found)")
        return 0
    parsed = parse_index_file(args.index)
    if not parsed.entries:
        print("no runs (index.jsonl empty)")
        return 0
    print(f"run_count={len(parsed.entries)}")
    for entry in parsed.entries:
        print(
            f"run_id={entry.run_id}\tplan={entry.plan}\toutcome={entry.outcome}"
            f"\tartifacts={entry.artifact_count}\tstarted_at={entry.started_at}"
        )
    if parsed.malformed_line_count:
        print(f"malformed_line_count={parsed.malformed_line_count}")
    return 0


def _cmd_verify(args: argparse.Namespace) -> int:
    if args.min_executed < 1:
        print("--min-executed must be >= 1", file=sys.stderr)
        return 2
    result = verify_run(args.run_dir, min_executed=args.min_executed)
    for line in result.concise_lines():
        print(line)
    if args.summary:
        args.summary.write_text(
            json.dumps(result.summary_dict(), ensure_ascii=False, indent=2, sort_keys=True)
            + "\n",
            encoding="utf-8",
        )
    return 0 if result.passed else 1


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__.split("\n", 1)[0])
    sub = parser.add_subparsers(dest="command", required=True)

    p_ids = sub.add_parser("list-run-ids", help="resolve run_id(s) from index.jsonl")
    p_ids.add_argument("--index", type=Path)
    p_ids.add_argument("--select", choices=("all", "latest", "one"), default="all")
    p_ids.add_argument("--run-id")
    p_ids.set_defaults(func=_cmd_list_run_ids)

    p_list = sub.add_parser("list-runs", help="human-readable run listing")
    p_list.add_argument("--index", type=Path)
    p_list.set_defaults(func=_cmd_list_runs)

    p_verify = sub.add_parser("verify", help="integrity + zero-execution gate")
    p_verify.add_argument("--run-dir", type=Path, required=True)
    p_verify.add_argument("--min-executed", type=int, default=1)
    p_verify.add_argument("--summary", type=Path)
    p_verify.set_defaults(func=_cmd_verify)

    args = parser.parse_args(argv)
    return args.func(args)


if __name__ == "__main__":
    raise SystemExit(main())
