#!/usr/bin/env python3
from __future__ import annotations

import json
import importlib.util
import argparse
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest


SCRIPT = Path(__file__).with_name("run_connected_ipad_taption_ui_tests.py")
REPO_ROOT = Path(__file__).resolve().parents[2]
RECOVERY_COMMAND_FRAGMENT = "enable_xcui_host_automation.sh"

SPEC = importlib.util.spec_from_file_location("connected_ipad_runner", SCRIPT)
assert SPEC is not None and SPEC.loader is not None
RUNNER = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(RUNNER)


def write_device_fixture(path: Path, devices: list[dict]) -> None:
    path.write_text(
        json.dumps(
            {
                "info": {
                    "outcome": "success",
                    "commandType": "devicectl.list.devices",
                    "jsonVersion": 3,
                },
                "result": {
                    "devices": devices,
                },
            },
            indent=2,
            sort_keys=True,
        )
        + "\n",
        encoding="utf-8",
    )


def ipad_device(identifier: str = "COREDEVICE-IPAD", udid: str = "HARDWARE-IPAD-UDID") -> dict:
    return {
        "identifier": identifier,
        "connectionProperties": {
            "pairingState": "paired",
            "transportType": "usb",
        },
        "deviceProperties": {
            "name": "Fixture iPad",
        },
        "hardwareProperties": {
            "deviceType": "iPad",
            "marketingName": "iPad Pro",
            "platform": "iOS",
            "reality": "physical",
            "udid": udid,
        },
    }


def iphone_device() -> dict:
    return {
        "identifier": "COREDEVICE-IPHONE",
        "connectionProperties": {
            "pairingState": "paired",
            "transportType": "usb",
        },
        "deviceProperties": {
            "name": "Fixture iPhone",
        },
        "hardwareProperties": {
            "deviceType": "iPhone",
            "marketingName": "iPhone 14 Pro",
            "platform": "iOS",
            "reality": "physical",
            "udid": "HARDWARE-IPHONE-UDID",
        },
    }


def write_text_fixture(path: Path, text: str) -> Path:
    path.write_text(text, encoding="utf-8")
    return path


