#!/usr/bin/env python3
"""Analyze Recognition backend alternatives release-candidate matrix."""

from __future__ import annotations

import argparse
import json
from pathlib import Path
import sys
from typing import Any


ALLOWED_NON_RELEASE_STATUSES = {"research_only", "blocked", "deferred"}
RELEASE_CANDIDATE_STATUS = "benchmarked_release_candidate"
REQUIRED_RELEASE_CANDIDATE_PROOF_KEYS = {
    "korean_english_quality",
    "speed_latency",
    "memory",
    "battery",
    "thermal",
    "storage",
    "privacy_app_review",
    "timestamp_alignment",
    "cancellation",
    "playback_edit_responsiveness",
    "taption_subtitle_packaging",
    "connected_ipad_proof",
    "simulator_noise_separated",
}


def load_json(path: Path) -> dict[str, Any]:
    with path.open("r", encoding="utf-8") as handle:
        payload = json.load(handle)
    if not isinstance(payload, dict):
        raise ValueError("matrix root must be an object")
    return payload


def string_value(payload: dict[str, Any], key: str) -> str:
    value = payload.get(key)
    return value if isinstance(value, str) else ""


def bool_value(payload: dict[str, Any], key: str) -> bool | None:
    value = payload.get(key)
    return value if isinstance(value, bool) else None


def analyze_candidate(
    candidate: dict[str, Any],
    required_proof_keys: list[str],
) -> dict[str, Any]:
    candidate_id = string_value(candidate, "id") or "unnamed_candidate"
    failures: list[str] = []
    proof = candidate.get("proof")
    if not isinstance(proof, dict):
        proof = {}
    release_candidate = bool_value(candidate, "release_candidate")
    sends_source_media_by_default = bool_value(candidate, "sends_source_media_by_default")
    status = string_value(candidate, "status")
    release_blocker = string_value(candidate, "release_blocker")

    if not string_value(candidate, "id"):
        failures.append("candidate_missing_id")
    if not string_value(candidate, "name"):
        failures.append(f"candidate_{candidate_id}_missing_name")
    if release_candidate is None:
        failures.append(f"candidate_{candidate_id}_missing_release_candidate_bool")
    if sends_source_media_by_default is None:
        failures.append(f"candidate_{candidate_id}_missing_source_media_default_bool")
    elif sends_source_media_by_default:
        failures.append(f"candidate_{candidate_id}_sends_source_media_by_default")

    missing_release_proof = [
        key
        for key in required_proof_keys
        if proof.get(key) is not True
    ]

    if release_candidate is True:
        if status != RELEASE_CANDIDATE_STATUS:
            failures.append(
                f"candidate_{candidate_id}_release_candidate_status_{status or 'missing'}"
            )
        if missing_release_proof:
            failures.append(
                "candidate_"
                + candidate_id
                + "_missing_release_proof_"
                + ",".join(missing_release_proof)
            )
    elif release_candidate is False:
        if status not in ALLOWED_NON_RELEASE_STATUSES:
            failures.append(
                f"candidate_{candidate_id}_non_release_status_{status or 'missing'}"
            )
        if not release_blocker:
            failures.append(f"candidate_{candidate_id}_missing_release_blocker")

    return {
        "id": candidate_id,
        "status": status,
        "release_candidate": release_candidate,
        "sends_source_media_by_default": sends_source_media_by_default,
        "missing_release_proof": missing_release_proof,
        "failures": failures,
    }


def analyze_matrix(matrix: dict[str, Any]) -> dict[str, Any]:
    failures: list[str] = []
    required_proof_keys_raw = matrix.get("required_release_candidate_proof_keys")
    required_proof_keys = (
        [key for key in required_proof_keys_raw if isinstance(key, str)]
        if isinstance(required_proof_keys_raw, list)
        else []
    )
    if not required_proof_keys:
        failures.append("missing_required_release_candidate_proof_keys")
    duplicate_required_keys = sorted(
        key for key in set(required_proof_keys) if required_proof_keys.count(key) > 1
    )
    missing_required_keys = sorted(REQUIRED_RELEASE_CANDIDATE_PROOF_KEYS - set(required_proof_keys))
    unknown_required_keys = sorted(set(required_proof_keys) - REQUIRED_RELEASE_CANDIDATE_PROOF_KEYS)
    for duplicate_key in duplicate_required_keys:
        failures.append(f"duplicate_required_release_candidate_proof_key_{duplicate_key}")
    if missing_required_keys:
        failures.append(
            "missing_required_release_candidate_proof_key_"
            + ",".join(missing_required_keys)
        )
    if unknown_required_keys:
        failures.append(
            "unknown_required_release_candidate_proof_key_"
            + ",".join(unknown_required_keys)
        )

    primary_backend = matrix.get("primary_backend")
    if not isinstance(primary_backend, dict):
        primary_backend = {}
    if string_value(primary_backend, "id") != "whisperkit":
        failures.append("primary_backend_not_whisperkit")
    if string_value(primary_backend, "status") != "active_primary":
        failures.append("primary_backend_not_active_primary")

    candidates_raw = matrix.get("candidates")
    candidates = (
        [candidate for candidate in candidates_raw if isinstance(candidate, dict)]
        if isinstance(candidates_raw, list)
        else []
    )
    if not candidates:
        failures.append("missing_backend_candidates")

    candidate_results = [
        analyze_candidate(candidate, required_proof_keys)
        for candidate in candidates
    ]
    candidate_ids = [result["id"] for result in candidate_results]
    duplicate_ids = sorted(
        candidate_id
        for candidate_id in set(candidate_ids)
        if candidate_ids.count(candidate_id) > 1
    )
    for duplicate_id in duplicate_ids:
        failures.append(f"duplicate_candidate_id_{duplicate_id}")
    for result in candidate_results:
        failures.extend(result["failures"])

    release_candidates = [
        result["id"]
        for result in candidate_results
        if result["release_candidate"] is True
    ]
    passed = not failures
    return {
        "status": "pass" if passed else "fail",
        "recognition_backend_alternatives_ready": passed,
        "release_candidate_count": len(release_candidates),
        "release_candidate_ids": release_candidates,
        "candidate_count": len(candidate_results),
        "required_release_candidate_proof_keys": required_proof_keys,
        "candidate_results": candidate_results,
        "failures": failures,
        "notes": [
            "WhisperKit remains primary until a candidate has all required proof.",
            "A pass does not mean an alternative backend is release-ready; it means the matrix is not overclaiming readiness.",
        ],
    }


def parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "--matrix",
        default=".agents/skills/taption-speech-ai/references/recognition-backend-alternatives.json",
        help="Backend alternatives matrix JSON",
    )
    return parser.parse_args()


def main() -> int:
    args = parse_args()
    result = analyze_matrix(load_json(Path(args.matrix)))
    print(json.dumps(result, indent=2, sort_keys=True))
    return 0 if not result["failures"] else 5


if __name__ == "__main__":
    sys.exit(main())
