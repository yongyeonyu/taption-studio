#!/usr/bin/env python3
"""Audit real-device visual proof for the Complete NLE transition.

This is a proof gate. It does not create visual proof and it must not treat
simulator screenshots as connected-device evidence.
"""

from __future__ import annotations

import argparse
import hashlib
import json
from pathlib import Path
import subprocess
from typing import Any


DEFAULT_EVIDENCE = Path("docs/validation_evidence/nle_real_device_visual_proof.json")
REQUIRED_SCENARIOS = [
    "segment_fill_border",
    "playhead_tail",
    "resize_dashed_preview",
    "move_guide",
    "arrow_diamond_handles",
    "keyboard_focus_edit_mode",
]
VISUAL_PROOF_RELEVANT_PREFIXES = (
    "ios/Taption/",
    "ios/TaptionTests/",
    "ios/TaptionUITests/",
    "ios/taption.xcodeproj/",
    "ios/Scripts/analyze_device_timeline_log.py",
    "ios/Scripts/audit_nle_goal_completion.py",
    "ios/Scripts/audit_nle_real_device_visual_proof.py",
    "ios/Scripts/build_nle_real_device_visual_evidence.py",
    "ios/Scripts/run_nle_real_device_proof_gate.py",
    "ios/Scripts/test_audit_nle_real_device_visual_proof.py",
    "docs/nle_engine/NLE_GOAL_PROTOCOL.md",
    "docs/nle_engine/NLE_EXECUTION_PROTOCOL.md",
)
SIMULATOR_REF_MARKERS = ("simulator", "iphonesimulator")


def read_text(path: Path) -> str:
    try:
        return path.read_text(encoding="utf-8")
    except FileNotFoundError:
        return ""
    except UnicodeDecodeError:
        return path.read_text(encoding="utf-8", errors="ignore")


def load_json(path: Path) -> dict[str, Any]:
    try:
        value = json.loads(read_text(path))
    except json.JSONDecodeError:
        return {}
    return value if isinstance(value, dict) else {}


def current_git_sha(repo_root: Path) -> str | None:
    completed = subprocess.run(
        ["git", "-C", str(repo_root), "rev-parse", "HEAD"],
        check=False,
        text=True,
        capture_output=True,
    )
    if completed.returncode != 0:
        return None
    return completed.stdout.strip()


def git_command(repo_root: Path, args: list[str]) -> subprocess.CompletedProcess[str]:
    return subprocess.run(
        ["git", "-C", str(repo_root), *args],
        check=False,
        text=True,
        capture_output=True,
    )


def is_git_ancestor(repo_root: Path, ancestor: str, descendant: str) -> bool:
    completed = git_command(repo_root, ["merge-base", "--is-ancestor", ancestor, descendant])
    return completed.returncode == 0


def changed_files_between(repo_root: Path, base_sha: str, head_sha: str) -> list[str] | None:
    completed = git_command(repo_root, ["diff", "--name-only", f"{base_sha}..{head_sha}"])
    if completed.returncode != 0:
        return None
    return [line.strip() for line in completed.stdout.splitlines() if line.strip()]


def working_tree_changed_files(repo_root: Path) -> list[str] | None:
    completed = subprocess.run(
        [
            "git",
            "-C",
            str(repo_root),
            "status",
            "--porcelain=v1",
            "--untracked-files=all",
        ],
        check=False,
        text=True,
        capture_output=True,
    )
    if completed.returncode != 0:
        return None
    paths: list[str] = []
    for line in completed.stdout.splitlines():
        if len(line) < 4:
            continue
        path = line[3:].strip()
        if " -> " in path:
            path = path.split(" -> ", 1)[1]
        paths.append(path.strip('"'))
    return paths


def is_visual_proof_relevant_path(path: str) -> bool:
    return any(path == prefix or path.startswith(prefix) for prefix in VISUAL_PROOF_RELEVANT_PREFIXES)


