#!/usr/bin/env python3
"""Audit Taption's paid public no-ad release source surface."""

from __future__ import annotations

import argparse
import json
import plistlib
from pathlib import Path
import re
import sys
from typing import Any


FORBIDDEN_INFO_PLIST_KEYS = [
    "GADApplicationIdentifier",
    "NSUserTrackingUsageDescription",
    "SKAdNetworkItems",
    "TaptionHomeBannerAdUnitID",
    "TaptionSaveInterstitialAdUnitID",
    "TaptionRewardedExportAdUnitID",
]

FORBIDDEN_PROJECT_TOKENS = [
    "GoogleMobileAds",
    "GoogleUserMessagingPlatform",
    "swift-package-manager-google-mobile-ads",
    "swift-package-manager-google-user-messaging-platform",
]

REQUIRED_POLICY_LITERALS = {
    "isPaidUpfrontApp": True,
    "includesOnDeviceRecognition": True,
    "releaseAllowsAdSurfaces": False,
    "releaseAllowsRemoveAdsProductSurface": False,
    "releaseAllowsAdConsentSurfaces": False,
}

PUBLIC_COPY_PATHS = [
    Path("ios/Taption/Core/Common/AppStore/AppStoreProductPageCopy.swift"),
    Path("ios/Taption/Core/Common/Help/HelpContent.swift"),
    Path("ios/Taption/Core/Common/Help/HelpLanguage.swift"),
]

APP_STORE_COPY_PATH = Path("ios/Taption/Core/Common/AppStore/AppStoreProductPageCopy.swift")

FORBIDDEN_PUBLIC_COPY_LITERALS = [
    "Remove Ads",
]

OPEN_SOURCE_NOTICE_PATHS = [
    Path("ios/Taption/Core/Common/Help/HelpContent.swift"),
    Path("ios/Taption/Core/Common/Help/HelpLanguage.swift"),
    Path("ios/Taption/Core/Common/Help/HelpNoticeCatalog.swift"),
    Path("ios/Taption/UI/Release/Components/Help/HelpLegalDocumentViews.swift"),
    Path("Language/screens/help.json"),
    Path("ios/Taption/Resources/ThirdPartyNotices/Taption-Third-Party-Notice-Index.txt"),
]
OPEN_SOURCE_NOTICE_DIRECTORY = Path("ios/Taption/Resources/ThirdPartyNotices")

REQUIRED_OPEN_SOURCE_NOTICE_TOKENS = [
    "Open Source Notices",
    "libfvad",
    "dav1d",
    "libwebm",
    "libvpx",
    "Opus",
    "BSD 2-Clause",
    "BSD 3-Clause",
    "WebRTC audio processing",
    "Abseil",
    "RNNoise",
    # CC-BY-4.0 attribution for the optional Neural Speaker Model (owner
    # accepted 2026-08-05). Shipping the engine without these notices would
    # break the licence, so the gate now guards them.
    "FluidAudio",
    "Apache License 2.0",
    "CC BY 4.0",
    "patent notices",
    "WhisperKit",
    "Argmax OSS 1.0.0",
    "OpenAI Whisper",
    "first-party code",
]

OPEN_SOURCE_NOTICE_TOKEN_ALIASES = {
    "BSD 2-Clause": ("BSD 2-Clause", "BSD-2-Clause"),
    "BSD 3-Clause": ("BSD 3-Clause", "BSD-3-Clause"),
    "patent notices": ("patent notices", "PATENTS.txt", "Patent-Grant.txt"),
}

REQUIRED_APP_STORE_COPY_TOKENS = [
    "Paid upfront",
    "Data Not Collected",
    "iPad and iPhone",
    "on-device Auto Caption",
    "does not upload user media",
]

REQUIRED_APP_STORE_URL_NAMES = [
    "marketingURL",
    "supportURL",
    "privacyPolicyURL",
]

REQUIRED_RENDERED_URL_TOKENS = {
    "marketingURL": [
        "Taption",
        "Help",
        "Auto Caption",
        "iPad",
        "iPhone",
        "Open Source Notices",
        "dav1d",
        "libwebm",
        "libvpx",
        "Opus",
        "WebRTC audio processing",
        "Abseil",
        "RNNoise",
        "patent notices",
        "WhisperKit",
        "OpenAI Whisper",
        "first-party code",
    ],
    "supportURL": [
        "Taption",
        "Help",
        "Auto Caption",
        "iPad",
        "iPhone",
        "Open Source Notices",
        "dav1d",
        "libwebm",
        "libvpx",
        "Opus",
        "WebRTC audio processing",
        "Abseil",
        "RNNoise",
        "patent notices",
        "WhisperKit",
        "OpenAI Whisper",
        "first-party code",
    ],
    "privacyPolicyURL": ["Privacy", "Taption", "Data Not Collected"],
}

