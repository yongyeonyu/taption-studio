#!/usr/bin/env python3
"""Tests for analyze_reactive_body_reeval_cost.py (perf overhaul benchmark gate)."""
import json
import re
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

import analyze_reactive_body_reeval_cost as gate

SCRIPT = Path(__file__).with_name("analyze_reactive_body_reeval_cost.py")


def _rows(*rows: dict) -> str:
    return "\n".join(json.dumps(r) for r in rows) + "\n"


def _run(flag_state: str, *, evals: int, builds: int, ticks: int, allocs: int) -> str:
    out = []
    for _ in range(evals):
        out.append({"event": "nle_reactive_body_eval", "fields": {"flag_state": flag_state}})
    for _ in range(builds):
        out.append({"event": "nle_cache_build", "fields": {"flag_state": flag_state, "cache": "visibleLayoutCache", "hit": True}})
    for i in range(ticks):
        out.append({"event": "nle_playback_tick", "fields": {"flag_state": flag_state}})
        out.append({"event": "nle_playback_tick_mainhop", "fields": {"flag_state": flag_state, "allocated": i < allocs}})
    return _rows(*out)


class SummarizeTests(unittest.TestCase):
    def test_counts_per_state(self) -> None:
        text = _run("off", evals=10, builds=10, ticks=5, allocs=5)
        states = gate.summarize(text)
        self.assertEqual(states["off"]["body_evals"], 10)
        self.assertEqual(states["off"]["cache_builds"]["visibleLayoutCache"], 10)
        self.assertEqual(states["off"]["playback_ticks"], 5)
        self.assertEqual(states["off"]["mainhop_allocations"], 5)

    def test_pair_shape_and_unknown_cache(self) -> None:
        text = _rows(
            {"name": "nle_reactive_body_eval", "fields": {"flag_state": "on"}},
            {"name": "nle_cache_build", "fields": {"flag_state": "on", "cache": "mysteryCache"}},
        )
        states = gate.summarize(text)
        self.assertEqual(states["on"]["body_evals"], 1)
        self.assertEqual(states["on"]["cache_builds_other"], 1)


class EvaluateTests(unittest.TestCase):
    def _summ(self, text: str) -> dict:
        return gate.summarize(text)

    def test_improvement_passes(self) -> None:
        baseline = self._summ(_run("off", evals=10, builds=10, ticks=5, allocs=5))
        candidate = self._summ(_run("on", evals=10, builds=3, ticks=5, allocs=0))
        result = gate.evaluate(baseline, candidate, max_alloc_per_tick=0.0)
        self.assertTrue(result["reactive_body_reeval_improved"], result["findings"])

    def test_cache_regression_fails(self) -> None:
        baseline = self._summ(_run("off", evals=10, builds=3, ticks=5, allocs=0))
        candidate = self._summ(_run("on", evals=10, builds=9, ticks=5, allocs=0))
        result = gate.evaluate(baseline, candidate, max_alloc_per_tick=0.0)
        self.assertFalse(result["reactive_body_reeval_improved"])
        self.assertIn("cache_regressed:visibleLayoutCache", result["findings"])

    def test_alloc_over_budget_fails(self) -> None:
        baseline = self._summ(_run("off", evals=10, builds=10, ticks=5, allocs=5))
        candidate = self._summ(_run("on", evals=10, builds=3, ticks=5, allocs=2))
        result = gate.evaluate(baseline, candidate, max_alloc_per_tick=0.0)
        self.assertFalse(result["reactive_body_reeval_improved"])
        self.assertIn("mainhop_alloc_per_tick_over_budget", result["findings"])

    def test_missing_instrumentation_fails_closed(self) -> None:
        baseline = self._summ(_run("off", evals=10, builds=10, ticks=5, allocs=5))
        result = gate.evaluate(baseline, {}, max_alloc_per_tick=0.0)
        self.assertFalse(result["reactive_body_reeval_improved"])
        self.assertIn("candidate_missing_flag_on_body_evals", result["findings"])


class CliExitCodeTests(unittest.TestCase):
    def _write(self, text: str) -> str:
        fh = tempfile.NamedTemporaryFile("w", suffix=".jsonl", delete=False)
        fh.write(text)
        fh.close()
        return fh.name

    def test_exit_zero_on_improvement(self) -> None:
        base = self._write(_run("off", evals=10, builds=10, ticks=5, allocs=5))
        cand = self._write(_run("on", evals=10, builds=2, ticks=5, allocs=0))
        completed = subprocess.run(
            [sys.executable, str(SCRIPT), "--baseline", base, "--candidate", cand],
            check=False, text=True, capture_output=True,
        )
        self.assertEqual(completed.returncode, 0, completed.stdout + completed.stderr)

    def test_exit_five_on_regression(self) -> None:
        base = self._write(_run("off", evals=10, builds=2, ticks=5, allocs=0))
        cand = self._write(_run("on", evals=10, builds=9, ticks=5, allocs=3))
        completed = subprocess.run(
            [sys.executable, str(SCRIPT), "--baseline", base, "--candidate", cand],
            check=False, text=True, capture_output=True,
        )
        self.assertEqual(completed.returncode, 5, completed.stdout + completed.stderr)


class PerfSignpostCacheParityTests(unittest.TestCase):
    """`PerfSignpost.Cache` (Swift) and this gate's ``AUDITED_CACHES`` (Python)
    are two hand-maintained lists in two languages. ``PerfSignpostTests.swift``
    locks the Swift side to itself, but nothing tied it to this gate — a rename
    or reordering on either side could silently split them and the gate would
    start bucketing a real cache into ``cache_builds_other``. This closes that
    cross-language axis by reading the raw values straight out of the Swift enum.
    """

    PERF_SIGNPOST_SWIFT = (
        SCRIPT.parent.parent
        / "Taption" / "Core" / "Common" / "Utilities" / "PerfSignpost.swift"
    )

    @staticmethod
    def _swift_cache_raw_values(text: str) -> list:
        values = []
        in_cache = False
        for line in text.splitlines():
            stripped = line.strip()
            if not in_cache:
                if "enum Cache" in stripped and "String" in stripped:
                    in_cache = True
                continue
            if stripped == "}":
                break
            match = re.match(r'case\s+\w+\s*=\s*"([^"]+)"', stripped)
            if match:
                values.append(match.group(1))
        return values

    def test_audited_caches_match_swift_cache_enum(self) -> None:
        self.assertTrue(
            self.PERF_SIGNPOST_SWIFT.exists(),
            f"PerfSignpost.swift not found at {self.PERF_SIGNPOST_SWIFT}",
        )
        swift_values = self._swift_cache_raw_values(
            self.PERF_SIGNPOST_SWIFT.read_text(encoding="utf-8")
        )
        self.assertEqual(len(swift_values), 7, swift_values)
        self.assertEqual(
            swift_values,
            gate.AUDITED_CACHES,
            "PerfSignpost.Cache raw values and AUDITED_CACHES drifted "
            "(order-sensitive). Update the Swift enum and this gate together.",
        )


if __name__ == "__main__":
    unittest.main()
