#!/usr/bin/env python3
"""Unit tests for analyze_export_output.evaluate_export (pure verdict logic)."""

import unittest

from analyze_export_output import evaluate_export


def _check(result, name):
    for check in result["checks"]:
        if check["check"] == name:
            return check
    return None


class EvaluateExportTests(unittest.TestCase):
    def test_subtitle_only_pass(self):
        # 180s @ 30fps source; VFR output kept full length but collapsed frames.
        result = evaluate_export(
            mode="subtitle_only",
            output_duration=180.0,
            output_frame_count=600,        # ~cue boundaries, far below 5400 CFR
            source_duration=180.0,
            fps=30,
        )
        self.assertTrue(result["passed"])
        self.assertTrue(_check(result, "vfr_frame_collapse")["passed"])
        self.assertLess(_check(result, "vfr_frame_collapse")["collapse_ratio"], 0.2)

    def test_truncated_duration_fails(self):
        # Output ended at the last cue instead of full length → duration mismatch.
        result = evaluate_export(
            mode="subtitle_only",
            output_duration=140.0,
            output_frame_count=500,
            source_duration=180.0,
            fps=30,
        )
        self.assertFalse(result["passed"])
        self.assertFalse(_check(result, "duration_matches_source")["passed"])

    def test_one_frame_tolerance_passes(self):
        # Off by ~one frame (VFR final-frame lock) is within tolerance.
        result = evaluate_export(
            mode="subtitle_only",
            output_duration=180.0 + 1.0 / 30.0,
            output_frame_count=600,
            source_duration=180.0,
            fps=30,
        )
        self.assertTrue(_check(result, "duration_matches_source")["passed"])

    def test_empty_output_fails(self):
        result = evaluate_export(
            mode="subtitle_only",
            output_duration=180.0,
            output_frame_count=0,
            source_duration=180.0,
            fps=30,
        )
        self.assertFalse(result["passed"])
        self.assertFalse(_check(result, "has_frames")["passed"])

    def test_no_collapse_fails_when_ratio_capped(self):
        # Output has ~CFR frame count (no VFR collapse) and a strict cap is set.
        result = evaluate_export(
            mode="subtitle_only",
            output_duration=180.0,
            output_frame_count=5400,
            source_duration=180.0,
            fps=30,
            max_collapse_ratio=0.5,
        )
        self.assertFalse(result["passed"])
        self.assertFalse(_check(result, "vfr_frame_collapse")["passed"])

    def test_frame_count_cap(self):
        result = evaluate_export(
            mode="subtitle_only",
            output_duration=180.0,
            output_frame_count=800,
            source_duration=180.0,
            fps=30,
            max_frame_count=500,
        )
        self.assertFalse(result["passed"])
        self.assertFalse(_check(result, "frame_count_within_cap")["passed"])

    def test_burned_mode_skips_vfr_check(self):
        result = evaluate_export(
            mode="burned",
            output_duration=180.0,
            output_frame_count=5400,      # CFR is expected for the burned path
            source_duration=180.0,
            fps=30,
        )
        self.assertTrue(result["passed"])
        self.assertIsNone(_check(result, "vfr_frame_collapse"))

    def test_burned_duration_mismatch_fails(self):
        result = evaluate_export(
            mode="burned",
            output_duration=120.0,
            output_frame_count=3600,
            source_duration=180.0,
            fps=30,
        )
        self.assertFalse(result["passed"])


if __name__ == "__main__":
    unittest.main()
