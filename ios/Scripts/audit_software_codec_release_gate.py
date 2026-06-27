#!/usr/bin/env python3
"""Audit the NLE software-codec release gate.

This script does not decide legal compliance. It records local evidence and
fails the release-ready gate until explicit product/legal/device proof exists in
a structured evidence file.
"""

from __future__ import annotations

import argparse
import json
import os
from pathlib import Path
import sys
from typing import Any


DEFAULT_EVIDENCE_FILE = Path("docs/validation_evidence/software_codec_release_gate.json")
EXPECTED_EVIDENCE_SCHEMA_VERSION = 1

RELEASE_EVIDENCE_FIELDS = {
    "license_notice_approved": ("license_notice", "approved"),
    "binary_size_review_approved": ("binary_size_review", "approved"),
    "app_store_review_approved": ("app_store_review", "approved"),
    "real_device_proof_pass": ("real_device_proof", "pass"),
}


def read_text(path: Path) -> str:
    try:
        return path.read_text(encoding="utf-8")
    except FileNotFoundError:
        return ""
    except UnicodeDecodeError:
        return path.read_text(encoding="utf-8", errors="ignore")


def load_swiftvlc_pin(repo_root: Path) -> dict[str, Any]:
    package_resolved = repo_root / "ios/taption.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved"
    try:
        data = json.loads(read_text(package_resolved))
    except json.JSONDecodeError:
        return {}

    for pin in data.get("pins", []):
        if str(pin.get("identity", "")).lower() == "swiftvlc":
            state = pin.get("state", {})
            return {
                "identity": pin.get("identity"),
                "location": pin.get("location"),
                "revision": state.get("revision"),
                "version": state.get("version"),
            }
    return {}


def find_swift_files_with(repo_root: Path, needle: str) -> list[str]:
    base = repo_root / "ios/Taption"
    matches: list[str] = []
    if not base.exists():
        return matches
    for path in base.rglob("*.swift"):
        text = read_text(path)
        if needle in text:
            matches.append(str(path.relative_to(repo_root)))
    return sorted(matches)


def app_help_mentions_swiftvlc(repo_root: Path) -> bool:
    help_paths = [
        repo_root / "ios/Taption/Core/Common/Help/HelpContent.swift",
        repo_root / "ios/Taption/Core/Common/Help/HelpLanguage.swift",
    ]
    text = "\n".join(read_text(path) for path in help_paths)
    return "SwiftVLC" in text or "libVLC" in text or "CLibVLC" in text


def load_release_evidence(path: Path) -> tuple[dict[str, Any], str | None]:
    if not path.exists():
        return {}, "missing"
    try:
        payload = json.loads(read_text(path))
    except json.JSONDecodeError as error:
        return {}, f"invalid_json:{error.msg}"
    if not isinstance(payload, dict):
        return {}, "root_not_object"
    return payload, None


def release_evidence_schema_error(evidence: dict[str, Any], load_error: str | None) -> str | None:
    if load_error is not None:
        return load_error
    if evidence.get("schema_version") != EXPECTED_EVIDENCE_SCHEMA_VERSION:
        return f"unsupported_schema_version:{evidence.get('schema_version')}"
    if not isinstance(evidence.get("release_ready_intent"), bool):
        return "missing_or_invalid_release_ready_intent"
    return None


def evidence_ref_exists(repo_root: Path, ref: str) -> bool:
    if ref.startswith(("http://", "https://")):
        return True
    path = Path(ref)
    if path.is_absolute():
        return path.exists()
    return (repo_root / path).exists()


def validate_evidence_refs(repo_root: Path, entry: dict[str, Any]) -> tuple[bool, list[str]]:
    refs = entry.get("evidence_refs")
    if not isinstance(refs, list) or not refs:
        return False, []
    invalid_refs: list[str] = []
    for item in refs:
        if not isinstance(item, str) or not item.strip():
            invalid_refs.append(str(item))
            continue
        if not evidence_ref_exists(repo_root, item.strip()):
            invalid_refs.append(item.strip())
    return not invalid_refs, invalid_refs


def gate_from_structured_evidence(
    repo_root: Path,
    evidence: dict[str, Any],
    schema_error: str | None,
    field_name: str,
    required_status: str,
) -> tuple[bool, dict[str, Any]]:
    if schema_error is not None:
        return False, {
            "field": field_name,
            "reason": "schema_invalid",
            "schema_error": schema_error,
        }

    entry = evidence.get(field_name)
    if not isinstance(entry, dict):
        return False, {"field": field_name, "reason": "missing_or_not_object"}

    status = str(entry.get("status", "")).strip().lower()
    refs_ok, invalid_refs = validate_evidence_refs(repo_root, entry)
    approved = status == required_status and refs_ok
    reason = "ok" if approved else "status_or_refs_incomplete"
    return approved, {
        "field": field_name,
        "required_status": required_status,
        "status": status,
        "has_evidence_refs": refs_ok,
        "invalid_evidence_refs": invalid_refs,
        "reason": reason,
    }


def artifact_size_bytes(artifact_root: Path | None) -> int | None:
    if artifact_root is None or not artifact_root.exists():
        return None
    total = 0
    for current_root, _, files in os.walk(artifact_root):
        for filename in files:
            try:
                total += (Path(current_root) / filename).stat().st_size
            except OSError:
                continue
    return total