def local_evidence_ref_path(repo_root: Path, value: Any) -> tuple[Path | None, str | None]:
    if not isinstance(value, str) or not value.strip():
        return None, "ref is missing"
    ref = value.strip()
    if ref.startswith(("http://", "https://")):
        return None, "ref must be a local file path, not a URL"
    lower_ref = ref.lower()
    if any(marker in lower_ref for marker in SIMULATOR_REF_MARKERS):
        return None, "ref looks like simulator evidence"
    path = Path(ref)
    resolved = path if path.is_absolute() else repo_root / path
    if not resolved.exists():
        return resolved, "ref file does not exist"
    return resolved, None


def evidence_ref_exists(repo_root: Path, value: Any) -> bool:
    _, error = local_evidence_ref_path(repo_root, value)
    return error is None


def sha256_file(path: Path) -> str | None:
    try:
        return hashlib.sha256(path.read_bytes()).hexdigest()
    except OSError:
        return None


def verify_hashed_local_ref(
    repo_root: Path,
    value: Any,
    expected_sha256: Any,
    ref_name: str,
) -> list[str]:
    path, error = local_evidence_ref_path(repo_root, value)
    if error is not None:
        return [f"{ref_name} is invalid: {error}"]
    if not isinstance(expected_sha256, str) or not expected_sha256.strip():
        return [f"{ref_name}_sha256 is required"]
    actual_sha256 = sha256_file(path)
    if actual_sha256 != expected_sha256.strip():
        return [
            f"{ref_name}_sha256 mismatch expected={expected_sha256} actual={actual_sha256}"
        ]
    return []


def scenario_entries(payload: dict[str, Any]) -> dict[str, dict[str, Any]]:
    scenarios = payload.get("scenarios")
    if isinstance(scenarios, dict):
        return {
            str(name): value
            for name, value in scenarios.items()
            if isinstance(value, dict)
        }
    if isinstance(scenarios, list):
        result: dict[str, dict[str, Any]] = {}
        for value in scenarios:
            if isinstance(value, dict) and isinstance(value.get("id"), str):
                result[value["id"]] = value
        return result
    return {}


