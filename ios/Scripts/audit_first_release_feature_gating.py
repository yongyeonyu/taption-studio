#!/usr/bin/env python3
"""Audit first-public-release feature gating boundaries."""

from __future__ import annotations

import argparse
import json
from pathlib import Path
import sys
from typing import Any


APP_ENVIRONMENT_PATH = Path("ios/Taption/Core/Common/Utilities/AppEnvironment.swift")
DEBUG_LAUNCH_ARGUMENTS_PATH = Path("ios/Taption/Core/Common/Utilities/DebugLaunchArguments.swift")
PRODUCT_SURFACE_POLICY_PATH = Path("ios/Taption/Core/Common/Monetization/ProductSurfaceGatingPolicy.swift")
MONETIZATION_STATE_PATH = Path("ios/Taption/Core/Common/Monetization/MonetizationState.swift")
CONTENT_VIEW_PATH = Path("ios/Taption/ContentView.swift")
BETA_DEVICE_TEST_RUNNER_PATH = Path("ios/Taption/test/BetaDeviceTestRunner.swift")
APP_STORE_COPY_PATH = Path("ios/Taption/Core/Common/AppStore/AppStoreProductPageCopy.swift")

DEPRECATED_RELEASE_CHANNEL_TOKENS = [
    "appStoreReceiptURL",
    "sandboxReceipt",
]

FORBIDDEN_PUBLIC_COPY_TOKENS = [
    "AdMob",
    "Beta",
    "Debug",
    "Remove Ads",
    "TestFlight",
]


def read_text(path: Path) -> str:
    try:
        return path.read_text(encoding="utf-8")
    except FileNotFoundError:
        return ""
    except UnicodeDecodeError:
        return path.read_text(encoding="utf-8", errors="ignore")


def has_all(text: str, tokens: list[str]) -> bool:
    return all(token in text for token in tokens)


def forbidden_hits(text: str, tokens: list[str]) -> list[str]:
    return sorted(token for token in tokens if token in text)


