#!/usr/bin/env python3
"""Audit future iPhone/compact-device readiness gates without changing release scope."""

from __future__ import annotations

import argparse
import json
from pathlib import Path
import re
import sys
from typing import Any


DEFAULT_EVIDENCE_PATH = Path("docs/validation_evidence/future_device_readiness_20260702.json")
SCHEMA = "taption.future_device_readiness.v1"

REQUIRED_DEVICE_SCOPE_PHRASES = [
    "Device families: `iPad`",
    "Next device roadmap: `iPhone support`",
    "iPhone is not part of the first public release.",
]

REQUIRED_ACCEPTED_FIELDS = [
    "ipad_portrait_keyboard_flow_connected_device_proof_present",
    "ipad_portrait_waveform_timeline_fit_connected_device_proof_present",
    "ipad_portrait_touch_target_overlap_connected_device_proof_present",
    "compact_width_layout_overflow_audit_present",
    "low_memory_iphone_recognition_avplayer_peak_guard_present",
    "low_end_phone_connected_device_performance_proof_present",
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


def field(data: dict[str, Any], dotted: str) -> Any:
    current: Any = data
    for part in dotted.split("."):
        if not isinstance(current, dict) or part not in current:
            return None
        current = current[part]
    return current


def normalize_targeted_device_family(raw_value: str) -> dict[str, Any]:
    normalized = raw_value.strip().strip('"')
    family_ids = [part.strip() for part in normalized.split(",") if part.strip()]
    family_names = [
        {
            "1": "iPhone",
            "2": "iPad",
        }.get(family_id, f"unknown:{family_id}")
        for family_id in family_ids
    ]
    return {
        "raw": raw_value.strip(),
        "family_ids": family_ids,
        "families": family_names,
        "includes_iphone": "1" in family_ids,
        "includes_ipad": "2" in family_ids,
        "ipad_only": family_ids == ["2"],
    }


def audit_app_targeted_device_families(project_text: str) -> dict[str, Any]:
    configurations: dict[str, Any] = {}
    configuration_pattern = re.compile(
        r"/\* (?P<comment_name>[^*]+) \*/ = \{\s*"
        r"isa = XCBuildConfiguration;\s*"
        r"buildSettings = \{(?P<settings>.*?)\n\s*\};\s*"
        r"name = (?P<configuration_name>[^;]+);",
        re.DOTALL,
    )
    for match in configuration_pattern.finditer(project_text):
        settings = match.group("settings")
        if "PRODUCT_BUNDLE_IDENTIFIER = com.taption.app;" not in settings:
            continue
        configuration_name = match.group("configuration_name").strip().strip('"')
        target_match = re.search(r"TARGETED_DEVICE_FAMILY\s*=\s*([^;]+);", settings)
        if target_match is None:
            configurations[configuration_name] = {
                "raw": None,
                "family_ids": [],
                "families": [],
                "includes_iphone": False,
                "includes_ipad": False,
                "ipad_only": False,
                "missing": True,
            }
            continue
        configurations[configuration_name] = normalize_targeted_device_family(target_match.group(1))
    return configurations


def audit(repo_root: Path, evidence_path: Path) -> dict[str, Any]:
    repo_root = repo_root.resolve()
    evidence = load_json(evidence_path)
    compatible_devices_text = read_text(repo_root / "docs/project_reference/COMPATIBLE_DEVICES.md")
    device_resource_tests = read_text(repo_root / "ios/TaptionTests/Core/DeviceResourceManagerTests.swift")
    layout_tests = read_text(repo_root / "ios/TaptionTests/UX/EditorWidgetLayoutTests.swift")
    device_scope_audit = read_text(repo_root / "ios/Scripts/audit_device_surface_release_scope.py")
    app_store_copy = read_text(repo_root / "ios/Taption/Core/Common/AppStore/AppStoreProductPageCopy.swift")
    project_text = read_text(repo_root / "ios/taption.xcodeproj/project.pbxproj")
    targeted_device_family = audit_app_targeted_device_families(project_text)
    release_target = targeted_device_family.get("Release", {})
    release_includes_iphone = release_target.get("includes_iphone") is True
    evidence_release_includes_iphone = None

    required = field(evidence, "required_before_iphone")
    required = required if isinstance(required, dict) else {}
    if "release_target_includes_iphone" in required:
        evidence_release_includes_iphone = required.get("release_target_includes_iphone") is True
    missing_device_scope_phrases = sorted(
        phrase for phrase in REQUIRED_DEVICE_SCOPE_PHRASES if phrase not in compatible_devices_text
    )

    accepted_field_gates = {
        name: required.get(name) is True
        for name in REQUIRED_ACCEPTED_FIELDS
    }

    gates = {
        "json_loaded": "_json_error" not in evidence and bool(evidence),
        "schema_valid": field(evidence, "schema") == SCHEMA,
        "status_known": field(evidence, "status") in {"blocked", "accepted"},
        "release_scope_still_ipad_only": field(evidence, "current_release_scope.device_family") == "iPad",
        "project_release_target_family_present": bool(release_target),
        "release_target_family_matches_evidence": (
            evidence_release_includes_iphone is None
            or release_includes_iphone == evidence_release_includes_iphone
        ),
        "release_target_family_ipad_only_while_blocked": (
            field(evidence, "status") != "blocked"
            or release_target.get("ipad_only") is True
        ),
        "low_end_phone_proof_required_before_release_iphone_target": (
            not release_includes_iphone
            or required.get("low_end_phone_connected_device_performance_proof_present") is True
        ),
        "iphone_target_change_not_allowed_while_blocked": (
            field(evidence, "status") != "blocked"
            or field(evidence, "public_iphone_target_change_allowed") is False
        ),
        "compatible_devices_defer_iphone": not missing_device_scope_phrases,
        "app_store_copy_does_not_market_iphone": (
            "iPhone support" not in app_store_copy
            and "Public release scope is iPad only" in app_store_copy
        ),
        "device_surface_release_scope_audit_present": "release_target_is_ipad_only" in device_scope_audit,
        "phone_portrait_layout_fixture_present": "phonePortraitLayoutStacksSameWidgetsForFutureReassembly" in layout_tests,
        "compact_width_layout_overflow_fixture_present": (
            "phoneCompactWidthLayoutAvoidsOverflowAcrossFutureFixtures" in layout_tests
        ),
        "low_tier_phone_resource_profile_test_present": "lowTierProfilePrefersSmallerPreviewAndWaveformSettings" in device_resource_tests,
        "low_memory_iphone_recognition_avplayer_peak_guard_fixture_present": (
            "lowMemoryPhoneRecognitionAVPlayerPeakGuardCapsPlaybackAndSTTWork" in device_resource_tests
        ),
        "blocked_reasons_present_when_blocked": (
            field(evidence, "status") != "blocked"
            or bool(field(evidence, "blocked_reasons"))
        ),
        **accepted_field_gates,
    }

    accepted = (
        field(evidence, "status") == "accepted"
        and field(evidence, "public_iphone_target_change_allowed") is True
        and all(accepted_field_gates.values())
        and gates["compatible_devices_defer_iphone"]
        and gates["project_release_target_family_present"]
        and gates["release_target_family_matches_evidence"]
        and gates["low_end_phone_proof_required_before_release_iphone_target"]
        and gates["phone_portrait_layout_fixture_present"]
        and gates["compact_width_layout_overflow_fixture_present"]
        and gates["low_tier_phone_resource_profile_test_present"]
        and gates["low_memory_iphone_recognition_avplayer_peak_guard_fixture_present"]
    )
    safely_blocked = (
        field(evidence, "status") == "blocked"
        and gates["json_loaded"]
        and gates["schema_valid"]
        and gates["release_scope_still_ipad_only"]
        and gates["project_release_target_family_present"]
        and gates["release_target_family_matches_evidence"]
        and gates["release_target_family_ipad_only_while_blocked"]
        and gates["low_end_phone_proof_required_before_release_iphone_target"]
        and gates["iphone_target_change_not_allowed_while_blocked"]
        and gates["compatible_devices_defer_iphone"]
        and gates["blocked_reasons_present_when_blocked"]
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
            "missing_device_scope_phrases": missing_device_scope_phrases,
            "targeted_device_family": targeted_device_family,
            "required_before_iphone": required,
            "blocked_reasons": field(evidence, "blocked_reasons") or [],
        },
        "notes": [
            "Blocked is expected while the public release remains iPad-only and iPhone proof is incomplete.",
            "Accepted must be true before changing the release target or public copy to iPhone support.",
        ],
    }


def parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--repo-root", default=".", help="Taption repository root")
    parser.add_argument("--evidence", default=str(DEFAULT_EVIDENCE_PATH), help="Future-device evidence JSON")
    parser.add_argument("--require-blocked", action="store_true", help="Require safely blocked state")
    parser.add_argument("--require-accepted", action="store_true", help="Require future-device accepted state")
    return parser.parse_args()


def main() -> int:
    args = parse_args()
    evidence_path = Path(args.evidence)
    if not evidence_path.is_absolute():
        evidence_path = Path(args.repo_root) / evidence_path
    result = audit(Path(args.repo_root), evidence_path)
    print(json.dumps(result, indent=2, sort_keys=True))
    if args.require_blocked and not result["safely_blocked"]:
        return 5
    if args.require_accepted and not result["accepted"]:
        return 5
    return 0


if __name__ == "__main__":
    sys.exit(main())
