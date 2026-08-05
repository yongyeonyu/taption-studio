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
SCRIPT = REPO_ROOT / "ios/Scripts/audit_paid_public_release_surface.py"


def run_audit_for_repo(repo_root: Path, *extra_args: str) -> subprocess.CompletedProcess[str]:
    return subprocess.run(
        [sys.executable, str(SCRIPT), "--repo-root", str(repo_root), *extra_args],
        check=False,
        text=True,
        stdout=subprocess.PIPE,
        stderr=subprocess.PIPE,
    )


class PaidPublicReleaseSurfaceAuditTests(unittest.TestCase):
    def write_fixture_repo(
        self,
        root: Path,
        *,
        info_plist_extra: str = "",
        project_text: str = "",
        package_resolved_text: str = '{"pins":[],"version":3}',
        policy_text: str | None = None,
    ) -> None:
        info_path = root / "ios/Taption/Info.plist"
        info_path.parent.mkdir(parents=True, exist_ok=True)
        info_path.write_text(
            textwrap.dedent(
                f"""\
                <?xml version="1.0" encoding="UTF-8"?>
                <!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
                <plist version="1.0">
                <dict>
                    <key>CFBundleIdentifier</key>
                    <string>com.taption.test</string>
                    {info_plist_extra}
                </dict>
                </plist>
                """
            ),
            encoding="utf-8",
        )
        project_path = root / "ios/taption.xcodeproj/project.pbxproj"
        project_path.parent.mkdir(parents=True, exist_ok=True)
        project_path.write_text(project_text, encoding="utf-8")
        package_path = (
            root
            / "ios/taption.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved"
        )
        package_path.parent.mkdir(parents=True, exist_ok=True)
        package_path.write_text(package_resolved_text, encoding="utf-8")
        policy_path = root / "ios/Taption/Core/Common/Monetization/ProductManager.swift"
        policy_path.parent.mkdir(parents=True, exist_ok=True)
        policy_path.write_text(policy_text or self.default_policy_text(), encoding="utf-8")
        self.write_public_copy(
            root,
            "ios/Taption/Core/Common/AppStore/AppStoreProductPageCopy.swift",
            self.default_app_store_copy_text(),
        )
        self.write_public_copy(
            root,
            "ios/Taption/Core/Common/Help/HelpContent.swift",
            textwrap.dedent(
                """\
                let help = "Open Source Notices libfvad dav1d libwebm libvpx Opus BSD 2-Clause BSD 3-Clause WebRTC audio processing Abseil RNNoise FluidAudio Apache License 2.0 CC BY 4.0 patent notices WhisperKit Argmax OSS 1.0.0 OpenAI Whisper first-party code"
                """
            ),
        )
        self.write_public_copy(
            root,
            "ios/Taption/Core/Common/Help/HelpLanguage.swift",
            'let title = "Open Source Notices"',
        )

    def write_public_copy(self, root: Path, relative_path: str, text: str) -> None:
        path = root / relative_path
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(text, encoding="utf-8")

    @staticmethod
    def default_policy_text() -> str:
        return textwrap.dedent(
            """\
            enum FirstPublicReleasePolicy {
                nonisolated static let isPaidUpfrontApp = true
                nonisolated static let includesOnDeviceRecognition = true
                nonisolated static let releaseAllowsAdSurfaces = false
                nonisolated static let releaseAllowsRemoveAdsProductSurface = false
                nonisolated static let releaseAllowsAdConsentSurfaces = false
            }
            """
        )

    @staticmethod
    def default_app_store_copy_text() -> str:
        return textwrap.dedent(
            """\
            enum AppStoreSubmissionMetadata {
                static let marketingURL = "https://example.com/help"
                static let supportURL = "https://example.com/support"
                static let privacyPolicyURL = "https://example.com/help#privacy"
                static let priceTier = "Paid upfront"
                static let privacyLabel = "Data Not Collected"
            }
            enum AppStoreProductPageCopy {
                static let description = "The app supports iPad and iPhone with on-device Auto Caption."
                static let reviewNotes = ["The app does not upload user media."]
            }
            """
        )

    def test_current_repo_passes_paid_public_surface_audit(self) -> None:
        completed = run_audit_for_repo(REPO_ROOT, "--require-pass")

        self.assertEqual(completed.returncode, 0, completed.stderr + completed.stdout)
        result = json.loads(completed.stdout)
        self.assertEqual(result["status"], "pass")
        self.assertTrue(result["paid_public_release_surface_ready"])
        self.assertEqual(result["findings"], [])

    def test_forbidden_info_plist_key_fails(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            self.write_fixture_repo(
                root,
                info_plist_extra="""
                    <key>GADApplicationIdentifier</key>
                    <string>ca-app-pub-3940256099942544~1458002511</string>
                """,
            )

            completed = run_audit_for_repo(root, "--require-pass")

        self.assertEqual(completed.returncode, 5)
        result = json.loads(completed.stdout)
        self.assertFalse(result["gates"]["no_ad_info_plist_keys"])
        self.assertIn("GADApplicationIdentifier", result["facts"]["present_forbidden_info_keys"])

    def test_google_package_link_fails(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            self.write_fixture_repo(root, project_text="GoogleMobileAds in Frameworks")

            completed = run_audit_for_repo(root, "--require-pass")

        self.assertEqual(completed.returncode, 5)
        result = json.loads(completed.stdout)
        self.assertFalse(result["gates"]["no_ad_package_target_links"])
        self.assertIn("GoogleMobileAds", result["facts"]["project_forbidden_tokens"])

    def test_stale_package_resolved_pin_fails(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            self.write_fixture_repo(
                root,
                package_resolved_text=json.dumps(
                    {
                        "pins": [
                            {
                                "identity": "swift-package-manager-google-mobile-ads",
                                "kind": "remoteSourceControl",
                                "location": "https://github.com/googleads/swift-package-manager-google-mobile-ads.git",
                            }
                        ],
                        "version": 3,
                    }
                ),
            )

            completed = run_audit_for_repo(root, "--require-pass")

        self.assertEqual(completed.returncode, 5)
        result = json.loads(completed.stdout)
        self.assertFalse(result["gates"]["no_stale_ad_package_pins"])

    def test_public_release_policy_mismatch_fails(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            policy_text = self.default_policy_text().replace(
                "releaseAllowsAdSurfaces = false",
                "releaseAllowsAdSurfaces = true",
            )
            self.write_fixture_repo(root, policy_text=policy_text)

            completed = run_audit_for_repo(root, "--require-pass")

        self.assertEqual(completed.returncode, 5)
        result = json.loads(completed.stdout)
        self.assertFalse(result["gates"]["first_public_release_policy_locked"])
        self.assertIn(
            "releaseAllowsAdSurfaces",
            result["findings"][0]["mismatches"],
        )

    def test_public_remove_ads_copy_fails(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            self.write_fixture_repo(root)
            self.write_public_copy(
                root,
                "ios/Taption/Core/Common/Help/HelpContent.swift",
                'let copy = "No in-app Remove Ads purchase"',
            )

            completed = run_audit_for_repo(root, "--require-pass")

        self.assertEqual(completed.returncode, 5)
        result = json.loads(completed.stdout)
        self.assertFalse(result["gates"]["no_public_remove_ads_copy"])
        self.assertIn(
            "ios/Taption/Core/Common/Help/HelpContent.swift",
            result["facts"]["public_copy_forbidden_literal_hits"],
        )

    def test_missing_open_source_notice_fails(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            self.write_fixture_repo(root)
            self.write_public_copy(
                root,
                "ios/Taption/Core/Common/Help/HelpContent.swift",
                'let help = "Open Source Notices"',
            )
            self.write_public_copy(
                root,
                "ios/Taption/Core/Common/Help/HelpLanguage.swift",
                'let title = "Open Source Notices"',
            )

            completed = run_audit_for_repo(root, "--require-pass")

        self.assertEqual(completed.returncode, 5)
        result = json.loads(completed.stdout)
        self.assertFalse(result["gates"]["open_source_notices_present"])
        self.assertIn("libfvad", result["facts"]["missing_open_source_notice_tokens"])

    def test_missing_app_store_metadata_source_fails(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            self.write_fixture_repo(root)
            self.write_public_copy(
                root,
                "ios/Taption/Core/Common/AppStore/AppStoreProductPageCopy.swift",
                textwrap.dedent(
                    """\
                    enum AppStoreSubmissionMetadata {
                        static let marketingURL = "http://example.com/help"
                        static let supportURL = "https://example.com/support"
                        static let privacyPolicyURL = ""
                    }
                    """
                ),
            )

            completed = run_audit_for_repo(root, "--require-pass")

        self.assertEqual(completed.returncode, 5)
        result = json.loads(completed.stdout)
        self.assertFalse(result["gates"]["app_store_metadata_source_present"])
        self.assertIn("Data Not Collected", result["facts"]["missing_app_store_copy_tokens"])
        self.assertIn("marketingURL", result["facts"]["invalid_app_store_urls"])
        self.assertIn("privacyPolicyURL", result["facts"]["invalid_app_store_urls"])

    def test_rendered_url_proof_passes_when_required_tokens_are_visible(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            self.write_fixture_repo(root)
            proof_path = root / "ios/Reports/ValidationEvidence/app_store_url_render_proof.json"
            proof_path.parent.mkdir(parents=True, exist_ok=True)
            proof_path.write_text(
                json.dumps(
                    {
                        "results": [
                            {
                                "name": "marketingURL",
                                "status": "pass",
                                "url": "https://example.com/help",
                                "title": "Taption Help",
                                "bodyLength": 320,
                                "requiredHits": [
                                    {"token": "Taption", "hit": True},
                                    {"token": "Help", "hit": True},
                                    {"token": "Auto Caption", "hit": True},
                                ],
                                "renderedTextSample": "Taption Help Auto Caption iPad iPhone Open Source Notices dav1d libwebm libvpx Opus WebRTC audio processing Abseil RNNoise FluidAudio Apache License 2.0 CC BY 4.0 patent notices WhisperKit OpenAI Whisper first-party code",
                            },
                            {
                                "name": "supportURL",
                                "status": "pass",
                                "url": "https://example.com/support",
                                "title": "Taption Help",
                                "bodyLength": 320,
                                "requiredHits": [
                                    {"token": "Taption", "hit": True},
                                    {"token": "Help", "hit": True},
                                    {"token": "Auto Caption", "hit": True},
                                ],
                                "renderedTextSample": "Taption Help Auto Caption iPad iPhone Open Source Notices dav1d libwebm libvpx Opus WebRTC audio processing Abseil RNNoise FluidAudio Apache License 2.0 CC BY 4.0 patent notices WhisperKit OpenAI Whisper first-party code",
                            },
                            {
                                "name": "privacyPolicyURL",
                                "status": "pass",
                                "url": "https://example.com/help#privacy",
                                "title": "Privacy Policy",
                                "bodyLength": 320,
                                "requiredHits": [
                                    {"token": "Privacy", "hit": True},
                                    {"token": "Taption", "hit": True},
                                ],
                                "renderedTextSample": "Taption Privacy Data Not Collected",
                            },
                        ]
                    }
                ),
                encoding="utf-8",
            )

            completed = run_audit_for_repo(
                root,
                "--require-pass",
                "--url-render-proof",
                str(proof_path.relative_to(root)),
            )

        self.assertEqual(completed.returncode, 0, completed.stderr + completed.stdout)
        result = json.loads(completed.stdout)
        self.assertTrue(result["gates"]["app_store_url_render_proof_passed"])

    def test_rendered_url_proof_rejects_removed_vlc_runtime_copy(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            self.write_fixture_repo(root)
            proof_path = root / "ios/Reports/ValidationEvidence/app_store_url_render_proof.json"
            proof_path.parent.mkdir(parents=True, exist_ok=True)
            complete_support = (
                "Taption Help Auto Caption iPad iPhone Open Source Notices "
                "dav1d libwebm libvpx Opus WebRTC audio processing Abseil RNNoise "
                "FluidAudio Apache License 2.0 CC BY 4.0 "
                "patent notices WhisperKit OpenAI Whisper first-party code"
            )
            proof_path.write_text(
                json.dumps(
                    {
                        "results": [
                            {
                                "name": "marketingURL",
                                "status": "pass",
                                "url": "https://example.com/help",
                                "renderedTextSample": f"{complete_support} SwiftVLC libVLC",
                            },
                            {
                                "name": "supportURL",
                                "status": "pass",
                                "url": "https://example.com/support",
                                "renderedTextSample": complete_support,
                            },
                            {
                                "name": "privacyPolicyURL",
                                "status": "pass",
                                "url": "https://example.com/help#privacy",
                                "renderedTextSample": "Taption Privacy Data Not Collected",
                            },
                        ]
                    }
                ),
                encoding="utf-8",
            )

            completed = run_audit_for_repo(
                root,
                "--require-pass",
                "--url-render-proof",
                str(proof_path.relative_to(root)),
            )

        self.assertEqual(completed.returncode, 5)
        result = json.loads(completed.stdout)
        failures = result["facts"]["app_store_url_render_proof"]["failures"]
        self.assertEqual(["SwiftVLC", "libVLC"], failures[0]["forbidden_hits"])

    def test_rendered_url_proof_fails_when_support_page_is_not_visible(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            self.write_fixture_repo(root)
            proof_path = root / "ios/Reports/ValidationEvidence/app_store_url_render_proof.json"
            proof_path.parent.mkdir(parents=True, exist_ok=True)
            proof_path.write_text(
                json.dumps(
                    {
                        "results": [
                            {
                                "name": "marketingURL",
                                "status": "fail",
                                "url": "https://example.com/help",
                                "title": "Notion",
                                "bodyLength": 106,
                                "blockerMarkers": ["notion_page_not_found_or_permission"],
                                "requiredHits": [
                                    {"token": "Taption", "hit": False},
                                    {"token": "Help", "hit": False},
                                    {"token": "Auto Caption", "hit": False},
                                ],
                            },
                            {
                                "name": "supportURL",
                                "status": "fail",
                                "url": "https://example.com/support",
                                "title": "Notion",
                                "bodyLength": 106,
                                "blockerMarkers": ["notion_page_not_found_or_permission"],
                                "requiredHits": [
                                    {"token": "Taption", "hit": False},
                                    {"token": "Help", "hit": False},
                                    {"token": "Auto Caption", "hit": False},
                                ],
                            },
                            {
                                "name": "privacyPolicyURL",
                                "status": "pass",
                                "url": "https://example.com/help#privacy",
                                "title": "Privacy Policy",
                                "bodyLength": 320,
                                "requiredHits": [
                                    {"token": "Privacy", "hit": True},
                                    {"token": "Taption", "hit": True},
                                ],
                                "renderedTextSample": "Taption Privacy Data Not Collected",
                            },
                        ]
                    }
                ),
                encoding="utf-8",
            )

            completed = run_audit_for_repo(
                root,
                "--require-pass",
                "--url-render-proof",
                str(proof_path.relative_to(root)),
            )

        self.assertEqual(completed.returncode, 5)
        result = json.loads(completed.stdout)
        self.assertFalse(result["gates"]["app_store_url_render_proof_passed"])
        failures = result["facts"]["app_store_url_render_proof"]["failures"]
        self.assertEqual(["marketingURL", "supportURL"], [failure["name"] for failure in failures])
        self.assertIn(
            "notion_page_not_found_or_permission",
            failures[0]["blocker_markers"],
        )


if __name__ == "__main__":
    unittest.main(verbosity=2)
