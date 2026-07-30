#!/usr/bin/env python3
"""Audit the STT2 regional model catalog fail-closed contract."""

from __future__ import annotations

import argparse
import json
from pathlib import Path
import sys
from typing import Any


DEFAULT_CATALOG = Path(
    ".agents/skills/taption-speech-ai/references/stt2-regional-model-catalog.json"
)
EXPECTED_SCHEMA = "taption.stt2_regional_model_catalog.v1"
EXPECTED_REQUIRED_PROOF_KEYS = [
    "commercial_use_license",
    "model_artifact_checksum",
    "model_artifact_byte_size",
    "model_version",
    "runtime_compatibility",
    "privacy_app_review_wording",
    "connected_device_performance",
    "quality_beats_multilingual_default",
    "app_language_selection",
]
REQUIRED_SELECTIONS = {
    "ko": "ko_specialized",
    "de": "de_specialized",
    "*": "multilingual_fallback",
}
REQUIRED_SLOTS = {"ko_specialized", "de_specialized", "multilingual_fallback"}
# Regional slots that must stay fully blocked (empty selection, no proof keys)
# while they carry the pending-selection status.
REGIONAL_BLOCKED_SLOT_IDS = {"ko_specialized", "de_specialized"}
BLOCKED_PENDING_STATUS = "blocked_pending_model_selection"


def load_json(path: Path) -> dict[str, Any]:
    with path.open("r", encoding="utf-8") as handle:
        payload = json.load(handle)
    if not isinstance(payload, dict):
        raise ValueError(f"{path} root must be an object")
    return payload


def _is_true_map(payload: Any, keys: list[str]) -> bool:
    if not isinstance(payload, dict):
        return False
    return all(payload.get(key) is True for key in keys)


