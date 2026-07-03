#!/usr/bin/env python3
"""Audit that Medium STT runtime download is not enabled before proof exists."""

from __future__ import annotations

import argparse
import json
from pathlib import Path
import re
import sys
from typing import Any


DEFAULT_EVIDENCE_PATH = Path("docs/speech_stt/model_lifecycle_manifest_checksum_storage_20260702.json")
MODEL_CATALOG_PATH = Path("ios/Taption/Core/Release/Speech/Whisper/WhisperRecognitionModelCatalogStore.swift")


def read_text(path: Path) -> str:
    try:
        return path.read_text(encoding="utf-8")
    except FileNotFoundError:
        return ""
    except UnicodeDecodeError:
        return path.read_text(encoding="utf-8", errors="ignore")


def load_json(path: Path) -> dict[str, Any]:
    try:
        payload = json.loads(path.read_text(encoding="utf-8"))
    except (FileNotFoundError, json.JSONDecodeError):
        return {}
    return payload if isinstance(payload, dict) else {}


def json_field(payload: dict[str, Any], dotted: str) -> Any:
    value: Any = payload
    for component in dotted.split("."):
        if not isinstance(value, dict) or component not in value:
            return None
        value = value[component]
    return value


def medium_runtime_download_supported(skeleton_text: str) -> bool | None:
    descriptor_match = re.search(
        r"id:\s*\.mediumMultilingual\b.*?isRuntimeDownloadSupported:\s*(true|false)",
        skeleton_text,
        flags=re.DOTALL,
    )
    if not descriptor_match:
        return None
    return descriptor_match.group(1) == "true"


def audit(repo_root: Path, evidence_path: Path) -> dict[str, Any]:
    repo_root = repo_root.resolve()
    evidence = load_json(evidence_path)
    catalog_text = read_text(repo_root / MODEL_CATALOG_PATH)
    runtime_supported = medium_runtime_download_supported(catalog_text)
    manifest_download_proof = (
        json_field(evidence, "manifest.connected_ipad_manifest_accepted_download_proof_present")
        is True
    )
    taption_manifest_entry_present = (
        json_field(evidence, "manifest.taption_controlled_manifest_entry_present")
        is True
    )
    expected_checksum_proof = (
        json_field(evidence, "manifest.expected_checksum_proof_present")
        is True
    )
    expected_byte_count_proof = (
        json_field(evidence, "manifest.expected_byte_count_proof_present")
        is True
    )
    local_manifest_acceptance_code_proof = (
        json_field(evidence, "manifest.local_manifest_acceptance_code_proof_present")
        is True
    )
    relaunch_all_models_proof = (
        json_field(evidence, "device.post_relaunch_small_medium_large_connected_ipad_proof_present")
        is True
    )
    local_manifest_proof = (
        taption_manifest_entry_present
        and expected_checksum_proof
        and expected_byte_count_proof
        and local_manifest_acceptance_code_proof
    )
    evidence_allows_medium = (
        local_manifest_proof
        and manifest_download_proof
        and relaunch_all_models_proof
    )

    gates = {
        "evidence_loaded": bool(evidence),
        "medium_descriptor_found": runtime_supported is not None,
        "runtime_enabled_requires_taption_manifest_entry": (
            runtime_supported is not True or taption_manifest_entry_present
        ),
        "runtime_enabled_requires_expected_checksum_proof": (
            runtime_supported is not True or expected_checksum_proof
        ),
        "runtime_enabled_requires_expected_byte_count_proof": (
            runtime_supported is not True or expected_byte_count_proof
        ),
        "runtime_enabled_requires_local_manifest_acceptance_code_proof": (
            runtime_supported is not True or local_manifest_acceptance_code_proof
        ),
        "runtime_enabled_requires_connected_manifest_download_proof": (
            runtime_supported is not True or manifest_download_proof
        ),
        "runtime_enabled_requires_post_relaunch_all_models_proof": (
            runtime_supported is not True or relaunch_all_models_proof
        ),
        "blocked_evidence_keeps_runtime_disabled": (
            evidence_allows_medium or runtime_supported is False
        ),
    }
    findings = [
        {"gate": gate, "expected": True, "actual": passed}
        for gate, passed in gates.items()
        if not passed
    ]
    safely_blocked = (
        gates["evidence_loaded"]
        and gates["medium_descriptor_found"]
        and runtime_supported is False
        and not evidence_allows_medium
    )
    accepted = (
        gates["evidence_loaded"]
        and gates["medium_descriptor_found"]
        and runtime_supported is True
        and evidence_allows_medium
    )
    return {
        "status": "accepted" if accepted else ("blocked" if safely_blocked else "fail"),
        "accepted": accepted,
        "safely_blocked": safely_blocked,
        "evidence_path": str(evidence_path),
        "model_catalog_path": str(repo_root / MODEL_CATALOG_PATH),
        "facts": {
            "medium_runtime_download_supported": runtime_supported,
            "taption_controlled_manifest_entry_present": taption_manifest_entry_present,
            "expected_checksum_proof_present": expected_checksum_proof,
            "expected_byte_count_proof_present": expected_byte_count_proof,
            "local_manifest_acceptance_code_proof_present": local_manifest_acceptance_code_proof,
            "local_manifest_proof_present": local_manifest_proof,
            "connected_ipad_manifest_accepted_download_proof_present": manifest_download_proof,
            "post_relaunch_small_medium_large_connected_ipad_proof_present": relaunch_all_models_proof,
            "evidence_allows_medium_runtime_download": evidence_allows_medium,
        },
        "gates": gates,
        "findings": findings,
        "notes": [
            "Medium must not be enabled by flipping isRuntimeDownloadSupported alone.",
            "Accepted requires local Taption manifest/checksum/byte-count/code proof, connected-iPad manifest-accepted download proof, and post-relaunch Small/Medium/Large no-redownload proof.",
        ],
    }


def parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--repo-root", default=".", help="Taption repository root")
    parser.add_argument("--evidence", default=str(DEFAULT_EVIDENCE_PATH), help="Model lifecycle evidence JSON")
    parser.add_argument("--require-blocked", action="store_true", help="Require the current fail-closed Medium state")
    parser.add_argument("--require-accepted", action="store_true", help="Require Medium runtime download to be accepted")
    return parser.parse_args()


def main() -> int:
    args = parse_args()
    repo_root = Path(args.repo_root)
    evidence_path = Path(args.evidence)
    if not evidence_path.is_absolute():
        evidence_path = repo_root / evidence_path
    result = audit(repo_root, evidence_path)
    print(json.dumps(result, indent=2, sort_keys=True))
    if args.require_blocked and not result["safely_blocked"]:
        return 5
    if args.require_accepted and not result["accepted"]:
        return 5
    return 0 if result["status"] != "fail" else 5


if __name__ == "__main__":
    sys.exit(main())
