#!/usr/bin/env python3
from __future__ import annotations

import csv
import hashlib
import importlib.util
import json
import sys
import tempfile
import unittest
from pathlib import Path


SCRIPT = Path(__file__).with_name("evaluate_real_cut_analysis.py")
SPEC = importlib.util.spec_from_file_location("evaluate_real_cut_analysis", SCRIPT)
MODULE = importlib.util.module_from_spec(SPEC)
assert SPEC and SPEC.loader
sys.modules[SPEC.name] = MODULE
SPEC.loader.exec_module(MODULE)


class HarnessInputs:
    def __init__(self) -> None:
        self.temporary = tempfile.TemporaryDirectory()
        self.root = Path(self.temporary.name)
        self.video = self.root / "real-video.mp4"
        self.video.write_bytes(b"small-real-video-fixture")
        self.ground_truth_path = self.root / "real-video.cut-ground-truth.json"
        self.frames = [10, 30, 50, 70]

    def close(self) -> None:
        self.temporary.cleanup()

    def ground_truth(self) -> dict[str, object]:
        return {
            "schema": MODULE.GROUND_TRUTH_SCHEMA,
            "source_video_filename": self.video.name,
            "source_video_sha256": hashlib.sha256(self.video.read_bytes()).hexdigest(),
            "video": {
                "fps_numerator": 30,
                "fps_denominator": 1,
                "total_frames": 100,
                "duration_seconds": 100 / 30,
            },
            "annotation": {
                "authority": "user_confirmed",
                "boundary_definition": "first_frame_of_new_shot",
                "exact_frame_tolerance": 0,
                "boundaries": [{"frame": frame} for frame in self.frames],
            },
        }

    def results(self, frames_by_level: dict[int, list[int]] | None = None) -> dict[str, object]:
        frames_by_level = frames_by_level or {
            level: list(self.frames) for level in MODULE.LEVELS
        }
        return {
            "schema": MODULE.RESULTS_SCHEMA,
            "source_video": str(self.video),
            "source_video_sha256": hashlib.sha256(self.video.read_bytes()).hexdigest(),
            "source_fps": 30.0,
            "total_frames": 100,
            "runs": [
                {
                    "level": level,
                    "detected_frames": frames_by_level[level],
                    "boundaries": [
                        {"frame": frame, "kind": "test", "score": 1.0}
                        for frame in frames_by_level[level]
                    ],
                }
                for level in MODULE.LEVELS
            ],
        }

    def evaluate(
        self,
        results: dict[str, object] | None = None,
        *,
        tolerance_frames: int | None = None,
    ) -> dict[str, object]:
        return MODULE.evaluate(
            self.ground_truth(),
            results or self.results(),
            ground_truth_path=self.ground_truth_path,
            tolerance_frames=tolerance_frames,
        )