def analyze_catalog(catalog_path: Path) -> dict[str, Any]:
    catalog = load_json(catalog_path)
    failures: list[dict[str, Any]] = []

    def fail(gate: str, expected: Any, actual: Any) -> None:
        failures.append({"gate": gate, "expected": expected, "actual": actual})

    if catalog.get("schema") != EXPECTED_SCHEMA:
        fail("schema", EXPECTED_SCHEMA, catalog.get("schema"))

    required_keys = catalog.get("required_acceptance_proof_keys")
    if required_keys != EXPECTED_REQUIRED_PROOF_KEYS:
        fail("required_acceptance_proof_keys", EXPECTED_REQUIRED_PROOF_KEYS, required_keys)

    fallback_model_id = catalog.get("default_fallback_model_id")
    if not isinstance(fallback_model_id, str) or not fallback_model_id:
        fail("default_fallback_model_id", "non-empty string", fallback_model_id)

    if catalog.get("owner_public_default_enablement") is not False:
        fail("owner_public_default_enablement", False, catalog.get("owner_public_default_enablement"))

    selection_rows = catalog.get("app_language_selection")
    if not isinstance(selection_rows, list):
        fail("app_language_selection", "list", type(selection_rows).__name__)
        selection_rows = []
    selection_by_language: dict[str, Any] = {}
    for row in selection_rows:
        if not isinstance(row, dict):
            fail("app_language_selection.row", "object", row)
            continue
        code = row.get("app_language_code")
        if isinstance(code, str):
            selection_by_language[code] = row
    for code, expected_slot in REQUIRED_SELECTIONS.items():
        row = selection_by_language.get(code)
        if not isinstance(row, dict):
            fail(f"app_language_selection.{code}", expected_slot, None)
            continue
        if row.get("preferred_slot_id") != expected_slot:
            fail(f"app_language_selection.{code}.preferred_slot_id", expected_slot, row.get("preferred_slot_id"))
        if row.get("fallback_model_id") != fallback_model_id:
            fail(f"app_language_selection.{code}.fallback_model_id", fallback_model_id, row.get("fallback_model_id"))

    slots = catalog.get("candidate_slots")
    if not isinstance(slots, list):
        fail("candidate_slots", "list", type(slots).__name__)
        slots = []
    slot_by_id: dict[str, dict[str, Any]] = {}
    for slot in slots:
        if not isinstance(slot, dict):
            fail("candidate_slots.row", "object", slot)
            continue
        slot_id = slot.get("id")
        if not isinstance(slot_id, str) or not slot_id:
            fail("candidate_slots.id", "non-empty string", slot_id)
            continue
        if slot_id in slot_by_id:
            fail("candidate_slots.id.unique", "unique slot id", slot_id)
        slot_by_id[slot_id] = slot

    missing_slots = sorted(REQUIRED_SLOTS.difference(slot_by_id))
    if missing_slots:
        fail("candidate_slots.required_slots", sorted(REQUIRED_SLOTS), missing_slots)

    download_enabled_count = 0
    public_default_exposure_count = 0
    release_candidate_count = 0
    selected_regional_count = 0
    blocked_slot_count = 0
    fully_proven_candidate_count = 0
    accepted_regional_slot_ids: set[str] = set()

    for slot_id, slot in sorted(slot_by_id.items()):
        selected_model_id = slot.get("selected_model_id")
        proof = slot.get("proof")
        proof_is_complete = _is_true_map(proof, EXPECTED_REQUIRED_PROOF_KEYS)
        is_download_enabled = slot.get("download_enabled") is True
        is_public_default = slot.get("public_default_exposure") is True
        is_release_candidate = slot.get("release_candidate") is True
        has_regional_model = (
            isinstance(selected_model_id, str)
            and bool(selected_model_id)
            and selected_model_id != fallback_model_id
        )

        if is_download_enabled:
            download_enabled_count += 1
        if is_public_default:
            public_default_exposure_count += 1
        if is_release_candidate:
            release_candidate_count += 1
        if has_regional_model:
            selected_regional_count += 1

        if is_public_default:
            fail(f"{slot_id}.public_default_exposure", "false until separate owner enablement", True)

        # Fail-closed integrity for a regional slot that is still declared as
        # pending model selection: its selection must be empty and it must not
        # carry any acceptance proof keys.
        if slot_id in REGIONAL_BLOCKED_SLOT_IDS and slot.get("status") == BLOCKED_PENDING_STATUS:
            if selected_model_id not in (None, ""):
                fail(f"{slot_id}.blocked_selected_model_id_empty", "", selected_model_id)
            proof_keys_present = sorted(
                key
                for key in EXPECTED_REQUIRED_PROOF_KEYS
                if isinstance(proof, dict) and proof.get(key) not in (None, False)
            )
            if proof_keys_present:
                fail(
                    f"{slot_id}.blocked_proof_keys_absent",
                    "no acceptance proof keys set while blocked_pending_model_selection",
                    proof_keys_present,
                )

        if has_regional_model or is_download_enabled or is_release_candidate:
            if slot.get("commercial_use_status") != "accepted":
                fail(f"{slot_id}.commercial_use_status", "accepted", slot.get("commercial_use_status"))
            if not proof_is_complete:
                fail(f"{slot_id}.proof", f"all {len(EXPECTED_REQUIRED_PROOF_KEYS)} proof keys true", proof)
            if not is_download_enabled:
                fail(f"{slot_id}.download_enabled", True, slot.get("download_enabled"))
            if not is_release_candidate:
                fail(f"{slot_id}.release_candidate", True, slot.get("release_candidate"))
            if proof_is_complete and slot.get("commercial_use_status") == "accepted":
                fully_proven_candidate_count += 1
            if (
                has_regional_model
                and proof_is_complete
                and is_download_enabled
                and is_release_candidate
                and slot.get("commercial_use_status") == "accepted"
            ):
                accepted_regional_slot_ids.add(slot_id)
        else:
            blocked_slot_count += 1
            if slot.get("download_enabled") is not False:
                fail(f"{slot_id}.download_enabled", False, slot.get("download_enabled"))
            if slot.get("release_candidate") is not False:
                fail(f"{slot_id}.release_candidate", False, slot.get("release_candidate"))
            blocker = slot.get("blocker")
            if not isinstance(blocker, str) or not blocker.strip():
                fail(f"{slot_id}.blocker", "non-empty blocker string", blocker)

    # Until a regional slot is fully accepted, the effective app-language
    # selection for every language code must resolve to the default fallback
    # (large_multilingual), never to a non-accepted regional model.
    for code, row in sorted(selection_by_language.items()):
        preferred_slot_id = row.get("preferred_slot_id")
        if preferred_slot_id in accepted_regional_slot_ids:
            continue
        resolved_model_id = row.get("fallback_model_id")
        if resolved_model_id != fallback_model_id:
            fail(
                f"app_language_selection.{code}.resolved_model_until_regional_accepted",
                fallback_model_id,
                resolved_model_id,
            )

    fail_closed_ready = (
        not failures
        and public_default_exposure_count == 0
        and download_enabled_count == 0
        and release_candidate_count == 0
        and selected_regional_count == 0
        and REQUIRED_SLOTS.issubset(slot_by_id)
    )
    status = "pass" if not failures else "fail"

    return {
        "status": status,
        "catalog_path": str(catalog_path),
        "candidate_slot_count": len(slot_by_id),
        "blocked_slot_count": blocked_slot_count,
        "selected_regional_count": selected_regional_count,
        "fully_proven_candidate_count": fully_proven_candidate_count,
        "accepted_regional_slot_count": len(accepted_regional_slot_ids),
        "download_enabled_count": download_enabled_count,
        "public_default_exposure_count": public_default_exposure_count,
        "release_candidate_count": release_candidate_count,
        "stt2_regional_catalog_fail_closed_ready": fail_closed_ready,
        "failures": failures,
    }


def parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--repo-root", default=".", help="Taption repository root")
    parser.add_argument("--catalog", default=str(DEFAULT_CATALOG), help="STT2 regional catalog JSON")
    parser.add_argument("--require-pass", action="store_true")
    return parser.parse_args()


def main() -> int:
    args = parse_args()
    repo_root = Path(args.repo_root).resolve()
    catalog_path = Path(args.catalog)
    if not catalog_path.is_absolute():
        catalog_path = repo_root / catalog_path
    result = analyze_catalog(catalog_path)
    print(json.dumps(result, indent=2, sort_keys=True))
    if args.require_pass:
        return 0 if result["status"] == "pass" and result["stt2_regional_catalog_fail_closed_ready"] else 5
    return 0 if result["status"] == "pass" else 5


if __name__ == "__main__":
    sys.exit(main())
