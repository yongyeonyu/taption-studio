#!/usr/bin/env python3
from __future__ import annotations

import argparse
import csv
import hashlib
import importlib.util
import json
import sys
import tempfile
import unittest
from pathlib import Path
from unittest import mock


SCRIPT = Path(__file__).with_name("evaluate_cut_analysis_level_ladder.py")
SPEC = importlib.util.spec_from_file_location("evaluate_cut_analysis_level_ladder", SCRIPT)
MODULE = importlib.util.module_from_spec(SPEC)
assert SPEC and SPEC.loader
sys.modules[SPEC.name] = MODULE
SPEC.loader.exec_module(MODULE)


class HarnessInputs:
    def __init__(self) -> None:
        self.temporary = tempfile.TemporaryDirectory()
        self.root = Path(self.temporary.name)
        self.video = self.root / "taption-cut-analysis-level-ladder-v1.mp4"
        self.video.write_bytes(b"deterministic-fixture-video")
        self.package_root = self.root / "TaptionCutAnalysisKit"
        (self.package_root / "Sources" / "TaptionCutAnalysisKit").mkdir(parents=True)
        (self.package_root / "Package.swift").write_text("// package\n", encoding="utf-8")
        (self.package_root / "Sources" / "TaptionCutAnalysisKit" / "Library.swift").write_text(
            "public struct Library {}\n",
            encoding="utf-8",
        )
        self.executable = self.root / "TaptionCutLab"
        self.executable.write_bytes(b"release-executable")
        self.profile_manifest = json.dumps(
            {
                "levels": [
                    {"cost_units": index + 1, "level": level}
                    for index, level in enumerate(MODULE.LEVELS)
                ],
                "schema": MODULE.PROFILE_SCHEMA,
            },
            sort_keys=True,
            separators=(",", ":"),
        )

    def close(self) -> None:
        self.temporary.cleanup()

    def ground_truth(self) -> dict[str, object]:
        boundaries = [
            {
                "frame": (index + 1) * 45,
                "minimum_level": -10 + index // 3,
                "kind": "fixture",
                "variant": f"v{index % 3}",
            }
            for index in range(63)
        ]
        return {
            "schema": MODULE.GROUND_TRUTH_SCHEMA,
            "video": {
                "fps": 30.0,
                "frame_count": 2880,
                "duration_seconds": 96.0,
                "sha256": hashlib.sha256(self.video.read_bytes()).hexdigest(),
            },
            "contract": {
                **MODULE.canonical_contract(),
                "timing": "median total time must be non-decreasing by level within measurement tolerance",
            },
            "boundaries": boundaries,
            "expected_frames_by_level": {
                str(level): [row["frame"] for row in boundaries if row["minimum_level"] <= level]
                for level in MODULE.LEVELS
            },
        }

    def results(
        self,
        *,
        repetitions: int = MODULE.CANONICAL_TIMING_REPETITIONS,
        offset_frames: int = 0,
        flat_timing: bool = False,
        timing_increment: float = 0.1,
        mode: str = "cold",
    ) -> dict[str, object]:
        ground_truth = self.ground_truth()
        rows: list[dict[str, object]] = []
        run_order = 0
        for repetition in range(1, repetitions + 1):
            for level in MODULE.balanced_level_order(list(MODULE.LEVELS), repetition):
                expected = [
                    row["frame"] + offset_frames
                    for row in ground_truth["boundaries"]
                    if row["minimum_level"] <= level
                ]
                total = 1.0 if flat_timing else 1.0 + (level + 10) * timing_increment + repetition * 0.001
                run_order += 1
                rows.append(
                    {
                        "level": level,
                        "repetition": repetition,
                        "run_order": run_order,
                        "cache_mode": "shared" if mode == "tune" else "cold",
                        "cost_units": level + 11,
                        "detected_frames": expected,
                        "decode_seconds": total * 0.4,
                        "feature_extraction_seconds": total * 0.3,
                        "candidate_seconds": total * 0.2,
                        "refinement_seconds": total * 0.1,
                        "verification_seconds": total * 0.05,
                        "analysis_seconds": total * 0.6,
                        "total_seconds": total,
                        "peak_rss_bytes": 32 * 1024 * 1024 + run_order * 1024,
                        "physical_footprint_start_bytes": 20 * 1024 * 1024,
                        "physical_footprint_end_bytes": 21 * 1024 * 1024,
                        "physical_footprint_peak_bytes": 24 * 1024 * 1024,
                        "decoded_frame_count": 2880,
                        "tuning_telemetry": {"vision_request_count": 10 * (level + 11)},
                    }
                )
        return {
            "schema": MODULE.RESULTS_SCHEMA,
            "mode": mode,
            "source_video": str(self.video),
            "source_video_sha256": ground_truth["video"]["sha256"],
            "fixture_identity": MODULE.GROUND_TRUTH_SCHEMA,
            "source_fps": 30.0,
            "total_frames": 2880,
            "shared_feature_cache": mode == "tune",
            "measurement_repetitions": repetitions,
            "unrecorded_warmup_runs": 0 if mode == "tune" else 1,
            "run_order_strategy": MODULE.RUN_ORDER_STRATEGY,
            "peak_rss_semantics": MODULE.PEAK_RSS_SEMANTICS,
            "physical_footprint_semantics": MODULE.PHYSICAL_FOOTPRINT_SEMANTICS,
            "package_root": str(self.package_root),
            "package_source_sha256": MODULE.package_source_sha256(self.package_root),
            "executable_path": str(self.executable),
            "executable_sha256": MODULE.sha256_file(self.executable),
            "profile_origin": "bundled",
            "profile_manifest": self.profile_manifest,
            "profile_sha256": hashlib.sha256(self.profile_manifest.encode()).hexdigest(),
            "build_configuration": "release",
            "runs": rows,
        }


