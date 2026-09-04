#!/usr/bin/env python3
"""Audit Medium's pinned artifact bootstrap and post-download lifecycle proof."""

from __future__ import annotations

import argparse
import json
from pathlib import Path
import re
import sys
from typing import Any


DEFAULT_EVIDENCE_PATH = Path(
    ".agents/skills/taption-speech-ai/references/model-lifecycle-acceptance.json"
)
MODEL_CATALOG_PATHS = (
    Path("ios/Packages/TaptionSpeechRuntimeKit/Sources/TaptionSpeechRuntimeKit/SpeechRuntimeModelCatalog.swift"),
    Path("ios/Taption/Core/Release/Speech/Whisper/WhisperRecognitionModelCatalogStore.swift"),
)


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


_PLACEHOLDER_DESCRIPTOR_TOKENS = {
    "",
    "tbd",
    "todo",
    "pending",
    "placeholder",
    "changeme",
    "unknown",
    "none",
    "null",
    "n/a",
}


def _is_non_placeholder_descriptor_value(value: str | None) -> bool:
    """A descriptor string field counts only if it is present, non-empty,
    not a known placeholder token, and not an all-zero digest."""
    if value is None:
        return False
    normalized = value.strip()
    if not normalized:
        return False
    if normalized.lower() in _PLACEHOLDER_DESCRIPTOR_TOKENS:
        return False
    stripped = normalized.replace("-", "").replace("_", "")
    if stripped and set(stripped) <= {"0"}:
        return False
    return True


def _medium_descriptor_block(catalog_text: str) -> str | None:
    match = re.search(
        r"id:\s*\.mediumMultilingual\b.*?(?=\n\s*id:\s*\.|\Z)",
        catalog_text,
        flags=re.DOTALL,
    )
    return match.group(0) if match else None


def _descriptor_string_field(
    block: str,
    field: str,
    catalog_text: str = "",
) -> str | None:
    match = re.search(
        rf"(?<![A-Za-z0-9]){re.escape(field)}:\s*\"([^\"]*)\"",
        block,
    )
    if match:
        return match.group(1)
    reference = re.search(
        rf"(?<![A-Za-z0-9]){re.escape(field)}:\s*([A-Za-z_]\w*)",
        block,
    )
    if not reference:
        return None
    declaration = re.search(
        rf"\b(?:static\s+)?let\s+{re.escape(reference.group(1))}\s*=\s*\"([^\"]*)\"",
        catalog_text,
    )
    return declaration.group(1) if declaration else None


def _descriptor_int_field(block: str, field: str) -> int | None:
    match = re.search(
        rf"(?<![A-Za-z0-9]){re.escape(field)}:\s*(-?[0-9][0-9_]*)",
        block,
    )
    if not match:
        return None
    try:
        return int(match.group(1).replace("_", ""))
    except ValueError:
        return None


def medium_descriptor_checksum_fields_present(catalog_text: str) -> bool:
    """Return True only when the Medium (mediumMultilingual) descriptor carries
    non-placeholder ``checksum`` and ``checksumAlgorithm`` strings together with a
    positive ``expectedByteCount``. Empty/placeholder checksum fields or a
    non-positive byte count return False so that a flipped
    ``isRuntimeDownloadSupported`` can never reach the accepted state."""
    block = _medium_descriptor_block(catalog_text)
    if block is None:
        return False
    checksum = _descriptor_string_field(block, "checksum", catalog_text)
    checksum_algorithm = _descriptor_string_field(
        block,
        "checksumAlgorithm",
        catalog_text,
    )
    expected_byte_count = _descriptor_int_field(block, "expectedByteCount")
    return (
        _is_non_placeholder_descriptor_value(checksum)
        and _is_non_placeholder_descriptor_value(checksum_algorithm)
        and expected_byte_count is not None
        and expected_byte_count > 0
    )


def audit(repo_root: Path, evidence_path: Path) -> dict[str, Any]:
    repo_root = repo_root.resolve()
    evidence = load_json(evidence_path)
    model_catalog_path = next(
        (path for path in MODEL_CATALOG_PATHS if (repo_root / path).is_file()),
        MODEL_CATALOG_PATHS[0],
    )
    catalog_text = read_text(repo_root / model_catalog_path)
    runtime_supported = medium_runtime_download_supported(catalog_text)
    medium_checksum_fields_present = medium_descriptor_checksum_fields_present(catalog_text)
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
        "runtime_enabled_requires_medium_descriptor_checksum_fields": (
            runtime_supported is not True or medium_checksum_fields_present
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
    bootstrap_ready = (
        gates["evidence_loaded"]
        and gates["medium_descriptor_found"]
        and runtime_supported is True
        and local_manifest_proof
        and medium_checksum_fields_present
    )
    accepted = (
        bootstrap_ready
        and manifest_download_proof
        and relaunch_all_models_proof
    )
    return {
        "status": (
            "accepted"
            if accepted
            else ("bootstrap_ready" if bootstrap_ready else ("blocked" if safely_blocked else "fail"))
        ),
        "accepted": accepted,
        "bootstrap_ready": bootstrap_ready,
        "safely_blocked": safely_blocked,
        "evidence_path": str(evidence_path),
        "model_catalog_path": str(repo_root / model_catalog_path),
        "facts": {
            "medium_runtime_download_supported": runtime_supported,
            "medium_descriptor_checksum_fields_present": medium_checksum_fields_present,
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
            "Runtime bootstrap requires a local Taption manifest plus pinned checksum and byte count; connected-device proof is collected after download begins.",
            "Accepted requires a connected-iPad verified download and post-relaunch Small/Medium/Large no-redownload proof.",
        ],
    }


def parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--repo-root", default=".", help="Taption repository root")
    parser.add_argument("--evidence", default=str(DEFAULT_EVIDENCE_PATH), help="Model lifecycle evidence JSON")
    parser.add_argument("--require-blocked", action="store_true", help="Require the current fail-closed Medium state")
    parser.add_argument("--require-bootstrap", action="store_true", help="Require pinned Medium download bootstrap readiness")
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
    if args.require_bootstrap and not result["bootstrap_ready"]:
        return 5
    if args.require_accepted and not result["accepted"]:
        return 5
    return 0 if result["status"] != "fail" else 5


if __name__ == "__main__":
    sys.exit(main())
