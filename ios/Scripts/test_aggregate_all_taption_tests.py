#!/usr/bin/env python3
"""Unit tests for aggregate_all_taption_tests.py (KPD-219)."""

import json
import tempfile
import unittest
from pathlib import Path

import aggregate_all_taption_tests as agg


class NormalizeLaneTests(unittest.TestCase):
    def test_real_touch_shape_with_method_and_counts(self):
        raw = {
            "lane": "real-touch",
            "counts": {"passed": 2, "failed": 1, "skipped": 0, "unknown": 3},
            "per_test": [
                {"filter": "T/T/testA", "method": "testA", "outcome": "passed"},
                {"filter": "T/T/testB", "method": "testB", "outcome": "failed"},
            ],
        }
        lane = agg.normalize_lane(raw, "fallback")
        self.assertEqual(lane["lane"], "real-touch")
        # producer counts are trusted verbatim
        self.assertEqual(lane["counts"], {"passed": 2, "failed": 1, "skipped": 0, "unknown": 3})
        self.assertEqual(lane["per_test"][0], {"name": "testA", "outcome": "passed"})

    def test_counts_derived_from_per_test_when_absent(self):
        raw = {
            "per_test": [
                {"name": "a", "outcome": "passed"},
                {"name": "b", "outcome": "passed"},
                {"name": "c", "outcome": "failed"},
            ]
        }
        lane = agg.normalize_lane(raw, "console")
        self.assertEqual(lane["lane"], "console")
        self.assertEqual(lane["counts"], {"passed": 2, "failed": 1, "skipped": 0, "unknown": 0})

    def test_unknown_outcome_is_coerced(self):
        raw = {"per_test": [{"name": "x", "outcome": "weird"}]}
        lane = agg.normalize_lane(raw, "l")
        self.assertEqual(lane["per_test"][0]["outcome"], "unknown")
        self.assertEqual(lane["counts"]["unknown"], 1)


class LaneVerdictTests(unittest.TestCase):
    def test_pass_requires_executed_no_fail_no_unknown(self):
        self.assertEqual(agg.lane_verdict({"passed": 3, "failed": 0, "skipped": 1, "unknown": 0}), "pass")

    def test_unknown_forces_fail(self):
        self.assertEqual(agg.lane_verdict({"passed": 3, "failed": 0, "skipped": 0, "unknown": 1}), "fail")

    def test_failure_forces_fail(self):
        self.assertEqual(agg.lane_verdict({"passed": 3, "failed": 1, "skipped": 0, "unknown": 0}), "fail")

    def test_no_executed_is_empty(self):
        self.assertEqual(agg.lane_verdict({"passed": 0, "failed": 0, "skipped": 2, "unknown": 0}), "empty")


class AggregateTests(unittest.TestCase):
    def test_pass_across_lanes(self):
        lanes = [
            agg.normalize_lane({"per_test": [{"name": "a", "outcome": "passed"}]}, "console"),
            agg.normalize_lane({"per_test": [{"name": "b", "outcome": "passed"}]}, "real-touch"),
        ]
        summary = agg.aggregate(lanes)
        self.assertEqual(summary["overall"], "pass")
        self.assertEqual(summary["totals"]["passed"], 2)

    def test_one_lane_unknown_fails_overall(self):
        lanes = [
            agg.normalize_lane({"per_test": [{"name": "a", "outcome": "passed"}]}, "console"),
            agg.normalize_lane({"per_test": [{"name": "b", "outcome": "unknown"}]}, "real-touch"),
        ]
        self.assertEqual(agg.aggregate(lanes)["overall"], "fail")

    def test_no_lanes(self):
        self.assertEqual(agg.aggregate([])["overall"], "no_lanes")

    def test_all_skipped_is_empty(self):
        lanes = [agg.normalize_lane({"per_test": [{"name": "a", "outcome": "skipped"}]}, "console")]
        self.assertEqual(agg.aggregate(lanes)["overall"], "empty")

    def test_blocked_lane_is_blocked_not_fail(self):
        lanes = [
            agg.normalize_lane({"status": "blocked", "counts": {"passed": 0, "failed": 0, "skipped": 0, "unknown": 1},
                                "per_test": [{"name": "preflight", "outcome": "unknown"}]}, "real-touch"),
            agg.normalize_lane({"per_test": [{"name": "a", "outcome": "passed"}]}, "console"),
        ]
        summary = agg.aggregate(lanes)
        self.assertEqual(summary["overall"], "blocked")
        self.assertEqual(summary["lanes"][0]["verdict"], "blocked")

    def test_real_failure_dominates_blocked(self):
        lanes = [
            agg.normalize_lane({"status": "blocked", "counts": {"passed": 0, "failed": 0, "skipped": 0, "unknown": 1},
                                "per_test": []}, "real-touch"),
            agg.normalize_lane({"per_test": [{"name": "a", "outcome": "failed"}]}, "console"),
        ]
        self.assertEqual(agg.aggregate(lanes)["overall"], "fail")


class EndToEndTests(unittest.TestCase):
    def test_main_reads_lane_files_and_writes_report(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            (root / "real-touch-lane-summary.json").write_text(json.dumps({
                "lane": "real-touch",
                "counts": {"passed": 1, "failed": 0, "skipped": 0, "unknown": 0},
                "per_test": [{"method": "testDrag", "outcome": "passed"}],
            }))
            (root / "console-lane-summary.json").write_text(json.dumps({
                "lane": "console",
                "per_test": [{"name": "basic_features", "outcome": "passed"}],
            }))
            rc = agg.main(["--report-root", str(root), "--run-id", "run-x"])
            self.assertEqual(rc, 0)
            out = json.loads((root / "all-taption-tests-summary.json").read_text())
            self.assertEqual(out["overall"], "pass")
            self.assertEqual(out["run_id"], "run-x")
            self.assertEqual(len(out["lanes"]), 2)
            md = (root / "ALL_TAPTION_TESTS_REPORT.md").read_text()
            self.assertIn("All Taption Tests", md)
            self.assertIn("testDrag", md)

    def test_main_fail_exit_on_failure(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            (root / "console-lane-summary.json").write_text(json.dumps({
                "per_test": [{"name": "x", "outcome": "failed"}],
            }))
            self.assertEqual(agg.main(["--report-root", str(root)]), 1)

    def test_require_executed_exit_on_empty(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            self.assertEqual(agg.main(["--report-root", str(root), "--require-executed"]), 3)


if __name__ == "__main__":
    unittest.main()
