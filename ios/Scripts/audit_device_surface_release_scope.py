#!/usr/bin/env python3
"""Audit Taption's current public device-surface release scope."""

from __future__ import annotations

import argparse
import json
import plistlib
from pathlib import Path
import re
import sys
from typing import Any


PROJECT_PATH = Path("ios/taption.xcodeproj/project.pbxproj")
INFO_PLIST_PATH = Path("ios/Taption/Info.plist")
COMPATIBLE_DEVICES_PATH = Path("docs/project_reference/COMPATIBLE_DEVICES.md")
APP_STORE_COPY_PATH = Path("ios/Taption/Core/Common/AppStore/AppStoreProductPageCopy.swift")

REQUIRED_IPAD_ORIENTATIONS = {
    "UIInterfaceOrientationLandscapeLeft",
    "UIInterfaceOrientationLandscapeRight",
    "UIInterfaceOrientationPortrait",
}

FORBIDDEN_IPAD_ORIENTATIONS = {
    "UIInterfaceOrientationPortraitUpsideDown",
}

REQUIRED_COMPATIBLE_DEVICE_PHRASES = [
    "Device families: `iPad`",
    "Public release scope: `iPad landscape + iPad portrait integrated edit mode`",
    "Next device roadmap: `iPhone support`",
    "iPhone is not part of the first public release.",
]


def read_text(path: Path) -> str:
    try:
        return path.read_text(encoding="utf-8")
    except FileNotFoundError:
        return ""
    except UnicodeDecodeError:
        return path.read_text(encoding="utf-8", errors="ignore")


def load_plist(path: Path) -> dict[str, Any]:
    try:
        with path.open("rb") as handle:
            payload = plistlib.load(handle)
    except (FileNotFoundError, plistlib.InvalidFileException, OSError):
        return {}
    return payload if isinstance(payload, dict) else {}


def release_app_targeted_device_families(project_text: str) -> list[str]:
    values: list[str] = []
    for chunk in project_text.split("isa = XCBuildConfiguration;"):
        if "PRODUCT_BUNDLE_IDENTIFIER = com.taption.app;" not in chunk:
            continue
        if not re.search(r"\bname\s*=\s*Release\s*;", chunk):
            continue
        match = re.search(r"\bTARGETED_DEVICE_FAMILY\s*=\s*(\"?[0-9,]+\"?)\s*;", chunk)
        if match is not None:
            values.append(match.group(1).strip('"'))
    return sorted(values)


def audit(repo_root: Path) -> dict[str, Any]:
    repo_root = repo_root.resolve()
    project_text = read_text(repo_root / PROJECT_PATH)
    info_plist = load_plist(repo_root / INFO_PLIST_PATH)
    compatible_devices_text = read_text(repo_root / COMPATIBLE_DEVICES_PATH)
    app_store_copy_text = read_text(repo_root / APP_STORE_COPY_PATH)

    release_device_families = release_app_targeted_device_families(project_text)
    ipad_orientations = set(info_plist.get("UISupportedInterfaceOrientations~ipad") or [])
    missing_ipad_orientations = sorted(REQUIRED_IPAD_ORIENTATIONS - ipad_orientations)
    forbidden_ipad_orientations = sorted(FORBIDDEN_IPAD_ORIENTATIONS & ipad_orientations)
    missing_compatible_device_phrases = sorted(
        phrase
        for phrase in REQUIRED_COMPATIBLE_DEVICE_PHRASES
        if phrase not in compatible_devices_text
    )

    gates = {
        "release_target_is_ipad_only": release_device_families == ["2"],
        "ipad_landscape_and_portrait_integrated_orientation": (
            not missing_ipad_orientations and not forbidden_ipad_orientations
        ),
        "compatible_devices_defer_iphone": not missing_compatible_device_phrases,
        "app_store_copy_does_not_market_iphone": (
            "iPhone support" not in app_store_copy_text
            and "optimized for iPad" in app_store_copy_text
            and "Public release scope is iPad only" in app_store_copy_text
        ),
    }

    findings: list[dict[str, Any]] = []
    if not gates["release_target_is_ipad_only"]:
        findings.append(
            {
                "gate": "release_target_is_ipad_only",
                "path": str(PROJECT_PATH),
                "release_device_families": release_device_families,
                "expected": ["2"],
            }
        )
    if not gates["ipad_landscape_and_portrait_integrated_orientation"]:
        findings.append(
            {
                "gate": "ipad_landscape_and_portrait_integrated_orientation",
                "path": str(INFO_PLIST_PATH),
                "missing_orientations": missing_ipad_orientations,
                "forbidden_orientations": forbidden_ipad_orientations,
            }
        )
    if missing_compatible_device_phrases:
        findings.append(
            {
                "gate": "compatible_devices_defer_iphone",
                "path": str(COMPATIBLE_DEVICES_PATH),
                "missing_phrases": missing_compatible_device_phrases,
            }
        )
    if not gates["app_store_copy_does_not_market_iphone"]:
        findings.append(
            {
                "gate": "app_store_copy_does_not_market_iphone",
                "path": str(APP_STORE_COPY_PATH),
            }
        )

    passed = all(gates.values())
    return {
        "status": "pass" if passed else "fail",
        "device_surface_release_scope_ready": passed,
        "gates": gates,
        "findings": findings,
        "facts": {
            "release_device_families": release_device_families,
            "ipad_orientations": sorted(ipad_orientations),
            "missing_ipad_orientations": missing_ipad_orientations,
            "forbidden_ipad_orientations": forbidden_ipad_orientations,
            "missing_compatible_device_phrases": missing_compatible_device_phrases,
        },
        "notes": [
            "Debug can keep future-device test hooks, but the Release app target stays iPad-only.",
            "This is a source-surface audit, not an iPhone UI readiness proof.",
        ],
    }


def parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--repo-root", default=".", help="Taption repository root")
    parser.add_argument(
        "--require-pass",
        action="store_true",
        help="Exit non-zero unless the public device-surface source scope passes.",
    )
    return parser.parse_args()


def main() -> int:
    args = parse_args()
    result = audit(Path(args.repo_root))
    print(json.dumps(result, indent=2, sort_keys=True))
    if args.require_pass and not result["device_surface_release_scope_ready"]:
        return 5
    return 0


if __name__ == "__main__":
    sys.exit(main())