class CutAnalysisLevelLadderEvaluationTests(unittest.TestCase):
    def setUp(self) -> None:
        self.inputs = HarnessInputs()

    def tearDown(self) -> None:
        self.inputs.close()

    def test_perfect_canonical_ladder_passes_all_gates(self) -> None:
        evaluation = MODULE.evaluate(self.inputs.ground_truth(), self.inputs.results())
        self.assertEqual(evaluation["status"], "passed")
        self.assertTrue(evaluation["summary"]["seal_pass"])
        self.assertEqual(evaluation["settings"]["minimum_timing_repetitions"], 7)
        self.assertEqual(evaluation["levels"][0]["expected"], 3)
        self.assertEqual(evaluation["levels"][10]["expected"], 33)
        self.assertEqual(evaluation["levels"][-1]["matched"], 63)

    def test_supported_4k_fixture_schema_uses_its_own_identity(self) -> None:
        ground_truth = self.inputs.ground_truth()
        ground_truth["schema"] = "taption_cut_analysis_cinematic_4k_v2"
        results = self.inputs.results()
        results["fixture_identity"] = ground_truth["schema"]

        evaluation = MODULE.evaluate(ground_truth, results)

        self.assertEqual(evaluation["status"], "passed")
        self.assertEqual(
            evaluation["inputs"]["ground_truth_schema"],
            ground_truth["schema"],
        )

    def test_real_flow_fixture_accepts_output_frames_and_exact_contract(self) -> None:
        ground_truth = self.inputs.ground_truth()
        ground_truth["schema"] = MODULE.REAL_FLOW_GROUND_TRUTH_SCHEMA
        ground_truth["contract"]["boundary_match_tolerance_frames"] = 0
        for row in ground_truth["boundaries"]:
            row["output_frame"] = row.pop("frame")
            row["removed_frames"] = max(1, 11 - row["minimum_level"])
            row.pop("kind")
            row.pop("variant")
        results = self.inputs.results()
        results["fixture_identity"] = ground_truth["schema"]

        evaluation = MODULE.evaluate(
            ground_truth,
            results,
            exploratory=True,
            tolerance_frames=0,
            minimum_timing_repetitions=7,
        )

        self.assertEqual(evaluation["status"], "exploratory_passed")
        self.assertEqual(evaluation["levels"][-1]["matched"], 63)

    def test_controlled_flow_fixtures_accept_manifest_owned_affine_truth(self) -> None:
        for schema in MODULE.CONTROLLED_FLOW_GROUND_TRUTH_SCHEMAS:
            with self.subTest(schema=schema):
                ground_truth = self.inputs.ground_truth()
                ground_truth["schema"] = schema
                for index, row in enumerate(ground_truth["boundaries"]):
                    row["output_frame"] = row.pop("frame")
                    row["source_frames_removed"] = 0
                    row["variant_name"] = f"affine_{index % 3}"
                    row.pop("kind")
                    row.pop("variant")
                results = self.inputs.results()
                results["fixture_identity"] = ground_truth["schema"]

                evaluation = MODULE.evaluate(ground_truth, results)

                self.assertEqual(evaluation["status"], "passed")
                self.assertEqual(evaluation["levels"][-1]["matched"], 63)

    def test_fixture_identity_may_differ_from_supported_schema(self) -> None:
        ground_truth = self.inputs.ground_truth()
        ground_truth["schema"] = next(
            schema
            for schema in MODULE.CONTROLLED_FLOW_GROUND_TRUTH_SCHEMAS
            if schema.endswith("_v3")
        )
        ground_truth["fixture_identity"] = "taption-controlled-4k-flow-ladder-v3"
        for index, row in enumerate(ground_truth["boundaries"]):
            row["output_frame"] = row.pop("frame")
            row["source_frames_removed"] = 0
            row["variant_name"] = f"affine_{index % 3}"
            row.pop("kind")
            row.pop("variant")
        results = self.inputs.results()
        results["fixture_identity"] = ground_truth["fixture_identity"]

        evaluation = MODULE.evaluate(ground_truth, results)

        self.assertEqual(evaluation["status"], "passed")
        self.assertEqual(
            evaluation["inputs"]["ground_truth_schema"],
            ground_truth["schema"],
        )

    def test_one_frame_shift_fails_exact_frame_contract(self) -> None:
        payload = self.inputs.results()
        for run in payload["runs"]:
            run["detected_frames"] = [
                frame + (1 if index % 2 else -1)
                for index, frame in enumerate(run["detected_frames"])
            ]
        evaluation = MODULE.evaluate(self.inputs.ground_truth(), payload)
        self.assertEqual(evaluation["status"], "failed")
        self.assertEqual(evaluation["levels"][-1]["matched"], 0)

    def test_missed_extra_and_non_monotonic_detection_fail(self) -> None:
        payload = self.inputs.results()
        for run in payload["runs"]:
            if run["level"] == 0:
                run["detected_frames"] = run["detected_frames"][:-1] + [2000]
        evaluation = MODULE.evaluate(self.inputs.ground_truth(), payload)
        zero = evaluation["levels"][10]
        self.assertEqual(evaluation["status"], "failed")
        self.assertEqual(zero["missed"], 1)
        self.assertEqual(zero["extra"], 1)
        self.assertFalse(evaluation["summary"]["detection_monotonic_pass"])

    def _partial(self, payload: dict, keep_level_offset: int) -> dict:
        """Keep only boundaries whose minimum level is at least
        `keep_level_offset` below each run's level (a weaker detector)."""
        truth = {row["frame"]: row["minimum_level"] for row in self.inputs.ground_truth()["boundaries"]}
        for run in payload["runs"]:
            run["detected_frames"] = [
                frame for frame in run["detected_frames"]
                if truth.get(frame, -99) <= run["level"] - keep_level_offset
            ]
        return payload

    def test_reference_gate_accepts_superset_of_reference_and_rejects_negative_control(self) -> None:
        reference = self._partial(self.inputs.results(repetitions=1), 2)
        candidate = self.inputs.results(repetitions=1)
        corrupted = self.inputs.results(repetitions=1, offset_frames=1)
        gate = MODULE.evaluate_reference_gate(
            self.inputs.ground_truth(), candidate, reference, corrupted
        )
        self.assertEqual(gate["status"], "passed")
        self.assertTrue(gate["negative_control_rejected"])
        self.assertTrue(gate["candidate"]["timing_pass"])

    def test_reference_gate_fails_when_a_reference_boundary_is_lost(self) -> None:
        reference = self.inputs.results(repetitions=1)
        candidate = self._partial(self.inputs.results(repetitions=1), 1)
        corrupted = self.inputs.results(repetitions=1, offset_frames=1)
        gate = MODULE.evaluate_reference_gate(
            self.inputs.ground_truth(), candidate, reference, corrupted
        )
        self.assertEqual(gate["status"], "failed")
        lost = [row for row in gate["candidate"]["levels"] if row["lost_reference_frames"]]
        self.assertTrue(lost)

    def test_reference_gate_reports_but_does_not_enforce_losses_outside_selected_levels(self) -> None:
        reference = self.inputs.results(repetitions=1)
        candidate = self.inputs.results(repetitions=1)
        truth = {row["frame"]: row["minimum_level"] for row in self.inputs.ground_truth()["boundaries"]}
        lost_frame = next(frame for frame, level in truth.items() if level == 0)
        for run in candidate["runs"]:
            if run["level"] in (0, 1):
                run["detected_frames"] = [f for f in run["detected_frames"] if f != lost_frame]
        corrupted = self.inputs.results(repetitions=1, offset_frames=1)
        everywhere = MODULE.evaluate_reference_gate(
            self.inputs.ground_truth(), candidate, reference, corrupted
        )
        self.assertEqual(everywhere["status"], "failed")
        product = MODULE.evaluate_reference_gate(
            self.inputs.ground_truth(), candidate, reference, corrupted, {-8, -3, 5, 6, 8, 9}
        )
        self.assertEqual(product["status"], "passed")
        self.assertEqual(product["candidate"]["unenforced_reference_losses"], {"0": [lost_frame], "1": [lost_frame]})

    def test_reference_gate_fails_when_negative_control_is_not_rejected(self) -> None:
        reference = self.inputs.results(repetitions=1)
        candidate = self.inputs.results(repetitions=1)
        not_corrupted = self.inputs.results(repetitions=1)
        gate = MODULE.evaluate_reference_gate(
            self.inputs.ground_truth(), candidate, reference, not_corrupted
        )
        self.assertFalse(gate["negative_control_rejected"])
        self.assertEqual(gate["status"], "failed")

    def test_reference_gate_rejects_extra_boundary_and_faster_higher_level(self) -> None:
        reference = self.inputs.results(repetitions=1)
        corrupted = self.inputs.results(repetitions=1, offset_frames=1)
        extra = self.inputs.results(repetitions=1)
        for run in extra["runs"]:
            if run["level"] == 3:
                run["detected_frames"] = run["detected_frames"] + [2000]
        gate = MODULE.evaluate_reference_gate(self.inputs.ground_truth(), extra, reference, corrupted)
        self.assertEqual(gate["status"], "failed")
        slower_low = self.inputs.results(repetitions=1)
        for run in slower_low["runs"]:
            if run["level"] == 5:
                self._set_total(run, 100.0)
        gate = MODULE.evaluate_reference_gate(self.inputs.ground_truth(), slower_low, reference, corrupted)
        self.assertFalse(gate["candidate"]["timing_pass"])
        self.assertFalse(gate["candidate"]["product_wall_time_pass"])
        self.assertEqual(gate["status"], "failed")

    @staticmethod
    def _set_total(run: dict, total: float) -> None:
        for field, share in (
            ("decode_seconds", 0.4), ("feature_extraction_seconds", 0.3),
            ("candidate_seconds", 0.2), ("refinement_seconds", 0.1),
            ("verification_seconds", 0.05),
        ):
            run[field] = total * share
        run["analysis_seconds"] = total * 0.6
        run["total_seconds"] = run["decode_seconds"] + run["analysis_seconds"]

    def _gate(self, candidate: dict) -> dict:
        reference = self.inputs.results(repetitions=1)
        corrupted = self.inputs.results(repetitions=1, offset_frames=1)
        return MODULE.evaluate_reference_gate(
            self.inputs.ground_truth(), candidate, reference, corrupted,
            set(MODULE.PRODUCT_LADDER_ENGINE_LEVELS),
        )

    def test_reference_gate_v2_records_rule_counters_and_product_steps(self) -> None:
        gate = self._gate(self.inputs.results(repetitions=3))
        self.assertEqual(gate["schema"], "taption_cut_analysis_reference_gate_v2")
        self.assertEqual(gate["status"], "passed")
        candidate = gate["candidate"]
        self.assertEqual(candidate["timing_rule"], MODULE.REFERENCE_GATE_TIMING_RULE)
        self.assertEqual(gate["timing_rule"], MODULE.REFERENCE_GATE_TIMING_RULE)
        self.assertTrue(candidate["work_monotonic_pass"])
        self.assertTrue(candidate["product_wall_time_pass"])
        self.assertEqual(candidate["timing"]["equal_work_pairs"], [])
        steps = candidate["timing"]["product_wall_time_steps"]
        self.assertEqual(
            [(step["from_level"], step["to_level"]) for step in steps],
            [(-8, -3), (-3, 5), (5, 6), (6, 8), (8, 9)],
        )
        self.assertTrue(all(step["wall_time_compared"] and step["verdict"] == "pass" for step in steps))
        self.assertEqual(len(candidate["timing"]["work_steps"]), 20)

    def test_reference_gate_fails_when_work_counters_decrease(self) -> None:
        candidate = self.inputs.results(repetitions=1)
        for run in candidate["runs"]:
            if run["level"] == 0:
                run["tuning_telemetry"]["vision_request_count"] = 5
        gate = self._gate(candidate)
        self.assertEqual(gate["status"], "failed")
        self.assertFalse(gate["candidate"]["work_monotonic_pass"])
        self.assertFalse(gate["candidate"]["timing_pass"])
        step = next(
            step for step in gate["candidate"]["timing"]["work_steps"]
            if (step["from_level"], step["to_level"]) == (-1, 0)
        )
        self.assertEqual(step["classification"], "decreasing_work")
        self.assertFalse(step["pass"])

    def test_reference_gate_fails_when_decoded_frames_decrease(self) -> None:
        candidate = self.inputs.results(repetitions=1)
        for run in candidate["runs"]:
            if run["level"] == 7:
                run["decoded_frame_count"] = 1440
        gate = self._gate(candidate)
        self.assertEqual(gate["status"], "failed")
        self.assertFalse(gate["candidate"]["work_monotonic_pass"])

    def test_product_pair_drop_beyond_jitter_band_fails_and_within_band_passes(self) -> None:
        for drop, expected in ((0.06, "fail"), (0.04, "pass")):
            with self.subTest(drop=drop):
                candidate = self.inputs.results(repetitions=3)
                fives = {run["repetition"]: run["total_seconds"] for run in candidate["runs"] if run["level"] == 5}
                for run in candidate["runs"]:
                    if run["level"] == 6:
                        self._set_total(run, fives[run["repetition"]] * (1 - drop))
                gate = self._gate(candidate)
                step = next(
                    step for step in gate["candidate"]["timing"]["product_wall_time_steps"]
                    if (step["from_level"], step["to_level"]) == (5, 6)
                )
                self.assertEqual(step["work_classification"], "increasing_work")
                self.assertTrue(step["wall_time_compared"])
                self.assertEqual(step["verdict"], expected)
                self.assertEqual(gate["status"], "passed" if expected == "pass" else "failed")

    def test_equal_work_pairs_are_reported_and_not_wall_time_compared(self) -> None:
        candidate = self.inputs.results(repetitions=1)
        for run in candidate["runs"]:
            if run["level"] <= -2:
                run["tuning_telemetry"]["vision_request_count"] = 68
            # Noise inside the equal-work region: -7 is 20% slower than -6
            # and -8 is 20% slower than -3 (a product pair).
            if run["level"] in (-8, -7):
                self._set_total(run, 3.0)
            if run["level"] in (-6, -3):
                self._set_total(run, 2.4)
        gate = self._gate(candidate)
        timing = gate["candidate"]["timing"]
        self.assertEqual(gate["status"], "passed")
        self.assertEqual(
            timing["equal_work_pairs"],
            [[level, level + 1] for level in range(-10, -2)],
        )
        product = timing["product_wall_time_steps"][0]
        self.assertEqual((product["from_level"], product["to_level"]), (-8, -3))
        self.assertEqual(product["work_classification"], "equal_work")
        self.assertFalse(product["wall_time_compared"])
        self.assertEqual(product["verdict"], "equal_work_not_compared")
        self.assertNotEqual(product["verdict"], "pass")
        diagnostic = gate["candidate"]["v1_adjacent_wall_time_diagnostic"]
        self.assertIn([-7, -6], diagnostic["failed_adjacent_steps"])

    def test_completely_flat_work_ladder_fails(self) -> None:
        candidate = self.inputs.results(repetitions=1)
        for run in candidate["runs"]:
            run["tuning_telemetry"]["vision_request_count"] = 68
        gate = self._gate(candidate)
        self.assertTrue(gate["candidate"]["work_monotonic_pass"])
        self.assertFalse(gate["candidate"]["timing"]["work_range_pass"])
        self.assertEqual(gate["status"], "failed")

    def test_missing_or_inconsistent_work_counters_fail_closed(self) -> None:
        missing = self.inputs.results(repetitions=1)
        for run in missing["runs"]:
            if run["level"] == 2:
                del run["tuning_telemetry"]
        gate = self._gate(missing)
        self.assertEqual(gate["status"], "failed")
        self.assertEqual(
            gate["candidate"]["timing"]["level_work_counters"][12]["problem"],
            "missing_work_counters",
        )
        inconsistent = self.inputs.results(repetitions=2)
        for run in inconsistent["runs"]:
            if run["level"] == 4 and run["repetition"] == 2:
                run["tuning_telemetry"]["vision_request_count"] += 1
        gate = self._gate(inconsistent)
        self.assertEqual(gate["status"], "failed")
        self.assertEqual(
            gate["candidate"]["timing"]["level_work_counters"][14]["problem"],
            "work_counters_differ_across_repetitions",
        )

    def test_tune_accuracy_evidence_has_no_timing_verdict(self) -> None:
        candidate = self.inputs.results(repetitions=1, mode="tune")
        for run in candidate["runs"]:
            del run["tuning_telemetry"]
        gate = self._gate(candidate)
        self.assertEqual(gate["status"], "passed")
        self.assertIsNone(gate["candidate"]["timing_pass"])
        self.assertIsNone(gate["candidate"]["timing"])

    def test_perfect_ladder_reports_unit_scores(self) -> None:
        evaluation = MODULE.evaluate(self.inputs.ground_truth(), self.inputs.results())
        for row in evaluation["levels"]:
            with self.subTest(level=row["level"]):
                self.assertEqual(row["precision"], 1.0)
                self.assertEqual(row["recall"], 1.0)
                self.assertEqual(row["f1"], 1.0)
                self.assertTrue(row["precision_pass"])
                self.assertTrue(row["recall_pass"])
                self.assertTrue(row["f1_pass"])
        summary = evaluation["summary"]
        self.assertTrue(summary["precision_pass"])
        self.assertTrue(summary["recall_pass"])
        self.assertTrue(summary["f1_pass"])
        self.assertEqual(summary["macro_precision"], 1.0)
        self.assertEqual(summary["macro_recall"], 1.0)
        self.assertEqual(summary["macro_f1"], 1.0)
        self.assertEqual(summary["precision_at_plus_ten"], 1.0)
        self.assertEqual(summary["recall_at_plus_ten"], 1.0)
        self.assertEqual(summary["f1_at_plus_ten"], 1.0)

    def test_missed_detection_lowers_recall_only(self) -> None:
        payload = self.inputs.results()
        for run in payload["runs"]:
            if run["level"] == 0:
                run["detected_frames"] = run["detected_frames"][:-1]
        evaluation = MODULE.evaluate(self.inputs.ground_truth(), payload)
        row = next(item for item in evaluation["levels"] if item["level"] == 0)
        self.assertEqual(row["expected"], 33)
        self.assertEqual(row["matched"], 32)
        self.assertEqual(row["missed"], 1)
        self.assertEqual(row["extra"], 0)
        self.assertEqual(row["precision"], 1.0)
        self.assertAlmostEqual(row["recall"], 32 / 33, places=12)
        self.assertAlmostEqual(row["f1"], 64 / 65, places=12)
        self.assertTrue(row["precision_pass"])
        self.assertFalse(row["recall_pass"])
        self.assertFalse(row["f1_pass"])
        self.assertFalse(evaluation["summary"]["quality_pass"])

    def test_extra_detection_lowers_precision_only(self) -> None:
        payload = self.inputs.results()
        for run in payload["runs"]:
            if run["level"] == 0:
                run["detected_frames"] = run["detected_frames"] + [2000]
        evaluation = MODULE.evaluate(self.inputs.ground_truth(), payload)
        row = next(item for item in evaluation["levels"] if item["level"] == 0)
        self.assertEqual(row["matched"], 33)
        self.assertEqual(row["missed"], 0)
        self.assertEqual(row["extra"], 1)
        self.assertAlmostEqual(row["precision"], 33 / 34, places=12)
        self.assertEqual(row["recall"], 1.0)
        self.assertAlmostEqual(row["f1"], 66 / 67, places=12)
        self.assertFalse(row["precision_pass"])
        self.assertTrue(row["recall_pass"])
        self.assertFalse(row["f1_pass"])
        self.assertFalse(evaluation["summary"]["quality_pass"])

    def test_zero_denominator_score_conventions(self) -> None:
        self.assertEqual(
            MODULE.detection_scores(0, 0, 0),
            {"precision": 1.0, "recall": 1.0, "f1": 1.0},
        )
        self.assertEqual(
            MODULE.detection_scores(0, 0, 5),
            {"precision": 0.0, "recall": 1.0, "f1": 0.0},
        )
        self.assertEqual(
            MODULE.detection_scores(0, 5, 0),
            {"precision": 1.0, "recall": 0.0, "f1": 0.0},
        )
        self.assertEqual(
            MODULE.detection_scores(0, 3, 2),
            {"precision": 0.0, "recall": 0.0, "f1": 0.0},
        )

    def test_f1_is_harmonic_mean(self) -> None:
        for matched, missed, extra in ((63, 0, 0), (2, 1, 0), (3, 0, 1), (5, 2, 3), (0, 0, 0)):
            with self.subTest(matched=matched, missed=missed, extra=extra):
                scores = MODULE.detection_scores(matched, missed, extra)
                precision = scores["precision"]
                recall = scores["recall"]
                total = precision + recall
                expected_f1 = 0.0 if total == 0 else 2.0 * precision * recall / total
                self.assertAlmostEqual(scores["f1"], expected_f1, places=12)

    def test_score_conditions_are_redundant_with_accuracy_gate(self) -> None:
        def legacy_quality_pass(evaluation: dict[str, object]) -> bool:
            summary = evaluation["summary"]
            return bool(
                summary["accuracy_pass"]
                and summary["detection_monotonic_pass"]
                and summary["plus_ten_63_of_63_extra_zero_pass"]
                and summary["timing_pass"]
            )

        payloads = {
            "perfect": self.inputs.results(),
            "missed": self.inputs.results(),
            "extra": self.inputs.results(),
            "inconsistent": self.inputs.results(),
        }
        for run in payloads["missed"]["runs"]:
            if run["level"] == 0:
                run["detected_frames"] = run["detected_frames"][:-1]
        for run in payloads["extra"]["runs"]:
            if run["level"] == 0:
                run["detected_frames"] = run["detected_frames"] + [2000]
        for run in payloads["inconsistent"]["runs"]:
            if run["level"] == 0 and run["repetition"] == 1:
                run["detected_frames"] = [frame + 1 for frame in run["detected_frames"]]

        for name, payload in payloads.items():
            with self.subTest(payload=name):
                evaluation = MODULE.evaluate(self.inputs.ground_truth(), payload)
                self.assertEqual(
                    evaluation["summary"]["quality_pass"],
                    legacy_quality_pass(evaluation),
                )

        inconsistent = MODULE.evaluate(self.inputs.ground_truth(), payloads["inconsistent"])
        row = inconsistent["levels"][10]
        self.assertEqual(row["precision"], 1.0)
        self.assertEqual(row["recall"], 1.0)
        self.assertEqual(row["f1"], 1.0)
        self.assertTrue(row["precision_pass"])
        self.assertTrue(row["recall_pass"])
        self.assertTrue(row["f1_pass"])
        self.assertFalse(row["accuracy_pass"])
        self.assertFalse(inconsistent["summary"]["quality_pass"])
        self.assertEqual(inconsistent["status"], "failed")

    def test_csv_and_markdown_include_score_columns(self) -> None:
        evaluation = MODULE.evaluate(self.inputs.ground_truth(), self.inputs.results())
        output = self.inputs.root / "score-reports"
        outputs = MODULE.write_reports(output, evaluation)
        with outputs["csv"].open(newline="") as handle:
            rows = list(csv.DictReader(handle))
        self.assertEqual(len(rows), 21)
        self.assertIn("precision", rows[0])
        self.assertIn("recall", rows[0])
        self.assertIn("f1", rows[0])
        for row in rows:
            self.assertEqual(float(row["precision"]), 1.0)
            self.assertEqual(float(row["recall"]), 1.0)
            self.assertEqual(float(row["f1"]), 1.0)
        markdown = outputs["markdown"].read_text()
        self.assertIn(
            "| Level | Expected | Detected | Matched | Missed | Extra | P | R | F1 |",
            markdown,
        )
        self.assertIn("- Precision: PASS (macro 1.0000)", markdown)
        self.assertIn("- Recall: PASS (macro 1.0000)", markdown)
        self.assertIn("- F1: PASS (macro 1.0000)", markdown)

    def test_flat_timing_fails_positive_progression(self) -> None:
        evaluation = MODULE.evaluate(
            self.inputs.ground_truth(),
            self.inputs.results(flat_timing=True),
        )
        self.assertFalse(evaluation["summary"]["timing_pass"])
        self.assertEqual(evaluation["timing_linearity_diagnostic"]["slope_seconds_per_level"], 0.0)

    def test_large_timing_drop_fails_step_gate(self) -> None:
        payload = self.inputs.results()
        for run in payload["runs"]:
            if run["level"] == 1:
                run["decode_seconds"] = 0.08
                run["analysis_seconds"] = 0.12
                run["total_seconds"] = 0.2
        evaluation = MODULE.evaluate(self.inputs.ground_truth(), payload)
        step = next(row for row in evaluation["timing_steps"] if row["to_level"] == 1)
        self.assertFalse(step["pass"])
        self.assertFalse(evaluation["summary"]["timing_pass"])

    def test_seven_repetitions_are_required_by_default(self) -> None:
        evaluation = MODULE.evaluate(
            self.inputs.ground_truth(),
            self.inputs.results(repetitions=6),
            exploratory=True,
        )
        self.assertFalse(evaluation["summary"]["timing_minimum_repetitions_pass"])
        self.assertEqual(evaluation["status"], "failed")

    def test_canonical_seal_requires_exactly_seven_repetitions(self) -> None:
        for repetitions in (6, 8):
            with self.subTest(repetitions=repetitions):
                with self.assertRaises(MODULE.EvaluationError):
                    MODULE.evaluate(
                        self.inputs.ground_truth(),
                        self.inputs.results(repetitions=repetitions),
                    )

    def test_wrong_video_identity_is_rejected(self) -> None:
        payload = self.inputs.results()
        payload["source_video_sha256"] = "b" * 64
        with self.assertRaises(MODULE.EvaluationError):
            MODULE.evaluate(self.inputs.ground_truth(), payload)

    def test_avfoundation_nominal_fps_rounding_is_accepted(self) -> None:
        payload = self.inputs.results()
        payload["source_fps"] = 29.999998092651367
        evaluation = MODULE.evaluate(self.inputs.ground_truth(), payload)
        self.assertEqual(evaluation["status"], "passed")

    def test_changed_package_source_is_rejected(self) -> None:
        payload = self.inputs.results()
        (self.inputs.package_root / "Sources" / "TaptionCutAnalysisKit" / "Library.swift").write_text(
            "public struct Changed {}\n",
            encoding="utf-8",
        )
        with self.assertRaises(MODULE.EvaluationError):
            MODULE.evaluate(self.inputs.ground_truth(), payload)

    def test_changed_executable_is_rejected(self) -> None:
        payload = self.inputs.results()
        self.inputs.executable.write_bytes(b"changed-executable")
        with self.assertRaises(MODULE.EvaluationError):
            MODULE.evaluate(self.inputs.ground_truth(), payload)

    def test_changed_profile_manifest_is_rejected(self) -> None:
        payload = self.inputs.results()
        payload["profile_manifest"] += " "
        with self.assertRaises(MODULE.EvaluationError):
            MODULE.evaluate(self.inputs.ground_truth(), payload)

    def test_shared_tune_runs_are_not_cold_speed_evidence(self) -> None:
        evaluation = MODULE.evaluate(
            self.inputs.ground_truth(),
            self.inputs.results(mode="tune"),
        )
        self.assertTrue(evaluation["summary"]["accuracy_pass"])
        self.assertFalse(evaluation["summary"]["cold_timing_evidence_pass"])
        self.assertFalse(evaluation["summary"]["timing_pass"])

    def test_step_function_timing_fails_linearity_and_ratio(self) -> None:
        payload = self.inputs.results()
        for run in payload["runs"]:
            total = 2.0 if run["level"] == 10 else 1.0
            run["decode_seconds"] = total * 0.4
            run["analysis_seconds"] = total * 0.6
            run["total_seconds"] = total
        evaluation = MODULE.evaluate(self.inputs.ground_truth(), payload)
        self.assertFalse(evaluation["summary"]["timing_linearity_pass"])
        self.assertFalse(evaluation["summary"]["timing_pass"])

    def test_relaxed_settings_require_exploratory_and_cannot_seal(self) -> None:
        payload = self.inputs.results(repetitions=1, offset_frames=10, timing_increment=0.001)
        settings = {
            "tolerance_frames": 10,
            "minimum_timing_repetitions": 1,
            "minimum_timing_r_squared": 0,
            "minimum_endpoint_runtime_ratio": 1,
        }
        with self.assertRaises(MODULE.EvaluationError):
            MODULE.evaluate(self.inputs.ground_truth(), payload, **settings)
        evaluation = MODULE.evaluate(
            self.inputs.ground_truth(),
            payload,
            exploratory=True,
            **settings,
        )
        self.assertEqual(evaluation["status"], "exploratory_passed")
        self.assertTrue(evaluation["summary"]["quality_pass"])
        self.assertFalse(evaluation["summary"]["seal_pass"])
        self.assertFalse(evaluation["summary"]["overall_pass"])

    def test_debug_or_custom_profile_cannot_canonical_seal(self) -> None:
        debug_payload = self.inputs.results()
        debug_payload["build_configuration"] = "debug"
        with self.assertRaises(MODULE.EvaluationError):
            MODULE.evaluate(self.inputs.ground_truth(), debug_payload)
        custom_payload = self.inputs.results()
        custom_payload["profile_origin"] = "custom"
        with self.assertRaises(MODULE.EvaluationError):
            MODULE.evaluate(self.inputs.ground_truth(), custom_payload)

    def test_unbalanced_or_duplicate_run_order_is_rejected(self) -> None:
        payload = self.inputs.results()
        payload["runs"][0]["run_order"] = payload["runs"][1]["run_order"]
        with self.assertRaises(MODULE.EvaluationError):
            MODULE.evaluate(self.inputs.ground_truth(), payload)

    def test_balanced_schedule_pairs_each_rotation_with_its_reverse(self) -> None:
        levels = list(MODULE.LEVELS)
        for odd_repetition in (1, 3, 5):
            ascending = MODULE.balanced_level_order(levels, odd_repetition)
            descending = MODULE.balanced_level_order(levels, odd_repetition + 1)
            self.assertEqual(descending, list(reversed(ascending)))
            for level in levels:
                self.assertEqual(
                    ascending.index(level) + descending.index(level),
                    len(levels) - 1,
                )
        orders = [MODULE.balanced_level_order(levels, repetition) for repetition in range(1, 8)]
        mean_positions = {
            level: sum(order.index(level) + 1 for order in orders) / len(orders)
            for level in levels
        }
        self.assertLessEqual(
            max(abs(position - 11) for position in mean_positions.values()),
            10 / 7 + 1e-12,
        )

    def test_lower_level_boundary_move_fails_accuracy_and_cumulative_identity(self) -> None:
        payload = self.inputs.results()
        for run in payload["runs"]:
            if run["level"] == -10:
                run["detected_frames"][0] -= 1
        evaluation = MODULE.evaluate(self.inputs.ground_truth(), payload)
        self.assertFalse(evaluation["summary"]["accuracy_pass"])
        self.assertFalse(evaluation["summary"]["detection_monotonic_pass"])
        self.assertEqual(evaluation["status"], "failed")

    def test_cold_result_requires_one_unrecorded_warmup(self) -> None:
        payload = self.inputs.results()
        payload["unrecorded_warmup_runs"] = 0
        with self.assertRaises(MODULE.EvaluationError):
            MODULE.evaluate(self.inputs.ground_truth(), payload)

    def test_reports_are_atomic_non_overwriting_set_with_phase_stats_and_rtf(self) -> None:
        evaluation = MODULE.evaluate(self.inputs.ground_truth(), self.inputs.results())
        output = self.inputs.root / "reports"
        outputs = MODULE.write_reports(output, evaluation)
        self.assertEqual(json.loads(outputs["json"].read_text())["status"], "passed")
        with outputs["csv"].open(newline="") as handle:
            rows = list(csv.DictReader(handle))
        self.assertEqual(len(rows), 21)
        self.assertIn("p95_verification_seconds", rows[0])
        self.assertIn("p50_rtf", rows[0])
        self.assertIn("p95_peak_physical_footprint_bytes", rows[0])
        markdown = outputs["markdown"].read_text()
        self.assertIn("Package source SHA-256", markdown)
        self.assertIn("Runtime (p50 / p95)", markdown)
        self.assertIn("Phase timing meaning", markdown)
        self.assertIn("Process peak RSS", markdown)
        self.assertIn("Peak physical footprint", markdown)
        with self.assertRaises(FileExistsError):
            MODULE.write_reports(output, evaluation)
        self.assertEqual(json.loads(outputs["json"].read_text())["status"], "passed")

        failed_output = self.inputs.root / "failed-reports"
        with mock.patch.object(MODULE, "markdown_report", side_effect=RuntimeError("injected")):
            with self.assertRaises(RuntimeError):
                MODULE.write_reports(failed_output, evaluation)
        self.assertFalse(failed_output.exists())
        self.assertFalse(any(self.inputs.root.glob(".failed-reports.*")))

    def test_cli_threshold_override_requires_exploratory(self) -> None:
        args = argparse.Namespace(
            exploratory=False,
            tolerance_frames=10,
            timing_relative_tolerance=None,
            timing_absolute_tolerance_seconds=None,
            minimum_timing_repetitions=None,
            minimum_timing_r_squared=None,
            minimum_endpoint_runtime_ratio=None,
        )
        with self.assertRaises(MODULE.EvaluationError):
            MODULE.resolved_cli_settings(args)
        args.exploratory = True
        self.assertEqual(MODULE.resolved_cli_settings(args)["tolerance_frames"], 10)

    def test_invalid_ground_truth_contract_is_rejected(self) -> None:
        payload = self.inputs.ground_truth()
        payload["contract"]["boundary_match_tolerance_frames"] = 2
        with self.assertRaises(MODULE.EvaluationError):
            MODULE.evaluate(payload, self.inputs.results())

    def test_invalid_ground_truth_duration_is_rejected(self) -> None:
        payload = self.inputs.ground_truth()
        payload["video"]["duration_seconds"] = 90.0
        with self.assertRaises(MODULE.EvaluationError):
            MODULE.evaluate(payload, self.inputs.results())

    def test_zero_runtime_or_peak_rss_is_rejected(self) -> None:
        for field in ("total_seconds", "peak_rss_bytes"):
            with self.subTest(field=field):
                payload = self.inputs.results()
                payload["runs"][0][field] = 0
                if field == "total_seconds":
                    payload["runs"][0]["decode_seconds"] = 0
                    payload["runs"][0]["analysis_seconds"] = 0
                with self.assertRaises(MODULE.EvaluationError):
                    MODULE.evaluate(self.inputs.ground_truth(), payload)

    def test_physical_footprint_peak_must_cover_start_and_end(self) -> None:
        payload = self.inputs.results()
        payload["runs"][0]["physical_footprint_peak_bytes"] = 1
        with self.assertRaises(MODULE.EvaluationError):
            MODULE.evaluate(self.inputs.ground_truth(), payload)


if __name__ == "__main__":
    unittest.main()