class RealCutAnalysisEvaluationTests(unittest.TestCase):
    def setUp(self) -> None:
        self.inputs = HarnessInputs()

    def tearDown(self) -> None:
        self.inputs.close()

    def test_perfect_21_level_result_passes(self) -> None:
        evaluation = self.inputs.evaluate()

        self.assertEqual(evaluation["status"], "passed")
        self.assertTrue(evaluation["summary"]["plus_10_exact_pass"])
        self.assertEqual(evaluation["summary"]["best_f1"]["score"], 1.0)
        self.assertEqual(evaluation["summary"]["first_full_recall"]["level"], -10)
        self.assertEqual(len(evaluation["levels"]), 21)
        self.assertTrue(all(row["f1"] == 1.0 for row in evaluation["levels"]))

    def test_source_identity_mismatches_are_rejected(self) -> None:
        mutations = (
            ("source_video_sha256", "b" * 64),
            ("source_fps", 29.97),
            ("total_frames", 101),
        )
        for field, value in mutations:
            with self.subTest(field=field):
                payload = self.inputs.results()
                payload[field] = value
                with self.assertRaises(MODULE.EvaluationError):
                    self.inputs.evaluate(payload)

        payload = self.inputs.results()
        self.inputs.video.write_bytes(b"changed-after-result")
        with self.assertRaises(MODULE.EvaluationError):
            self.inputs.evaluate(payload)

    def test_missing_and_duplicate_levels_are_rejected(self) -> None:
        missing = self.inputs.results()
        missing["runs"] = [row for row in missing["runs"] if row["level"] != 0]
        with self.assertRaisesRegex(MODULE.EvaluationError, "missing levels"):
            self.inputs.evaluate(missing)

        duplicate = self.inputs.results()
        duplicate["runs"].append(dict(duplicate["runs"][0]))
        with self.assertRaisesRegex(MODULE.EvaluationError, "duplicate result level"):
            self.inputs.evaluate(duplicate)

    def test_cumulative_detection_violation_is_rejected(self) -> None:
        frames_by_level = {level: list(self.inputs.frames) for level in MODULE.LEVELS}
        frames_by_level[-10] = [10, 30]
        frames_by_level[-9] = [10]

        with self.assertRaisesRegex(MODULE.EvaluationError, "cumulative violation"):
            self.inputs.evaluate(self.inputs.results(frames_by_level))

    def test_moved_frame_is_one_false_positive_and_one_false_negative(self) -> None:
        moved = [11, 30, 50, 70]
        frames_by_level = {level: list(moved) for level in MODULE.LEVELS}
        evaluation = self.inputs.evaluate(self.inputs.results(frames_by_level))
        row = evaluation["levels"][0]

        self.assertEqual(row["true_positive"], 3)
        self.assertEqual(row["false_positive"], 1)
        self.assertEqual(row["false_negative"], 1)
        self.assertEqual(row["false_frames"], [11])
        self.assertEqual(row["missed_frames"], [10])
        self.assertEqual(row["precision"], 0.75)
        self.assertEqual(row["recall"], 0.75)
        self.assertEqual(row["f1"], 0.75)

        relaxed = self.inputs.evaluate(
            self.inputs.results(frames_by_level),
            tolerance_frames=1,
        )
        self.assertEqual(relaxed["levels"][0]["true_positive"], 4)

    def test_best_first_full_recall_and_plus_ten_summary(self) -> None:
        lower = [10, 50, 70]
        full_with_false = [10, 20, 30, 40, 50, 60, 70, 80, 90]
        frames_by_level = {
            level: list(lower if level == -10 else full_with_false)
            for level in MODULE.LEVELS
        }
        evaluation = self.inputs.evaluate(self.inputs.results(frames_by_level))

        self.assertEqual(evaluation["summary"]["best_f1"]["first_level"], -10)
        self.assertEqual(evaluation["summary"]["first_full_recall"]["level"], -9)
        self.assertEqual(evaluation["summary"]["first_full_recall"]["false_positive"], 5)
        self.assertEqual(evaluation["summary"]["plus_10"]["true_positive"], 4)
        self.assertEqual(evaluation["summary"]["plus_10"]["false_positive"], 5)
        self.assertFalse(evaluation["summary"]["plus_10_exact_pass"])

    def test_report_set_is_atomic_non_overwriting_and_compact(self) -> None:
        evaluation = self.inputs.evaluate()
        output_dir = self.inputs.root / "report-set"
        outputs = MODULE.write_reports(output_dir, evaluation)
        original_json = outputs["json"].read_bytes()

        self.assertEqual(set(outputs), {"json", "csv"})
        with outputs["csv"].open(encoding="utf-8", newline="") as handle:
            rows = list(csv.DictReader(handle))
        self.assertEqual(len(rows), 21)
        self.assertEqual(rows[0]["level"], "-10")
        self.assertEqual(rows[-1]["level"], "10")

        with self.assertRaises(FileExistsError):
            MODULE.write_reports(output_dir, evaluation)
        self.assertEqual(outputs["json"].read_bytes(), original_json)


if __name__ == "__main__":
    unittest.main()
