#!/usr/bin/env python3

from __future__ import annotations

import json
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest


REPO_ROOT = Path(__file__).resolve().parents[2]
SCRIPT = REPO_ROOT / "ios/Scripts/audit_future_device_readiness.py"


def run_audit(*args: str) -> subprocess.CompletedProcess[str]:
    return subprocess.run(
        [sys.executable, str(SCRIPT), *args],
        check=False,
        text=True,
        stdout=subprocess.PIPE,
        stderr=subprocess.PIPE,
    )


def accepted_fixture() -> dict[str, object]:
    return {
        "schema": "taption.future_device_readiness.v1",
        "status": "accepted",
        "public_iphone_target_change_allowed": True,
        "current_release_scope": {
            "device_family": "iPad",
            "ipad_landscape_and_portrait_integrated": True,
            "iphone_deferred": True,
        },
        "required_before_iphone": {
            "ipad_portrait_keyboard_flow_connected_device_proof_present": True,
            "ipad_portrait_waveform_timeline_fit_connected_device_proof_present": True,
            "ipad_portrait_touch_target_overlap_connected_device_proof_present": True,
            "compact_width_layout_overflow_audit_present": True,
            "low_memory_iphone_recognition_avplayer_peak_guard_present": True,
            "low_end_phone_connected_device_performance_proof_present": True,
            "app_store_copy_markets_iphone": False,
            "release_target_includes_iphone": False,
        },
        "blocked_reasons": [],
    }


