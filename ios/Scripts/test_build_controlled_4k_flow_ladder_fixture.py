#!/usr/bin/env python3
from __future__ import annotations

import importlib.util
import json
import math
import os
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path
from types import SimpleNamespace


SCRIPT = Path(__file__).with_name("build_controlled_4k_flow_ladder_fixture.py")
SPEC = importlib.util.spec_from_file_location("build_controlled_4k_flow_ladder_fixture", SCRIPT)
MODULE = importlib.util.module_from_spec(SPEC)
assert SPEC and SPEC.loader
sys.modules[SPEC.name] = MODULE
SPEC.loader.exec_module(MODULE)


class Controlled4KFlowLadderFixtureTests(unittest.TestCase):
    def setUp(self) -> None:
        self.plan = MODULE.build_fixture_plan()

    def test_plan_has_63_exact_boundaries_over_one_real_anchor_frame(self) -> None:
        self.assertEqual(len(self.plan.boundaries), 63)
        self.assertEqual(
            [row.output_frame for row in self.plan.boundaries],
            list(range(90, 5_760, 90)),
        )
        self.assertEqual(MODULE.ANCHOR_FRAME, 1_800)
        for boundary in self.plan.boundaries:
            self.assertEqual(boundary.source_before_frame, MODULE.ANCHOR_FRAME)
            self.assertEqual(boundary.source_after_frame, MODULE.ANCHOR_FRAME)

    def test_each_level_owns_three_variants_and_truth_is_cumulative(self) -> None:
        for level in range(-10, 11):
            owned = [row for row in self.plan.boundaries if row.minimum_level == level]
            self.assertEqual(len(owned), 3)
            self.assertEqual({row.variant_index for row in owned}, {0, 1, 2})

        expected = {
            level: [
                row.output_frame
                for row in self.plan.boundaries
                if row.minimum_level <= level
            ]
            for level in range(-10, 11)
        }
        self.assertEqual(len(expected[-10]), 3)
        self.assertEqual(len(expected[0]), 33)
        self.assertEqual(len(expected[10]), 63)
        self.assertTrue(
            all(set(expected[level]) < set(expected[level + 1]) for level in range(-10, 10))
        )

    def test_tier_strength_translation_rotation_and_edges_have_twenty_percent_margin(self) -> None:
        strengths = [MODULE.strength_for_level(level) for level in range(-10, 11)]
        self.assertTrue(
            all(stronger / weaker >= 1.20 for stronger, weaker in zip(strengths, strengths[1:]))
        )
        for variant_index in range(3):
            steps = [
                MODULE.build_affine_step(level, variant_index)
                for level in range(-10, 11)
            ]
            translations = [math.hypot(step.dx_lattice_px, step.dy_lattice_px) for step in steps]
            rotations = [abs(step.rotation_radians) for step in steps]
            disocclusions = [step.edge_disocclusion_fraction for step in steps]
            for values in (translations, rotations, disocclusions):
                self.assertTrue(
                    all(
                        stronger / weaker >= 1.20
                        for stronger, weaker in zip(values, values[1:])
                    )
                )

    def test_affine_step_rms_matches_manifest_strength(self) -> None:
        radius = MODULE.lattice_rms_radius()
        for boundary in self.plan.boundaries:
            step = boundary.step
            measured = math.sqrt(
                step.dx_lattice_px ** 2
                + step.dy_lattice_px ** 2
                + (step.rotation_radians * radius) ** 2
            )
            self.assertAlmostEqual(measured, step.strength_lattice_px, places=12)
            self.assertGreater(step.edge_disocclusion_fraction, 0.0)
            self.assertLess(step.edge_disocclusion_fraction, 1.0)

    def test_actual_authored_boundary_delta_is_monotonic_with_full_tier_margin(self) -> None:
        by_shot = {
            boundary.boundary_index + 1: boundary
            for boundary in self.plan.boundaries
        }
        actual = {
            (boundary.minimum_level, boundary.variant_index):
                MODULE.actual_boundary_impulse_strength(boundary, by_shot)
            for boundary in self.plan.boundaries
        }
        for boundary in self.plan.boundaries:
            self.assertAlmostEqual(
                actual[(boundary.minimum_level, boundary.variant_index)],
                boundary.step.strength_lattice_px,
                places=12,
            )
        for stronger in range(-10, 10):
            for variant_index in range(3):
                self.assertGreaterEqual(
                    actual[(stronger, variant_index)]
                    / actual[(stronger + 1, variant_index)],
                    MODULE.TIER_RATIO - 1e-10,
                )

    def test_cosine_recovery_is_fractional_smooth_monotonic_and_exact_at_ends(self) -> None:
        weights = [MODULE.recovery_weight(frame) for frame in range(90)]
        self.assertEqual(weights[0], 1.0)
        self.assertEqual(weights[-1], 0.0)
        self.assertTrue(all(left >= right for left, right in zip(weights, weights[1:])))
        self.assertTrue(any(not math.isclose(value, round(value)) for value in weights[1:-1]))
        strongest = MODULE.strength_for_level(-10)
        maximum_recovery_delta = max(
            strongest * abs(after - before)
            for before, after in zip(weights, weights[1:])
        )
        self.assertLess(maximum_recovery_delta, 1.0)

    def test_plus_10_has_four_times_margin_over_continuous_controls(self) -> None:
        self.assertGreaterEqual(len(self.plan.negative_control_windows), 6)
        maximum_control = max(
            row["maximum_synthetic_delta_lattice_px"]
            for row in self.plan.negative_control_windows
        )
        self.assertGreaterEqual(MODULE.strength_for_level(10) / maximum_control, 4.0)
        boundary_pairs = {
            (boundary.output_frame - 1, boundary.output_frame)
            for boundary in self.plan.boundaries
        }
        for control in self.plan.negative_control_windows:
            start = control["start_frame"]
            end = control["end_frame_exclusive"]
            self.assertFalse(
                any(start <= before and after < end for before, after in boundary_pairs)
            )

    def test_filter_uses_frame_evaluated_cubic_affine_and_mirrored_real_pixels(self) -> None:
        video_filter = MODULE.build_video_filter(self.plan)
        self.assertIn("trim=start_frame=1800:end_frame=1801", video_filter)
        self.assertIn("loop=loop=5759:size=1:start=0", video_filter)
        self.assertIn("pad=4608:2592:384:216", video_filter)
        self.assertIn("fillborders=left=384:right=384:top=216:bottom=216:mode=mirror", video_filter)
        self.assertIn("perspective=", video_filter)
        self.assertIn("sense=source:eval=frame:interpolation=cubic", video_filter)
        self.assertIn("between(in\\,91\\,180)", video_filter)
        self.assertIn("cos(PI*(in-91)/89)", video_filter)
        self.assertIn("sin(2*PI*mod((in-1)\\,90)/89)", video_filter)
        self.assertIn("crop=3840:2160:384:216", video_filter)
        self.assertNotIn("floor(", video_filter)
        self.assertNotIn("round(", video_filter)

    def test_ffmpeg_raw_frame_hash_proves_output_90_gets_the_authored_step(self) -> None:
        ffmpeg = MODULE.require_tool("ffmpeg")
        shift = "between(in\\,91\\,180)*1.25"
        video_filter = (
            "perspective="
            f"x0='{shift}':y0=0:x1='W+{shift}':y1=0:"
            f"x2='{shift}':y2=H:x3='W+{shift}':y3=H:"
            "sense=source:eval=frame:interpolation=cubic,format=gray"
        )
        completed = subprocess.run(
            [
                ffmpeg,
                "-hide_banner",
                "-loglevel", "error",
                "-f", "lavfi",
                "-i",
                (
                    "color=c=black:s=64x64:r=60:d=2,"
                    "drawbox=x=9:y=11:w=21:h=27:color=white:t=fill"
                ),
                "-vf", video_filter,
                "-frames:v", "92",
                "-f", "framemd5",
                "-",
            ],
            check=True,
            capture_output=True,
            text=True,
        )
        hashes = [
            line.split(",")[-1].strip()
            for line in completed.stdout.splitlines()
            if line and not line.startswith("#")
        ]
        self.assertEqual(len(hashes), 92)
        self.assertEqual(hashes[88], hashes[89])
        self.assertNotEqual(hashes[89], hashes[90])
        self.assertEqual(hashes[90], hashes[91])

    def test_contact_sheet_selects_all_126_ordered_boundary_tiles(self) -> None:
        frames = MODULE.contact_sheet_frame_indexes(self.plan.boundaries)
        self.assertEqual(len(frames), 126)
        self.assertEqual(frames[:4], [89, 90, 179, 180])
        self.assertEqual(frames[-2:], [5_669, 5_670])
        self.assertEqual(
            MODULE.contact_sheet_select_expression(self.plan.boundaries),
            "gte(n\\,89)*lte(n\\,5670)*(eq(mod(n\\,90)\\,89)+eq(mod(n\\,90)\\,0))",
        )

    def test_ground_truth_records_independent_geometry_and_exact_contract(self) -> None:
        duration = MODULE.Fraction(MODULE.OUTPUT_FRAME_COUNT, 1) / MODULE.SOURCE_FRAME_RATE
        payload = MODULE.build_ground_truth(
            self.plan,
            {
                "sha256": MODULE.SOURCE_SHA256,
                "filename": MODULE.SOURCE_FILENAME,
                "parent_video_sha256": MODULE.SOURCE_SHA256,
                "parent_frame_index": MODULE.ANCHOR_FRAME,
                "anchor_decoded_frame_sha256": "c" * 64,
            },
            {
                "filename": MODULE.VIDEO_FILENAME,
                "sha256": "a" * 64,
                "duration_rational": f"{duration.numerator}/{duration.denominator}",
            },
            {"filename": MODULE.CONTACT_SHEET_FILENAME, "sha256": "b" * 64},
            "hevc_videotoolbox",
        )
        self.assertEqual(payload["schema"], "taption_controlled_4k_flow_ladder_v3")
        self.assertTrue(payload["truth_ownership"]["independent_of_shipping_detector"])
        self.assertEqual(payload["contract"]["boundary_match_tolerance_frames"], 0)
        self.assertEqual(payload["contract"]["plus_10_requires"]["matched"], 63)
        self.assertEqual(len(payload["boundaries"]), 63)
        self.assertEqual(len(payload["expected_frames_by_level"]["-10"]), 3)
        self.assertEqual(len(payload["expected_frames_by_level"]["10"]), 63)
        self.assertGreaterEqual(len(payload["continuous_negative_control_windows"]), 6)
        first = payload["boundaries"][0]
        self.assertEqual(first["output_frame"], 90)
        self.assertEqual(first["output_time_rational"], "3003/2000")
        self.assertEqual(first["source_frames_removed"], 0)
        self.assertEqual(len(first["step"]["matrix_analysis_lattice"]), 3)
        self.assertEqual(
            payload["generation"]["frame_indexing"]["conversion"],
            "output_frame = perspective_in - 1",
        )
        self.assertEqual(payload["generation"]["base_source_mode"], "single_real_4k_anchor")
        self.assertEqual(payload["generation"]["source_kind"], "direct_real_4k_anchor")
        self.assertEqual(payload["generation"]["parent_frame_index"], 1_800)
        self.assertEqual(payload["generation"]["parent_video_sha256"], MODULE.SOURCE_SHA256)
        self.assertFalse(payload["generation"]["dynamic_source_motion"])
        self.assertGreaterEqual(
            payload["design_gates"]["minimum_actual_authored_adjacent_tier_ratio"],
            MODULE.TIER_RATIO - 1e-10,
        )

    def test_decoded_anchor_hash_command_is_exact_raw_10_bit_frame(self) -> None:
        command = MODULE.build_decoded_anchor_hash_command(Path("source.mp4"), "ffmpeg")
        self.assertEqual(command[command.index("-vf") + 1], "select=eq(n\\,1800)")
        self.assertEqual(command[command.index("-frames:v") + 1], "1")
        self.assertEqual(command[command.index("-c:v") + 1], "rawvideo")
        self.assertEqual(command[command.index("-pix_fmt") + 1], "yuv420p10le")
        self.assertEqual(command[command.index("-hash") + 1], "sha256")

    def test_generator_never_claims_the_deleted_source_or_v2_derivative(self) -> None:
        source = SCRIPT.read_text(encoding="utf-8")
        self.assertNotIn("controlled_v2_derivative_anchor", source)

    def test_encode_command_preserves_4k_sixty_fps_main10_and_removes_audio(self) -> None:
        command = MODULE.build_encode_command(
            Path("source.mp4"),
            Path("output.mp4"),
            Path("filter.txt"),
            "ffmpeg",
            "hevc_videotoolbox",
        )
        self.assertIn("-n", command)
        self.assertNotIn("-y", command)
        self.assertIn("-an", command)
        self.assertEqual(command[command.index("-frames:v") + 1], "5760")
        self.assertEqual(command[command.index("-r") + 1], "60000/1001")
        self.assertEqual(command[command.index("-fps_mode:v") + 1], "cfr")
        self.assertEqual(command[command.index("-profile:v") + 1], "main10")
        self.assertEqual(command[command.index("-pix_fmt") + 1], "p010le")

    def test_existing_destination_is_never_overwritten(self) -> None:
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            existing = root / MODULE.VIDEO_FILENAME
            existing.write_bytes(b"keep-me")
            with self.assertRaises(FileExistsError):
                MODULE.ensure_destinations_absent(MODULE.destination_paths(root))
            self.assertEqual(existing.read_bytes(), b"keep-me")

    def test_free_space_gate_requires_two_point_two_gib_before_work_or_publish(self) -> None:
        minimum = MODULE.MINIMUM_FREE_SPACE_BYTES
        self.assertEqual(minimum, math.ceil(2.2 * 1024 ** 3))
        self.assertEqual(
            MODULE.ensure_free_space(
                Path("."),
                disk_usage=lambda _: SimpleNamespace(free=minimum),
            ),
            minimum,
        )
        with self.assertRaises(RuntimeError):
            MODULE.ensure_free_space(
                Path("."),
                disk_usage=lambda _: SimpleNamespace(free=minimum - 1),
            )

    def test_publish_rolls_back_only_new_links(self) -> None:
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

    def test_json_writer_refuses_overwrite(self) -> None:
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / "truth.json"
            MODULE.write_json(path, {"value": 1})
            self.assertEqual(json.loads(path.read_text()), {"value": 1})
            with self.assertRaises(FileExistsError):
                MODULE.write_json(path, {"value": 2})
            self.assertEqual(json.loads(path.read_text()), {"value": 1})


if __name__ == "__main__":
    unittest.main()