class ConnectedIPadTaptionUITestRunnerTests(unittest.TestCase):
    def run_script(self, *args: str) -> subprocess.CompletedProcess[str]:
        return subprocess.run(
            [sys.executable, str(SCRIPT), "--repo-root", str(REPO_ROOT), *args],
            check=False,
            text=True,
            capture_output=True,
        )

    def test_no_connected_ipad_records_skip_without_failing_or_using_simulator(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            temp_path = Path(temp)
            fixture = temp_path / "devices.json"
            manifest = temp_path / "manifest.json"
            write_device_fixture(fixture, [iphone_device()])

            result = self.run_script(
                "--device-list-json",
                str(fixture),
                "--manifest-path",
                str(manifest),
                "--dry-run",
            )
            payload = json.loads(manifest.read_text(encoding="utf-8"))

        self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
        self.assertEqual(payload["status"], "skipped_no_connected_ipad")
        self.assertFalse(payload["connected_ipad_present"])
        self.assertFalse(payload["simulator_substituted"])
        self.assertFalse(payload["command_available"])
        self.assertFalse(payload["ui_test_harness_required_for_applicable_proof"])
        self.assertIsNone(payload["command"])
        self.assertEqual(payload["automation_preflight_status"], "not_required_no_connected_ipad")
        self.assertEqual(payload["automation_mode_status"], "not_checked")
        self.assertNotIn("iOS Simulator", result.stdout)

    def test_connected_ipad_dry_run_records_xcuitest_command_with_hardware_udid(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            temp_path = Path(temp)
            fixture = temp_path / "devices.json"
            manifest = temp_path / "manifest.json"
            write_device_fixture(fixture, [iphone_device(), ipad_device()])

            result = self.run_script(
                "--device-list-json",
                str(fixture),
                "--manifest-path",
                str(manifest),
                "--run-id",
                "fixture-xcui",
                "--skip-test-filter",
                "TaptionUITests/TaptionUITests/testSpecializedFixture",
                "--dry-run",
            )
            payload = json.loads(manifest.read_text(encoding="utf-8"))

        self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
        self.assertEqual(payload["status"], "command_available")
        self.assertTrue(payload["connected_ipad_present"])
        self.assertTrue(payload["command_available"])
        self.assertTrue(payload["ui_test_harness_required_for_applicable_proof"])
        self.assertFalse(payload["simulator_substituted"])
        self.assertEqual(payload["xcode_destination_id"], "HARDWARE-IPAD-UDID")
        command = payload["command"]
        self.assertIn("xcodebuild", command)
        self.assertIn("test", command)
        self.assertIn("-scheme", command)
        scheme_index = command.index("-scheme")
        self.assertEqual(command[scheme_index + 1], "TaptionPhysicalUITests")
        self.assertIn("-destination", command)
        self.assertIn("platform=iOS,id=HARDWARE-IPAD-UDID", command)
        self.assertIn("-collect-test-diagnostics", command)
        diagnostics_flag_index = command.index("-collect-test-diagnostics")
        self.assertEqual(command[diagnostics_flag_index + 1], "never")
        self.assertIn(
            "-only-testing:TaptionUITests/TaptionUITests/testEditorAutomationIdentifiersExist",
            command,
        )
        self.assertIn(
            "-skip-testing:TaptionUITests/TaptionUITests/testSpecializedFixture",
            command,
        )
        self.assertIn("-skip-testing:TaptionTests", command)
        self.assertEqual(
            payload["skip_test_filters"],
            ["TaptionTests", "TaptionUITests/TaptionUITests/testSpecializedFixture"],
        )
        self.assertNotIn("platform=iOS Simulator", payload["command_text"])
        self.assertEqual(payload["automation_preflight_status"], "dry_run_not_executed")
        self.assertEqual(payload["automation_mode_status"], "not_checked")
        self.assertIn("host-developer-tools-security.log", payload["host_developer_tools_security_log"])
        self.assertIn("host-automation-mode.log", payload["host_automation_mode_log"])
        self.assertIn("host-automation-mode-preflight.json", payload["host_automation_preflight_json"])
        self.assertIn("DevToolsSecurity -status", payload["host_automation_preflight"]["developer_tools_command_text"])
        self.assertIn("automationmodetool status", payload["host_automation_preflight"]["automation_mode_command_text"])

    def test_requested_ipad_identifier_selects_matching_device(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            temp_path = Path(temp)
            fixture = temp_path / "devices.json"
            manifest = temp_path / "manifest.json"
            write_device_fixture(
                fixture,
                [
                    ipad_device(identifier="FIRST-IPAD", udid="FIRST-UDID"),
                    ipad_device(identifier="SECOND-IPAD", udid="SECOND-UDID"),
                ],
            )

            result = self.run_script(
                "--device-list-json",
                str(fixture),
                "--manifest-path",
                str(manifest),
                "--device-id",
                "SECOND-IPAD",
                "--dry-run",
            )
            payload = json.loads(manifest.read_text(encoding="utf-8"))

        self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
        self.assertEqual(payload["status"], "command_available")
        self.assertEqual(payload["selected_device"]["identifier"], "SECOND-IPAD")
        self.assertEqual(payload["xcode_destination_id"], "SECOND-UDID")
        self.assertEqual(payload["device_check"]["status"], "requested_available")

    def test_requested_missing_ipad_records_skip(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            temp_path = Path(temp)
            fixture = temp_path / "devices.json"
            manifest = temp_path / "manifest.json"
            write_device_fixture(fixture, [ipad_device(identifier="FIRST-IPAD")])

            result = self.run_script(
                "--device-list-json",
                str(fixture),
                "--manifest-path",
                str(manifest),
                "--device-id",
                "MISSING-IPAD",
                "--dry-run",
            )
            payload = json.loads(manifest.read_text(encoding="utf-8"))

        self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
        self.assertEqual(payload["status"], "skipped_no_connected_ipad")
        self.assertFalse(payload["connected_ipad_present"])
        self.assertEqual(payload["device_check"]["status"], "requested_unavailable")

    def test_real_touch_lane_expands_to_full_manifest_filter_set(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            temp_path = Path(temp)
            fixture = temp_path / "devices.json"
            manifest = temp_path / "manifest.json"
            write_device_fixture(fixture, [ipad_device()])

            result = self.run_script(
                "--device-list-json",
                str(fixture),
                "--manifest-path",
                str(manifest),
                "--lane",
                "real-touch",
                "--dry-run",
            )
            payload = json.loads(manifest.read_text(encoding="utf-8"))

        self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
        self.assertEqual(payload["lane"], "real-touch")
        self.assertEqual(payload["status"], "command_available")
        # More than the single default filter, and the physical-touch proofs are in.
        self.assertGreater(len(payload["test_filters"]), 20)
        self.assertIn(
            "TaptionUITests/TaptionUITests/testPhysicalDeviceTrackpadMultiTouchPinchProof",
            payload["test_filters"],
        )
        self.assertIn(
            "TaptionUITests/PlayheadSnapInteractionUITests/testDragEndArrowToCenteredPlayheadKeepsSnapTouchingTail",
            payload["test_filters"],
        )
        # A LANE B (function-level) test must NOT be in the real-touch lane.
        self.assertNotIn(
            "TaptionUITests/TaptionUITests/testEditorAutomationIdentifiersExist",
            payload["test_filters"],
        )
        # Every real-touch filter becomes an -only-testing: flag.
        for flt in payload["test_filters"]:
            self.assertIn(f"-only-testing:{flt}", payload["command"])

    def test_default_lane_unchanged_backward_compatible(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            temp_path = Path(temp)
            fixture = temp_path / "devices.json"
            manifest = temp_path / "manifest.json"
            write_device_fixture(fixture, [ipad_device()])

            result = self.run_script(
                "--device-list-json",
                str(fixture),
                "--manifest-path",
                str(manifest),
                "--dry-run",
            )
            payload = json.loads(manifest.read_text(encoding="utf-8"))

        self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
        self.assertEqual(payload["lane"], "default")
        self.assertEqual(
            payload["test_filters"],
            ["TaptionUITests/TaptionUITests/testEditorAutomationIdentifiersExist"],
        )
        self.assertEqual(payload["skip_test_filters"], ["TaptionTests"])
        self.assertIn("-skip-testing:TaptionTests", payload["command"])
        self.assertIn("-skipPackagePluginValidation", payload["command"])
        self.assertIn("-skipMacroValidation", payload["command"])

    def test_proof_boundary_preserves_non_xcui_physical_requirements(self) -> None:
        source = SCRIPT.read_text(encoding="utf-8")

        self.assertIn("physical multi-touch", source)
        self.assertIn("real external keyboard", source)
        self.assertIn("manual feel proof", source)
        self.assertIn("simulator_substituted", source)

    def test_runtime_automation_timeout_is_prerequisite_not_product_failure(self) -> None:
        outcome = RUNNER.classify_xcodebuild_outcome(
            65,
            'Failed to initialize for UI testing: "Timed out while enabling automation mode."',
            {
                "counts": {
                    "passed": 0,
                    "failed": 0,
                    "skipped": 0,
                    "unknown": 1,
                }
            },
        )

        self.assertEqual(outcome["category"], "device_ui_automation_prerequisite")
        self.assertEqual(outcome["product_verdict"], "not_evaluated")
        self.assertFalse(outcome["requested_tests_executed"])
        self.assertIn("Enable UI Automation", outcome["recovery"])

    def test_build_failure_before_execution_is_not_product_failure(self) -> None:
        outcome = RUNNER.classify_xcodebuild_outcome(
            65,
            "Testing cancelled because the build failed.",
            {
                "counts": {
                    "passed": 0,
                    "failed": 0,
                    "skipped": 0,
                    "unknown": 1,
                }
            },
        )

        self.assertEqual(outcome["category"], "build_failure")
        self.assertEqual(outcome["product_verdict"], "not_evaluated")
        self.assertFalse(outcome["requested_tests_executed"])

    def test_executed_test_failure_requires_product_or_harness_classification(self) -> None:
        outcome = RUNNER.classify_xcodebuild_outcome(
            65,
            "Test Case '-[TaptionUITests.TaptionUITests testExample]' failed.",
            {
                "counts": {
                    "passed": 0,
                    "failed": 1,
                    "skipped": 0,
                    "unknown": 0,
                }
            },
        )

        self.assertEqual(outcome["category"], "test_or_harness_failure")
        self.assertEqual(outcome["product_verdict"], "unclassified")
        self.assertTrue(outcome["requested_tests_executed"])
        self.assertIn("current-session app log", outcome["recovery"])

    def test_developer_tools_security_disabled_fails_fast_before_xcodebuild(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            temp_path = Path(temp)
            fixture = temp_path / "devices.json"
            manifest = temp_path / "manifest.json"
            developer_tools_log = write_text_fixture(
                temp_path / "developer-tools.log",
                "Developer mode is currently disabled.\n",
            )
            automation_mode_log = write_text_fixture(
                temp_path / "automation-mode.log",
                "Automation Mode is enabled.\n",
            )
            write_device_fixture(fixture, [ipad_device()])

            result = self.run_script(
                "--device-list-json",
                str(fixture),
                "--manifest-path",
                str(manifest),
                "--developer-tools-status-log",
                str(developer_tools_log),
                "--automation-mode-status-log",
                str(automation_mode_log),
            )
            payload = json.loads(manifest.read_text(encoding="utf-8"))

        self.assertEqual(result.returncode, 4)
        self.assertEqual(payload["status"], "skipped_host_automation_preflight")
        self.assertEqual(payload["automation_preflight_status"], "blocked")
        self.assertEqual(payload["host_automation_preflight"]["reason"], "host_developer_tools_security_disabled")
        self.assertIsNone(payload["command"])
        self.assertFalse(payload["command_available"])
        self.assertIn(RECOVERY_COMMAND_FRAGMENT, payload["host_automation_preflight"]["recovery_command"])

    def test_automation_mode_disabled_with_auth_required_fails_fast(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            temp_path = Path(temp)
            fixture = temp_path / "devices.json"
            manifest = temp_path / "manifest.json"
            developer_tools_log = write_text_fixture(
                temp_path / "developer-tools.log",
                "Developer mode is currently enabled.\n",
            )
            automation_mode_log = write_text_fixture(
                temp_path / "automation-mode.log",
                "Automation Mode is disabled.\n",
            )
            write_device_fixture(fixture, [ipad_device()])

            result = self.run_script(
                "--device-list-json",
                str(fixture),
                "--manifest-path",
                str(manifest),
                "--developer-tools-status-log",
                str(developer_tools_log),
                "--automation-mode-status-log",
                str(automation_mode_log),
            )
            payload = json.loads(manifest.read_text(encoding="utf-8"))

        self.assertEqual(result.returncode, 4)
        self.assertEqual(payload["status"], "skipped_host_automation_preflight")
        self.assertEqual(payload["automation_preflight_status"], "blocked")
        self.assertEqual(payload["automation_mode_status"], "disabled_authentication_required")
        self.assertEqual(
            payload["host_automation_preflight"]["reason"],
            "host_automation_mode_disabled_authentication_required",
        )
        self.assertIsNone(payload["command"])

    def test_automation_mode_disabled_with_auth_bypass_warns_without_failing_dry_run(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            temp_path = Path(temp)
            fixture = temp_path / "devices.json"
            manifest = temp_path / "manifest.json"
            developer_tools_log = write_text_fixture(
                temp_path / "developer-tools.log",
                "Developer mode is currently enabled.\n",
            )
            automation_mode_log = write_text_fixture(
                temp_path / "automation-mode.log",
                "Automation Mode is disabled.\n"
                "This device DOES NOT REQUIRE user authentication to enable Automation Mode.\n",
            )
            write_device_fixture(fixture, [ipad_device()])

            result = self.run_script(
                "--device-list-json",
                str(fixture),
                "--manifest-path",
                str(manifest),
                "--developer-tools-status-log",
                str(developer_tools_log),
                "--automation-mode-status-log",
                str(automation_mode_log),
                "--dry-run",
            )
            payload = json.loads(manifest.read_text(encoding="utf-8"))

        self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
        self.assertEqual(payload["status"], "command_available")
        self.assertEqual(payload["automation_preflight_status"], "preflight_needed")
        self.assertEqual(payload["automation_mode_status"], "disabled_auth_bypass_on_demand")
        self.assertEqual(
            payload["host_automation_preflight"]["reason"],
            "host_automation_mode_disabled_auth_bypass_on_demand",
        )
        self.assertTrue(payload["host_automation_preflight"]["should_run_xcodebuild"])
        self.assertIn("xcodebuild", payload["command"])


class RestrictedHostOverrideTests(unittest.TestCase):
    """The two overrides exist only for hosts that cannot do the default thing.

    Both must be absent unless their environment variable asks for them, so a
    normal run keeps network resolution and keeps the compiler sandboxing its
    macro plugin server.
    """

    def call_with(self, **env: str) -> list[str]:
        saved = {key: os.environ.get(key) for key in
                 ("TAPTION_SWIFTPM_CACHE_DIR", "TAPTION_DISABLE_NESTED_SANDBOX")}
        try:
            for key in saved:
                os.environ.pop(key, None)
            os.environ.update(env)
            return RUNNER.build_environment_overrides()
        finally:
            for key, value in saved.items():
                if value is None:
                    os.environ.pop(key, None)
                else:
                    os.environ[key] = value

    def test_no_overrides_by_default(self) -> None:
        self.assertEqual(self.call_with(), [])

    def test_blank_cache_dir_is_not_an_override(self) -> None:
        self.assertEqual(self.call_with(TAPTION_SWIFTPM_CACHE_DIR="   "), [])

    def test_cache_dir_becomes_cloned_source_packages(self) -> None:
        self.assertEqual(
            self.call_with(TAPTION_SWIFTPM_CACHE_DIR="/tmp/cache"),
            ["-clonedSourcePackagesDirPath", "/tmp/cache"],
        )

    def test_nested_sandbox_flag_requires_the_literal_one(self) -> None:
        self.assertEqual(self.call_with(TAPTION_DISABLE_NESTED_SANDBOX="0"), [])
        self.assertEqual(self.call_with(TAPTION_DISABLE_NESTED_SANDBOX="yes"), [])

    def test_nested_sandbox_flag_disables_both_sandboxes(self) -> None:
        # Macro expansion runs inside sandbox-exec, and User Script Sandboxing
        # wraps script phases in it too. Disabling only one leaves the other
        # failing with the same "Operation not permitted".
        self.assertEqual(
            self.call_with(TAPTION_DISABLE_NESTED_SANDBOX="1"),
            [
                "OTHER_SWIFT_FLAGS=$(inherited) -disable-sandbox",
                "ENABLE_USER_SCRIPT_SANDBOXING=NO",
            ],
        )

    def test_overrides_land_in_the_xcodebuild_command(self) -> None:
        saved = {key: os.environ.get(key) for key in
                 ("TAPTION_SWIFTPM_CACHE_DIR", "TAPTION_DISABLE_NESTED_SANDBOX")}
        try:
            os.environ["TAPTION_SWIFTPM_CACHE_DIR"] = "/tmp/cache"
            os.environ["TAPTION_DISABLE_NESTED_SANDBOX"] = "1"
            args = argparse.Namespace(
                scheme="TaptionPhysicalUITests",
                configuration="Debug",
                derived_data_path=None,
                result_bundle_path=None,
                test_filter=["TaptionUITests/BatchCaptionQueuePhysicalDeviceUITests"],
                skip_test_filter=[],
            )
            command = RUNNER.build_xcodebuild_command(
                Path("/repo/ios"), args, Path("/repo/ios/build/report"), "HARDWARE-IPAD-UDID"
            )
        finally:
            for key, value in saved.items():
                if value is None:
                    os.environ.pop(key, None)
                else:
                    os.environ[key] = value

        self.assertIn("-clonedSourcePackagesDirPath", command)
        self.assertIn("/tmp/cache", command)
        self.assertIn("ENABLE_USER_SCRIPT_SANDBOXING=NO", command)
        self.assertIn("OTHER_SWIFT_FLAGS=$(inherited) -disable-sandbox", command)
        # The overrides must not displace the test selection or the destination.
        self.assertIn(
            "-only-testing:TaptionUITests/BatchCaptionQueuePhysicalDeviceUITests", command
        )
        self.assertIn("platform=iOS,id=HARDWARE-IPAD-UDID", command)


class ClassFilterSummaryTests(unittest.TestCase):
    """A class filter must not be reported as 'unknown'.

    The lane scripts pass ``Target/Class`` (no method), which is what the queue
    device runner uses. Before this was fixed the log said the test passed while
    the summary said ``unknown``, and ``aggregate`` therefore failed the run with
    ``passed=0 failed=0 skipped=0 unknown=1`` — a passing run reported as FAIL.
    """

    LOG = "\n".join([
        "Test Suite 'BatchCaptionQueuePhysicalDeviceUITests' started at 2026-10-24 17:15:54.260.",
        "Test Case '-[TaptionUITests.BatchCaptionQueuePhysicalDeviceUITests "
        "testStagedQueueRowsKeepFirstAndLastBoundariesOnDevice]' passed (41.506 seconds).",
        "Test Case '-[TaptionUITests.BatchCaptionQueuePhysicalDeviceUITests testSomethingElse]' "
        "skipped (0.001 seconds).",
        "Test Case '-[TaptionUITests.OtherUITests testUnrelated]' passed (1.0 seconds).",
    ])

    def test_class_filter_resolves_to_its_methods(self) -> None:
        summary = RUNNER.summarize_test_results(
            self.LOG, ["TaptionUITests/BatchCaptionQueuePhysicalDeviceUITests"]
        )
        self.assertEqual(summary["counts"], {"passed": 1, "failed": 0, "skipped": 0, "unknown": 0})
        self.assertEqual(summary["per_test"][0]["outcome"], "passed")
        self.assertEqual(
            summary["per_test"][0]["matched_methods"],
            [
                {"method": "testSomethingElse", "outcome": "skipped"},
                {
                    "method": "testStagedQueueRowsKeepFirstAndLastBoundariesOnDevice",
                    "outcome": "passed",
                },
            ],
        )

    def test_skip_stays_visible_in_the_breakdown(self) -> None:
        # Folding pass+skip into "passed" is only acceptable because the skip is
        # still recorded. If this assertion ever drops, the fold becomes a lie.
        summary = RUNNER.summarize_test_results(
            self.LOG, ["TaptionUITests/BatchCaptionQueuePhysicalDeviceUITests"]
        )
        outcomes = {m["method"]: m["outcome"] for m in summary["per_test"][0]["matched_methods"]}
        self.assertEqual(outcomes["testSomethingElse"], "skipped")

    def test_a_failing_method_fails_the_class(self) -> None:
        log = self.LOG + (
            "\nTest Case '-[TaptionUITests.BatchCaptionQueuePhysicalDeviceUITests testBoom]' "
            "failed (0.5 seconds)."
        )
        summary = RUNNER.summarize_test_results(
            log, ["TaptionUITests/BatchCaptionQueuePhysicalDeviceUITests"]
        )
        self.assertEqual(summary["per_test"][0]["outcome"], "failed")

    def test_method_filter_still_matches_exactly(self) -> None:
        summary = RUNNER.summarize_test_results(
            self.LOG,
            [
                "TaptionUITests/BatchCaptionQueuePhysicalDeviceUITests/"
                "testStagedQueueRowsKeepFirstAndLastBoundariesOnDevice"
            ],
        )
        self.assertEqual(summary["counts"]["passed"], 1)
        self.assertEqual(summary["counts"]["unknown"], 0)

    def test_a_class_with_no_matching_lines_is_still_unknown(self) -> None:
        # The honesty rule survives the fix: no log evidence, no pass.
        summary = RUNNER.summarize_test_results(
            self.LOG, ["TaptionUITests/NeverRanUITests"]
        )
        self.assertEqual(summary["counts"], {"passed": 0, "failed": 0, "skipped": 0, "unknown": 1})
        self.assertEqual(summary["per_test"][0]["matched_methods"], [])

    def test_class_filter_makes_xcodebuild_outcome_report_executed_tests(self) -> None:
        summary = RUNNER.summarize_test_results(
            self.LOG, ["TaptionUITests/BatchCaptionQueuePhysicalDeviceUITests"]
        )
        outcome = RUNNER.classify_xcodebuild_outcome(0, self.LOG, summary)
        self.assertTrue(outcome["requested_tests_executed"])
        self.assertEqual(outcome["executed_test_count"], 1)
        self.assertEqual(outcome["product_verdict"], "passed")


if __name__ == "__main__":
    unittest.main(verbosity=2)