class FutureDeviceReadinessAuditTests(unittest.TestCase):
    def write_evidence(self, root: Path, data: dict[str, object]) -> Path:
        path = root / "future_device.json"
        path.write_text(json.dumps(data), encoding="utf-8")
        return path

    def write_minimal_repo(self, root: Path, release_target_family: str = "2") -> None:
        (root / "docs/project_reference").mkdir(parents=True)
        (root / "ios/TaptionTests/Core").mkdir(parents=True)
        (root / "ios/TaptionTests/UX").mkdir(parents=True)
        (root / "ios/Scripts").mkdir(parents=True)
        (root / "ios/Taption/Core/Common/AppStore").mkdir(parents=True)
        (root / "ios/taption.xcodeproj").mkdir(parents=True)
        (root / "docs/project_reference/COMPATIBLE_DEVICES.md").write_text(
            "\n".join(
                [
                    "Device families: `iPad`",
                    "Next device roadmap: `iPhone support`",
                    "iPhone is not part of the first public release.",
                ]
            ),
            encoding="utf-8",
        )
        (root / "ios/TaptionTests/Core/DeviceResourceManagerTests.swift").write_text(
            "\n".join(
                [
                    "func lowTierProfilePrefersSmallerPreviewAndWaveformSettings() {}",
                    "func lowMemoryPhoneRecognitionAVPlayerPeakGuardCapsPlaybackAndSTTWork() {}",
                ]
            ),
            encoding="utf-8",
        )
        (root / "ios/TaptionTests/UX/EditorWidgetLayoutTests.swift").write_text(
            "\n".join(
                [
                    "func phonePortraitLayoutStacksSameWidgetsForFutureReassembly() {}",
                    "func phoneCompactWidthLayoutAvoidsOverflowAcrossFutureFixtures() {}",
                ]
            ),
            encoding="utf-8",
        )
        (root / "ios/Scripts/audit_device_surface_release_scope.py").write_text(
            "release_target_is_ipad_only = True\n",
            encoding="utf-8",
        )
        (root / "ios/Taption/Core/Common/AppStore/AppStoreProductPageCopy.swift").write_text(
            "let releaseScope = \"Public release scope is iPad only\"\n",
            encoding="utf-8",
        )
        (root / "ios/taption.xcodeproj/project.pbxproj").write_text(
            f"""
		APPDEBUG /* Debug */ = {{
			isa = XCBuildConfiguration;
			buildSettings = {{
				PRODUCT_BUNDLE_IDENTIFIER = com.taption.app;
				TARGETED_DEVICE_FAMILY = "1,2";
			}};
			name = Debug;
		}};
		APPRELEASE /* Release */ = {{
			isa = XCBuildConfiguration;
			buildSettings = {{
				PRODUCT_BUNDLE_IDENTIFIER = com.taption.app;
				TARGETED_DEVICE_FAMILY = {release_target_family};
			}};
			name = Release;
		}};
""",
            encoding="utf-8",
        )

    def test_current_repo_is_safely_blocked(self) -> None:
        completed = run_audit("--repo-root", str(REPO_ROOT), "--require-blocked")

        self.assertEqual(completed.returncode, 0, completed.stderr + completed.stdout)
        payload = json.loads(completed.stdout)
        self.assertEqual(payload["status"], "blocked")
        self.assertTrue(payload["safely_blocked"])
        self.assertFalse(payload["accepted"])
        self.assertTrue(payload["gates"]["compact_width_layout_overflow_fixture_present"])
        self.assertTrue(payload["gates"]["low_memory_iphone_recognition_avplayer_peak_guard_fixture_present"])
        self.assertTrue(payload["gates"]["ipad_portrait_waveform_timeline_fit_connected_device_proof_present"])
        self.assertTrue(payload["gates"]["ipad_portrait_keyboard_flow_connected_device_proof_present"])
        self.assertTrue(payload["gates"]["ipad_portrait_touch_target_overlap_connected_device_proof_present"])
        self.assertFalse(payload["gates"]["low_end_phone_connected_device_performance_proof_present"])
        self.assertTrue(payload["gates"]["project_release_target_family_present"])
        self.assertTrue(payload["gates"]["release_target_family_matches_evidence"])
        self.assertTrue(payload["gates"]["release_target_family_ipad_only_while_blocked"])
        self.assertTrue(payload["gates"]["low_end_phone_proof_required_before_release_iphone_target"])
        self.assertEqual(payload["facts"]["targeted_device_family"]["Release"]["family_ids"], ["2"])
        self.assertEqual(payload["facts"]["targeted_device_family"]["Debug"]["family_ids"], ["1", "2"])

    def test_require_accepted_fails_for_current_blocked_evidence(self) -> None:
        completed = run_audit("--repo-root", str(REPO_ROOT), "--require-accepted")

        self.assertEqual(completed.returncode, 5)
        payload = json.loads(completed.stdout)
        self.assertFalse(payload["accepted"])

    def test_complete_fixture_is_accepted_against_current_source_gates(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            evidence = self.write_evidence(Path(temp), accepted_fixture())
            completed = run_audit("--repo-root", str(REPO_ROOT), "--evidence", str(evidence), "--require-accepted")

        self.assertEqual(completed.returncode, 0, completed.stderr + completed.stdout)
        payload = json.loads(completed.stdout)
        self.assertEqual(payload["status"], "accepted")
        self.assertTrue(payload["accepted"])
        self.assertTrue(payload["gates"]["compact_width_layout_overflow_fixture_present"])
        self.assertTrue(payload["gates"]["low_memory_iphone_recognition_avplayer_peak_guard_fixture_present"])

    def test_missing_compact_width_audit_keeps_fixture_unaccepted(self) -> None:
        data = accepted_fixture()
        data["required_before_iphone"]["compact_width_layout_overflow_audit_present"] = False  # type: ignore[index]
        with tempfile.TemporaryDirectory() as temp:
            evidence = self.write_evidence(Path(temp), data)
            completed = run_audit("--repo-root", str(REPO_ROOT), "--evidence", str(evidence), "--require-accepted")

        self.assertEqual(completed.returncode, 5)
        payload = json.loads(completed.stdout)
        self.assertFalse(payload["gates"]["compact_width_layout_overflow_audit_present"])

    def test_missing_low_end_phone_proof_keeps_fixture_unaccepted(self) -> None:
        data = accepted_fixture()
        data["required_before_iphone"]["low_end_phone_connected_device_performance_proof_present"] = False  # type: ignore[index]
        with tempfile.TemporaryDirectory() as temp:
            evidence = self.write_evidence(Path(temp), data)
            completed = run_audit("--repo-root", str(REPO_ROOT), "--evidence", str(evidence), "--require-accepted")

        self.assertEqual(completed.returncode, 5)
        payload = json.loads(completed.stdout)
        self.assertFalse(payload["accepted"])
        self.assertFalse(payload["gates"]["low_end_phone_connected_device_performance_proof_present"])

    def test_blocked_evidence_must_not_allow_iphone_target_change(self) -> None:
        data = accepted_fixture()
        data["status"] = "blocked"
        data["public_iphone_target_change_allowed"] = True
        data["blocked_reasons"] = ["should still be blocked"]
        with tempfile.TemporaryDirectory() as temp:
            evidence = self.write_evidence(Path(temp), data)
            completed = run_audit("--repo-root", str(REPO_ROOT), "--evidence", str(evidence), "--require-blocked")

        self.assertEqual(completed.returncode, 5)
        payload = json.loads(completed.stdout)
        self.assertFalse(payload["gates"]["iphone_target_change_not_allowed_while_blocked"])

    def test_release_target_iphone_change_requires_low_end_phone_proof(self) -> None:
        data = accepted_fixture()
        data["status"] = "blocked"
        data["public_iphone_target_change_allowed"] = False
        data["blocked_reasons"] = ["low-end phone proof is still missing"]
        data["required_before_iphone"]["low_end_phone_connected_device_performance_proof_present"] = False  # type: ignore[index]
        data["required_before_iphone"]["release_target_includes_iphone"] = True  # type: ignore[index]
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            self.write_minimal_repo(root, release_target_family='"1,2"')
            evidence = self.write_evidence(root, data)
            completed = run_audit("--repo-root", str(root), "--evidence", str(evidence), "--require-blocked")

        self.assertEqual(completed.returncode, 5)
        payload = json.loads(completed.stdout)
        self.assertFalse(payload["safely_blocked"])
        self.assertTrue(payload["gates"]["release_target_family_matches_evidence"])
        self.assertFalse(payload["gates"]["release_target_family_ipad_only_while_blocked"])
        self.assertFalse(payload["gates"]["low_end_phone_proof_required_before_release_iphone_target"])
        self.assertTrue(payload["facts"]["targeted_device_family"]["Release"]["includes_iphone"])

    def test_release_target_family_must_match_evidence(self) -> None:
        data = accepted_fixture()
        data["required_before_iphone"]["release_target_includes_iphone"] = False  # type: ignore[index]
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            self.write_minimal_repo(root, release_target_family='"1,2"')
            evidence = self.write_evidence(root, data)
            completed = run_audit("--repo-root", str(root), "--evidence", str(evidence), "--require-accepted")

        self.assertEqual(completed.returncode, 5)
        payload = json.loads(completed.stdout)
        self.assertFalse(payload["accepted"])
        self.assertFalse(payload["gates"]["release_target_family_matches_evidence"])


if __name__ == "__main__":
    unittest.main(verbosity=2)
