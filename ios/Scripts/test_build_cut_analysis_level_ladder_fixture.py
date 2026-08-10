#!/usr/bin/env python3
from __future__ import annotations

import hashlib
import importlib.util
import sys
import unittest
from pathlib import Path


SCRIPT = Path(__file__).with_name("build_cut_analysis_level_ladder_fixture.py")
SPEC = importlib.util.spec_from_file_location("build_cut_analysis_level_ladder_fixture", SCRIPT)
MODULE = importlib.util.module_from_spec(SPEC)
assert SPEC and SPEC.loader
sys.modules[SPEC.name] = MODULE
SPEC.loader.exec_module(MODULE)


class CutAnalysisLevelLadderFixtureTests(unittest.TestCase):
    @staticmethod
    def render_person(**overrides: int) -> bytes:
        canvas = MODULE.Canvas(100, 100, bytes((210, 220, 230)) * 100 * 100)
        MODULE.draw_person(
            canvas,
            50,
            70,
            overrides.get("size", 22),
            overrides.get("pose", 0),
            overrides.get("head_offset", 0),
            overrides.get("head_turn", 0),
            overrides.get("expression", 0),
            overrides.get("hand_nudge", 0),
            overrides.get("gaze_nudge", 0),
            (208, 70, 58),
        )
        return bytes(canvas.pixels)

    @staticmethod
    def changed_pixel_count(left: bytes, right: bytes) -> int:
        changed_channels = sum(a != b for a, b in zip(left, right))
        return changed_channels // 3

    def test_boundary_plan_has_three_new_boundaries_at_every_level(self) -> None:
        boundaries = MODULE.build_boundary_specs()
        self.assertEqual(len(boundaries), 63)
        self.assertEqual([row.frame for row in boundaries], list(range(45, 2880, 45)))
        for level in range(-10, 11):
            owned = [row for row in boundaries if row.minimum_level == level]
            expected = [row for row in boundaries if row.minimum_level <= level]
            self.assertEqual(len(owned), 3)
            self.assertEqual(len(expected), 3 * (level + 11))

    def test_plus_ten_contains_micro_jump_and_two_dissolves(self) -> None:
        plus_ten = [row for row in MODULE.build_boundary_specs() if row.minimum_level == 10]
        self.assertEqual([row.variant for row in plus_ten], [
            "face_direction_micro_jump",
            "short_dissolve",
            "long_dissolve",
        ])
        self.assertIsNone(plus_ten[0].transition_range)
        self.assertEqual(plus_ten[1].transition_range, (2786, 2794))
        self.assertEqual(plus_ten[2].transition_range, (2828, 2842))

    def test_ground_truth_carries_video_identity_and_cumulative_expectations(self) -> None:
        boundaries = MODULE.build_boundary_specs()
        video = {
            "filename": MODULE.VIDEO_FILENAME,
            "fps": 30.0,
            "frame_count": 2880,
            "duration_seconds": 96.0,
            "sha256": "a" * 64,
        }
        payload = MODULE.build_ground_truth(boundaries, video)
        self.assertEqual(payload["schema"], "taption_cut_analysis_level_ladder_v1")
        self.assertEqual(payload["video"]["sha256"], "a" * 64)
        self.assertEqual(len(payload["expected_frames_by_level"]["-10"]), 3)
        self.assertEqual(len(payload["expected_frames_by_level"]["0"]), 33)
        self.assertEqual(len(payload["expected_frames_by_level"]["10"]), 63)
        self.assertGreaterEqual(len(payload["non_boundaries"]), 5)
        boundary_frames = {row.frame for row in boundaries}
        for control in payload["non_boundaries"]:
            start, end = control["range"]
            self.assertLess(start, control["frame"])
            self.assertLess(control["frame"], end)
            self.assertFalse(any(start <= frame <= end for frame in boundary_frames))
            self.assertGreater(min(abs(start - frame) for frame in boundary_frames), 12)
            self.assertGreater(min(abs(end - frame) for frame in boundary_frames), 12)

    def test_rendering_is_repeatable_without_frame_files(self) -> None:
        boundaries = MODULE.build_boundary_specs()
        states = MODULE.build_scene_states(boundaries)
        background = MODULE.make_background(states[0])
        first = MODULE.render_state_frame(states[0], 0, background)
        second = MODULE.render_state_frame(states[0], 0, background)
        self.assertEqual(first, second)
        self.assertEqual(len(first), MODULE.WORK_WIDTH * MODULE.WORK_HEIGHT * 3)
        self.assertEqual(hashlib.sha256(first).hexdigest(), hashlib.sha256(second).hexdigest())

    def test_boundary_frames_change_and_control_frames_remain_progressive(self) -> None:
        boundaries = MODULE.build_boundary_specs()
        states = MODULE.build_scene_states(boundaries)
        backgrounds = [MODULE.make_background(state) for state in states[:2]]
        before = MODULE.render_state_frame(states[0], 44, backgrounds[0])
        after = MODULE.render_state_frame(states[1], 45, backgrounds[1])
        self.assertNotEqual(before, after)

    def test_non_boundary_control_offsets_enter_and_exit_at_zero(self) -> None:
        self.assertEqual(MODULE.continuous_control_offset(0.0, 16), 0)
        self.assertEqual(MODULE.continuous_control_offset(1.0, 16), 0)
        offsets = [MODULE.continuous_control_offset(index / 39, 16) for index in range(40)]
        self.assertEqual(offsets[:2], [0, 0])
        self.assertEqual(offsets[-2:], [0, 0])
        self.assertLessEqual(max(abs(right - left) for left, right in zip(offsets, offsets[1:])), 3)
        self.assertGreater(max(offsets), 0)
        self.assertLess(min(offsets), 0)

    def test_contact_sheet_has_sixty_three_before_after_pairs(self) -> None:
        boundaries = MODULE.build_boundary_specs()
        selected = []
        for boundary in boundaries:
            if boundary.transition_range is None:
                selected.extend([boundary.frame - 1, boundary.frame])
            else:
                start, end = boundary.transition_range
                selected.extend([start - 1, end + 1])
        self.assertEqual(len(selected), 126)
        self.assertEqual(selected[-4:], [2785, 2795, 2827, 2843])

    def test_level_zero_removes_exactly_one_person_at_each_boundary(self) -> None:
        boundaries = MODULE.build_boundary_specs()
        states = MODULE.build_scene_states(boundaries)
        zero_indexes = [index for index, row in enumerate(boundaries) if row.minimum_level == 0]
        self.assertEqual(len(zero_indexes), 3)
        for index in zero_indexes:
            self.assertEqual(states[index].people_count - states[index + 1].people_count, 1)

    def test_jump_cut_levels_advance_one_continuous_motion_take(self) -> None:
        boundaries = MODULE.build_boundary_specs()
        states = MODULE.build_scene_states(boundaries)
        skips_by_level = {5: [12, 12, 12], 6: [8, 8, 8], 7: [4, 4, 4]}
        for level, expected_skips in skips_by_level.items():
            indexes = [index for index, row in enumerate(boundaries) if row.minimum_level == level]
            actual = [
                states[index + 1].motion_frame_offset - states[index].motion_frame_offset
                for index in indexes
            ]
            self.assertEqual(actual, expected_skips)
            self.assertTrue(all(states[index].continuous_motion_active for index in indexes))

    def test_plus_three_motion_ramp_follows_a_stable_post_plus_two_interval(self) -> None:
        boundaries = MODULE.build_boundary_specs()
        last_plus_two = max(row.frame for row in boundaries if row.minimum_level == 2)
        self.assertEqual(last_plus_two, MODULE.LEVEL_TWO_LAST_BOUNDARY_FRAME)
        self.assertGreaterEqual(MODULE.MOTION_RAMP_START_FRAME - last_plus_two, 15)

        inactive = MODULE.SceneState(continuous_motion_active=False)
        self.assertEqual(
            MODULE.prepared_motion_strength(inactive, MODULE.MOTION_RAMP_START_FRAME - 1),
            0.0,
        )
        self.assertEqual(
            MODULE.prepared_motion_strength(inactive, MODULE.MOTION_RAMP_START_FRAME),
            0.0,
        )
        self.assertGreater(
            MODULE.prepared_motion_strength(inactive, MODULE.MOTION_RAMP_START_FRAME + 1),
            0.0,
        )
        self.assertEqual(
            MODULE.prepared_motion_strength(inactive, MODULE.MOTION_RAMP_FULL_FRAME),
            1.0,
        )
        self.assertEqual(
            MODULE.prepared_motion_strength(
                inactive,
                MODULE.LEVEL_THREE_FIRST_BOUNDARY_FRAME - 1,
            ),
            1.0,
        )

    def test_structural_tiers_keep_tuned_state_delta_spacing(self) -> None:
        boundaries = MODULE.build_boundary_specs()
        states = MODULE.build_scene_states(boundaries)

        def deltas(level: int, field: str) -> list[int]:
            indexes = [index for index, row in enumerate(boundaries) if row.minimum_level == level]
            return [
                abs(getattr(states[index + 1], field) - getattr(states[index], field))
                for index in indexes
            ]

        self.assertEqual(deltas(-6, "ridge_shift"), [8, 7, 6])
        self.assertEqual(deltas(-5, "camera_x"), [27, 24, 21])
        self.assertEqual(deltas(-4, "camera_x"), [12, 10, 9])
        self.assertEqual(deltas(-3, "camera_x"), [7, 6, 5])
        self.assertEqual(deltas(-2, "camera_x"), [2, 1, 1])
        self.assertEqual(deltas(-2, "path_offset"), [2, 1, 2])

    def test_level_one_position_and_scale_deltas_are_tuned(self) -> None:
        boundaries = MODULE.build_boundary_specs()
        states = MODULE.build_scene_states(boundaries)
        indexes = [index for index, row in enumerate(boundaries) if row.minimum_level == 1]
        x_deltas = [
            abs(states[index + 1].subject_x - states[index].subject_x)
            for index in indexes
        ]
        size_deltas = [
            states[index + 1].subject_size - states[index].subject_size
            for index in indexes
        ]
        self.assertEqual(x_deltas, [5, 4, 0])
        self.assertEqual(size_deltas, [0, 0, 3])

    def test_body_pose_moves_head_and_has_a_clear_visual_signature(self) -> None:
        left_lean = self.render_person(pose=0)
        right_lean = self.render_person(pose=2)
        body_change = self.changed_pixel_count(left_lean, right_lean)
        head_only_change = self.changed_pixel_count(
            right_lean,
            self.render_person(pose=2, head_offset=4),
        )
        scale_change = self.changed_pixel_count(
            right_lean,
            self.render_person(pose=2, size=24),
        )
        self.assertGreaterEqual(body_change, 400)
        self.assertGreater(body_change, max(head_only_change, scale_change))

    def test_body_pose_changes_the_torso_shape_without_moving_the_scene(self) -> None:
        color = bytes((208, 70, 58))
        left_lean = self.render_person(pose=0)
        right_lean = self.render_person(pose=2)

        def torso_mask(pixels: bytes) -> set[int]:
            return {
                offset // 3
                for offset in range(0, len(pixels), 3)
                if pixels[offset : offset + 3] == color
            }

        self.assertGreaterEqual(len(torso_mask(left_lean) ^ torso_mask(right_lean)), 150)

    def test_four_face_expressions_are_visually_distinct(self) -> None:
        expressions = [self.render_person(expression=index) for index in range(4)]
        for left in range(4):
            for right in range(left + 1, 4):
                self.assertGreaterEqual(
                    self.changed_pixel_count(expressions[left], expressions[right]),
                    30,
                )

    def test_plus_eight_transitions_change_a_broad_face_area(self) -> None:
        face_states = [(0, 0), (1, 5), (3, 0), (2, 4)]
        rendered = [
            self.render_person(expression=expression, gaze_nudge=gaze)
            for expression, gaze in face_states
        ]
        changes = [
            self.changed_pixel_count(left, right)
            for left, right in zip(rendered, rendered[1:])
        ]
        self.assertTrue(all(change >= 45 for change in changes), changes)

    def test_fine_levels_keep_two_pixel_then_one_pixel_displacements(self) -> None:
        state = MODULE.SceneState()
        for level in range(-10, 9):
            for variant in range(3):
                state = MODULE.next_state(state, level, variant)

        head = MODULE.next_state(state, 9, 0)
        hand = MODULE.next_state(head, 9, 1)
        gaze = MODULE.next_state(hand, 9, 2)
        face = MODULE.next_state(gaze, 10, 0)
        self.assertEqual(head.head_offset - state.head_offset, 2)
        self.assertEqual(hand.hand_nudge - head.hand_nudge, 2)
        self.assertEqual(gaze.gaze_nudge - hand.gaze_nudge, 2)
        self.assertEqual(face.head_turn - gaze.head_turn, -1)

    def test_cinematic_preset_is_distinct_4k_and_keeps_the_96_second_contract(self) -> None:
        self.assertEqual(MODULE.CINEMATIC_WORK_WIDTH, 960)
        self.assertEqual(MODULE.CINEMATIC_WORK_HEIGHT, 540)
        self.assertGreaterEqual(MODULE.CINEMATIC_WORK_WIDTH, 480)
        self.assertGreaterEqual(MODULE.CINEMATIC_WORK_HEIGHT, 270)
        self.assertEqual(
            (MODULE.CINEMATIC_OUTPUT_WIDTH, MODULE.CINEMATIC_OUTPUT_HEIGHT),
            (3840, 2160),
        )
        self.assertEqual(MODULE.FPS, 30)
        self.assertEqual(MODULE.FRAME_COUNT, 2880)
        self.assertEqual(MODULE.DURATION_SECONDS, 96.0)
        self.assertTrue({
            MODULE.VIDEO_FILENAME,
            MODULE.GROUND_TRUTH_FILENAME,
            MODULE.CONTACT_SHEET_FILENAME,
        }.isdisjoint({
            MODULE.CINEMATIC_VIDEO_FILENAME,
            MODULE.CINEMATIC_GROUND_TRUTH_FILENAME,
            MODULE.CINEMATIC_CONTACT_SHEET_FILENAME,
        }))

    def test_cinematic_ground_truth_keeps_all_63_cumulative_boundaries(self) -> None:
        boundaries = MODULE.build_boundary_specs()
        video = {
            "filename": MODULE.CINEMATIC_VIDEO_FILENAME,
            "fps": 30.0,
            "frame_rate": "30/1",
            "frame_count": 2880,
            "duration_seconds": 96.0,
            "width": 3840,
            "height": 2160,
            "pixel_format": "yuv420p",
            "codec": "h264",
            "sha256": "b" * 64,
        }

        payload = MODULE.build_cinematic_ground_truth(boundaries, video)

        self.assertEqual(payload["schema"], MODULE.CINEMATIC_SCHEMA)
        self.assertEqual(payload["preset"], MODULE.CINEMATIC_PRESET)
        self.assertEqual(payload["generation"]["working_resolution"], [960, 540])
        self.assertEqual(payload["generation"]["output_resolution"], [3840, 2160])
        self.assertEqual(len(payload["boundaries"]), 63)
        for level in range(-10, 11):
            self.assertEqual(
                len(payload["expected_frames_by_level"][str(level)]),
                3 * (level + 11),
            )
        self.assertEqual(payload["contract"]["plus_10_requires"]["matched"], 63)
        self.assertIn("same_place_different_angle", payload["generation"]["scene_examples"])
        self.assertIn("similar_mountain_environment", payload["generation"]["scene_examples"])
        self.assertIn("completely_different", payload["generation"]["scene_examples"])

    def test_cinematic_camera_and_controls_enter_and_exit_continuously(self) -> None:
        for control in MODULE.NON_BOUNDARY_CONTROLS:
            if control["kind"] not in {"continuous_pan", "camera_shake", "continuous_zoom"}:
                continue
            start, end = control["range"]
            self.assertEqual(
                MODULE.cinematic_camera_pose(start),
                MODULE.cinematic_camera_pose(start, include_control=False),
            )
            self.assertEqual(
                MODULE.cinematic_camera_pose(end),
                MODULE.cinematic_camera_pose(end, include_control=False),
            )

        poses = [MODULE.cinematic_camera_pose(frame) for frame in range(MODULE.FRAME_COUNT)]
        maximum_step = max(
            max(
                abs(right.background_x - left.background_x),
                abs(right.background_y - left.background_y),
                abs(right.foreground_x - left.foreground_x),
                abs(right.foreground_y - left.foreground_y),
            )
            for left, right in zip(poses, poses[1:])
        )
        self.assertLessEqual(maximum_step, 5)
        self.assertEqual(MODULE.cinematic_control_envelope(0.0), 0.0)
        self.assertEqual(MODULE.cinematic_control_envelope(1.0), 0.0)
        self.assertGreater(MODULE.cinematic_control_envelope(0.5), 0.99)

    def test_cinematic_render_is_repeatable_textured_and_motion_rich(self) -> None:
        state = MODULE.SceneState()
        background = MODULE.make_cinematic_background(state)
        first = MODULE.render_cinematic_state_frame(state, 200, background)
        repeated = MODULE.render_cinematic_state_frame(state, 200, background)
        advanced = MODULE.render_cinematic_state_frame(state, 201, background)

        self.assertEqual(first, repeated)
        self.assertNotEqual(first, advanced)
        self.assertEqual(
            len(first),
            MODULE.CINEMATIC_WORK_WIDTH * MODULE.CINEMATIC_WORK_HEIGHT * 3,
        )
        sampled_colors = {
            first[offset : offset + 3]
            for offset in range(0, len(first), 3 * 97)
        }
        self.assertGreater(len(sampled_colors), 150)
        self.assertEqual(
            hashlib.sha256(first).hexdigest(),
            hashlib.sha256(repeated).hexdigest(),
        )

    def test_cli_defaults_to_preserved_v1_and_accepts_cinematic_mode(self) -> None:
        self.assertEqual(MODULE.parse_args([]).preset, MODULE.DEFAULT_PRESET)
        self.assertEqual(
            MODULE.parse_args(["--preset", MODULE.CINEMATIC_PRESET]).preset,
            MODULE.CINEMATIC_PRESET,
        )


if __name__ == "__main__":
    unittest.main()
