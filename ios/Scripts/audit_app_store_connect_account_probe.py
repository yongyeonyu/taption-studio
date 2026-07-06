#!/usr/bin/env python3
"""Audit read-only App Store Connect account-side release probe evidence."""

from __future__ import annotations

import argparse
import json
from pathlib import Path
import sys
from typing import Any


DEFAULT_PROOF = Path("docs/validation_evidence/app_store_connect_account_probe_20260703.json")


def load_json(path: Path) -> dict[str, Any]:
    with path.open("r", encoding="utf-8") as handle:
        payload = json.load(handle)
    if not isinstance(payload, dict):
        raise ValueError(f"{path} root must be an object")
    return payload


def read_text(path: Path) -> str:
    try:
        return path.read_text(encoding="utf-8")
    except FileNotFoundError:
        return ""
    except UnicodeDecodeError:
        return path.read_text(encoding="utf-8", errors="ignore")


def resolve_path(repo_root: Path, value: Any) -> Path:
    path = Path(str(value or ""))
    return path if path.is_absolute() else repo_root / path


def analyze(repo_root: Path, proof_path: Path) -> dict[str, Any]:
    proof = load_json(proof_path)
    build_status = proof.get("build_status")
    if not isinstance(build_status, dict):
        build_status = {}
    app_store_text = proof.get("app_store_text_download")
    if not isinstance(app_store_text, dict):
        app_store_text = {}
    account_fields = proof.get("account_side_fields")
    if not isinstance(account_fields, dict):
        account_fields = {}

    build_log_path = resolve_path(repo_root, build_status.get("log_path"))
    text_log_path = resolve_path(repo_root, app_store_text.get("log_path"))
    build_log = read_text(build_log_path)
    text_log = read_text(text_log_path)
    delivery_uuid = str(proof.get("delivery_uuid") or "")
    version = str(proof.get("version") or "")
    build_summary = str(build_status.get("summary_excerpt") or "")
    text_failure_excerpt = str(app_store_text.get("failure_excerpt") or "")

    required_account_fields = [
        "metadata_verified",
        "privacy_answers_verified",
        "screenshots_verified",
        "review_notes_verified",
        "paid_pricing_tier_verified",
    ]
    missing_account_fields = [
        field for field in required_account_fields
        if account_fields.get(field) is not True
    ]
    version_text_created = app_store_text.get("version_text_created") is True
    account_ready = bool(proof.get("account_side_closeout_ready"))
    missing_version_token = f"version {version}" if version else "version "
    version_text_missing_confirmed = any(
        "Failed to get App Store Text" in source
        and missing_version_token in source
        and "Verify that App Store Text for this version has been created" in source
        for source in [text_log, text_failure_excerpt]
    )
    build_status_fields_confirm_valid = (
        build_status.get("status") == "VALID"
        and build_status.get("import_status") == "VALID"
        and build_status.get("is_on_app_store_connect") is True
        and bool(delivery_uuid)
    )
    build_status_log_confirms_valid = (
        "BUILD-STATUS: VALID" in build_log
        and "IMPORT-STATUS: VALID" in build_log
        and "IS-ON-APP-STORE-CONNECT: true" in build_log
        and delivery_uuid in build_log
    )
    build_status_summary_confirms_valid = (
        "BUILD-STATUS: VALID" in build_summary
        and "IMPORT-STATUS: VALID" in build_summary
        and "IS-ON-APP-STORE-CONNECT: true" in build_summary
        and delivery_uuid in build_summary
    )
    build_status_log_has_failure = any(
        failure_token in build_log
        for failure_token in [
            "ERROR:",
            "ExitFailure",
            "Expected delivery ID argument is missing",
            "altool_build_status_rc=1",
        ]
    )
    build_status_tracked_evidence_confirms_valid = (
        build_status_log_confirms_valid
        or (
            not build_log
            and build_status_summary_confirms_valid
            and build_status_fields_confirm_valid
        )
    )

    gates = {
        "proof_loaded": True,
        "probe_is_read_only": proof.get("probe_mode") == "read_only",
        "delivery_uuid_present": bool(delivery_uuid),
        "build_status_log_confirms_valid": build_status_log_confirms_valid,
        "build_status_summary_confirms_valid": build_status_summary_confirms_valid,
        "build_status_tracked_evidence_confirms_valid": build_status_tracked_evidence_confirms_valid,
        "build_status_log_has_no_failure": not build_status_log_has_failure,
        "testflight_build_valid": build_status_fields_confirm_valid,
        "app_store_text_log_or_excerpt_exists": bool(text_log or text_failure_excerpt),
        "app_store_text_version_missing_confirmed": version_text_missing_confirmed,
        "app_store_text_version_created": version_text_created,
        "account_side_fields_verified": not missing_account_fields,
        "account_side_closeout_ready": account_ready,
    }

    accepted = (
        gates["build_status_tracked_evidence_confirms_valid"]
        and gates["build_status_log_has_no_failure"]
        and gates["testflight_build_valid"]
        and gates["app_store_text_version_created"]
        and gates["account_side_fields_verified"]
        and gates["account_side_closeout_ready"]
    )
    safely_blocked = (
        gates["probe_is_read_only"]
        and gates["build_status_tracked_evidence_confirms_valid"]
        and gates["build_status_log_has_no_failure"]
        and gates["testflight_build_valid"]
        and gates["app_store_text_version_missing_confirmed"]
        and not accepted
    )
    status = "accepted" if accepted else "blocked" if safely_blocked else "fail"

    findings = [
        {"gate": gate, "expected": True, "actual": value}
        for gate, value in gates.items()
        if gate not in {
            "app_store_text_version_created",
            "account_side_fields_verified",
            "account_side_closeout_ready",
            "build_status_log_confirms_valid",
            "build_status_summary_confirms_valid",
        }
        and value is not True
    ]
    if accepted and status != "accepted":
        findings.append({"gate": "accepted_state", "expected": "accepted", "actual": status})

    return {
        "status": status,
        "accepted": accepted,
        "safely_blocked": safely_blocked,
        "proof_path": str(proof_path),
        "gates": gates,
        "findings": findings,
        "facts": {
            "apple_id": proof.get("apple_id"),
            "bundle_id": proof.get("bundle_id"),
            "version": proof.get("version"),
            "build": proof.get("build"),
            "delivery_uuid": delivery_uuid,
            "build_log_path": str(build_log_path),
            "build_log_present": bool(build_log),
            "build_log_has_failure": build_status_log_has_failure,
            "app_store_text_log_path": str(text_log_path),
            "app_store_text_log_present": bool(text_log),
            "missing_account_fields": missing_account_fields,
            "blocked_reasons": proof.get("blocked_reasons", []),
        },
        "notes": [
            "TestFlight VALID is delivery proof only.",
            "App Store metadata closeout remains blocked until version text and account-side fields are verified.",
        ],
    }


def parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--repo-root", default=".", help="Taption repository root")
    parser.add_argument("--proof", default=str(DEFAULT_PROOF), help="Account probe evidence JSON")
    parser.add_argument("--require-blocked", action="store_true")
    parser.add_argument("--require-accepted", action="store_true")
    return parser.parse_args()


def main() -> int:
    args = parse_args()
    repo_root = Path(args.repo_root).resolve()
    proof_path = Path(args.proof)
    if not proof_path.is_absolute():
        proof_path = repo_root / proof_path
    result = analyze(repo_root, proof_path)
    print(json.dumps(result, indent=2, sort_keys=True))
    if args.require_blocked:
        return 0 if result["status"] == "blocked" and result["safely_blocked"] else 5
    if args.require_accepted:
        return 0 if result["status"] == "accepted" and result["accepted"] else 5
    return 0 if result["status"] in {"accepted", "blocked"} else 5


if __name__ == "__main__":
    sys.exit(main())