def audit(repo_root: Path, evidence_path: Path = DEFAULT_EVIDENCE) -> dict[str, Any]:
    repo_root = repo_root.resolve()
    if not evidence_path.is_absolute():
        evidence_path = repo_root / evidence_path
    payload = load_json(evidence_path)
    head = current_git_sha(repo_root)
    evidence_git_sha = payload.get("git_sha")
    scenarios = scenario_entries(payload)
    dirty_files = working_tree_changed_files(repo_root)
    dirty_relevant_files = (
        [path for path in dirty_files if is_visual_proof_relevant_path(path)]
        if dirty_files is not None
        else None
    )
    committed_relevant_files_after_evidence: list[str] | None = None
    missing: list[str] = []
    scenario_results: dict[str, dict[str, Any]] = {}

    if not evidence_path.exists():
        missing.append("visual proof evidence file is missing")
    if payload.get("schema_version") != 1:
        missing.append("schema_version must be 1")
    if payload.get("status") != "pass":
        missing.append(f"status is not pass: {payload.get('status')}")
    if payload.get("is_real_device_proof") is not True:
        missing.append("is_real_device_proof must be true")
    if payload.get("capture_source") != "connected_device":
        missing.append(f"capture_source must be connected_device: {payload.get('capture_source')}")
    if not isinstance(payload.get("device_id"), str) or not payload.get("device_id", "").strip():
        missing.append("device_id is required")
    if evidence_git_sha != head:
        if (
            isinstance(evidence_git_sha, str)
            and evidence_git_sha.strip()
            and isinstance(head, str)
            and head.strip()
            and is_git_ancestor(repo_root, evidence_git_sha.strip(), head)
        ):
            committed_files_after_evidence = changed_files_between(
                repo_root,
                evidence_git_sha.strip(),
                head,
            )
            if committed_files_after_evidence is None:
                missing.append("committed changes after evidence git_sha could not be read")
            else:
                committed_relevant_files_after_evidence = [
                    path
                    for path in committed_files_after_evidence
                    if is_visual_proof_relevant_path(path)
                ]
                if committed_relevant_files_after_evidence:
                    missing.append(
                        "visual proof-relevant committed files exist after evidence git_sha: "
                        f"{committed_relevant_files_after_evidence}"
                    )
        else:
            missing.append(
                f"git_sha must match current HEAD expected={head} actual={payload.get('git_sha')}"
            )
    if dirty_files is None:
        missing.append("working tree dirty state could not be read")
    elif dirty_relevant_files:
        missing.append(f"visual proof-relevant dirty files exist: {dirty_relevant_files}")
    if not evidence_ref_exists(repo_root, payload.get("real_device_log_ref")):
        missing.append("real_device_log_ref is missing or invalid")
    if not evidence_ref_exists(repo_root, payload.get("real_device_manifest_ref")):
        missing.append("real_device_manifest_ref is missing or invalid")
    termination_path, termination_error = local_evidence_ref_path(
        repo_root,
        payload.get("termination_status_ref"),
    )
    if termination_error is not None:
        missing.append(f"termination_status_ref is missing or invalid: {termination_error}")
    else:
        if "status=terminated" not in read_text(termination_path):
            missing.append("termination_status_ref must include status=terminated")
    missing.extend(
        verify_hashed_local_ref(
            repo_root,
            payload.get("termination_status_ref"),
            payload.get("termination_status_sha256"),
            "termination_status_ref",
        )
    )

    for scenario_id in REQUIRED_SCENARIOS:
        entry = scenarios.get(scenario_id)
        if not isinstance(entry, dict):
            missing.append(f"missing scenario: {scenario_id}")
            scenario_results[scenario_id] = {"status": "missing"}
            continue
        entry_missing: list[str] = []
        if entry.get("status") != "pass":
            entry_missing.append(f"status is not pass: {entry.get('status')}")
        if entry.get("capture_source") != "connected_device":
            entry_missing.append(f"capture_source is not connected_device: {entry.get('capture_source')}")
        entry_missing.extend(
            verify_hashed_local_ref(
                repo_root,
                entry.get("screenshot_ref"),
                entry.get("screenshot_sha256"),
                "screenshot_ref",
            )
        )
        entry_missing.extend(
            verify_hashed_local_ref(
                repo_root,
                entry.get("analysis_ref"),
                entry.get("analysis_sha256"),
                "analysis_ref",
            )
        )
        if not isinstance(entry.get("reviewer"), str) or not entry.get("reviewer", "").strip():
            entry_missing.append("reviewer is required")
        if not isinstance(entry.get("notes"), str) or not entry.get("notes", "").strip():
            entry_missing.append("notes are required")
        if entry_missing:
            missing.append(f"{scenario_id}: {entry_missing}")
        scenario_results[scenario_id] = {
            "status": "pass" if not entry_missing else "partial",
            "missing": entry_missing,
            "screenshot_ref": entry.get("screenshot_ref"),
            "analysis_ref": entry.get("analysis_ref"),
        }

    status = "proved" if evidence_path.exists() and not missing else (
        "partial" if evidence_path.exists() else "unproved"
    )
    return {
        "schema_version": 1,
        "path": str(evidence_path),
        "exists": evidence_path.exists(),
        "status": status,
        "current_git_sha": head,
        "evidence_git_sha": evidence_git_sha,
        "dirty_changes": dirty_files,
        "dirty_visual_proof_relevant_changes": dirty_relevant_files,
        "committed_visual_proof_relevant_changes_after_evidence": committed_relevant_files_after_evidence,
        "required_scenarios": REQUIRED_SCENARIOS,
        "scenario_results": scenario_results,
        "missing": missing,
        "proof_boundary": [
            "requires connected-device screenshot evidence",
            "simulator screenshots do not close this gate",
            "visual proof refs must be local files with matching hashes",
            "visual proof does not replace real-device performance logs",
        ],
    }


def parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--repo-root", default=".", help="Taption repository root")
    parser.add_argument(
        "--evidence",
        default=str(DEFAULT_EVIDENCE),
        help="Visual proof evidence JSON path",
    )
    parser.add_argument(
        "--require-pass",
        action="store_true",
        help="Exit 5 unless the visual proof gate is proved.",
    )
    return parser.parse_args()


def main() -> int:
    args = parse_args()
    result = audit(Path(args.repo_root), Path(args.evidence))
    print(json.dumps(result, indent=2, sort_keys=True))
    return 0 if result["status"] == "proved" or not args.require_pass else 5


if __name__ == "__main__":
    raise SystemExit(main())
