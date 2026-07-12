#!/usr/bin/env python3

import unittest

from analyze_interaction_signpost_metrics import evaluate


class InteractionSignpostMetricTests(unittest.TestCase):
    def metrics(self):
        rows = []
        for name in [
            "Frame Rate (scrub)",
            "Duration (scrub)",
            "Hitch Time Ratio (scrub)",
        ]:
            rows.append({
                "displayName": name,
                "measurements": [1, 2, 3, 4, 5],
                "unitOfMeasurement": "unit",
            })
        return [{"testRuns": [{"metrics": rows}]}]

    def logs(self):
        rows = []
        for _ in range(6):
            rows.append({
                "event": "performance_interaction_interval_started",
                "interaction": "scrub",
            })
            rows.append({
                "event": "performance_interaction_interval_completed",
                "interaction": "scrub",
                "duration_ms": 100,
            })
        return rows

    def test_complete_metric_and_log_bundle_passes(self):
        self.assertTrue(evaluate(self.metrics(), self.logs())["passed"])

    def test_missing_required_metric_fails(self):
        metrics = self.metrics()
        metrics[0]["testRuns"][0]["metrics"].pop()
        self.assertFalse(evaluate(metrics, self.logs())["passed"])

    def test_unpaired_app_intervals_fail(self):
        logs = self.logs()
        logs.pop()
        self.assertFalse(evaluate(self.metrics(), logs)["passed"])

    def test_zero_duration_fails(self):
        logs = self.logs()
        logs[1]["duration_ms"] = 0
        self.assertFalse(evaluate(self.metrics(), logs)["passed"])

    def test_optional_mean_thresholds_pass(self):
        result = evaluate(
            self.metrics(),
            self.logs(),
            minimum_frame_rate_mean=3,
            maximum_hitch_ratio_mean=3,
        )
        self.assertTrue(result["passed"])
        checks = {row["check"]: row for row in result["checks"]}
        self.assertEqual(checks["minimum_frame_rate_mean"]["actual"], 3)
        self.assertEqual(checks["maximum_hitch_ratio_mean"]["actual"], 3)

    def test_optional_frame_rate_mean_threshold_fails_closed(self):
        result = evaluate(
            self.metrics(),
            self.logs(),
            minimum_frame_rate_mean=3.1,
        )
        self.assertFalse(result["passed"])
        checks = {row["check"]: row for row in result["checks"]}
        self.assertFalse(checks["minimum_frame_rate_mean"]["passed"])

    def test_optional_hitch_ratio_mean_threshold_fails_closed(self):
        result = evaluate(
            self.metrics(),
            self.logs(),
            maximum_hitch_ratio_mean=2.9,
        )
        self.assertFalse(result["passed"])
        checks = {row["check"]: row for row in result["checks"]}
        self.assertFalse(checks["maximum_hitch_ratio_mean"]["passed"])


if __name__ == "__main__":
    unittest.main()
