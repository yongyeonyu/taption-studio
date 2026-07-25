#!/usr/bin/env python3
"""Audit RNNoise source/model acceptance evidence before app-target integration."""

from __future__ import annotations

import argparse
import json
from pathlib import Path
import re
import sys
from typing import Any


DEFAULT_EVIDENCE_PATH = Path(
    "ios/Reports/ValidationEvidence/rnnoise_source_model_acceptance_20260702.json"
)
SCHEMA = "taption.rnnoise_source_model_acceptance.v1"
SHA256_RE = re.compile(r"^[0-9a-f]{64}$")
COMMIT_RE = re.compile(r"^[0-9a-f]{7,40}$")
REQUIRED_UPDATE_POLICY_PHRASES = [
    "RNNoise Model Lifecycle Policy",
    "Version display:",
    "Update button:",
    "Delete behavior:",
    "It must not fetch arbitrary RNNoise model files at app runtime.",
]
REQUIRED_SOURCE_NOTICE_PHRASES = [
    "RNNoise Source Notice Capture",
    "Copyright (c) 2007-2017, 2024 Jean-Marc Valin",
    "Copyright (c) 2023 Amazon",
    "Copyright (c) 2017, Mozilla",
    "Copyright (c) 2005-2017, Xiph.Org Foundation",
    "Copyright (c) 2003-2004, Mark Borgerding",
    "Neither the name of the Xiph.Org Foundation nor the names of its contributors may be used to endorse or promote products derived from this software without specific prior written permission.",
]
REQUIRED_APP_REVIEW_WORDING_PHRASES = [
    "RNNoise App Review / Privacy Wording Draft",
    "This feature is hidden/internal and is not part of the first public release.",
    "Noise reduction, when enabled in a future release, processes audio locally on device.",
    "No user media is uploaded to an external server for RNNoise processing.",
    "RNNoise model resources are local ML resource files, not executable code.",
]
REQUIRED_PRIVACY_WORDING_PHRASES = [
    "Privacy wording:",
    "Taption does not collect or transmit source video, source audio, denoised audio, or generated model cache files for RNNoise processing.",
    "Delete removes RNNoise-owned model/cache files only.",
]
REQUIRED_BLOCKED_REASONS = [
    "model artifact license is not accepted",
    "connected-device performance proof is missing",
    "App Review and privacy wording are documented but not approved",
]


def read_text(path: Path) -> str:
    try:
        return path.read_text(encoding="utf-8")
    except FileNotFoundError:
        return ""
    except UnicodeDecodeError:
        return path.read_text(encoding="utf-8", errors="ignore")


def load_json(path: Path) -> dict[str, Any]:
    try:
        data = json.loads(path.read_text(encoding="utf-8"))
    except FileNotFoundError:
        return {}
    except json.JSONDecodeError as error:
        return {"_json_error": str(error)}
    return data if isinstance(data, dict) else {"_json_error": "root is not object"}


def resolve_path(repo_root: Path, value: Any) -> Path | None:
    if not nonempty_string(value):
        return None
    path = Path(value)
    return path if path.is_absolute() else repo_root / path


def field(data: dict[str, Any], dotted: str) -> Any:
    current: Any = data
    for part in dotted.split("."):
        if not isinstance(current, dict) or part not in current:
            return None
        current = current[part]
    return current


def nonempty_string(value: Any) -> bool:
    return isinstance(value, str) and bool(value.strip())


def positive_int(value: Any) -> bool:
    return isinstance(value, int) and value > 0


def sha256(value: Any) -> bool:
    return isinstance(value, str) and bool(SHA256_RE.match(value))


def commit_hash(value: Any) -> bool:
    return isinstance(value, str) and bool(COMMIT_RE.match(value))


