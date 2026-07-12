#!/usr/bin/env python3

from __future__ import annotations

import unittest

from analyze_randomized_ui_smoke import evaluate


def trace() -> dict[str, object]:
    kinds = ["button_tap", "canvas_tap", "canvas_swipe", "dismiss_button"]
    return {
        "schema": "taption.randomized_ui_smoke.v1",
        "seed": 20260712,
        "requested_steps": 16,
        "completed_steps": 16,
        "final_state": "running_foreground",
        "failures": [],
        "actions": [
            {"step": index, "kind": kinds[index % len(kinds)], "detail": "fixture"}
            for index in range(16)
        ],
    }


class RandomizedUISmokeAnalysisTests(unittest.TestCase):
    def test_complete_diverse_trace_passes(self) -> None:
        result = evaluate(trace())
        self.assertTrue(result["passed"], result)
        self.assertEqual(len(result["action_kinds"]), 4)

    def test_short_or_incomplete_trace_fails(self) -> None:
        payload = trace()
        payload["completed_steps"] = 8
        payload["actions"] = payload["actions"][:8]  # type: ignore[index]
        result = evaluate(payload)
        self.assertFalse(result["passed"])
        failed = {row["check"] for row in result["checks"] if not row["passed"]}
        self.assertIn("minimum_steps", failed)
        self.assertIn("all_requested_steps_completed", failed)

    def test_foreground_exit_or_failure_fails(self) -> None:
        payload = trace()
        payload["final_state"] = "running_background"
        payload["failures"] = ["app_left_foreground_at_step_7"]
        result = evaluate(payload)
        self.assertFalse(result["passed"])
        failed = {row["check"] for row in result["checks"] if not row["passed"]}
        self.assertIn("no_failures", failed)
        self.assertIn("app_remained_foreground", failed)

    def test_low_action_diversity_fails(self) -> None:
        payload = trace()
        payload["actions"] = [
            {"step": index, "kind": "canvas_tap", "detail": "fixture"}
            for index in range(16)
        ]
        result = evaluate(payload)
        self.assertFalse(result["passed"])
        self.assertEqual(result["action_kinds"], ["canvas_tap"])


if __name__ == "__main__":
    unittest.main(verbosity=2)
