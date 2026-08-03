#!/usr/bin/env python3
"""Tests for pull_taption_tests_runs.sh argument/plan logic (KPD-151 slice 5).

Exercises the device-free --print-commands seam: the resolved devicectl copy
contract (index + selected runs), device-id resolution, selection modes
(--run-id / --latest / --all / --list), and usage errors. No device or Xcode is
required — the seam prints the command plan as JSON and exits before any real
work.
"""
from __future__ import annotations

import json
from pathlib import Path
import subprocess
import tempfile
import unittest


REPO_ROOT = Path(__file__).resolve().parents[2]
SCRIPT = REPO_ROOT / "ios/Scripts/pull_taption_tests_runs.sh"
INDEX_LINES = [
    {"run_id": "20260711T035500Z", "plan": "stt", "started_at": "2026-07-11T03:55:00.000Z",
     "ended_at": "", "outcome": "aborted", "artifact_count": 0},
    {"run_id": "20260711T045500Z", "plan": "nle_playback", "started_at": "2026-07-11T04:55:00.000Z",
     "ended_at": "2026-07-11T05:00:00.000Z", "outcome": "completed", "artifact_count": 1},
    {"run_id": "20260711T065500Z", "plan": "basic_features", "started_at": "2026-07-11T06:55:00.000Z",
     "ended_at": "2026-07-11T07:00:00.000Z", "outcome": "completed", "artifact_count": 2},
]


def write_index(directory: Path) -> Path:
    path = directory / "index.jsonl"
    path.write_text(
        "".join(json.dumps(line, sort_keys=True) + "\n" for line in INDEX_LINES),
        encoding="utf-8",
    )
    return path


def run_print(*args: str, **env: str) -> subprocess.CompletedProcess[str]:
    return subprocess.run(
        ["bash", str(SCRIPT), "--print-commands", *args],
        check=False,
        text=True,
        capture_output=True,
        env={"PATH": "/usr/bin:/bin:/usr/local/bin", **env},
    )


def run_raw(*args: str, **env: str) -> subprocess.CompletedProcess[str]:
    return subprocess.run(
        ["bash", str(SCRIPT), *args],
        check=False,
        text=True,
        capture_output=True,
        env={"PATH": "/usr/bin:/bin:/usr/local/bin", **env},
    )


class PrintCommandsRunIdTests(unittest.TestCase):
    def plan(self, *args: str, **env: str) -> dict:
        result = run_print(*args, **env)
        self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
        return json.loads(result.stdout)

    def test_run_id_plan_shape(self) -> None:
        plan = self.plan(
            "--run-id", "20260711T045500Z",
            "--device", "DEV123",
            "--reports-dir", "/work/Reports/TaptionTests",
        )
        self.assertEqual(plan["device_id"], "DEV123")
        self.assertEqual(plan["bundle_id"], "com.taption.studio")
        self.assertEqual(plan["domain_type"], "appDataContainer")
        self.assertEqual(plan["select"], "one")
        self.assertEqual(plan["run_ids"], ["20260711T045500Z"])
        self.assertEqual(
            plan["index"]["remote_source"], "Documents/TaptionTests/index.jsonl"
        )
        self.assertEqual(
            plan["index"]["local_destination"],
            "/work/Reports/TaptionTests/index.jsonl",
        )

    def test_run_copy_from_argv_is_exact(self) -> None:
        plan = self.plan(
            "--run-id", "R1", "--device", "DEV9",
            "--reports-dir", "/r",
        )
        run = plan["runs"][0]
        self.assertEqual(run["remote_source"], "Documents/TaptionTests/Runs/R1")
        self.assertEqual(run["final_destination"], "/r/R1")
        self.assertEqual(run["staging_destination"], "/r/.R1.partial")
        self.assertEqual(
            run["copy_from_argv"],
            [
                "xcrun", "devicectl", "device", "copy", "from",
                "--device", "DEV9",
                "--domain-type", "appDataContainer",
                "--domain-identifier", "com.taption.studio",
                "--source", "Documents/TaptionTests/Runs/R1",
                "--destination", "/r/.R1.partial",
            ],
        )

    def test_device_id_from_env(self) -> None:
        plan = self.plan("--run-id", "R1", DEVICE_ID="ENVDEV")
        self.assertEqual(plan["device_id"], "ENVDEV")

    def test_device_placeholder_when_unresolved(self) -> None:
        plan = self.plan("--run-id", "R1")
        self.assertEqual(plan["device_id"], "<device-id>")

    def test_min_executed_forwarded(self) -> None:
        plan = self.plan("--run-id", "R1", "--min-executed", "3")
        self.assertEqual(plan["min_executed"], 3)


