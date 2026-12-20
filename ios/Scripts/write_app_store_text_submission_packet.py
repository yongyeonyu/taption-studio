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
DEFAULT_ACCOUNT_PROBE = Path("ios/Reports/ValidationEvidence/app_store_connect_account_probe_20260703.json")
DEFAULT_OUTPUT = Path("ios/Reports/ValidationEvidence/app_store_text_submission_packet_20260712.json")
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
    "iPad and iPhone",
    "integrated edit mode",
    "on-device Auto Caption",
    "paid upfront app",
    "no ads",
    "on device",
]

REQUIRED_REVIEW_NOTE_TOKENS = [
    "iPad and iPhone",
    "paid upfront",
    "no in-app purchases",
    "local ML resource files",
    "not executable code",
    "does not upload user media",
]

MAX_SCREENSHOTS_PER_FAMILY = 10
ACCEPTED_SCREENSHOT_DIMENSIONS = {
    "ipad": {
        (2752, 2064),
        (2064, 2752),
        (2732, 2048),
        (2048, 2732),
    },
    "iphone": {
        (2736, 1260),
        (1260, 2736),
        (2796, 1290),
        (1290, 2796),
        (2868, 1320),
        (1320, 2868),
    },
}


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


def png_metadata(path: Path) -> tuple[int | None, int | None, bool | None]:
    payload = path.read_bytes()
    if len(payload) < 26 or payload[:8] != b"\x89PNG\r\n\x1a\n":
        return None, None, None
    width, height = struct.unpack(">II", payload[16:24])
    color_type = payload[25]
    has_alpha = color_type in {4, 6}
    offset = 8
    while offset + 12 <= len(payload):
        chunk_length = struct.unpack(">I", payload[offset:offset + 4])[0]
        chunk_type = payload[offset + 4:offset + 8]
        if chunk_type == b"tRNS":
            has_alpha = True
        offset += 12 + chunk_length
        if chunk_type == b"IEND":
            break
    return width, height, has_alpha


def jpeg_dimensions(path: Path) -> tuple[int | None, int | None]:
    payload = path.read_bytes()
    if len(payload) < 4 or payload[:2] != b"\xff\xd8":
        return None, None
    start_of_frame_markers = {
        0xC0, 0xC1, 0xC2, 0xC3,
        0xC5, 0xC6, 0xC7,
        0xC9, 0xCA, 0xCB,
        0xCD, 0xCE, 0xCF,
    }
    offset = 2
    while offset + 4 <= len(payload):
        if payload[offset] != 0xFF:
            offset += 1
            continue
        while offset < len(payload) and payload[offset] == 0xFF:
            offset += 1
        if offset >= len(payload):
            break
        marker = payload[offset]
        offset += 1
        if marker in {0x01, *range(0xD0, 0xD9)}:
            continue
        if offset + 2 > len(payload):
            break
        segment_length = struct.unpack(">H", payload[offset:offset + 2])[0]
        if segment_length < 2 or offset + segment_length > len(payload):
            break
        if marker in start_of_frame_markers and segment_length >= 7:
            height, width = struct.unpack(">HH", payload[offset + 3:offset + 7])
            return width, height
        offset += segment_length
    return None, None


def screenshot_entries(screenshot_dir: Path) -> list[dict[str, Any]]:
    if not screenshot_dir.exists():
        return []
    entries: list[dict[str, Any]] = []
    for path in sorted(screenshot_dir.iterdir()):
        if path.suffix.lower() not in {".png", ".jpg", ".jpeg"}:
            continue
        width: int | None
        height: int | None
        has_alpha: bool | None
        if path.suffix.lower() == ".png":
            width, height, has_alpha = png_metadata(path)
            image_format = "png"
        else:
            width, height = jpeg_dimensions(path)
            has_alpha = False if width is not None and height is not None else None
            image_format = "jpeg"
        entries.append({
            "path": str(path),
            "byte_count": path.stat().st_size,
            "sha256": sha256(path),
            "pixel_width": width,
            "pixel_height": height,
            "format": image_format,
            "has_alpha": has_alpha,
        })
    return entries


