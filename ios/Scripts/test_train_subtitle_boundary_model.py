#!/usr/bin/env python3

import importlib.util
import math
import sys
import tempfile
import unittest
from pathlib import Path


SCRIPT = Path(__file__).with_name("train_subtitle_boundary_model.py")
SPEC = importlib.util.spec_from_file_location("train_subtitle_boundary_model", SCRIPT)
assert SPEC and SPEC.loader
MODULE = importlib.util.module_from_spec(SPEC)
sys.modules[SPEC.name] = MODULE
SPEC.loader.exec_module(MODULE)


class SubtitleBoundaryTrainingTests(unittest.TestCase):
    def test_vad_training_library_compiles_from_runtime_package(self):
        with tempfile.TemporaryDirectory() as temporary_directory:
            output = MODULE.compile_vad_library(
                SCRIPT.parents[2],
                Path(temporary_directory),
            )

            self.assertTrue(output.is_file())
            self.assertGreater(output.stat().st_size, 0)

    def test_feature_vector_is_fixed_order_and_frame_native(self):
        values = MODULE.boundary_feature_vector(
            gap_duration_frames=12,
            source_fps=30,
            left_duration_frames=90,
            right_duration_frames=60,
            left_text=" 끝? ",
            right_text="- 시작",
        )
        self.assertEqual(tuple(MODULE.FEATURE_NAMES), (
            "vad_gap_seconds",
            "left_duration_seconds",
            "right_duration_seconds",
            "left_character_count",
            "right_character_count",
            "left_characters_per_second",
            "right_characters_per_second",
            "left_ends_question",
            "left_ends_exclamation",
            "right_starts_dialogue_marker",
        ))
        self.assertEqual(len(values), len(MODULE.FEATURE_NAMES))
        self.assertTrue(math.isclose(values[0], 0.4))
        self.assertTrue(math.isclose(values[1], 3.0))
        self.assertTrue(math.isclose(values[2], 2.0))
        self.assertEqual(values[3], 2.0)
        self.assertEqual(values[4], 3.0)
        self.assertEqual(values[7:], (1.0, 0.0, 1.0))

    def test_nearest_frame_matches_nonnegative_away_from_zero_contract(self):
        self.assertEqual(MODULE.nearest_frame(1.5 / 30, 30), 2)
        self.assertEqual(MODULE.nearest_frame(1.49 / 30, 30), 1)
        self.assertEqual(MODULE.nearest_frame(-1, 30), 0)
        self.assertEqual(MODULE.nearest_frame(float("nan"), 30), 0)

    def test_media_split_is_deterministic_and_disjoint(self):
        keys = [f"media-{index}" for index in range(20)]
        first = MODULE.split_media_keys(keys, 42)
        second = MODULE.split_media_keys(list(reversed(keys)), 42)
        self.assertEqual(first, second)
        self.assertFalse(first["train"] & first["validation"])
        self.assertFalse(first["train"] & first["test"])
        self.assertFalse(first["validation"] & first["test"])
        self.assertEqual(set(keys), first["train"] | first["validation"] | first["test"])

    def test_promotion_requires_frame_and_ratio_improvement_on_held_out_media(self):
        values = dict(
            test_example_count=866,
            test_media_count=8,
            model_test_mae_ratio=0.1354,
            ratio_baseline_test_mae_ratio=0.2952,
            median_baseline_test_mae_ratio=0.1373,
            model_test_mae_frames=3.0,
            ratio_baseline_test_mae_frames=6.8,
            median_baseline_test_mae_frames=3.096,
            model_validation_mae_ratio=0.1969,
            median_baseline_validation_mae_ratio=0.2060,
            model_validation_mae_frames=2.91,
            median_baseline_validation_mae_frames=3.076,
        )
        self.assertTrue(MODULE.promotion_is_eligible(**values))
        self.assertFalse(MODULE.promotion_is_eligible(**(values | {
            "model_test_mae_frames": 3.05,
        })))
        self.assertFalse(MODULE.promotion_is_eligible(**(values | {
            "model_validation_mae_ratio": 0.21,
        })))

    def test_source_revision_covers_every_training_feature_and_target(self):
        original = MODULE.BoundaryExample(
            media_key="media",
            features=(0.4,) * len(MODULE.FEATURE_NAMES),
            target_ratio=0.6,
            target_frame=36,
            left_end_frame=30,
            right_start_frame=40,
        )
        changed = MODULE.BoundaryExample(
            media_key=original.media_key,
            features=(0.5,) + original.features[1:],
            target_ratio=original.target_ratio,
            target_frame=original.target_frame,
            left_end_frame=original.left_end_frame,
            right_start_frame=original.right_start_frame,
        )
        self.assertNotEqual(
            MODULE.example_source_revision([original]),
            MODULE.example_source_revision([changed]),
        )


if __name__ == "__main__":
    unittest.main()
