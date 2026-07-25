#!/usr/bin/env python3
"""Account for Medium's internal bootstrap and TransNetV2's legal block."""

from __future__ import annotations

import argparse
import json
from pathlib import Path
from typing import Any


EVIDENCE_PATH = Path(
    "ios/Reports/ValidationEvidence/external_model_provenance_candidates_20260712.json"
)
ACTION_PATH = Path("docs/planning_queue/ACTION_ITEMS.md")
APP_SOURCE_PATHS = (Path("ios/Taption"), Path("ios/taption.xcodeproj/project.pbxproj"))
TRANSNET_RUNTIME_MARKERS = ("TransNetV2", "soCzech/TransNetV2", "transnetv2-weights")


def _is_sha256(value: Any) -> bool:
    return isinstance(value, str) and len(value) == 64 and all(
        character in "0123456789abcdef" for character in value
    )


def _read_app_text(repo_root: Path) -> str:
    chunks: list[str] = []
    for relative_path in APP_SOURCE_PATHS:
        path = repo_root / relative_path
        if path.is_dir():
            for source in path.rglob("*.swift"):
                chunks.append(source.read_text(encoding="utf-8", errors="ignore"))
        elif path.is_file():
            chunks.append(path.read_text(encoding="utf-8", errors="ignore"))
    return "\n".join(chunks)


def _read_json_object(path: Path) -> dict[str, Any]:
    try:
        payload = json.loads(path.read_text(encoding="utf-8"))
    except (FileNotFoundError, json.JSONDecodeError, UnicodeDecodeError):
        return {}
    return payload if isinstance(payload, dict) else {}


def _read_text(path: Path) -> str:
    try:
        return path.read_text(encoding="utf-8")
    except (FileNotFoundError, UnicodeDecodeError):
        return ""


def audit(repo_root: Path) -> dict[str, Any]:
    evidence = _read_json_object(repo_root / EVIDENCE_PATH)
    actions = _read_text(repo_root / ACTION_PATH)
    candidates = evidence.get("candidates", {})
    medium = candidates.get("medium_multilingual", {})
    transnet = candidates.get("transnetv2", {})
    app_text = _read_app_text(repo_root)

    medium_weights = medium.get("conversion_artifact", {}).get("large_weight_files", [])
    transnet_weights = transnet.get("weight_files", [])
    gates = {
        "generated_evidence_present": bool(evidence),
        "schema_matches": evidence.get("schema")
        == "taption.external_model_provenance_candidates.v1",
        "overall_status_accounted": evidence.get("status") == "partially_accepted"
        and evidence.get("legal_acceptance_recorded") is False,
        "medium_internal_runtime_accounted": medium.get("status") == "internal_runtime_accepted"
        and medium.get("app_target_integration_allowed") is True
        and medium.get("runtime_download_allowed") is True
        and medium.get("public_release_allowed") is False,
        "medium_repository_pinned": len(
            medium.get("conversion_artifact", {}).get("revision", "")
        ) == 40
        and medium.get("conversion_artifact", {}).get("file_count") == 20
        and medium.get("conversion_artifact", {}).get("total_byte_count") == 1529654233
        and _is_sha256(
            medium.get("conversion_artifact", {}).get("tree_manifest_sha256")
        ),
        "medium_bundle_checksum_pinned": _is_sha256(
            medium.get("conversion_artifact", {}).get("bundle_checksum_sha256")
        ),
        "medium_public_license_gate_stays_open": medium.get(
            "conversion_artifact", {}
        ).get("model_card_license_field") is None
        and evidence.get("legal_acceptance_recorded") is False,
        "medium_weight_pins_present": len(medium_weights) == 3
        and all(
            _is_sha256(item.get("sha256")) and item.get("byte_count", 0) > 0
            for item in medium_weights
        ),
        "transnet_stays_blocked": transnet.get("status") == "blocked"
        and transnet.get("app_target_integration_allowed") is False
        and transnet.get("coreml_conversion_allowed") is False,
        "transnet_source_and_weights_pinned": len(transnet.get("revision", "")) == 40
        and _is_sha256(transnet.get("source_archive_sha256"))
        and len(transnet_weights) == 3
        and all(
            _is_sha256(item.get("sha256")) and item.get("byte_count", 0) > 0
            for item in transnet_weights
        ),
        "transnet_training_diligence_blocked": transnet.get(
            "training_data_commercial_diligence_status"
        )
        == "blocked"
        and transnet.get("reported_training_sources") == ["TRECVID IACC.3", "ClipShots"],
        "no_transnet_app_target_integration": not any(
            marker in app_text for marker in TRANSNET_RUNTIME_MARKERS
        ),
        "live_queue_keeps_both_gates": "Medium model artifact and lifecycle gate" in actions
        and "TransNetV2 legal gate" in actions,
    }
    findings = [name for name, passed in gates.items() if not passed]
    return {
        "schema": "taption.external_model_provenance_gate_audit.v1",
        "status": "passed_accounted" if not findings else "failed",
        "gates": gates,
        "findings": findings,
    }


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--repo-root", default=".")
    parser.add_argument("--require-accounted", action="store_true")
    args = parser.parse_args()
    result = audit(Path(args.repo_root).resolve())
    print(json.dumps(result, indent=2, sort_keys=True))
    if args.require_accounted and result["status"] != "passed_accounted":
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