def human_size(byte_count: int | None) -> str | None:
    if byte_count is None:
        return None
    value = float(byte_count)
    for suffix in ["B", "KB", "MB", "GB", "TB"]:
        if value < 1024 or suffix == "TB":
            return f"{value:.1f}{suffix}" if suffix != "B" else f"{int(value)}B"
        value /= 1024
    return f"{byte_count}B"


def audit(repo_root: Path, artifact_root: Path | None, evidence_file: Path | None) -> dict[str, Any]:
    repo_root = repo_root.resolve()
    project_text = read_text(repo_root / "ios/taption.xcodeproj/project.pbxproj")
    evidence_path = evidence_file or (repo_root / DEFAULT_EVIDENCE_FILE)
    if not evidence_path.is_absolute():
        evidence_path = repo_root / evidence_path
    release_evidence, release_evidence_error = load_release_evidence(evidence_path)
    schema_error = release_evidence_schema_error(release_evidence, release_evidence_error)
    clibvlc_import_files = find_swift_files_with(repo_root, "import CLibVLC")
    libvlc_call_files = find_swift_files_with(repo_root, "libvlc_")
    swiftvlc_pin = load_swiftvlc_pin(repo_root)
    observed_artifact_size = artifact_size_bytes(artifact_root)

    facts = {
        "swiftvlc_pin": swiftvlc_pin,
        "project_references_swiftvlc": "SwiftVLC" in project_text,
        "project_references_clibvlc": "CLibVLC" in project_text,
        "clibvlc_import_files": clibvlc_import_files,
        "libvlc_call_files": libvlc_call_files,
        "app_help_mentions_swiftvlc_or_libvlc": app_help_mentions_swiftvlc(repo_root),
        "artifact_root": str(artifact_root) if artifact_root else None,
        "artifact_size_bytes": observed_artifact_size,
        "artifact_size_human": human_size(observed_artifact_size),
        "release_evidence_file": str(evidence_path),
        "release_evidence_schema_version": release_evidence.get("schema_version"),
        "release_evidence_schema_valid": schema_error is None,
        "release_evidence_load_error": release_evidence_error,
    }

    runtime_dependency_present = bool(
        swiftvlc_pin
        or facts["project_references_swiftvlc"]
        or facts["project_references_clibvlc"]
        or clibvlc_import_files
        or libvlc_call_files
    )

    gates: dict[str, bool] = {}
    gate_details: dict[str, Any] = {}
    gates["release_ready_intent_true"] = (
        schema_error is None and release_evidence.get("release_ready_intent") is True
    )
    gate_details["release_ready_intent_true"] = {
        "field": "release_ready_intent",
        "required_value": True,
        "value": release_evidence.get("release_ready_intent"),
        "reason": "ok" if gates["release_ready_intent_true"] else "intent_not_true_or_schema_invalid",
        "schema_error": schema_error,
    }
    for gate_name, (field_name, required_status) in RELEASE_EVIDENCE_FIELDS.items():
        gate_passed, detail = gate_from_structured_evidence(
            repo_root,
            release_evidence,
            schema_error,
            field_name,
            required_status,
        )
        gates[gate_name] = gate_passed
        gate_details[gate_name] = detail
    gates["app_help_notice_present"] = facts["app_help_mentions_swiftvlc_or_libvlc"]
    gate_details["app_help_notice_present"] = {
        "field": "app_help",
        "reason": "computed_from_app_help_content",
    }

    required_gates = [
        "release_ready_intent_true",
        "license_notice_approved",
        "binary_size_review_approved",
        "app_store_review_approved",
        "real_device_proof_pass",
        "app_help_notice_present",
    ]
    missing = [name for name in required_gates if not gates.get(name, False)]
    release_ready = runtime_dependency_present and not missing

    return {
        "status": "pass" if release_ready else "open",
        "release_ready": release_ready,
        "runtime_dependency_present": runtime_dependency_present,
        "missing_gates": missing,
        "gates": gates,
        "gate_details": gate_details,
        "facts": facts,
        "notes": [
            "This audit is an evidence gate, not a legal-compliance opinion.",
            "Release approval requires structured evidence entries plus app Help notice and real-device proof.",
        ],
    }


def parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--repo-root", default=".", help="Taption repository root")
    parser.add_argument(
        "--artifact-root",
        default=None,
        help="Optional SwiftVLC/libVLC artifact root for observed binary-size evidence",
    )
    parser.add_argument(
        "--evidence-file",
        default=None,
        help="Optional structured software-codec release evidence JSON file.",
    )
    parser.add_argument(
        "--require-release-ready",
        action="store_true",
        help="Exit non-zero unless every software-codec release gate is closed",
    )
    return parser.parse_args()


def main() -> int:
    args = parse_args()
    artifact_root = Path(args.artifact_root).expanduser() if args.artifact_root else None
    evidence_file = Path(args.evidence_file).expanduser() if args.evidence_file else None
    result = audit(Path(args.repo_root), artifact_root, evidence_file)
    print(json.dumps(result, indent=2, sort_keys=True))
    if args.require_release_ready and not result["release_ready"]:
        return 5
    return 0


if __name__ == "__main__":
    sys.exit(main())
