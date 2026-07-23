#!/usr/bin/env python3
"""Write the local App Store Text submission packet from Taption source copy."""

from __future__ import annotations

import argparse
import hashlib
import json
from pathlib import Path
import re
import struct
import sys
from typing import Any


COPY_SOURCE = Path("ios/Taption/Core/Common/AppStore/AppStoreProductPageCopy.swift")
DEFAULT_ACCOUNT_PROBE = Path("docs/validation_evidence/app_store_connect_account_probe_20260703.json")
DEFAULT_OUTPUT = Path("docs/validation_evidence/app_store_text_submission_packet_20260712.json")
DEFAULT_SCREENSHOT_ROOT = Path("ios/Reports/AppStoreScreenshots")
PROJECT_FILE = Path("ios/taption.xcodeproj/project.pbxproj")

STRING_FIELDS = [
    "displayName",
    "bundleIdentifier",
    "sku",
    "publicReleaseDeviceFamily",
    "publicReleaseOrientation",
    "primaryCategory",
    "ageRating",
    "priceTier",
    "inAppPurchase",
    "privacyLabel",
    "marketingURL",
    "supportURL",
    "privacyPolicyURL",
    "appName",
    "subtitle",
    "promotionalText",
    "keywords",
]

LIMIT_FIELDS = {
    "appName": "app_name",
    "subtitle": "subtitle",
    "promotionalText": "promotional_text",
    "keywords": "keywords",
    "description": "description",
}

REQUIRED_DESCRIPTION_TOKENS = [
    "SRT",
    "iPad",
    "portrait integrated edit mode",
    "on-device Auto Caption",
    "paid upfront app",
    "does not show banner",
    "on device",
]

REQUIRED_REVIEW_NOTE_TOKENS = [
    "iPad only",
    "paid upfront",
    "suppresses banner",
    "local ML resource files",
    "not executable code",
    "does not upload user media",
]

REQUIRED_SCREENSHOT_DIMENSIONS = (2732, 2048)


def read_text(path: Path) -> str:
    return path.read_text(encoding="utf-8")


def load_json(path: Path) -> dict[str, Any]:
    try:
        payload = json.loads(path.read_text(encoding="utf-8"))
    except FileNotFoundError:
        return {}
    if not isinstance(payload, dict):
        return {}
    return payload


def sha256(path: Path) -> str:
    return hashlib.sha256(path.read_bytes()).hexdigest()


def current_project_target(repo_root: Path) -> tuple[str, str]:
    project_path = repo_root / PROJECT_FILE
    project_text = read_text(project_path) if project_path.is_file() else ""
    values: dict[str, str] = {}
    for name in ("MARKETING_VERSION", "CURRENT_PROJECT_VERSION"):
        matches = {
            match.group(1).strip().strip('"')
            for match in re.finditer(rf"\b{re.escape(name)}\s*=\s*([^;]+);", project_text)
        }
        values[name] = next(iter(matches)) if len(matches) == 1 else ""
    return values["MARKETING_VERSION"], values["CURRENT_PROJECT_VERSION"]


def parse_string_literal(text: str, name: str) -> str:
    pattern = rf"\bstatic\s+let\s+{re.escape(name)}\s*=\s*\"([^\"]*)\""
    match = re.search(pattern, text)
    if match is None:
        raise ValueError(f"Missing string literal: {name}")
    return match.group(1)


def parse_int_literal(text: str, name: str) -> int:
    pattern = rf"\bstatic\s+let\s+{re.escape(name)}\s*=\s*(\d+)\b"
    match = re.search(pattern, text)
    if match is None:
        raise ValueError(f"Missing integer literal: {name}")
    return int(match.group(1))


def parse_triple_string(text: str, name: str) -> str:
    pattern = rf"\bstatic\s+let\s+{re.escape(name)}\s*=\s*\"\"\"\n(.*?)\n\"\"\""
    match = re.search(pattern, text, re.S)
    if match is None:
        raise ValueError(f"Missing triple string literal: {name}")
    return match.group(1)


def parse_string_array(text: str, name: str) -> list[str]:
    pattern = rf"\bstatic\s+let\s+{re.escape(name)}\s*=\s*\[(.*?)\n\s*\]"
    match = re.search(pattern, text, re.S)
    if match is None:
        raise ValueError(f"Missing string array literal: {name}")
    body = match.group(1)
    values = re.findall(r'"([^"]*)"', body)
    if not values:
        raise ValueError(f"Empty string array literal: {name}")
    return values