def audit(evidence_path: Path, repo_root: Path) -> dict[str, Any]:
    evidence = load_json(evidence_path)
    source = field(evidence, "source") if isinstance(field(evidence, "source"), dict) else {}
    model = field(evidence, "model") if isinstance(field(evidence, "model"), dict) else {}
    blocked_reasons = field(evidence, "blocked_reasons")
    artifact_review_report_path = resolve_path(
        repo_root,
        field(evidence, "model.license_review.artifact_review_report"),
    )
    artifact_review_report = load_json(artifact_review_report_path) if artifact_review_report_path else {}
    policy_text = read_text(
        repo_root / "docs/product_behavior/RNNOISE_AUDIO_NOISE_REDUCTION_REVIEW.md"
    )
    normalized_policy_text = " ".join(policy_text.split())
    missing_update_policy_phrases = sorted(
        phrase for phrase in REQUIRED_UPDATE_POLICY_PHRASES
        if " ".join(phrase.split()) not in normalized_policy_text
    )
    missing_source_notice_phrases = sorted(
        phrase for phrase in REQUIRED_SOURCE_NOTICE_PHRASES
        if " ".join(phrase.split()) not in normalized_policy_text
    )
    missing_app_review_wording_phrases = sorted(
        phrase for phrase in REQUIRED_APP_REVIEW_WORDING_PHRASES
        if " ".join(phrase.split()) not in normalized_policy_text
    )
    missing_privacy_wording_phrases = sorted(
        phrase for phrase in REQUIRED_PRIVACY_WORDING_PHRASES
        if " ".join(phrase.split()) not in normalized_policy_text
    )

    gates = {
        "json_loaded": "_json_error" not in evidence and bool(evidence),
        "schema_valid": field(evidence, "schema") == SCHEMA,
        "status_known": field(evidence, "status") in {"blocked", "accepted"},
        "app_target_integration_not_allowed_while_blocked": (
            field(evidence, "status") != "blocked"
            or field(evidence, "app_target_integration_allowed") is False
        ),
        "blocked_reasons_present_when_blocked": (
            field(evidence, "status") != "blocked"
            or (isinstance(blocked_reasons, list) and len(blocked_reasons) > 0)
        ),
        "blocked_reasons_cover_current_blockers": (
            field(evidence, "status") != "blocked"
            or (
                isinstance(blocked_reasons, list)
                and all(reason in blocked_reasons for reason in REQUIRED_BLOCKED_REASONS)
            )
        ),
        "source_commit_pinned": commit_hash(field(evidence, "source.reviewed_source_commit")),
        "source_checksum_pinned": sha256(field(evidence, "source.source_checksum_sha256")),
        "source_license_accepted": field(evidence, "source.license") == "BSD-3-Clause",
        "source_notice_captured": (
            field(evidence, "source.notice_captured") is True
            and not missing_source_notice_phrases
        ),
        "model_artifact_named": nonempty_string(field(evidence, "model.artifact_name")),
        "model_version_named": nonempty_string(field(evidence, "model.artifact_version")),
        "model_checksum_pinned": sha256(field(evidence, "model.artifact_checksum_sha256")),
        "model_byte_count_pinned": positive_int(field(evidence, "model.artifact_byte_count")),
        "model_official_xiph_provenance_documented": (
            field(evidence, "model.provenance.official_upstream_project_url")
            == "https://gitlab.xiph.org/xiph/rnnoise"
            and field(evidence, "model.provenance.browsable_review_source_url")
            == "https://github.com/xiph/rnnoise"
            and field(evidence, "model.provenance.repository_license") == "BSD-3-Clause"
            and field(evidence, "model.provenance.readme_states_model_files_downloaded_from_xiph")
            is True
            and field(evidence, "model.provenance.download_script_model_version_contract_present")
            is True
        ),
        "model_tarball_checksum_verified": (
            field(evidence, "model.provenance.artifact_checksum_verified_against_download")
            is True
        ),
        "model_tarball_license_absence_recorded": (
            field(evidence, "model.provenance.artifact_tarball_license_file_present") is False
            and field(evidence, "model.license_review.model_tarball_license_file_present") is False
        ),
        "model_tarball_license_absence_report_verified": (
            nonempty_string(field(evidence, "model.license"))
            or (
                field(artifact_review_report, "schema")
                == "taption.rnnoise_model_artifact_review.v1"
                and field(artifact_review_report, "status") == "license_file_absent_blocked"
                and field(artifact_review_report, "artifact_name")
                == field(evidence, "model.artifact_name")
                and field(artifact_review_report, "artifact_url")
                == field(evidence, "model.artifact_url")
                and field(artifact_review_report, "expected_checksum_sha256")
                == field(evidence, "model.artifact_checksum_sha256")
                and field(artifact_review_report, "actual_checksum_sha256")
                == field(evidence, "model.artifact_checksum_sha256")
                and field(artifact_review_report, "checksum_verified") is True
                and field(artifact_review_report, "expected_byte_count")
                == field(evidence, "model.artifact_byte_count")
                and field(artifact_review_report, "actual_byte_count")
                == field(evidence, "model.artifact_byte_count")
                and field(artifact_review_report, "byte_count_verified") is True
                and field(artifact_review_report, "artifact_tarball_license_file_present") is False
                and field(artifact_review_report, "license_file_candidate_count") == 0
                and field(artifact_review_report, "model_license_acceptance_status")
                == "blocked_missing_separate_license"
            )
        ),
        "model_license_named": nonempty_string(field(evidence, "model.license")),
        "model_license_missing_reviewed_when_blocked": (
            field(evidence, "status") != "blocked"
            or nonempty_string(field(evidence, "model.license"))
            or (
                field(evidence, "model.license_review.model_tarball_license_file_reviewed") is True
                and field(evidence, "model.license_review.model_tarball_license_file_present") is False
                and field(evidence, "model.license_review.model_license_acceptance_status")
                == "blocked_missing_separate_license"
            )
        ),
        "runtime_model_download_disabled": field(evidence, "model.runtime_model_download_allowed") is False,
        "version_display_proof_present": (
            field(evidence, "lifecycle.version_display_proof_present") is True
        ),
        "update_button_policy_documented": (
            field(evidence, "lifecycle.update_button_policy_documented") is True
            and not missing_update_policy_phrases
        ),
        "delete_behavior_proof_present": (
            field(evidence, "lifecycle.delete_behavior_proof_present") is True
        ),
        "app_review_wording_documented": (
            field(evidence, "app_review.wording_documented") is True
            and not missing_app_review_wording_phrases
        ),
        "privacy_wording_documented": (
            field(evidence, "app_review.privacy_wording_documented") is True
            and not missing_privacy_wording_phrases
        ),
        "app_review_wording_approved": field(evidence, "app_review.wording_status") == "approved",
        "privacy_wording_approved": field(evidence, "app_review.privacy_status") == "approved",
        "connected_device_performance_proof_present": (
            field(evidence, "performance.connected_device_proof_present") is True
        ),
        "low_end_device_proof_present": field(evidence, "performance.low_end_device_proof_present")
        is True,
        "playback_edit_responsiveness_proof_present": (
            field(evidence, "performance.playback_edit_responsiveness_proof_present") is True
        ),
    }
    accepted_gate_names = [
        "json_loaded",
        "schema_valid",
        "status_known",
        "source_commit_pinned",
        "source_checksum_pinned",
        "source_license_accepted",
        "source_notice_captured",
        "model_artifact_named",
        "model_version_named",
        "model_checksum_pinned",
        "model_byte_count_pinned",
        "model_official_xiph_provenance_documented",
        "model_tarball_checksum_verified",
        "model_tarball_license_absence_recorded",
        "model_license_named",
        "runtime_model_download_disabled",
        "version_display_proof_present",
        "update_button_policy_documented",
        "delete_behavior_proof_present",
        "app_review_wording_documented",
        "privacy_wording_documented",
        "app_review_wording_approved",
        "privacy_wording_approved",
        "connected_device_performance_proof_present",
        "low_end_device_proof_present",
        "playback_edit_responsiveness_proof_present",
    ]
    accepted = field(evidence, "status") == "accepted" and all(
        gates[name] for name in accepted_gate_names
    )
    safely_blocked = (
        field(evidence, "status") == "blocked"
        and gates["json_loaded"]
        and gates["schema_valid"]
        and gates["app_target_integration_not_allowed_while_blocked"]
        and gates["blocked_reasons_present_when_blocked"]
        and gates["blocked_reasons_cover_current_blockers"]
        and gates["model_license_missing_reviewed_when_blocked"]
        and gates["model_official_xiph_provenance_documented"]
        and gates["model_tarball_checksum_verified"]
        and gates["model_tarball_license_absence_recorded"]
        and gates["model_tarball_license_absence_report_verified"]
        and gates["runtime_model_download_disabled"]
    )
    findings = [
        {"gate": name, "expected": True, "actual": value}
        for name, value in gates.items()
        if not value
    ]
    return {
        "status": "accepted" if accepted else ("blocked" if safely_blocked else "fail"),
        "accepted": accepted,
        "safely_blocked": safely_blocked,
        "evidence_path": str(evidence_path),
        "gates": gates,
        "findings": findings,
        "facts": {
            "source": source,
            "model": model,
            "model_license_review": field(evidence, "model.license_review") or {},
            "model_artifact_review_report": artifact_review_report,
            "model_artifact_review_report_path": (
                str(artifact_review_report_path) if artifact_review_report_path else ""
            ),
            "required_blocked_reasons": REQUIRED_BLOCKED_REASONS,
            "blocked_reasons": blocked_reasons if isinstance(blocked_reasons, list) else [],
            "missing_update_policy_phrases": missing_update_policy_phrases,
            "missing_source_notice_phrases": missing_source_notice_phrases,
            "missing_app_review_wording_phrases": missing_app_review_wording_phrases,
            "missing_privacy_wording_phrases": missing_privacy_wording_phrases,
        },
        "notes": [
            "Blocked is the expected current state until source, model, lifecycle, App Review, and device proof are accepted.",
            "Accepted must be true before RNNoise source/model code is linked into the app target.",
        ],
    }


def parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--repo-root", default=".", help="Taption repository root")
    parser.add_argument(
        "--evidence",
        default=str(DEFAULT_EVIDENCE_PATH),
        help="RNNoise source/model acceptance evidence JSON",
    )
    parser.add_argument(
        "--require-blocked",
        action="store_true",
        help="Exit non-zero unless evidence proves RNNoise is safely blocked.",
    )
    parser.add_argument(
        "--require-accepted",
        action="store_true",
        help="Exit non-zero unless evidence proves RNNoise source/model acceptance.",
    )
    return parser.parse_args()


def main() -> int:
    args = parse_args()
    evidence_path = Path(args.evidence)
    if not evidence_path.is_absolute():
        evidence_path = Path(args.repo_root) / evidence_path
    result = audit(evidence_path, Path(args.repo_root))
    print(json.dumps(result, indent=2, sort_keys=True))
    if args.require_blocked and not result["safely_blocked"]:
        return 5
    if args.require_accepted and not result["accepted"]:
        return 5
    return 0


if __name__ == "__main__":
    sys.exit(main())