FORBIDDEN_RENDERED_URL_TOKENS = [
    "SwiftVLC",
    "libVLC",
    "Remove Ads",
    "banner ad",
    "interstitial ad",
    "rewarded ad",
]

URL_RENDER_BLOCKER_MARKERS = [
    "notion_page_not_found_or_permission",
    "page_not_found",
    "permission_denied",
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


def load_json(path: Path) -> Any:
    try:
        return json.loads(path.read_text(encoding="utf-8"))
    except (FileNotFoundError, json.JSONDecodeError, UnicodeDecodeError, OSError):
        return None


def parse_bool_literal(text: str, name: str) -> bool | None:
    pattern = rf"\bstatic\s+let\s+{re.escape(name)}\s*=\s*(true|false)\b"
    match = re.search(pattern, text)
    if match is None:
        return None
    return match.group(1) == "true"


def parse_string_literal(text: str, name: str) -> str | None:
    pattern = rf"\bstatic\s+let\s+{re.escape(name)}\s*=\s*\"([^\"]*)\""
    match = re.search(pattern, text)
    if match is None:
        return None
    return match.group(1)


def token_hits(text: str, tokens: list[str]) -> list[str]:
    return sorted(token for token in tokens if token in text)


def normalize_url_render_results(payload: Any) -> list[dict[str, Any]]:
    if isinstance(payload, list):
        return [item for item in payload if isinstance(item, dict)]
    if isinstance(payload, dict):
        results = payload.get("results")
        if isinstance(results, list):
            return [item for item in results if isinstance(item, dict)]
    return []


def validate_url_render_proof(
    source_urls: dict[str, str | None],
    proof_path: Path | None,
) -> dict[str, Any]:
    if proof_path is None:
        return {
            "status": "not_requested",
            "path": None,
            "failures": [],
            "results": [],
        }

    payload = load_json(proof_path)
    results = normalize_url_render_results(payload)
    result_by_name = {
        item.get("name"): item
        for item in results
        if isinstance(item.get("name"), str)
    }
    failures: list[dict[str, Any]] = []
    normalized_results: list[dict[str, Any]] = []

    for name, required_tokens in REQUIRED_RENDERED_URL_TOKENS.items():
        item = result_by_name.get(name)
        if item is None:
            failures.append({"name": name, "reason": "missing_render_result"})
            continue

        observed_url = item.get("url")
        source_url = source_urls.get(name)
        hit_pairs = item.get("requiredHits", [])
        rendered_text = " ".join(
            str(item.get(key, ""))
            for key in ("title", "sample", "renderedTextSample")
        )
        hit_tokens = {
            pair.get("token")
            for pair in hit_pairs
            if isinstance(pair, dict) and pair.get("hit") is True
        }
        missing_tokens = sorted(
            token
            for token in required_tokens
            if token not in hit_tokens and token not in rendered_text
        )
        blocker_markers = sorted(
            marker
            for marker in item.get("blockerMarkers", [])
            if marker in URL_RENDER_BLOCKER_MARKERS
        )
        reported_forbidden_hits = {
            str(token)
            for token in item.get("forbiddenHits", [])
            if isinstance(token, str)
        }
        forbidden_hits = sorted(
            token
            for token in FORBIDDEN_RENDERED_URL_TOKENS
            if token in rendered_text or token in reported_forbidden_hits
        )
        status = item.get("status")
        url_mismatch = (
            isinstance(source_url, str)
            and isinstance(observed_url, str)
            and observed_url != source_url
        )

        normalized_results.append(
            {
                "name": name,
                "status": status,
                "url": observed_url,
                "body_length": item.get("bodyLength"),
                "missing_tokens": missing_tokens,
                "blocker_markers": blocker_markers,
                "forbidden_hits": forbidden_hits,
                "url_mismatch": url_mismatch,
            }
        )
        if status == "fail" or missing_tokens or blocker_markers or forbidden_hits or url_mismatch:
            failures.append(
                {
                    "name": name,
                    "status": status,
                    "missing_tokens": missing_tokens,
                    "blocker_markers": blocker_markers,
                    "forbidden_hits": forbidden_hits,
                    "url_mismatch": url_mismatch,
                }
            )

    status = "pass" if payload is not None and not failures else "fail"
    return {
        "status": status,
        "path": str(proof_path),
        "failures": failures,
        "results": normalized_results,
    }


def audit(repo_root: Path, *, url_render_proof: Path | None = None) -> dict[str, Any]:
    repo_root = repo_root.resolve()
    info_plist_path = repo_root / "ios/Taption/Info.plist"
    project_path = repo_root / "ios/taption.xcodeproj/project.pbxproj"
    package_resolved_path = (
        repo_root
        / "ios/taption.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved"
    )
    policy_path = repo_root / "ios/Taption/Core/Common/Monetization/ProductManager.swift"

    info_plist = load_plist(info_plist_path)
    project_text = read_text(project_path)
    package_resolved_text = read_text(package_resolved_path)
    policy_text = read_text(policy_path)
    app_store_copy_text = read_text(repo_root / APP_STORE_COPY_PATH)

    present_info_keys = sorted(key for key in FORBIDDEN_INFO_PLIST_KEYS if key in info_plist)
    project_hits = token_hits(project_text, FORBIDDEN_PROJECT_TOKENS)
    package_resolved_hits = token_hits(package_resolved_text, FORBIDDEN_PROJECT_TOKENS)
    policy_values = {
        name: parse_bool_literal(policy_text, name)
        for name in REQUIRED_POLICY_LITERALS
    }
    policy_mismatches = sorted(
        name
        for name, expected in REQUIRED_POLICY_LITERALS.items()
        if policy_values.get(name) is not expected
    )
    public_copy_hits = {
        str(relative_path): token_hits(
            read_text(repo_root / relative_path),
            FORBIDDEN_PUBLIC_COPY_LITERALS,
        )
        for relative_path in PUBLIC_COPY_PATHS
    }
    public_copy_hits = {
        path: hits
        for path, hits in public_copy_hits.items()
        if hits
    }
    notice_directory = repo_root / OPEN_SOURCE_NOTICE_DIRECTORY
    notice_files = (
        sorted(path for path in notice_directory.iterdir() if path.is_file())
        if notice_directory.is_dir()
        else []
    )
    open_source_notice_text = "\n".join([
        *(read_text(repo_root / relative_path) for relative_path in OPEN_SOURCE_NOTICE_PATHS),
        *(read_text(path) for path in notice_files),
    ])
    missing_open_source_notice_tokens = sorted(
        token
        for token in REQUIRED_OPEN_SOURCE_NOTICE_TOKENS
        if not any(
            alias in open_source_notice_text
            for alias in OPEN_SOURCE_NOTICE_TOKEN_ALIASES.get(token, (token,))
        )
    )
    required_copy = list(REQUIRED_APP_STORE_COPY_TOKENS)
    if 'publicReleaseDeviceFamily = "iPad"' in app_store_copy_text:
        required_copy[required_copy.index("iPad and iPhone")] = "for iPad"
    missing_app_store_copy_tokens = sorted(
        token
        for token in required_copy
        if token not in app_store_copy_text
    )
    app_store_urls = {
        name: parse_string_literal(app_store_copy_text, name)
        for name in REQUIRED_APP_STORE_URL_NAMES
    }
    invalid_app_store_urls = sorted(
        name
        for name, value in app_store_urls.items()
        if not isinstance(value, str) or not value.startswith("https://")
    )
    privacy = app_store_urls.get("privacyPolicyURL") or ""
    if not privacy.endswith(("#privacy", "/privacy/", "/privacy")) and "privacyPolicyURL" not in invalid_app_store_urls:
        invalid_app_store_urls.append("privacyPolicyURL")
    resolved_url_render_proof = (
        None
        if url_render_proof is None
        else (url_render_proof if url_render_proof.is_absolute() else repo_root / url_render_proof)
    )
    url_render_result = validate_url_render_proof(app_store_urls, resolved_url_render_proof)

    gates = {
        "no_ad_info_plist_keys": not present_info_keys,
        "no_ad_package_target_links": not project_hits,
        "no_stale_ad_package_pins": not package_resolved_hits,
        "first_public_release_policy_locked": not policy_mismatches,
        "no_public_remove_ads_copy": not public_copy_hits,
        "open_source_notices_present": not missing_open_source_notice_tokens,
        "app_store_metadata_source_present": (
            not missing_app_store_copy_tokens and not invalid_app_store_urls
        ),
        "app_store_url_render_proof_passed": url_render_result["status"] != "fail",
    }
    findings: list[dict[str, Any]] = []
    if present_info_keys:
        findings.append(
            {
                "gate": "no_ad_info_plist_keys",
                "path": str(info_plist_path.relative_to(repo_root)),
                "present_keys": present_info_keys,
            }
        )
    if project_hits:
        findings.append(
            {
                "gate": "no_ad_package_target_links",
                "path": str(project_path.relative_to(repo_root)),
                "tokens": project_hits,
            }
        )
    if package_resolved_hits:
        findings.append(
            {
                "gate": "no_stale_ad_package_pins",
                "path": str(package_resolved_path.relative_to(repo_root)),
                "tokens": package_resolved_hits,
            }
        )
    if policy_mismatches:
        findings.append(
            {
                "gate": "first_public_release_policy_locked",
                "path": str(policy_path.relative_to(repo_root)),
                "expected": REQUIRED_POLICY_LITERALS,
                "observed": policy_values,
                "mismatches": policy_mismatches,
            }
        )
    if public_copy_hits:
        findings.append(
            {
                "gate": "no_public_remove_ads_copy",
                "hits": public_copy_hits,
            }
        )
    if missing_open_source_notice_tokens:
        findings.append(
            {
                "gate": "open_source_notices_present",
                "paths": [
                    *(str(path) for path in OPEN_SOURCE_NOTICE_PATHS),
                    *(str(path.relative_to(repo_root)) for path in notice_files),
                ],
                "missing_tokens": missing_open_source_notice_tokens,
            }
        )
    if missing_app_store_copy_tokens or invalid_app_store_urls:
        findings.append(
            {
                "gate": "app_store_metadata_source_present",
                "path": str(APP_STORE_COPY_PATH),
                "missing_tokens": missing_app_store_copy_tokens,
                "invalid_url_fields": invalid_app_store_urls,
            }
        )
    if url_render_result["status"] == "fail":
        findings.append(
            {
                "gate": "app_store_url_render_proof_passed",
                "proof_path": url_render_result["path"],
                "failures": url_render_result["failures"],
            }
        )

    passed = all(gates.values())
    return {
        "status": "pass" if passed else "fail",
        "paid_public_release_surface_ready": passed,
        "gates": gates,
        "findings": findings,
        "facts": {
            "info_plist": str(info_plist_path.relative_to(repo_root)),
            "project": str(project_path.relative_to(repo_root)),
            "package_resolved": str(package_resolved_path.relative_to(repo_root)),
            "policy": str(policy_path.relative_to(repo_root)),
            "present_forbidden_info_keys": present_info_keys,
            "project_forbidden_tokens": project_hits,
            "package_resolved_forbidden_tokens": package_resolved_hits,
            "policy_values": policy_values,
            "public_copy_forbidden_literal_hits": public_copy_hits,
            "missing_open_source_notice_tokens": missing_open_source_notice_tokens,
            "missing_app_store_copy_tokens": missing_app_store_copy_tokens,
            "app_store_urls": app_store_urls,
            "invalid_app_store_urls": invalid_app_store_urls,
            "app_store_url_render_proof": url_render_result,
        },
        "notes": [
            "This is a source-surface audit, not an App Store account or privacy-law decision.",
            "Future ad-supported releases must re-add SDK links, plist metadata, privacy copy, and review proof in one explicit batch.",
        ],
    }


def parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--repo-root", default=".", help="Taption repository root")
    parser.add_argument(
        "--require-pass",
        action="store_true",
        help="Exit non-zero unless the paid public no-ad source surface passes.",
    )
    parser.add_argument(
        "--url-render-proof",
        help="Optional browser-rendered App Store URL proof JSON to include in the release gate.",
    )
    return parser.parse_args()


def main() -> int:
    args = parse_args()
    result = audit(
        Path(args.repo_root),
        url_render_proof=Path(args.url_render_proof) if args.url_render_proof else None,
    )
    print(json.dumps(result, indent=2, sort_keys=True))
    if args.require_pass and not result["paid_public_release_surface_ready"]:
        return 5
    return 0


if __name__ == "__main__":
    sys.exit(main())
