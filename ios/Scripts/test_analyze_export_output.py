#!/usr/bin/env python3
"""Unit tests for analyze_export_output.evaluate_export (pure verdict logic)."""

import tempfile
import unittest
from pathlib import Path

from analyze_export_output import evaluate_cue_timing, evaluate_export, srt_cue_boundaries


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

    def test_cue_timing_passes_within_one_source_frame(self):
        result = evaluate_cue_timing(
            frame_pts=[0.0, 2.001667, 4.003333, 59.993333],
            cue_boundaries=[0.0, 2.0, 2.0, 4.0],
            fps=59.94005994,
        )
        self.assertTrue(result["passed"])
        self.assertEqual(result["cue_boundary_count"], 3)

    def test_cue_timing_fails_beyond_one_source_frame(self):
        result = evaluate_cue_timing(
            frame_pts=[0.0, 2.05, 4.0],
            cue_boundaries=[0.0, 2.0, 4.0],
            fps=30,
        )
        self.assertFalse(result["passed"])
        self.assertFalse(result["matches"][1]["passed"])

    def test_srt_parser_returns_unique_ready_boundaries(self):
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / "fixture.srt"
            path.write_text(
                "1\n00:00:00,000 --> 00:00:02,000\nFirst\n\n"
                "2\n00:00:02,000 --> 00:00:04,000\nSecond\n",
                encoding="utf-8",
            )
            self.assertEqual(srt_cue_boundaries(path), [0.0, 2.0, 2.0, 4.0])


if __name__ == "__main__":
    unittest.main()
