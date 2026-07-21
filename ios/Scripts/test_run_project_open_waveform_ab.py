#!/usr/bin/env python3
"""Locks the project-open waveform A/B host runner's plan-only 12-launch matrix.

Proves, without any device work, that run_project_open_waveform_ab.sh emits
exactly 12 launches from a single build/install, balanced across the OFF/ON
cold/warm groups, with every warm launch reusing its paired cold's staged media
and no unintended rebuild/reinstall.
"""
from __future__ import annotations

import collections
import json
from pathlib import Path
import subprocess
import unittest


REPO_ROOT = Path(__file__).resolve().parents[2]
SCRIPT = REPO_ROOT / "ios/Scripts/run_project_open_waveform_ab.sh"


def plan(**env: str) -> list[dict]:
    completed = subprocess.run(
        ["bash", str(SCRIPT)],
        check=False,
        text=True,
        capture_output=True,
        env={"PATH": "/usr/bin:/bin", "PLAN_ONLY": "1", **env},
    )
    assert completed.returncode == 0, completed.stderr + completed.stdout
    return json.loads(completed.stdout)


class ProjectOpenWaveformABRunnerTests(unittest.TestCase):
    def test_exactly_twelve_launches_one_build(self) -> None:
        rows = plan()
        self.assertEqual(len(rows), 12)
        self.assertEqual(sum(1 for r in rows if r["build"]), 1)
        self.assertEqual(sum(1 for r in rows if r["install"]), 1)
        # The single build/install is the very first launch.
        self.assertTrue(rows[0]["build"] and rows[0]["install"])
        self.assertTrue(all(not r["build"] for r in rows[1:]))

    def test_groups_are_balanced(self) -> None:
        tally = collections.Counter(r["group"] for r in plan())
        self.assertEqual(
            dict(tally),
            {"off_cold": 3, "off_warm": 3, "on_cold": 3, "on_warm": 3},
        )

    def test_warm_reuses_paired_cold_media_without_rebuild(self) -> None:
        rows = plan()
        for warm in [r for r in rows if not r["cold"]]:
            # A warm launch must skip build AND reuse staged media.
            self.assertTrue(warm["skip_build"], warm)
            self.assertTrue(warm["skip_media_copy"], warm)
            # Its paired cold (same reuse_flag + rep) staged the same namespace.
            paired = next(
                r for r in rows
                if r["cold"] and r["reuse_flag"] == warm["reuse_flag"] and r["rep"] == warm["rep"]
            )
            self.assertEqual(warm["media_namespace"], paired["media_namespace"])

    def test_cold_launches_stage_fresh_namespace(self) -> None:
        rows = plan()
        cold_namespaces = [r["media_namespace"] for r in rows if r["cold"]]
        self.assertEqual(len(cold_namespaces), len(set(cold_namespaces)))

    def test_flags_match_group(self) -> None:
        for r in plan():
            expected = "0" if r["group"].startswith("off") else "1"
            self.assertEqual(r["reuse_flag"], expected, r)

    def test_single_on_lifecycle_assertion_on_last_launch(self) -> None:
        rows = plan()
        lifecycle = [r for r in rows if r["lifecycle_assert"]]
        self.assertEqual(len(lifecycle), 1)
        self.assertEqual(lifecycle[0]["index"], 12)
        self.assertEqual(lifecycle[0]["reuse_flag"], "1")

    def test_repetitions_scale_the_matrix(self) -> None:
        rows = plan(REPETITIONS="2")
        self.assertEqual(len(rows), 8)
        self.assertEqual(sum(1 for r in rows if r["build"]), 1)


if __name__ == "__main__":
    unittest.main()