class PrintCommandsSelectionTests(unittest.TestCase):
    def plan_with_index(self, *args: str) -> dict:
        with tempfile.TemporaryDirectory() as tmp:
            index = write_index(Path(tmp))
            result = run_print(*args, "--index-file", str(index),
                               "--reports-dir", "/r", "--device", "D")
            self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
            return json.loads(result.stdout)

    def test_all_expands_every_run(self) -> None:
        plan = self.plan_with_index("--all")
        self.assertEqual(plan["select"], "all")
        self.assertEqual(
            plan["run_ids"],
            ["20260711T035500Z", "20260711T045500Z", "20260711T065500Z"],
        )
        self.assertEqual(len(plan["runs"]), 3)

    def test_latest_selects_greatest_started_at(self) -> None:
        plan = self.plan_with_index("--latest")
        self.assertEqual(plan["select"], "latest")
        self.assertEqual(plan["run_ids"], ["20260711T065500Z"])

    def test_list_pulls_index_only(self) -> None:
        plan = self.plan_with_index("--list")
        self.assertEqual(plan["select"], "list")
        self.assertEqual(plan["run_ids"], [])
        self.assertEqual(plan["runs"], [])

    def test_all_without_index_file_defers_resolution(self) -> None:
        # Without an index (real run pulls it from the device first), the plan
        # still prints the index copy contract and an empty run list.
        result = run_print("--all", "--device", "D", "--reports-dir", "/r")
        self.assertEqual(result.returncode, 0, result.stderr)
        plan = json.loads(result.stdout)
        self.assertEqual(plan["run_ids"], [])
        self.assertIn("copy_from_argv", plan["index"])


class UsageTests(unittest.TestCase):
    def test_no_selection_is_usage_error(self) -> None:
        result = run_raw("--device", "D")
        self.assertEqual(result.returncode, 2)
        self.assertIn("exactly one", result.stderr)

    def test_two_selections_rejected(self) -> None:
        result = run_raw("--all", "--latest")
        self.assertEqual(result.returncode, 2)

    def test_unknown_argument_rejected(self) -> None:
        result = run_raw("--nope")
        self.assertEqual(result.returncode, 2)

    def test_run_id_requires_value(self) -> None:
        result = run_raw("--run-id")
        self.assertEqual(result.returncode, 2)

    def test_unsafe_run_id_rejected(self) -> None:
        for bad in ("../evil", "a/b", "..", ".hidden"):
            result = run_print("--run-id", bad, "--device", "D")
            self.assertEqual(result.returncode, 2, f"{bad!r} should be rejected")
            self.assertIn("unsafe --run-id", result.stderr)

    def test_safe_run_id_accepted(self) -> None:
        result = run_print("--run-id", "20260711T045500Z", "--device", "D")
        self.assertEqual(result.returncode, 0, result.stderr)

    def test_help_exits_zero(self) -> None:
        result = run_raw("--help")
        self.assertEqual(result.returncode, 0)
        self.assertIn("pull_taption_tests_runs", result.stdout)


if __name__ == "__main__":
    unittest.main()
