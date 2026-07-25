#!/usr/bin/env python3
"""Write a software-codec release approval packet.

This script prepares review material. It does not approve release readiness,
legal notices, App Store risk, binary size, or connected-device proof.
"""

from __future__ import annotations

import argparse
from datetime import datetime, timezone
import hashlib
import json
from pathlib import Path
import subprocess
import sys
from typing import Any


DEFAULT_OUTPUT = Path("ios/Reports/ValidationEvidence/software_codec_release_approval_packet.json")
DEFAULT_RELEASE_EVIDENCE = Path("ios/Reports/ValidationEvidence/software_codec_release_gate.json")
DEFAULT_OBSERVATIONS = Path("ios/Reports/ValidationEvidence/software_codec_release_observations.json")
DEFAULT_BINARY_SIZE = Path("ios/Reports/ValidationEvidence/release_binary_size_observations.json")


def read_text(path: Path) -> str:
    try:
        return path.read_text(encoding="utf-8")
    except FileNotFoundError:
        return ""
    except UnicodeDecodeError:
        return path.read_text(encoding="utf-8", errors="ignore")


def load_json(path: Path) -> dict[str, Any]:
    try:
        payload = json.loads(read_text(path))
    except json.JSONDecodeError:
        return {}
    return payload if isinstance(payload, dict) else {}


def json_load_error(path: Path) -> str | None:
    if not path.exists():
        return "missing"
    try:
        json.loads(read_text(path))
    except json.JSONDecodeError as error:
        return str(error)
    return None


def sha256_file(path: Path) -> str | None:
    try:
        return hashlib.sha256(path.read_bytes()).hexdigest()
    except OSError:
        return None


def file_metadata(path: Path) -> dict[str, Any]:
    exists = path.exists()
    return {
        "path": str(path),
        "exists": exists,
        "size_bytes": path.stat().st_size if exists else None,
        "sha256": sha256_file(path) if exists else None,
        "json_load_error": json_load_error(path),
    }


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


def run_release_audit(repo_root: Path) -> tuple[dict[str, Any], int, str]:
    script = Path(__file__).with_name("audit_software_codec_release_gate.py")
    completed = subprocess.run(
        [sys.executable, str(script), "--repo-root", str(repo_root)],
        check=False,
        text=True,
        capture_output=True,
    )
    try:
        payload = json.loads(completed.stdout)
    except json.JSONDecodeError:
        payload = {}
    return payload if isinstance(payload, dict) else {}, completed.returncode, completed.stderr


def latest_real_device_manifest(repo_root: Path) -> dict[str, Any]:
    current_sha = current_git_sha(repo_root)
    log_dir = repo_root / "ios/Reports/Logs"
    candidates = sorted(
        log_dir.glob("*real-device-proof*manifest.json"),
        key=lambda path: path.stat().st_mtime,
        reverse=True,
    )
    if not candidates:
        return {
            "exists": False,
            "path": None,
            "status": None,
            "is_real_device_proof": False,
            "git_sha_matches_head": False,
        }
    path = candidates[0]
    payload = load_json(path)
    return {
        **file_metadata(path),
        "run_id": payload.get("run_id"),
        "exists": True,
        "path": str(path),
        "status": payload.get("status"),
        "is_real_device_proof": payload.get("is_real_device_proof") is True,
        "final_gate": payload.get("final_gate"),
        "expected_version": payload.get("expected_version"),
        "expected_build": payload.get("expected_build"),
        "expected_value_sources": payload.get("expected_value_sources"),
        "latest_log": payload.get("latest_log"),
        "input_log": payload.get("input_log"),
        "analysis_exit_code": payload.get("analysis_exit_code"),
        "analysis_log": payload.get("analysis_log"),
        "analyzer_args": payload.get("analyzer_args"),
        "device_list_log": payload.get("device_list_log"),
        "device_list_exit_code": payload.get("device_list_exit_code"),
        "proof_boundary": payload.get("proof_boundary"),
        "git_sha": payload.get("git_sha"),
        "current_git_sha": current_sha,
        "git_sha_matches_head": bool(payload.get("git_sha") and current_sha and payload.get("git_sha") == current_sha),
    }


