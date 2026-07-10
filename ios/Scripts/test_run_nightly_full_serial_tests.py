#!/usr/bin/env python3
"""Locks the nightly full-serial runner's command contract (DEX-135 lane).

The KPD-094 closure baseline is serial single-worker execution of the whole
TaptionTests target with a dedicated timestamped xcresult. If the runner ever
drops -parallel-testing-enabled NO, stops writing a per-run bundle, or loses
its bounded-log contract, nightly results silently stop being comparable to
that baseline. These tests exercise the device-free PRINT_NIGHTLY_COMMAND seam.
"""
from __future__ import annotations

import json
from pathlib import Path
import subprocess
import unittest


REPO_ROOT = Path(__file__).resolve().parents[2]
SCRIPT = REPO_ROOT / "ios/Scripts/run_nightly_full_serial_tests.sh"


def resolve_command(**env: str) -> dict:
    completed = subprocess.run(
        ["bash", str(SCRIPT)],
        check=False,
        text=True,
        capture_output=True,
        env={"PATH": "/usr/bin:/bin", "PRINT_NIGHTLY_COMMAND": "1", **env},
    )
    assert completed.returncode == 0, completed.stderr + completed.stdout
    return json.loads(completed.stdout.strip().splitlines()[-1])


class NightlyFullSerialRunnerTests(unittest.TestCase):
    def test_default_command_contract(self) -> None:
        resolved = resolve_command(NIGHTLY_STAMP="20990101T000000Z")
        command = resolved["command"]
        self.assertIn("-parallel-testing-enabled NO", command)
        self.assertIn("-only-testing:TaptionTests", command)
        self.assertIn("-scheme Taption", command)
        self.assertIn("iPad Air 11-inch (M4)", command)
        self.assertIn(
            "Reports/TestResults/nightly-full-serial-20990101T000000Z.xcresult",
            command,
        )
        self.assertTrue(
            resolved["result_bundle"].endswith(
                "Reports/TestResults/nightly-full-serial-20990101T000000Z.xcresult"
            )
        )
        self.assertTrue(
            resolved["log_file"].endswith(
                "Reports/Logs/nightly-full-serial-20990101T000000Z.log"
            )
        )
        self.assertEqual(resolved["log_tail_lines"], 400)

    def test_env_overrides_flow_into_command(self) -> None:
        resolved = resolve_command(
            NIGHTLY_STAMP="20990101T000000Z",
            SCHEME="TaptionBeta",
            DESTINATION="platform=iOS Simulator,name=iPhone 16",
            TEST_TARGET="TaptionUITests",
            LOG_TAIL_LINES="50",
        )
        command = resolved["command"]
        self.assertIn("-scheme TaptionBeta", command)
        self.assertIn("iPhone 16", command)
        self.assertIn("-only-testing:TaptionUITests", command)
        self.assertIn("-parallel-testing-enabled NO", command)
        self.assertEqual(resolved["log_tail_lines"], 50)

    def test_stamp_defaults_to_utc_when_not_injected(self) -> None:
        resolved = resolve_command()
        bundle = resolved["result_bundle"]
        self.assertIn("nightly-full-serial-", bundle)
        self.assertTrue(bundle.endswith("Z.xcresult"))

    def test_print_seam_does_not_create_artifacts(self) -> None:
        stamp = "20990102T000000Z"
        resolve_command(NIGHTLY_STAMP=stamp)
        bundle = REPO_ROOT / (
            "ios/Reports/TestResults/nightly-full-serial-%s.xcresult" % stamp
        )
        log = REPO_ROOT / ("ios/Reports/Logs/nightly-full-serial-%s.log" % stamp)
        self.assertFalse(bundle.exists())
        self.assertFalse(log.exists())


if __name__ == "__main__":
    unittest.main()
