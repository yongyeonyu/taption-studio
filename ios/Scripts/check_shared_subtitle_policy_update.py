#!/usr/bin/env python3
from __future__ import annotations

import argparse
import json
from pathlib import Path
from typing import Any


LIBRARY_SCHEMA = "aiss_taption.subtitle_policy_library.v1"
POLICY_SCHEMA = "aiss_taption.subtitle_learning_policy.v1"
PROFILE_ID = "korean_lora_deep_v1"


def version_tuple(value: str) -> tuple[int, int, int]:
    parts = value.split(".")
    if len(parts) != 3 or any(not part.isdigit() for part in parts):
        raise ValueError(f"invalid semantic version: {value}")
    return tuple(int(part) for part in parts)  # type: ignore[return-value]


def update_decision(current_version: str, manifest: dict[str, Any]) -> tuple[bool, str]:
    if manifest.get("library_schema") != LIBRARY_SCHEMA:
        return False, "library_schema_mismatch"
    if manifest.get("policy_schema") != POLICY_SCHEMA:
        return False, "policy_schema_mismatch"
    if manifest.get("profile_id") != PROFILE_ID:
        return False, "profile_id_mismatch"
    if not bool(manifest.get("learning_batch_ready")):
        return False, "learning_batch_not_ready"
    if not bool(manifest.get("parity_passed")):
        return False, "parity_not_passed"
    source_hash = str(manifest.get("source_sha256") or "")
    if len(source_hash) != 64 or any(character not in "0123456789abcdef" for character in source_hash):
        return False, "source_hash_invalid"
    timing = dict(manifest.get("timing_priority") or {})
    if (
        timing.get("highest") != "cut_exact"
        or not bool(timing.get("forbid_gap_bridge_across_exact_cut"))
        or not bool(timing.get("preserve_exact_cut_after_packaging"))
    ):
        return False, "exact_cut_priority_missing"
    available_version = str(manifest.get("library_version") or "")
    try:
        is_newer = version_tuple(available_version) > version_tuple(current_version)
    except ValueError:
        return False, "library_version_invalid"
    if not is_newer:
        return False, "library_not_newer"
    return True, "update_available"


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--current-version", required=True)
    parser.add_argument("--manifest", type=Path, required=True)
    args = parser.parse_args()
    manifest = json.loads(args.manifest.read_text(encoding="utf-8"))
    available, reason = update_decision(args.current_version, manifest)
    if available:
        print(
            "LORA_POLICY_UPDATE_AVAILABLE "
            f"current={args.current_version} available={manifest['library_version']} "
            f"hash={manifest['source_sha256']}"
        )
        return 0
    print(f"LORA_POLICY_NO_UPDATE reason={reason}")
    return 3


if __name__ == "__main__":
    raise SystemExit(main())