def audit(repo_root: Path) -> dict[str, Any]:
    repo_root = repo_root.resolve()
    app_environment_text = read_text(repo_root / APP_ENVIRONMENT_PATH)
    debug_launch_arguments_text = read_text(repo_root / DEBUG_LAUNCH_ARGUMENTS_PATH)
    product_surface_text = read_text(repo_root / PRODUCT_SURFACE_POLICY_PATH)
    monetization_state_text = read_text(repo_root / MONETIZATION_STATE_PATH)
    content_view_text = read_text(repo_root / CONTENT_VIEW_PATH)
    beta_runner_text = read_text(repo_root / BETA_DEVICE_TEST_RUNNER_PATH)
    app_store_copy_text = read_text(repo_root / APP_STORE_COPY_PATH)

    deprecated_release_channel_hits = forbidden_hits(
        app_environment_text,
        DEPRECATED_RELEASE_CHANNEL_TOKENS,
    )
    public_copy_internal_hits = forbidden_hits(
        app_store_copy_text,
        FORBIDDEN_PUBLIC_COPY_TOKENS,
    )

    gates = {
        "release_channel_uses_provisioning_profile_not_receipt": (
            not deprecated_release_channel_hits
            and has_all(
                app_environment_text,
                [
                    "case .release:",
                    "hasEmbeddedProvisioningProfile ? .internalBuild : .release",
                ],
            )
        ),
        "debug_launch_arguments_are_debug_only": has_all(
            debug_launch_arguments_text,
            [
                "#if DEBUG",
                'key: "AISS_APP_CHANNEL"',
                'key: "AISS_PRODUCT_SURFACE"',
                'key: "AISS_ACCESS_MODE"',
                "forcedAppChannel = nil",
                "forcedProductSurfaceMode = nil",
                "forcedAccessMode = nil",
                "#endif",
            ],
        ),
        "release_surface_for_non_internal_channel": has_all(
            product_surface_text,
            [
                "guard appEnvironment.isInternalBuild else",
                "return .release",
                "return forced",
                "return storedSurfaceMode",
            ],
        ),
        "internal_settings_require_explicit_admin_activation": has_all(
            app_environment_text,
            [
                "channel == .internalBuild && (Self.adminModeOverride ?? false)",
                "supportsInternalBuildControls",
            ],
        ) and has_all(
            product_surface_text,
            [
                "case .internalSettings:",
                "return isInternalBuild",
            ],
        ),
        "debug_premium_override_is_debug_only": has_all(
            monetization_state_text,
            [
                "#if DEBUG",
                'environment["AISS_DEBUG_PREMIUM_OVERRIDE"]',
                "#else",
                "return nil",
                "#endif",
            ],
        ),
        "beta_accessibility_overlay_is_debug_only": has_all(
            content_view_text,
            [
                "betaDeviceTestAccessibilityOverlay",
                "#if DEBUG",
                'accessibilityIdentifier("status.beta_device_test")',
                "#endif",
            ],
        ),
        "beta_device_test_requires_internal_channel": has_all(
            beta_runner_text,
            [
                "guard appEnvironment.channel == .internalBuild else",
                '"beta_device_test_rejected"',
                '"not_internal_channel"',
            ],
        ),
        "app_store_copy_has_no_internal_surface_terms": not public_copy_internal_hits,
    }

    findings: list[dict[str, Any]] = []
    if not gates["release_channel_uses_provisioning_profile_not_receipt"]:
        findings.append(
            {
                "gate": "release_channel_uses_provisioning_profile_not_receipt",
                "path": str(APP_ENVIRONMENT_PATH),
                "deprecated_tokens": deprecated_release_channel_hits,
            }
        )
    if not gates["debug_launch_arguments_are_debug_only"]:
        findings.append(
            {
                "gate": "debug_launch_arguments_are_debug_only",
                "path": str(DEBUG_LAUNCH_ARGUMENTS_PATH),
            }
        )
    if not gates["release_surface_for_non_internal_channel"]:
        findings.append(
            {
                "gate": "release_surface_for_non_internal_channel",
                "path": str(PRODUCT_SURFACE_POLICY_PATH),
            }
        )
    if not gates["internal_settings_require_explicit_admin_activation"]:
        findings.append(
            {
                "gate": "internal_settings_require_explicit_admin_activation",
                "paths": [str(APP_ENVIRONMENT_PATH), str(PRODUCT_SURFACE_POLICY_PATH)],
            }
        )
    if not gates["debug_premium_override_is_debug_only"]:
        findings.append(
            {
                "gate": "debug_premium_override_is_debug_only",
                "path": str(MONETIZATION_STATE_PATH),
            }
        )
    if not gates["beta_accessibility_overlay_is_debug_only"]:
        findings.append(
            {
                "gate": "beta_accessibility_overlay_is_debug_only",
                "path": str(CONTENT_VIEW_PATH),
            }
        )
    if not gates["beta_device_test_requires_internal_channel"]:
        findings.append(
            {
                "gate": "beta_device_test_requires_internal_channel",
                "path": str(BETA_DEVICE_TEST_RUNNER_PATH),
            }
        )
    if public_copy_internal_hits:
        findings.append(
            {
                "gate": "app_store_copy_has_no_internal_surface_terms",
                "path": str(APP_STORE_COPY_PATH),
                "tokens": public_copy_internal_hits,
            }
        )

    passed = all(gates.values())
    return {
        "status": "pass" if passed else "fail",
        "first_release_feature_gating_ready": passed,
        "gates": gates,
        "findings": findings,
        "facts": {
            "deprecated_release_channel_tokens": deprecated_release_channel_hits,
            "public_copy_internal_surface_tokens": public_copy_internal_hits,
        },
        "notes": [
            "This audit proves source gating boundaries only; it is not App Store account or real-device UI proof.",
            "Beta, debug, and automation harness code may exist in source, but release behavior must keep it non-public unless the explicit gates pass.",
        ],
    }


def parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--repo-root", default=".", help="Taption repository root")
    parser.add_argument(
        "--require-pass",
        action="store_true",
        help="Exit non-zero unless first-release feature gating passes.",
    )
    return parser.parse_args()


def main() -> int:
    args = parse_args()
    result = audit(Path(args.repo_root))
    print(json.dumps(result, indent=2, sort_keys=True))
    if args.require_pass and not result["first_release_feature_gating_ready"]:
        return 5
    return 0


if __name__ == "__main__":
    sys.exit(main())