def evidence_ref_status(repo_root: Path, refs: Any) -> list[dict[str, Any]]:
    result: list[dict[str, Any]] = []
    if not isinstance(refs, list):
        return result
    for ref in refs:
        if not isinstance(ref, str) or not ref.strip():
            result.append({"ref": str(ref), "exists": False})
            continue
        normalized = ref.strip()
        if normalized.startswith(("http://", "https://")):
            exists = True
        else:
            path = Path(normalized)
            exists = path.exists() if path.is_absolute() else (repo_root / path).exists()
        result.append({"ref": normalized, "exists": exists})
    return result


def approval_items(
    repo_root: Path,
    release_evidence: dict[str, Any],
    release_audit: dict[str, Any],
) -> list[dict[str, Any]]:
    gate_details = release_audit.get("gate_details", {})
    items: list[dict[str, Any]] = []
    for field, required_status, owner in [
        ("license_notice", "approved", "owner/legal"),
        ("binary_size_review", "approved", "owner/release"),
        ("app_store_review", "approved", "owner/App Store review"),
        ("real_device_proof", "pass", "owner/device QA"),
    ]:
        entry = release_evidence.get(field, {})
        if not isinstance(entry, dict):
            entry = {}
        gate_name = (
            "real_device_proof_pass"
            if field == "real_device_proof"
            else f"{field}_approved"
        )
        gate_passed = bool(release_audit.get("gates", {}).get(gate_name))
        refs = entry.get("evidence_refs", [])
        items.append(
            {
                "field": field,
                "required_status": required_status,
                "current_status": entry.get("status"),
                "owner": owner,
                "gate_passed": gate_passed,
                "gate_detail": gate_details.get(gate_name, {}),
                "evidence_refs": refs if isinstance(refs, list) else [],
                "evidence_ref_status": evidence_ref_status(repo_root, refs),
                "notes": entry.get("notes"),
                "decision_needed": not gate_passed,
            }
        )
    release_ready_intent_passed = bool(release_audit.get("gates", {}).get("release_ready_intent_true"))
    items.append(
        {
            "field": "release_ready_intent",
            "required_status": True,
            "current_status": release_evidence.get("release_ready_intent"),
            "owner": "owner/release",
            "gate_passed": release_ready_intent_passed,
            "gate_detail": gate_details.get("release_ready_intent_true", {}),
            "evidence_refs": [],
            "evidence_ref_status": [],
            "notes": "Set true only after every approval item and real-device proof are closed.",
            "decision_needed": not release_ready_intent_passed,
        }
    )
    return items


def owner_actions_for_items(items: list[dict[str, Any]]) -> list[str]:
    actions_by_field = {
        "license_notice": "Review license_notice evidence and set ios/Reports/ValidationEvidence/software_codec_release_gate.json license_notice.status=approved only after approval.",
        "binary_size_review": "Review current release-candidate archive/IPA size and set binary_size_review.status=approved only after approval.",
        "app_store_review": "Review App Store bundled software-codec dependency risk and set app_store_review.status=approved only after approval.",
        "real_device_proof": "Collect connected-device AV1 route/performance proof and set real_device_proof.status=pass only after analyzer/device proof passes.",
        "release_ready_intent": "Set release_ready_intent=true only after every approval item is closed.",
    }
    return [
        actions_by_field[item["field"]]
        for item in items
        if item.get("decision_needed") and item.get("field") in actions_by_field
    ]


