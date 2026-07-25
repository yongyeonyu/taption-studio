#!/usr/bin/env python3

from __future__ import annotations

import json
from pathlib import Path
import subprocess
import sys
import tempfile
import textwrap
import unittest


REPO_ROOT = Path(__file__).resolve().parents[2]
SCRIPT = REPO_ROOT / "ios/Scripts/audit_first_release_feature_gating.py"


def run_audit_for_repo(repo_root: Path, *extra_args: str) -> subprocess.CompletedProcess[str]:
    return subprocess.run(
        [sys.executable, str(SCRIPT), "--repo-root", str(repo_root), *extra_args],
        check=False,
        text=True,
        stdout=subprocess.PIPE,
        stderr=subprocess.PIPE,
    )


class FirstReleaseFeatureGatingAuditTests(unittest.TestCase):
    def write_fixture_repo(
        self,
        root: Path,
        *,
        app_environment_text: str | None = None,
        debug_launch_arguments_text: str | None = None,
        product_surface_text: str | None = None,
        content_view_text: str | None = None,
        beta_runner_text: str | None = None,
        app_store_copy_text: str | None = None,
    ) -> None:
        self.write_file(
            root,
            "ios/Taption/Core/Common/Utilities/AppEnvironment.swift",
            app_environment_text or self.default_app_environment_text(),
        )
        self.write_file(
            root,
            "ios/Taption/Core/Common/Utilities/DebugLaunchArguments.swift",
            debug_launch_arguments_text or self.default_debug_launch_arguments_text(),
        )
        self.write_file(
            root,
            "ios/Taption/Core/Common/Monetization/ProductManager.swift",
            product_surface_text or self.default_product_surface_text(),
        )
        self.write_file(
            root,
            "ios/Taption/ContentView.swift",
            content_view_text or self.default_content_view_text(),
        )
        self.write_file(
            root,
            "ios/Taption/test/BetaDeviceTestRunner.swift",
            beta_runner_text or self.default_beta_runner_text(),
        )
        self.write_file(
            root,
            "ios/Taption/Core/Common/AppStore/AppStoreProductPageCopy.swift",
            app_store_copy_text or self.default_app_store_copy_text(),
        )

    @staticmethod
    def write_file(root: Path, relative_path: str, text: str) -> None:
        path = root / relative_path
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(text, encoding="utf-8")

    @staticmethod
    def default_app_environment_text() -> str:
        return textwrap.dedent(
            """\
            enum AppBuildConfiguration { case debug; case release }
            struct AppEnvironment {
                static var adminModeOverride: Bool?
                let channel: AppChannel
                static func resolvedChannel(
                    forcedAppChannel: AppChannel?,
                    hasEmbeddedProvisioningProfile: Bool,
                    hasTestFlightSandboxReceipt: Bool,
                    buildConfiguration: AppBuildConfiguration
                ) -> AppChannel {
                    switch buildConfiguration {
                    case .debug:
                        return forcedAppChannel ?? .internalBuild
                    case .release:
                        return hasEmbeddedProvisioningProfile || hasTestFlightSandboxReceipt ? .internalBuild : .release
                    }
                }
                static func receiptURL() {
                    _ = NSSelectorFromString("appStoreReceiptURL")
                }
                static func hasVerifiedTestFlightAppTransaction() async -> Bool {
                    transaction.environment == .sandbox
                }
                var isInternalBuild: Bool {
                    channel == .internalBuild && (Self.adminModeOverride ?? false)
                }
                var supportsInternalBuildControls: Bool { channel == .internalBuild }
            }
            """
        )

    @staticmethod
    def default_debug_launch_arguments_text() -> str:
        return textwrap.dedent(
            """\
            struct DebugLaunchArguments {
                let forcedAppChannel: AppChannel?
                let forcedProductSurfaceMode: ProductSurfaceMode?
                init(environment: [String: String]) {
            #if DEBUG
                    forcedAppChannel = Self.readValue(environment: environment, key: "AISS_APP_CHANNEL", transform: { AppChannel(rawValue: $0) })
                    forcedProductSurfaceMode = Self.readValue(environment: environment, key: "AISS_PRODUCT_SURFACE", transform: { ProductSurfaceMode(rawValue: $0) })
            #else
                    forcedAppChannel = nil
                    forcedProductSurfaceMode = nil
            #endif
                }
            }
            """
        )

    @staticmethod
    def default_product_surface_text() -> str:
        return textwrap.dedent(
            """\
            enum PaidPublicReleasePolicy {
                static let isPaidUpfrontApp = true
            }
            final class ProductManager {
                var surfaceMode: ProductSurfaceMode {
                    guard appEnvironment.isInternalBuild else {
                        return .release
                    }
                    if let forced = appEnvironment.launchArguments.forcedProductSurfaceMode {
                        return forced
                    }
                    return isRunningTests ? .beta : .release
                }
                var featureAccessSnapshot: FeatureAccessSnapshot {
                    FeatureAccessSnapshot(
                        internalSettings: appEnvironment.isInternalBuild ? .enabled : .hidden
                    )
                }
            }
            """
        )

    @staticmethod
    def default_content_view_text() -> str:
        return textwrap.dedent(
            """\
            struct ContentView {
                var betaDeviceTestAccessibilityOverlay: some View {
            #if DEBUG
                    EmptyView().accessibilityIdentifier("status.beta_device_test")
            #endif
                }
            }
            """
        )

    @staticmethod
    def default_beta_runner_text() -> str:
        return textwrap.dedent(
            """\
            extension ContentViewModel {
                func runBetaDeviceTestIfRequested(environment: [String: String]) {
                    guard appEnvironment.channel == .internalBuild else {
                        logAutomation("beta_device_test_rejected", fields: ["reason": .string("not_internal_channel")])
                        return
                    }
                }
            }
            """
        )

    @staticmethod
    def default_app_store_copy_text() -> str:
        return 'let copy = "Paid upfront iPad only on-device Auto Caption"'

    def test_current_repo_passes_feature_gating_audit(self) -> None:
        completed = run_audit_for_repo(REPO_ROOT, "--require-pass")

        self.assertEqual(completed.returncode, 0, completed.stderr + completed.stdout)
        result = json.loads(completed.stdout)
        self.assertEqual(result["status"], "pass")
        self.assertTrue(result["first_release_feature_gating_ready"])

    def test_direct_deprecated_receipt_binding_fails(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            self.write_fixture_repo(
                root,
                app_environment_text=self.default_app_environment_text() + "\nlet old = Bundle.main.appStoreReceiptURL\n",
            )

            completed = run_audit_for_repo(root, "--require-pass")

        self.assertEqual(completed.returncode, 5)
        result = json.loads(completed.stdout)
        self.assertFalse(result["gates"]["release_channel_uses_internal_distribution_proof"])
        self.assertIn(
            "Bundle.main.appStoreReceiptURL",
            result["facts"]["forbidden_direct_receipt_tokens"],
        )

    def test_release_surface_without_non_internal_guard_fails(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            self.write_fixture_repo(
                root,
                product_surface_text=self.default_product_surface_text().replace(
                    "guard appEnvironment.isInternalBuild else",
                    "if appEnvironment.isInternalBuild",
                ),
            )

            completed = run_audit_for_repo(root, "--require-pass")

        self.assertEqual(completed.returncode, 5)
        result = json.loads(completed.stdout)
        self.assertFalse(result["gates"]["release_surface_for_non_internal_channel"])

    def test_beta_runner_without_internal_rejection_fails(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            self.write_fixture_repo(root, beta_runner_text='let event = "beta_device_test_started"')

            completed = run_audit_for_repo(root, "--require-pass")

        self.assertEqual(completed.returncode, 5)
        result = json.loads(completed.stdout)
        self.assertFalse(result["gates"]["beta_device_test_requires_internal_channel"])

    def test_app_store_copy_with_internal_terms_fails(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            self.write_fixture_repo(root, app_store_copy_text='let copy = "Beta Debug TestFlight"')

            completed = run_audit_for_repo(root, "--require-pass")

        self.assertEqual(completed.returncode, 5)
        result = json.loads(completed.stdout)
        self.assertFalse(result["gates"]["app_store_copy_has_no_internal_surface_terms"])
        self.assertEqual(["Beta", "Debug", "TestFlight"], result["facts"]["public_copy_internal_surface_tokens"])


if __name__ == "__main__":
    unittest.main(verbosity=2)
