#!/usr/bin/env python3
"""Audit gate that LOCKS the owner's iPhone-support HOLD.

Action item: ipad-portrait-refinement-and-iphone-support.

While iPhone support is on HOLD, the Release build of the app target must stay
iPad-only (`TARGETED_DEVICE_FAMILY = 2`). Debug may keep `1,2` for future-device
test hooks; only the Release config is locked. The audit also cross-checks that
`docs/project_reference/COMPATIBLE_DEVICES.md` still defers iPhone. It is a
fail-closed source-surface guard, not an iPhone UI readiness proof.
"""

from __future__ import annotations

import argparse
import json
from pathlib import Path
import re
import sys
from typing import Any


PROJECT_PATH = Path("ios/taption.xcodeproj/project.pbxproj")
COMPATIBLE_DEVICES_PATH = Path("docs/project_reference/COMPATIBLE_DEVICES.md")

APP_BUNDLE_IDENTIFIER = "com.taption.app"
IPAD_DEVICE_FAMILY = "2"
IPHONE_DEVICE_FAMILY = "1"

# Phrases that must remain in COMPATIBLE_DEVICES.md while iPhone support is on HOLD.
REQUIRED_IPHONE_DEFERRAL_PHRASES = [
    "Deferred device families",
    "iPhone is not part of the first public release.",
]


def read_text(path: Path) -> str:
    try:
        return path.read_text(encoding="utf-8")
    except FileNotFoundError:
        return ""
    except UnicodeDecodeError:
        return path.read_text(encoding="utf-8", errors="ignore")


def app_config_device_families(project_text: str) -> dict[str, list[str]]:
    """Return {build_config_name: [device_family, ...]} for the app target.

    Uses the same chunking idiom as audit_device_surface_release_scope.py: split
    on the XCBuildConfiguration marker so each chunk is one build config, then
    keep only the app target configs (matched by the exact app bundle identifier,
    which — with its trailing ``;`` — excludes ``com.taption.appTests`` and
    ``com.taption.appUITests``).
    """
    families: dict[str, list[str]] = {}
    for chunk in project_text.split("isa = XCBuildConfiguration;"):
        if f"PRODUCT_BUNDLE_IDENTIFIER = {APP_BUNDLE_IDENTIFIER};" not in chunk:
            continue
        name_match = re.search(r"\bname\s*=\s*([A-Za-z0-9_]+)\s*;", chunk)
        if name_match is None:
            continue
        config_name = name_match.group(1)
        family_match = re.search(
            r'\bTARGETED_DEVICE_FAMILY\s*=\s*("?[0-9,\s]+"?)\s*;', chunk
        )
        if family_match is None:
            continue
        raw = family_match.group(1).strip().strip('"')
        family = sorted(part.strip() for part in raw.split(",") if part.strip())
        families[config_name] = family
    return families


def audit(repo_root: Path) -> dict[str, Any]:
    repo_root = repo_root.resolve()
    project_text = read_text(repo_root / PROJECT_PATH)
    compatible_devices_text = read_text(repo_root / COMPATIBLE_DEVICES_PATH)

    families = app_config_device_families(project_text)
    release_families = families.get("Release", [])
    debug_families = families.get("Debug", [])

    missing_deferral_phrases = sorted(
        phrase
        for phrase in REQUIRED_IPHONE_DEFERRAL_PHRASES
        if phrase not in compatible_devices_text
    )
    iphone_in_release = IPHONE_DEVICE_FAMILY in release_families

    gates = {
        "app_release_config_found": "Release" in families,
        "release_device_family_ipad_only": release_families == [IPAD_DEVICE_FAMILY],
        "compatible_devices_defers_iphone": not missing_deferral_phrases,
    }

    findings: list[dict[str, Any]] = []
    if not gates["app_release_config_found"]:
        findings.append(
            {
                "gate": "app_release_config_found",
                "path": str(PROJECT_PATH),
                "app_bundle_identifier": APP_BUNDLE_IDENTIFIER,
            }
        )
    if not gates["release_device_family_ipad_only"]:
        findings.append(
            {
                "gate": "release_device_family_ipad_only",
                "path": str(PROJECT_PATH),
                "release_device_families": release_families,
                "expected": [IPAD_DEVICE_FAMILY],
                "iphone_included_in_release": iphone_in_release,
            }
        )
    if missing_deferral_phrases:
        findings.append(
            {
                "gate": "compatible_devices_defers_iphone",
                "path": str(COMPATIBLE_DEVICES_PATH),
                "missing_phrases": missing_deferral_phrases,
            }
        )

    hold_intact = all(gates.values())
    status = "pass" if hold_intact else "fail"

    if hold_intact:
        report_line = (
            "PASS iPhone-support HOLD intact: Release TARGETED_DEVICE_FAMILY=2 "
            "(iPad-only), Debug={debug} allowed, COMPATIBLE_DEVICES.md still "
            "defers iPhone."
        ).format(debug=",".join(debug_families) or "unset")
    else:
        reasons: list[str] = []
        if not gates["app_release_config_found"]:
            reasons.append("app Release build config not found")
        if not gates["release_device_family_ipad_only"]:
            reasons.append(
                "Release device family is {actual} (expected 2; iPhone must stay out)".format(
                    actual=",".join(release_families) or "unset"
                )
            )
        if missing_deferral_phrases:
            reasons.append("COMPATIBLE_DEVICES.md no longer defers iPhone")
        report_line = "BLOCKED iPhone-support HOLD broken: " + "; ".join(reasons) + "."

    return {
        "status": status,
        "iphone_support_hold_intact": hold_intact,
        "gates": gates,
        "findings": findings,
        "facts": {
            "app_bundle_identifier": APP_BUNDLE_IDENTIFIER,
            "release_device_families": release_families,
            "debug_device_families": debug_families,
            "app_config_device_families": families,
            "iphone_included_in_release": iphone_in_release,
            "missing_iphone_deferral_phrases": missing_deferral_phrases,
        },
        "report_line": report_line,
        "notes": [
            "Debug may keep 1,2 for future-device test hooks; only the Release app target is locked.",
            "This is a source-surface HOLD guard, not an iPhone UI readiness proof.",
        ],
    }


def parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--repo-root", default=".", help="Taption repository root")
    parser.add_argument(
        "--require-pass",
        action="store_true",
        help="Explicitly require the iPhone-support HOLD to be intact (fail-closed).",
    )
    return parser.parse_args()


def main() -> int:
    args = parse_args()
    result = audit(Path(args.repo_root))
    print(json.dumps(result, indent=2, sort_keys=True))
    print(result["report_line"], file=sys.stderr)
    if args.require_pass:
        return 0 if result["status"] == "pass" and result["iphone_support_hold_intact"] else 5
    return 0 if result["status"] == "pass" else 5


if __name__ == "__main__":
    sys.exit(main())
