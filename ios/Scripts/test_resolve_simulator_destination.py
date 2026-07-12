#!/usr/bin/env python3

from __future__ import annotations

import json
from pathlib import Path
import subprocess
import sys
import unittest


SCRIPT_DIR = Path(__file__).resolve().parent
sys.path.insert(0, str(SCRIPT_DIR))

from resolve_simulator_destination import (  # noqa: E402
    destination_fields,
    resolve_simulator_udid,
    runtime_version,
)


PAYLOAD = {
    "devices": {
        "com.apple.CoreSimulator.SimRuntime.iOS-26-4": [
            {
                "name": "iPad Air 11-inch (M4)",
                "udid": "OLDER-UDID",
                "isAvailable": True,
            }
        ],
        "com.apple.CoreSimulator.SimRuntime.iOS-26-5": [
            {
                "name": "iPad Air 11-inch (M4)",
                "udid": "CURRENT-UDID",
                "isAvailable": True,
            },
            {
                "name": "iPad Pro 13-inch (M4)",
                "udid": "UNAVAILABLE-UDID",
                "isAvailable": False,
            },
        ],
    }
}


class ResolveSimulatorDestinationTests(unittest.TestCase):
    def test_destination_fields_trim_components(self) -> None:
        self.assertEqual(
            destination_fields("platform=iOS Simulator, name=iPad Air, OS=26.5"),
            {"platform": "iOS Simulator", "name": "iPad Air", "OS": "26.5"},
        )

    def test_runtime_version_decodes_simctl_identifier(self) -> None:
        self.assertEqual(
            runtime_version("com.apple.CoreSimulator.SimRuntime.iOS-26-5"),
            "26.5",
        )

    def test_explicit_id_wins_without_device_lookup(self) -> None:
        self.assertEqual(
            resolve_simulator_udid({}, "platform=iOS Simulator,id=EXPLICIT-UDID"),
            "EXPLICIT-UDID",
        )

    def test_name_and_os_select_exact_runtime(self) -> None:
        self.assertEqual(
            resolve_simulator_udid(
                PAYLOAD,
                "platform=iOS Simulator,name=iPad Air 11-inch (M4),OS=26.5",
            ),
            "CURRENT-UDID",
        )

    def test_latest_selects_highest_available_runtime(self) -> None:
        self.assertEqual(
            resolve_simulator_udid(
                PAYLOAD,
                "platform=iOS Simulator,name=iPad Air 11-inch (M4),OS=latest",
            ),
            "CURRENT-UDID",
        )

    def test_unavailable_or_wrong_runtime_is_rejected(self) -> None:
        with self.assertRaisesRegex(ValueError, "no available simulator"):
            resolve_simulator_udid(
                PAYLOAD,
                "platform=iOS Simulator,name=iPad Pro 13-inch (M4),OS=26.5",
            )
        with self.assertRaisesRegex(ValueError, "no available simulator"):
            resolve_simulator_udid(
                PAYLOAD,
                "platform=iOS Simulator,name=iPad Air 11-inch (M4),OS=26.6",
            )

    def test_cli_reads_simctl_json_from_stdin(self) -> None:
        completed = subprocess.run(
            [
                sys.executable,
                str(SCRIPT_DIR / "resolve_simulator_destination.py"),
                "--destination",
                "platform=iOS Simulator,name=iPad Air 11-inch (M4),OS=26.5",
            ],
            input=json.dumps(PAYLOAD),
            check=False,
            text=True,
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
        )
        self.assertEqual(completed.returncode, 0, completed.stderr)
        self.assertEqual(completed.stdout.strip(), "CURRENT-UDID")


if __name__ == "__main__":
    unittest.main(verbosity=2)