def screenshot_entries(screenshot_dir: Path) -> list[dict[str, Any]]:
    if not screenshot_dir.exists():
        return []
    entries: list[dict[str, Any]] = []
    for path in sorted(screenshot_dir.iterdir()):
        if path.suffix.lower() not in {".png", ".jpg", ".jpeg"}:
            continue
        width: int | None = None
        height: int | None = None
        if path.suffix.lower() == ".png":
            header = path.read_bytes()[:24]
            if len(header) == 24 and header[:8] == b"\x89PNG\r\n\x1a\n":
                width, height = struct.unpack(">II", header[16:24])
        entries.append({
            "path": str(path),
            "byte_count": path.stat().st_size,
            "sha256": sha256(path),
            "pixel_width": width,
            "pixel_height": height,
        })
    return entries


def make_packet(
    repo_root: Path,
    account_probe_path: Path,
    screenshot_dir: Path,
    target_version: str | None = None,
    target_build: str | None = None,
) -> dict[str, Any]:
    source_path = repo_root / COPY_SOURCE
    source_text = read_text(source_path)
    account_probe = load_json(account_probe_path)

    strings = {
        name: parse_string_literal(source_text, name)
        for name in STRING_FIELDS
        if name != "appName"
    }
    strings["appName"] = strings["displayName"]
    limits = {
        "app_name": parse_int_literal(source_text, "appName"),
        "subtitle": parse_int_literal(source_text, "subtitle"),
        "promotional_text": parse_int_literal(source_text, "promotionalText"),
        "keywords": parse_int_literal(source_text, "keywords"),
        "description": parse_int_literal(source_text, "description"),
    }
    description = parse_triple_string(source_text, "description")
    review_notes = parse_string_array(source_text, "reviewNotes")
    screenshot_captions = parse_string_array(source_text, "screenshotCaptions")
    screenshots = screenshot_entries(screenshot_dir)

    field_lengths = {
        "app_name": len(strings["appName"]),
        "subtitle": len(strings["subtitle"]),
        "promotional_text": len(strings["promotionalText"]),
        "keywords": len(strings["keywords"]),
        "description": len(description),
    }
    budget_violations = [
        field for field, limit in limits.items()
        if field_lengths[field] > limit
    ]
    missing_description_tokens = [
        token for token in REQUIRED_DESCRIPTION_TOKENS
        if token not in description
    ]
    review_text = " ".join(review_notes)
    missing_review_note_tokens = [
        token for token in REQUIRED_REVIEW_NOTE_TOKENS
        if token not in review_text
    ]
    forbidden_public_claims = [
        token for token in ["iPhone", "Remove Ads", "ad-supported"]
        if token in description or token in review_text
    ]
    screenshot_files_present = len(screenshots) >= len(screenshot_captions)
    screenshot_dimensions_valid = screenshot_files_present and all(
        (entry.get("pixel_width"), entry.get("pixel_height"))
        == REQUIRED_SCREENSHOT_DIMENSIONS
        for entry in screenshots
    )
    ready_for_text_entry = (
        not budget_violations
        and not missing_description_tokens
        and not missing_review_note_tokens
        and not forbidden_public_claims
    )
    ready_for_account_entry = (
        ready_for_text_entry
        and screenshot_files_present
        and screenshot_dimensions_valid
    )

    probe_version = str(account_probe.get("version") or "")
    probe_build = str(account_probe.get("build") or "")
    project_version, project_build = current_project_target(repo_root)
    if target_version and target_build:
        version = target_version
        build = target_build
        target_source = "explicit"
    elif project_version and project_build:
        version = project_version
        build = project_build
        target_source = "xcode_project"
    else:
        version = probe_version or None
        build = probe_build or None
        target_source = "account_probe_fallback"
    account_probe_matches_target = bool(
        version and build and version == probe_version and build == probe_build
    )

    account_side_fields = account_probe.get("account_side_fields")
    if not isinstance(account_side_fields, dict):
        account_side_fields = {}
    if not account_probe_matches_target:
        account_side_fields = {}

    return {
        "schema": "taption.app_store_text_submission_packet.v1",
        "generated_by": "ios/Scripts/write_app_store_text_submission_packet.py",
        "source_path": str(COPY_SOURCE),
        "source_sha256": sha256(source_path),
        "account_probe_path": str(account_probe_path),
        "version": version,
        "build": build,
        "target_source": target_source,
        "delivery_uuid": (
            account_probe.get("delivery_uuid") if account_probe_matches_target else None
        ),
        "account_probe_matches_target": account_probe_matches_target,
        "ready_for_text_entry": ready_for_text_entry,
        "ready_for_account_entry": ready_for_account_entry,
        "account_side_closeout_ready": False,
        "budget_violations": budget_violations,
        "missing_description_tokens": missing_description_tokens,
        "missing_review_note_tokens": missing_review_note_tokens,
        "forbidden_public_claims": forbidden_public_claims,
        "bundle_id": strings["bundleIdentifier"],
        "sku": strings["sku"],
        "metadata": {
            "app_name": strings["appName"],
            "subtitle": strings["subtitle"],
            "promotional_text": strings["promotionalText"],
            "keywords": strings["keywords"],
            "description": description,
            "primary_category": strings["primaryCategory"],
            "age_rating": strings["ageRating"],
            "marketing_url": strings["marketingURL"],
            "support_url": strings["supportURL"],
            "privacy_policy_url": strings["privacyPolicyURL"],
        },
        "pricing_privacy": {
            "price_tier": strings["priceTier"],
            "in_app_purchase": strings["inAppPurchase"],
            "privacy_label": strings["privacyLabel"],
            "public_release_device_family": strings["publicReleaseDeviceFamily"],
            "public_release_orientation": strings["publicReleaseOrientation"],
        },
        "review_notes": review_notes,
        "screenshots": {
            "directory": str(screenshot_dir),
            "caption_count": len(screenshot_captions),
            "captions": screenshot_captions,
            "screenshot_count": len(screenshots),
            "files": screenshots,
        },
        "limits": limits,
        "field_lengths": field_lengths,
        "account_ui_checklist": [
            "Create App Store Text for the listed version before metadata upload.",
            "Paste app name, subtitle, promotional text, keywords, description, URLs, category, and age rating from this packet.",
            "Set pricing to paid upfront and verify no first-release in-app purchase.",
            "Set privacy answers to Data Not Collected only if the account UI matches the documented no-upload behavior.",
            "Upload and visually verify screenshots before marking screenshots_verified true.",
            "Paste review notes and verify reviewer-facing Auto Caption/privacy/ad-surface wording.",
        ],
        "account_side_fields_from_probe": account_side_fields,
        "proof": {
            "metadata_packet_present": True,
            "budget_violations": budget_violations,
            "missing_description_tokens": missing_description_tokens,
            "missing_review_note_tokens": missing_review_note_tokens,
            "forbidden_public_claims": forbidden_public_claims,
            "screenshot_files_present": screenshot_files_present,
            "screenshot_dimensions_valid": screenshot_dimensions_valid,
            "required_screenshot_dimensions": list(REQUIRED_SCREENSHOT_DIMENSIONS),
            "ready_for_text_entry": ready_for_text_entry,
            "ready_for_account_entry": ready_for_account_entry,
            "account_side_closeout_ready": False,
        },
        "proof_boundary": [
            "This packet prepares local App Store Text/account-entry content.",
            "It does not prove App Store Connect version text exists.",
            "It does not prove account-side metadata, privacy answers, screenshots, review notes, or pricing were saved.",
            "A historical account probe is not carried forward when its version/build differs from this packet target.",
        ],
    }


def parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--repo-root", default=".", help="Taption repository root")
    parser.add_argument("--account-probe", default=str(DEFAULT_ACCOUNT_PROBE))
    parser.add_argument("--screenshot-dir")
    parser.add_argument("--output", default=str(DEFAULT_OUTPUT))
    parser.add_argument("--target-version")
    parser.add_argument("--target-build")
    parser.add_argument("--require-ready", action="store_true")
    return parser.parse_args()


def main() -> int:
    args = parse_args()
    if bool(args.target_version) != bool(args.target_build):
        raise SystemExit("--target-version and --target-build must be provided together")
    repo_root = Path(args.repo_root).resolve()
    account_probe_path = Path(args.account_probe)
    if not account_probe_path.is_absolute():
        account_probe_path = repo_root / account_probe_path
    if args.screenshot_dir:
        screenshot_dir = Path(args.screenshot_dir)
        if not screenshot_dir.is_absolute():
            screenshot_dir = repo_root / screenshot_dir
    else:
        project_version, _ = current_project_target(repo_root)
        account_probe = load_json(account_probe_path)
        resolved_version = (
            args.target_version
            or project_version
            or str(account_probe.get("version") or "unknown")
        )
        screenshot_dir = (
            repo_root / DEFAULT_SCREENSHOT_ROOT / f"app_store_submission_v{resolved_version}"
        )
    output = Path(args.output)
    if not output.is_absolute():
        output = repo_root / output

    packet = make_packet(
        repo_root,
        account_probe_path,
        screenshot_dir,
        target_version=args.target_version,
        target_build=args.target_build,
    )
    output.parent.mkdir(parents=True, exist_ok=True)
    output.write_text(json.dumps(packet, indent=2, sort_keys=True) + "\n", encoding="utf-8")
    print(f"wrote={output}")
    print(f"ready_for_account_entry={packet['proof']['ready_for_account_entry']}")
    if args.require_ready and packet["proof"]["ready_for_account_entry"] is not True:
        return 5
    return 0


if __name__ == "__main__":
    sys.exit(main())