def write_packet(repo_root: Path, output: Path) -> dict[str, Any]:
    repo_root = repo_root.resolve()
    release_evidence_path = repo_root / DEFAULT_RELEASE_EVIDENCE
    observations_path = repo_root / DEFAULT_OBSERVATIONS
    binary_size_path = repo_root / DEFAULT_BINARY_SIZE
    release_evidence = load_json(release_evidence_path)
    observations = load_json(observations_path)
    binary_size = load_json(binary_size_path)
    release_audit, release_audit_exit_code, release_audit_stderr = run_release_audit(repo_root)
    device_manifest = latest_real_device_manifest(repo_root)

    items = approval_items(repo_root, release_evidence, release_audit)
    release_ready = bool(release_audit.get("release_ready"))
    packet: dict[str, Any] = {
        "schema_version": 1,
        "generated_by": "ios/Scripts/write_software_codec_release_approval_packet.py",
        "generated_at": datetime.now(timezone.utc).isoformat(),
        "current_git_sha": current_git_sha(repo_root),
        "status": "approved" if release_ready else "approval_required",
        "packet_status": "generated",
        "release_gate_status": release_audit.get("status"),
        "release_ready": release_ready,
        "release_approval": "granted" if release_ready else "not_granted",
        "proof_boundary": [
            "generated packet only",
            "approval is sourced from ios/Reports/ValidationEvidence/software_codec_release_gate.json",
            "packet generation does not mutate approval fields",
            "packet generation does not create new legal analysis",
            "packet generation does not create new connected-device proof",
        ],
        "release_audit": {
            "exit_code": release_audit_exit_code,
            "stderr": release_audit_stderr,
            "status": release_audit.get("status"),
            "release_ready": release_audit.get("release_ready"),
            "missing_gates": release_audit.get("missing_gates", []),
            "gates": release_audit.get("gates", {}),
            "gate_details": release_audit.get("gate_details", {}),
            "facts": release_audit.get("facts", {}),
        },
        "approval_items": items,
        "decision_needed_fields": [
            item["field"] for item in items if item.get("decision_needed")
        ],
        "evidence_files": {
            "release_gate": {
                **file_metadata(release_evidence_path),
                "schema_version": release_evidence.get("schema_version"),
                "release_ready_intent": release_evidence.get("release_ready_intent"),
            },
            "software_codec_observations": {
                **file_metadata(observations_path),
                "release_approval": observations.get("release_approval"),
                "proof_boundary": observations.get("proof_boundary"),
                "codec_runtime_id": observations.get("codec_runtime_id"),
                "artifact_size_human": observations.get("artifact_size_human"),
            },
            "binary_size_observations": {
                **file_metadata(binary_size_path),
                "release_approval": binary_size.get("release_approval"),
                "proof_boundary": binary_size.get("proof_boundary"),
                "selected_artifact_matches_current_project_version": binary_size.get(
                    "selected_artifact_matches_current_project_version"
                ),
                "ipa_size_human": (binary_size.get("ipa") or {}).get("size_human"),
                "archive_size_human": (binary_size.get("archive") or {}).get("size_human"),
                "app_bundle_size_human": (binary_size.get("app_bundle") or {}).get("size_human"),
            },
            "real_device_manifest": device_manifest,
        },
        "owner_actions": owner_actions_for_items(items),
    }
    if not output.is_absolute():
        output = repo_root / output
    output.parent.mkdir(parents=True, exist_ok=True)
    output.write_text(json.dumps(packet, indent=2, sort_keys=True) + "\n", encoding="utf-8")
    return packet


def parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--repo-root", default=".", help="Taption repository root")
    parser.add_argument(
        "--output",
        default=str(DEFAULT_OUTPUT),
        help="Output approval packet JSON path",
    )
    return parser.parse_args()


def main() -> int:
    args = parse_args()
    packet = write_packet(Path(args.repo_root), Path(args.output))
    print(json.dumps(packet, indent=2, sort_keys=True))
    return 0


if __name__ == "__main__":
    sys.exit(main())
