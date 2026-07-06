#!/usr/bin/env python3
from __future__ import annotations

import json
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest


SCRIPT = Path(__file__).with_name("run_connected_ipad_taption_ui_tests.py")
REPO_ROOT = Path(__file__).resolve().parents[2]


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
        self.assertIn("Taption", command)
        self.assertIn("-destination", command)
        self.assertIn("platform=iOS,id=HARDWARE-IPAD-UDID", command)
        self.assertIn(
            "-only-testing:TaptionUITests/TaptionUITests/testEditorAutomationIdentifiersExist",
            command,
        )
        self.assertNotIn("platform=iOS Simulator", payload["command_text"])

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

    def test_proof_boundary_preserves_non_xcui_physical_requirements(self) -> None:
        source = SCRIPT.read_text(encoding="utf-8")

        self.assertIn("physical multi-touch", source)
        self.assertIn("real external keyboard", source)
        self.assertIn("manual feel proof", source)
        self.assertIn("simulator_substituted", source)


if __name__ == "__main__":
    unittest.main(verbosity=2)