def screenshot_family_packet(
    family: str,
    screenshot_dir: Path,
    required_count: int,
) -> dict[str, Any]:
    entries = screenshot_entries(screenshot_dir)
    accepted_dimensions = ACCEPTED_SCREENSHOT_DIMENSIONS[family]
    count_valid = required_count <= len(entries) <= MAX_SCREENSHOTS_PER_FAMILY
    dimensions_valid = bool(entries) and all(
        (entry.get("pixel_width"), entry.get("pixel_height")) in accepted_dimensions
        for entry in entries
    )
    alpha_absent = bool(entries) and all(
        entry.get("has_alpha") is False
        for entry in entries
    )
    return {
        "directory": str(screenshot_dir),
        "screenshot_count": len(entries),
        "required_count": required_count,
        "maximum_count": MAX_SCREENSHOTS_PER_FAMILY,
        "accepted_dimensions": [
            list(dimensions)
            for dimensions in sorted(accepted_dimensions)
        ],
        "files": entries,
        "count_valid": count_valid,
        "dimensions_valid": dimensions_valid,
        "alpha_absent": alpha_absent,
        "ready": count_valid and dimensions_valid and alpha_absent,
    }


def make_packet(
    repo_root: Path,
    account_probe_path: Path,
    ipad_screenshot_dir: Path,
    iphone_screenshot_dir: Path,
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
    screenshot_families = {
        "ipad": screenshot_family_packet(
            "ipad",
            ipad_screenshot_dir,
            len(screenshot_captions),
        ),
        "iphone": screenshot_family_packet(
            "iphone",
            iphone_screenshot_dir,
            len(screenshot_captions),
        ),
    }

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
    ipad_only = 'publicReleaseDeviceFamily = "iPad"' in source_text
    def scoped_tokens(tokens: list[str]) -> list[str]:
        return ["for iPad" if ipad_only and t == "iPad and iPhone" else t for t in tokens]

    missing_description_tokens = [
        token for token in scoped_tokens(REQUIRED_DESCRIPTION_TOKENS)
        if token not in description
    ]
    review_text = " ".join(review_notes)
    missing_review_note_tokens = [
        token for token in scoped_tokens(REQUIRED_REVIEW_NOTE_TOKENS)
        if token not in review_text
    ]
    forbidden_public_claims = [
        token for token in ["Remove Ads", "ad-supported"]
        if token in description or token in review_text
    ]
    screenshot_files_present = all(
        family["count_valid"]
        for family in screenshot_families.values()
    )
    screenshot_dimensions_valid = all(
        family["dimensions_valid"]
        for family in screenshot_families.values()
    )
    screenshot_alpha_absent = all(
        family["alpha_absent"]
        for family in screenshot_families.values()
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
        and screenshot_alpha_absent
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
        "schema": "taption.app_store_text_submission_packet.v2",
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
            "caption_count": len(screenshot_captions),
            "captions": screenshot_captions,
            "families": screenshot_families,
        },
        "limits": limits,
        "field_lengths": field_lengths,
        "account_ui_checklist": [
            "Create App Store Text for the listed version before metadata upload.",
            "Paste app name, subtitle, promotional text, keywords, description, URLs, category, and age rating from this packet.",
            "Set pricing to paid upfront and verify no first-release in-app purchase.",
            "Set privacy answers to Data Not Collected only if the account UI matches the documented no-upload behavior.",
            "Upload and visually verify both iPad and iPhone screenshot families before marking screenshots_verified true.",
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
            "screenshot_alpha_absent": screenshot_alpha_absent,
            "required_screenshot_families": sorted(screenshot_families),
            "accepted_screenshot_dimensions": {
                family: packet["accepted_dimensions"]
                for family, packet in screenshot_families.items()
            },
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
    parser.add_argument(
        "--screenshot-dir",
        help="Root containing ipad/ and iphone/ screenshot directories",
    )
    parser.add_argument("--ipad-screenshot-dir")
    parser.add_argument("--iphone-screenshot-dir")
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
    project_version, _ = current_project_target(repo_root)
    account_probe = load_json(account_probe_path)
    resolved_version = (
        args.target_version
        or project_version
        or str(account_probe.get("version") or "unknown")
    )
    screenshot_root = (
        Path(args.screenshot_dir)
        if args.screenshot_dir
        else DEFAULT_SCREENSHOT_ROOT / f"app_store_submission_v{resolved_version}"
    )
    if not screenshot_root.is_absolute():
        screenshot_root = repo_root / screenshot_root

    def resolved_family_dir(explicit_value: str | None, family: str) -> Path:
        if explicit_value:
            path = Path(explicit_value)
            return path if path.is_absolute() else repo_root / path
        return screenshot_root / family

    ipad_screenshot_dir = resolved_family_dir(args.ipad_screenshot_dir, "ipad")
    iphone_screenshot_dir = resolved_family_dir(args.iphone_screenshot_dir, "iphone")
    output = Path(args.output)
    if not output.is_absolute():
        output = repo_root / output

    packet = make_packet(
        repo_root,
        account_probe_path,
        ipad_screenshot_dir,
        iphone_screenshot_dir,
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
