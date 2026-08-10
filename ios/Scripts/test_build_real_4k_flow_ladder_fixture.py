#!/usr/bin/env python3
from __future__ import annotations

import importlib.util
import json
import os
import sys
import tempfile
import unittest
from pathlib import Path


SCRIPT = Path(__file__).with_name("build_real_4k_flow_ladder_fixture.py")
SPEC = importlib.util.spec_from_file_location("build_real_4k_flow_ladder_fixture", SCRIPT)
MODULE = importlib.util.module_from_spec(SPEC)
assert SPEC and SPEC.loader
sys.modules[SPEC.name] = MODULE
SPEC.loader.exec_module(MODULE)


class Real4KFlowLadderFixtureTests(unittest.TestCase):
    def setUp(self) -> None:
        self.plan = MODULE.build_fixture_plan()

    def test_plan_has_64_ninety_frame_spans_and_63_boundaries(self) -> None:
        self.assertEqual(len(self.plan.spans), 64)
        self.assertEqual(len(self.plan.boundaries), 63)
        self.assertEqual(self.plan.spans[0].source_start_frame, 12_200)
        self.assertEqual(self.plan.spans[-1].source_end_frame_exclusive, 25_775)
        self.assertEqual(self.plan.spans[-1].output_end_frame_exclusive, 5_760)
        self.assertTrue(
            all(
                span.source_end_frame_exclusive - span.source_start_frame == 90
                for span in self.plan.spans
            )
        )

    def test_each_level_owns_three_boundaries_with_strictly_decreasing_gap(self) -> None:
        expected = [
            600, 480, 360, 300, 240, 180, 120, 90, 60, 45, 30,
            24, 18, 15, 12, 10, 8, 6, 4, 2, 1,
        ]
        actual = [MODULE.REMOVED_FRAMES_BY_LEVEL[level] for level in range(-10, 11)]
        self.assertEqual(actual, expected)
        self.assertTrue(all(left > right for left, right in zip(actual, actual[1:])))
        for level in range(-10, 11):
            owned = [row for row in self.plan.boundaries if row.minimum_level == level]
            self.assertEqual(len(owned), 3)
            self.assertTrue(
                all(row.removed_frames == MODULE.REMOVED_FRAMES_BY_LEVEL[level] for row in owned)
            )

    def test_every_boundary_joins_the_exact_before_and_after_source_frames(self) -> None:
        for index, boundary in enumerate(self.plan.boundaries):
            before = self.plan.spans[index]
            after = self.plan.spans[index + 1]
            self.assertEqual(boundary.output_frame, (index + 1) * 90)
            self.assertEqual(boundary.source_before_frame, before.source_end_frame_exclusive - 1)
            self.assertEqual(boundary.source_after_frame, after.source_start_frame)
            self.assertEqual(
                boundary.source_after_frame - boundary.source_before_frame - 1,
                boundary.removed_frames,
            )

    def test_no_source_span_or_used_envelope_crosses_a_true_cut(self) -> None:
        crossings = [
            (span.shot_index, cut)
            for span in self.plan.spans
            for cut in MODULE.SOURCE_TRUE_CUTS
            if MODULE.span_crosses_cut(span, cut)
        ]
        self.assertEqual(crossings, [])
        used_start = self.plan.spans[0].source_start_frame
        used_end = self.plan.spans[-1].source_end_frame_exclusive
        self.assertFalse(any(used_start < cut < used_end for cut in MODULE.SOURCE_TRUE_CUTS))
        self.assertGreater(used_start, 11_204)
        self.assertLess(used_end, 28_879)

    def test_source_select_expression_contains_all_exact_span_ranges(self) -> None:
        expression = MODULE.select_expression(self.plan.spans)
        self.assertEqual(expression.count("between("), 64)
        self.assertIn("between(n\\,12200\\,12289)", expression)
        last = self.plan.spans[-1]
        self.assertTrue(
            expression.endswith(
                f"between(n\\,{last.source_start_frame}\\,{last.source_end_frame_exclusive - 1})"
            )
        )

    def test_contact_sheet_selects_126_ordered_before_after_tiles(self) -> None:
        frames = MODULE.contact_sheet_frame_indexes(self.plan.boundaries)
        self.assertEqual(len(frames), 126)
        self.assertEqual(frames[:4], [89, 90, 179, 180])
        self.assertEqual(frames[-2:], [5_669, 5_670])
        self.assertTrue(
            all(
                pair == [boundary.output_frame - 1, boundary.output_frame]
                for boundary, pair in zip(
                    self.plan.boundaries,
                    (frames[index : index + 2] for index in range(0, len(frames), 2)),
                )
            )
        )
        self.assertEqual(
            MODULE.contact_sheet_select_expression(self.plan.boundaries),
            "gte(n\\,89)*lte(n\\,5670)*(eq(mod(n\\,90)\\,89)+eq(mod(n\\,90)\\,0))",
        )

    def test_ground_truth_is_cumulative_and_records_exact_rational_time(self) -> None:
        duration = MODULE.Fraction(MODULE.OUTPUT_FRAME_COUNT, 1) / MODULE.SOURCE_FRAME_RATE
        video = {
            "filename": MODULE.VIDEO_FILENAME,
            "duration_rational": f"{duration.numerator}/{duration.denominator}",
            "sha256": "a" * 64,
        }
        source = {"sha256": MODULE.SOURCE_SHA256}
        contact = {"sha256": "b" * 64}
        payload = MODULE.build_ground_truth(
            self.plan, source, video, contact, "hevc_videotoolbox"
        )
        self.assertEqual(payload["schema"], MODULE.SCHEMA)
        self.assertEqual(payload["generation"]["source_spans_crossing_true_cuts"], 0)
        self.assertEqual(len(payload["source_spans"]), 64)
        self.assertEqual(len(payload["boundaries"]), 63)
        self.assertEqual(len(payload["expected_frames_by_level"]["-10"]), 3)
        self.assertEqual(len(payload["expected_frames_by_level"]["0"]), 33)
        self.assertEqual(len(payload["expected_frames_by_level"]["10"]), 63)
        first = payload["boundaries"][0]
        self.assertEqual(first["output_frame"], 90)
        self.assertEqual(first["output_time_rational"], "3003/2000")
        self.assertEqual(first["output_timecode"], "00:00:01.501500")
        self.assertEqual(payload["removed_frames_by_level"]["10"], 1)

    def test_encode_command_keeps_source_fps_4k_frames_and_removes_audio(self) -> None:
        command = MODULE.build_encode_command(
            Path("source.mp4"),
            Path("staged.mp4"),
            "ffmpeg",
            self.plan,
            "hevc_videotoolbox",
        )
        self.assertIn("-an", command)
        self.assertEqual(command[command.index("-frames:v") + 1], "5760")
        self.assertEqual(command[command.index("-r") + 1], "60000/1001")
        self.assertEqual(command[command.index("-fps_mode:v") + 1], "cfr")
        self.assertEqual(command[command.index("-profile:v") + 1], "main10")
        self.assertIn("select='between(n\\,12200\\,12289)", command[command.index("-vf") + 1])

    def test_existing_destination_is_never_overwritten(self) -> None:
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            existing = root / MODULE.VIDEO_FILENAME
            existing.write_bytes(b"keep-me")
            with self.assertRaises(FileExistsError):
                MODULE.ensure_destinations_absent(MODULE.destination_paths(root))
            self.assertEqual(existing.read_bytes(), b"keep-me")

    def test_publish_rolls_back_new_links_and_preserves_preexisting_file_on_failure(self) -> None:
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            staged_one = root / "staged-one"
            staged_two = root / "staged-two"
            destination_one = root / "destination-one"
            destination_two = root / "destination-two"
            staged_one.write_bytes(b"one")
            staged_two.write_bytes(b"two")
            destination_two.write_bytes(b"preexisting")

            with self.assertRaises(FileExistsError):
                MODULE.publish_staged(
                    ((staged_one, destination_one), (staged_two, destination_two)),
                    link=os.link,
                )

            self.assertFalse(destination_one.exists())
            self.assertEqual(destination_two.read_bytes(), b"preexisting")
            self.assertEqual(staged_one.read_bytes(), b"one")
            self.assertEqual(staged_two.read_bytes(), b"two")

    def test_json_writer_refuses_overwrite(self) -> None:
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / "truth.json"
            MODULE.write_json(path, {"value": 1})
            self.assertEqual(json.loads(path.read_text(encoding="utf-8")), {"value": 1})
            with self.assertRaises(FileExistsError):
                MODULE.write_json(path, {"value": 2})
            self.assertEqual(json.loads(path.read_text(encoding="utf-8")), {"value": 1})


if __name__ == "__main__":
    unittest.main()
