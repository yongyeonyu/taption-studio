#!/usr/bin/env python3
"""Build the deterministic Taption cut-analysis 21-level ladder fixture.

The fixture contains 64 shots of 45 frames.  Their 63 boundaries are assigned
three at a time to minimum levels -10 through +10.  RGB frames are streamed
directly to ffmpeg, so no frame sequence is written to disk.
"""

from __future__ import annotations

import argparse
import dataclasses
import hashlib
import json
import math
import os
import shutil
import subprocess
import sys
import tempfile
from collections.abc import Iterable
from dataclasses import dataclass
from fractions import Fraction
from pathlib import Path


SCHEMA = "taption_cut_analysis_level_ladder_v1"
CINEMATIC_SCHEMA = "taption_cut_analysis_cinematic_4k_v2"
DEFAULT_PRESET = "level-ladder-v1"
CINEMATIC_PRESET = "cinematic-4k-v2"
FPS = 30
SHOT_FRAMES = 45
BOUNDARY_COUNT = 63
FRAME_COUNT = (BOUNDARY_COUNT + 1) * SHOT_FRAMES
DURATION_SECONDS = FRAME_COUNT / FPS
WORK_WIDTH = 480
WORK_HEIGHT = 270
OUTPUT_WIDTH = 1920
OUTPUT_HEIGHT = 1080
LEVEL_TWO_LAST_BOUNDARY_FRAME = SHOT_FRAMES * 39
LEVEL_THREE_FIRST_BOUNDARY_FRAME = SHOT_FRAMES * 40
MOTION_RAMP_START_FRAME = LEVEL_TWO_LAST_BOUNDARY_FRAME + 20
MOTION_RAMP_FULL_FRAME = LEVEL_TWO_LAST_BOUNDARY_FRAME + 40
VIDEO_FILENAME = "taption-cut-analysis-level-ladder-v1.mp4"
GROUND_TRUTH_FILENAME = "taption-cut-analysis-level-ladder-v1.ground-truth.json"
CONTACT_SHEET_FILENAME = "taption-cut-analysis-level-ladder-v1.contact-sheet.png"
CINEMATIC_WORK_WIDTH = 960
CINEMATIC_WORK_HEIGHT = 540
CINEMATIC_OUTPUT_WIDTH = 3840
CINEMATIC_OUTPUT_HEIGHT = 2160
CINEMATIC_VIDEO_FILENAME = "taption-cut-analysis-4k-cinematic-v2.mp4"
CINEMATIC_GROUND_TRUTH_FILENAME = "taption-cut-analysis-4k-cinematic-v2.ground-truth.json"
CINEMATIC_CONTACT_SHEET_FILENAME = "taption-cut-analysis-4k-cinematic-v2.contact-sheet.png"
DEFAULT_OUTPUT_DIR = Path("/Users/u_mo_c/Documents/테스트영상/Taption 컷 분석")

Color = tuple[int, int, int]


KIND_BY_LEVEL = {
    -10: "obvious_hard_cut",
    -9: "global_palette_cut",
    -8: "spatial_layout_cut",
    -7: "similar_environment_cut",
    -6: "similar_landscape_cut",
    -5: "same_place_large_angle_cut",
    -4: "same_place_medium_angle_cut",
    -3: "same_place_small_angle_cut",
    -2: "reframe_jump_cut",
    -1: "foreground_group_disappearance",
    0: "single_person_disappearance",
    1: "subject_position_jump",
    2: "small_object_disappearance",
    3: "body_pose_jump",
    4: "head_position_jump",
    5: "visible_jump_cut",
    6: "short_jump_cut",
    7: "micro_jump_cut",
    8: "facial_feature_jump",
    9: "one_frame_motion_discontinuity",
    10: "maximum_sensitivity_transition",
}

VARIANTS_BY_LEVEL = {
    -10: ("palette_layout_flip", "bright_dark_flip", "scene_family_flip"),
    -9: ("warm_cool", "high_low_luma", "saturation_flip"),
    -8: ("ridge_topology", "tree_layout", "path_layout"),
    -7: ("mountain_a_b", "forest_a_b", "trail_a_b"),
    -6: ("ridge_shift_large", "tree_shift_large", "path_shift_large"),
    -5: ("camera_right_large", "camera_left_large", "camera_height_large"),
    -4: ("camera_right_medium", "camera_left_medium", "camera_height_medium"),
    -3: ("camera_right_small", "camera_left_small", "camera_height_small"),
    -2: ("crop_in", "crop_out", "path_reframe"),
    -1: ("group_remove", "group_restore", "foreground_remove"),
    0: ("person_remove_one", "person_remove_two", "person_remove_three"),
    1: ("subject_jump_right", "subject_jump_left", "subject_scale_jump"),
    2: ("bag_remove", "bag_restore", "marker_remove"),
    3: ("arm_pose", "body_lean", "stance_jump"),
    4: ("head_up", "head_side", "head_scale"),
    5: ("visible_interval_skip_a", "visible_interval_skip_b", "visible_interval_skip_c"),
    6: ("short_interval_skip_a", "short_interval_skip_b", "short_interval_skip_c"),
    7: ("micro_interval_skip_a", "micro_interval_skip_b", "micro_interval_skip_c"),
    8: ("eye_direction", "mouth_shape", "brow_position"),
    9: ("head_one_pixel", "hand_one_pixel", "gaze_one_pixel"),
    10: ("face_direction_micro_jump", "short_dissolve", "long_dissolve"),
}

PALETTES: tuple[tuple[Color, Color, Color, Color, Color], ...] = (
    ((62, 126, 180), (174, 214, 231), (72, 112, 65), (69, 84, 72), (45, 76, 50)),
    ((186, 102, 63), (247, 190, 120), (112, 87, 52), (93, 69, 55), (75, 70, 42)),
    ((53, 68, 107), (128, 149, 178), (55, 74, 73), (54, 62, 76), (34, 51, 48)),
    ((137, 177, 205), (228, 236, 225), (94, 128, 76), (84, 103, 91), (57, 86, 57)),
    ((91, 112, 151), (189, 182, 204), (91, 105, 78), (74, 77, 80), (55, 70, 55)),
)


@dataclass(frozen=True)
class SceneState:
    palette: int = 0
    color_grade: int = 0
    environment_seed: int = 5
    ridge_shift: int = 0
    camera_x: int = 0
    camera_y: int = 0
    path_offset: int = 0
    people_count: int = 2
    subject_x: int = 244
    subject_y: int = 196
    subject_size: int = 22
    pose: int = 0
    head_offset: int = 0
    head_turn: int = 0
    face_expression: int = 0
    hand_nudge: int = 0
    gaze_nudge: int = 0
    small_object_visible: bool = True
    marker_visible: bool = True
    continuous_motion_active: bool = False
    motion_frame_offset: int = 0


@dataclass(frozen=True)
class BoundarySpec:
    frame: int
    minimum_level: int
    kind: str
    variant: str
    transition_range: tuple[int, int] | None = None

    def as_json(self) -> dict[str, object]:
        row: dict[str, object] = {
            "frame": self.frame,
            "minimum_level": self.minimum_level,
            "kind": self.kind,
            "variant": self.variant,
        }
        if self.transition_range is not None:
            row["transition_range"] = list(self.transition_range)
        return row


NON_BOUNDARY_CONTROLS: tuple[dict[str, object], ...] = (
    {"frame": 562, "range": [553, 571], "kind": "continuous_pan"},
    {"frame": 1012, "range": [1003, 1021], "kind": "exposure_pulse"},
    {"frame": 1462, "range": [1453, 1471], "kind": "continuous_subject_walk"},
    {"frame": 1912, "range": [1903, 1921], "kind": "natural_face_turn"},
    {"frame": 2362, "range": [2353, 2371], "kind": "camera_shake"},
    {"frame": 2542, "range": [2533, 2551], "kind": "continuous_zoom"},
)


def clamp(value: int, low: int = 0, high: int = 255) -> int:
    return max(low, min(high, value))


def adjust_color(color: Color, delta: int) -> Color:
    return tuple(clamp(channel + delta) for channel in color)  # type: ignore[return-value]


def graded_color(color: Color, grade: int) -> Color:
    if grade % 2 == 0:
        return color
    return (
        clamp(color[0] + 18),
        clamp(color[1] - 7),
        clamp(color[2] - 14),
    )


def build_boundary_specs() -> list[BoundarySpec]:
    boundaries: list[BoundarySpec] = []
    for index in range(BOUNDARY_COUNT):
        level = -10 + index // 3
        variant_index = index % 3
        frame = (index + 1) * SHOT_FRAMES
        transition_range = None
        if level == 10 and variant_index == 1:
            transition_range = (frame - 4, frame + 4)
        elif level == 10 and variant_index == 2:
            transition_range = (frame - 7, frame + 7)
        boundaries.append(
            BoundarySpec(
                frame=frame,
                minimum_level=level,
                kind=KIND_BY_LEVEL[level],
                variant=VARIANTS_BY_LEVEL[level][variant_index],
                transition_range=transition_range,
            )
        )
    validate_boundary_specs(boundaries)
    return boundaries


def validate_boundary_specs(boundaries: list[BoundarySpec]) -> None:
    if len(boundaries) != BOUNDARY_COUNT:
        raise ValueError(f"expected {BOUNDARY_COUNT} boundaries, got {len(boundaries)}")
    frames = [boundary.frame for boundary in boundaries]
    if frames != list(range(SHOT_FRAMES, FRAME_COUNT, SHOT_FRAMES)):
        raise ValueError("boundaries must be exactly 45 frames apart")
    for level in range(-10, 11):
        count = sum(boundary.minimum_level == level for boundary in boundaries)
        if count != 3:
            raise ValueError(f"level {level:+d} must own exactly three boundaries, got {count}")


def shifted(state: SceneState, **updates: object) -> SceneState:
    return dataclasses.replace(state, **updates)


def next_state(previous: SceneState, level: int, variant: int) -> SceneState:
    direction = 1 if variant % 2 == 0 else -1
    if level == -10:
        return shifted(
            previous,
            palette=(2, 1, 2)[variant],
            color_grade=0,
            environment_seed=previous.environment_seed + 19 + variant * 7,
            ridge_shift=previous.ridge_shift + direction * (28 - variant * 3),
            camera_x=previous.camera_x + direction * (34 - variant * 4),
            path_offset=previous.path_offset - direction * (24 - variant * 3),
        )
    if level == -9:
        return shifted(previous, color_grade=1 - previous.color_grade)
    if level == -8:
        return shifted(
            previous,
            environment_seed=previous.environment_seed + (11, 9, 7)[variant],
            ridge_shift=previous.ridge_shift + direction * (9, 8, 7)[variant],
            camera_x=previous.camera_x + direction * (12, 11, 10)[variant],
        )
    if level == -7:
        return shifted(
            previous,
            ridge_shift=previous.ridge_shift + direction * (10, 9, 8)[variant],
            camera_x=previous.camera_x + direction * (16, 15, 14)[variant],
            path_offset=previous.path_offset - direction * (9, 8, 7)[variant],
        )
    if level == -6:
        return shifted(previous, ridge_shift=previous.ridge_shift + direction * (8, 7, 6)[variant])
    if level == -5:
        return shifted(
            previous,
            camera_x=previous.camera_x + direction * (27, 24, 21)[variant],
            camera_y=previous.camera_y + (0, 0, 2)[variant],
        )
    if level == -4:
        return shifted(
            previous,
            camera_x=previous.camera_x + direction * (12, 10, 9)[variant],
            camera_y=previous.camera_y + (0, 0, 1)[variant],
        )
    if level == -3:
        return shifted(
            previous,
            camera_x=previous.camera_x + direction * (7, 6, 5)[variant],
            camera_y=previous.camera_y + (0, 0, 1)[variant],
        )
    if level == -2:
        return shifted(
            previous,
            camera_x=previous.camera_x + direction * (2, 1, 1)[variant],
            path_offset=previous.path_offset + direction * (2, 1, 2)[variant],
        )
    if level == -1:
        people_count = (4, 1, 4)[variant]
        return shifted(previous, people_count=people_count)
    if level == 0:
        return shifted(previous, people_count=max(1, previous.people_count - 1))
    if level == 1:
        if variant == 2:
            return shifted(previous, subject_size=previous.subject_size + 3)
        return shifted(previous, subject_x=previous.subject_x + direction * (5, 4, 4)[variant])
    if level == 2:
        if variant < 2:
            return shifted(previous, small_object_visible=not previous.small_object_visible)
        return shifted(previous, marker_visible=not previous.marker_visible)
    if level == 3:
        return shifted(
            previous,
            pose=2 if previous.pose == 0 else 0,
            continuous_motion_active=True,
        )
    if level == 4:
        if variant == 2:
            return shifted(previous, subject_size=previous.subject_size + 2)
        return shifted(previous, head_offset=previous.head_offset + direction * 4)
    if level == 5:
        return shifted(
            previous,
            motion_frame_offset=previous.motion_frame_offset + 12,
        )
    if level == 6:
        return shifted(
            previous,
            motion_frame_offset=previous.motion_frame_offset + 8,
        )
    if level == 7:
        return shifted(
            previous,
            motion_frame_offset=previous.motion_frame_offset + 4,
        )
    if level == 8:
        return shifted(
            previous,
            face_expression=(previous.face_expression + 1 + variant) % 4,
            gaze_nudge=previous.gaze_nudge + (5, -5, 4)[variant],
        )
    if level == 9:
        if variant == 0:
            return shifted(previous, head_offset=previous.head_offset + 2)
        if variant == 1:
            return shifted(previous, hand_nudge=previous.hand_nudge + 2)
        return shifted(previous, gaze_nudge=previous.gaze_nudge + 2)
    if level == 10 and variant == 0:
        return shifted(
            previous,
            head_turn=previous.head_turn - 1,
        )
    if level == 10 and variant == 1:
        return shifted(previous, camera_x=previous.camera_x + 5, ridge_shift=previous.ridge_shift + 3)
    if level == 10 and variant == 2:
        return shifted(previous, camera_x=previous.camera_x - 4, path_offset=previous.path_offset + 3)
    raise ValueError(f"unsupported level/variant: {level}/{variant}")


def build_scene_states(boundaries: list[BoundarySpec]) -> list[SceneState]:
    states = [SceneState()]
    for boundary in boundaries:
        states.append(next_state(states[-1], boundary.minimum_level, (boundary.frame // SHOT_FRAMES - 1) % 3))
    if len(states) != BOUNDARY_COUNT + 1:
        raise AssertionError("scene count must be boundary count plus one")
    return states


class Canvas:
    def __init__(self, width: int, height: int, pixels: bytes | bytearray | None = None) -> None:
        self.width = width
        self.height = height
        self.pixels = bytearray(pixels) if pixels is not None else bytearray(width * height * 3)

    def fill_horizontal(self, y: int, color: Color) -> None:
        if 0 <= y < self.height:
            start = y * self.width * 3
            self.pixels[start : start + self.width * 3] = bytes(color) * self.width

    def rect(self, x0: int, y0: int, x1: int, y1: int, color: Color) -> None:
        x0 = max(0, min(self.width, x0))
        x1 = max(0, min(self.width, x1))
        y0 = max(0, min(self.height, y0))
        y1 = max(0, min(self.height, y1))
        if x0 >= x1 or y0 >= y1:
            return
        row = bytes(color) * (x1 - x0)
        stride = self.width * 3
        for y in range(y0, y1):
            start = y * stride + x0 * 3
            self.pixels[start : start + len(row)] = row

    def circle(self, cx: int, cy: int, radius: int, color: Color) -> None:
        radius_sq = radius * radius
        for dy in range(-radius, radius + 1):
            half = int(math.sqrt(max(0, radius_sq - dy * dy)))
            self.rect(cx - half, cy + dy, cx + half + 1, cy + dy + 1, color)

    def polygon(self, points: list[tuple[int, int]], color: Color) -> None:
        if len(points) < 3:
            return
        min_y = max(0, min(y for _, y in points))
        max_y = min(self.height - 1, max(y for _, y in points))
        for y in range(min_y, max_y + 1):
            intersections: list[float] = []
            for index, (x1, y1) in enumerate(points):
                x2, y2 = points[(index + 1) % len(points)]
                if y1 == y2:
                    continue
                if min(y1, y2) <= y < max(y1, y2):
                    ratio = (y - y1) / (y2 - y1)
                    intersections.append(x1 + (x2 - x1) * ratio)
            intersections.sort()
            for index in range(0, len(intersections) - 1, 2):
                self.rect(math.floor(intersections[index]), y, math.ceil(intersections[index + 1]), y + 1, color)

    def line(self, x0: int, y0: int, x1: int, y1: int, color: Color, thickness: int = 1) -> None:
        dx = abs(x1 - x0)
        sx = 1 if x0 < x1 else -1
        dy = -abs(y1 - y0)
        sy = 1 if y0 < y1 else -1
        error = dx + dy
        while True:
            half = max(0, thickness // 2)
            self.rect(x0 - half, y0 - half, x0 + half + 1, y0 + half + 1, color)
            if x0 == x1 and y0 == y1:
                break
            doubled = 2 * error
            if doubled >= dy:
                error += dy
                x0 += sx
            if doubled <= dx:
                error += dx
                y0 += sy


def ridge_points(seed: int, shift: int, camera_x: int, horizon: int, width: int) -> list[tuple[int, int]]:
    points = [(-40, horizon)]
    value = seed & 0x7FFFFFFF
    step = 46
    for x in range(-40, width + 80, step):
        value = (1103515245 * value + 12345) & 0x7FFFFFFF
        peak = 34 + value % 58
        points.append((x + camera_x, horizon - peak + shift))
    points.extend([(width + 80, horizon), (-40, horizon)])
    return points


def make_background(state: SceneState) -> bytes:
    canvas = Canvas(WORK_WIDTH, WORK_HEIGHT)
    sky_top, sky_bottom, ground, far_mountain, near_mountain = (
        graded_color(color, state.color_grade) for color in PALETTES[state.palette]
    )
    horizon = 157 + state.camera_y
    for y in range(WORK_HEIGHT):
        if y < horizon:
            ratio = y / max(1, horizon - 1)
            color = tuple(round(a + (b - a) * ratio) for a, b in zip(sky_top, sky_bottom))
        else:
            depth = (y - horizon) / max(1, WORK_HEIGHT - horizon)
            color = adjust_color(ground, round(-18 * depth))
        canvas.fill_horizontal(y, color)  # type: ignore[arg-type]

    far = ridge_points(state.environment_seed, state.ridge_shift - 18, state.camera_x // 2, horizon + 8, WORK_WIDTH)
    near = ridge_points(state.environment_seed + 71, state.ridge_shift, state.camera_x, horizon + 17, WORK_WIDTH)
    canvas.polygon(far, far_mountain)
    canvas.polygon(near, near_mountain)

    path_center = WORK_WIDTH // 2 + state.path_offset + state.camera_x // 4
    canvas.polygon(
        [
            (path_center - 8, horizon + 2),
            (path_center + 8, horizon + 2),
            (path_center + 88, WORK_HEIGHT),
            (path_center - 96, WORK_HEIGHT),
        ],
        (151, 133, 101),
    )

    tree_color = adjust_color(near_mountain, -18)
    trunk = (82, 58, 39)
    for index, base_x in enumerate((50, 112, 178, 322, 382, 442)):
        jitter = ((state.environment_seed * (index + 3)) % 19) - 9
        x = base_x + jitter + state.camera_x
        y = horizon + 31 + ((state.environment_seed + index * 5) % 15)
        canvas.rect(x - 2, y - 20, x + 3, y + 5, trunk)
        canvas.polygon([(x, y - 54), (x - 17, y - 12), (x + 17, y - 12)], tree_color)
        canvas.polygon([(x, y - 42), (x - 20, y - 3), (x + 20, y - 3)], tree_color)

    # Stable same-place anchors: a red bench and a blue trail sign.
    anchor_x = 104 + state.camera_x
    anchor_y = horizon + 47
    canvas.rect(anchor_x - 19, anchor_y, anchor_x + 20, anchor_y + 5, (154, 48, 42))
    canvas.rect(anchor_x - 15, anchor_y + 5, anchor_x - 11, anchor_y + 18, (74, 51, 35))
    canvas.rect(anchor_x + 11, anchor_y + 5, anchor_x + 15, anchor_y + 18, (74, 51, 35))
    sign_x = 390 + state.camera_x
    canvas.rect(sign_x - 2, horizon + 30, sign_x + 3, horizon + 66, (78, 55, 39))
    canvas.rect(sign_x - 16, horizon + 24, sign_x + 17, horizon + 38, (47, 101, 163))
    return bytes(canvas.pixels)


def draw_person(
    canvas: Canvas,
    x: int,
    y: int,
    size: int,
    pose: int,
    head_offset: int,
    head_turn: int,
    expression: int,
    hand_nudge: int,
    gaze_nudge: int,
    color: Color,
) -> None:
    size = max(13, size)
    head_radius = max(4, size // 4)
    head_y = y - size - head_radius + head_offset
    skin = (218, 164, 123)
    dark = (40, 43, 48)
    lean = (pose % 3) - 1
    head_x = x + lean * max(4, size // 4)
    shoulder_x = x + lean * max(3, size // 5)
    shoulder_half_width = max(4, size // 4)
    hip_half_width = max(3, size // 5)
    canvas.circle(head_x, head_y, head_radius, skin)
    canvas.polygon(
        [
            (shoulder_x - shoulder_half_width, y - size),
            (shoulder_x + shoulder_half_width + 1, y - size),
            (x + hip_half_width + 1, y),
            (x - hip_half_width, y),
        ],
        color,
    )
    canvas.line(x - 2, y, x - size // 4 + lean, y + size // 2, dark, 2)
    canvas.line(x + 2, y, x + size // 4 + lean, y + size // 2, dark, 2)
    left_raise = ((pose + 1) % 4) - 1
    right_raise = ((pose + 3) % 4) - 1
    canvas.line(
        shoulder_x - size // 5,
        y - size + 5,
        x - size // 2,
        y - size // 2 - left_raise * 8,
        skin,
        2,
    )
    canvas.line(
        shoulder_x + size // 5,
        y - size + 5,
        x + size // 2,
        y - size // 2 - right_raise * 8 + hand_nudge,
        skin,
        2,
    )
    expression %= 4
    face_x = head_x + head_turn
    gaze_x = face_x + gaze_nudge
    eye_y = head_y - 2
    mouth_color = (125, 57, 54)

    if expression == 0:
        # Neutral: open eyes, level brows and a wide flat mouth.
        canvas.rect(gaze_x - 5, eye_y, gaze_x - 2, eye_y + 3, dark)
        canvas.rect(gaze_x + 2, eye_y, gaze_x + 5, eye_y + 3, dark)
        canvas.line(face_x - 5, eye_y - 2, face_x - 1, eye_y - 2, dark, 1)
        canvas.line(face_x + 1, eye_y - 2, face_x + 5, eye_y - 2, dark, 1)
        canvas.line(face_x - 3, head_y + 3, face_x + 3, head_y + 3, mouth_color, 1)
    elif expression == 1:
        # Smile: closed eyes, lifted brows and a visibly curved mouth.
        canvas.line(gaze_x - 5, eye_y + 1, gaze_x - 2, eye_y, dark, 1)
        canvas.line(gaze_x + 2, eye_y, gaze_x + 5, eye_y + 1, dark, 1)
        canvas.line(face_x - 4, eye_y - 3, face_x - 1, eye_y - 2, dark, 1)
        canvas.line(face_x + 1, eye_y - 2, face_x + 4, eye_y - 3, dark, 1)
        canvas.rect(face_x - 4, head_y + 2, face_x + 5, head_y + 5, mouth_color)
        canvas.rect(face_x - 2, head_y + 2, face_x + 3, head_y + 3, skin)
    elif expression == 2:
        # Surprise: tall eyes, raised brows and an open rectangular mouth.
        canvas.rect(gaze_x - 5, eye_y - 1, gaze_x - 2, eye_y + 3, dark)
        canvas.rect(gaze_x + 2, eye_y - 1, gaze_x + 5, eye_y + 3, dark)
        canvas.line(face_x - 5, eye_y - 4, face_x - 2, eye_y - 4, dark, 1)
        canvas.line(face_x + 2, eye_y - 4, face_x + 5, eye_y - 4, dark, 1)
        canvas.rect(face_x - 2, head_y + 2, face_x + 3, head_y + 6, mouth_color)
        canvas.rect(face_x - 1, head_y + 3, face_x + 2, head_y + 5, dark)
    else:
        # Frown: lowered eyes, inward brows and a downturned mouth.
        canvas.rect(gaze_x - 5, eye_y, gaze_x - 1, eye_y + 3, dark)
        canvas.rect(gaze_x + 1, eye_y, gaze_x + 5, eye_y + 3, dark)
        canvas.line(face_x - 5, eye_y - 2, face_x - 1, eye_y, dark, 1)
        canvas.line(face_x + 1, eye_y, face_x + 5, eye_y - 2, dark, 1)
        canvas.line(face_x - 3, head_y + 5, face_x, head_y + 3, mouth_color, 1)
        canvas.line(face_x, head_y + 3, face_x + 3, head_y + 5, mouth_color, 1)


def control_at(frame: int) -> dict[str, object] | None:
    for control in NON_BOUNDARY_CONTROLS:
        start, end = control["range"]  # type: ignore[misc]
        if start <= frame <= end:
            return control
    return None


def control_progress(control: dict[str, object], frame: int) -> float:
    start, end = control["range"]  # type: ignore[misc]
    return (frame - start) / max(1, end - start)


def continuous_control_offset(progress: float, amplitude: float) -> int:
    """Return a deterministic C1-like motion offset at control boundaries."""
    envelope = math.sin(progress * math.pi) ** 2
    return round(amplitude * math.sin(progress * math.tau) * envelope)


def prepared_motion_strength(state: SceneState, frame: int) -> float:
    if state.continuous_motion_active:
        return 1.0
    if not MOTION_RAMP_START_FRAME <= frame < LEVEL_THREE_FIRST_BOUNDARY_FRAME:
        return 0.0
    progress = min(
        1.0,
        max(
            0.0,
            (frame - MOTION_RAMP_START_FRAME)
            / (MOTION_RAMP_FULL_FRAME - MOTION_RAMP_START_FRAME),
        ),
    )
    return progress * progress * (3.0 - 2.0 * progress)


def shifted_pixels(pixels: bytes, dx: int, dy: int) -> bytes:
    if dx == 0 and dy == 0:
        return pixels
    stride = WORK_WIDTH * 3
    output = bytearray(len(pixels))
    for destination_y in range(WORK_HEIGHT):
        source_y = min(WORK_HEIGHT - 1, max(0, destination_y - dy))
        source_row = source_y * stride
        destination_row = destination_y * stride
        if dx >= 0:
            copied = WORK_WIDTH - dx
            if copied > 0:
                output[destination_row + dx * 3 : destination_row + WORK_WIDTH * 3] = pixels[
                    source_row : source_row + copied * 3
                ]
            edge = pixels[source_row : source_row + 3]
            output[destination_row : destination_row + min(dx, WORK_WIDTH) * 3] = edge * min(dx, WORK_WIDTH)
        else:
            amount = -dx
            copied = WORK_WIDTH - amount
            if copied > 0:
                output[destination_row : destination_row + copied * 3] = pixels[
                    source_row + amount * 3 : source_row + WORK_WIDTH * 3
                ]
            edge = pixels[source_row + (WORK_WIDTH - 1) * 3 : source_row + WORK_WIDTH * 3]
            output[destination_row + max(0, copied) * 3 : destination_row + WORK_WIDTH * 3] = edge * min(amount, WORK_WIDTH)
    return bytes(output)


def render_state_frame(
    state: SceneState,
    frame: int,
    background: bytes,
) -> bytes:
    control = control_at(frame)
    progress = control_progress(control, frame) if control is not None else 0.0
    canvas = Canvas(WORK_WIDTH, WORK_HEIGHT, background)

    cloud_x = int((frame * 0.32) % (WORK_WIDTH + 90)) - 45
    cloud_y = 42 + round(3 * math.sin(frame / 37.0))
    canvas.circle(cloud_x, cloud_y, 10, (230, 235, 232))
    canvas.circle(cloud_x + 12, cloud_y - 3, 13, (235, 239, 235))
    canvas.circle(cloud_x + 27, cloud_y + 1, 9, (228, 234, 231))

    subject_x = state.subject_x
    subject_y = state.subject_y
    subject_size = state.subject_size
    head_turn = state.head_turn
    if control is not None and control["kind"] == "continuous_subject_walk":
        subject_x += continuous_control_offset(progress, 16)
    motion_strength = prepared_motion_strength(state, frame)
    if motion_strength > 0:
        motion_frame = frame + state.motion_frame_offset
        subject_x += round(motion_strength * 14 * math.sin(motion_frame * 0.09))
        subject_y += round(motion_strength * 8 * math.cos(motion_frame * 0.09))
    if control is not None and control["kind"] == "natural_face_turn":
        head_turn += continuous_control_offset(progress, 3)
    if control is not None and control["kind"] == "continuous_zoom":
        subject_size += continuous_control_offset(progress, 2)

    # Keep the canonical subject stable unless a level or negative-control
    # scenario explicitly moves it. Integer-rounded ambient bobbing creates
    # artificial one-pixel jumps rather than a physically continuous take.
    breathing = 0
    people_positions = [subject_x]
    if state.people_count >= 2:
        people_positions.append(subject_x - 48)
    if state.people_count >= 3:
        people_positions.append(subject_x + 54)
    if state.people_count >= 4:
        people_positions.append(subject_x + 88)
    colors: tuple[Color, ...] = ((208, 70, 58), (53, 96, 174), (220, 159, 48), (106, 71, 145))
    for index, person_x in enumerate(people_positions):
        draw_person(
            canvas,
            person_x,
            subject_y + breathing + index % 2,
            subject_size if index == 0 else max(14, subject_size - 2),
            state.pose + index,
            state.head_offset,
            head_turn if index == 0 else 0,
            state.face_expression if index == 0 else index % 4,
            state.hand_nudge if index == 0 else 0,
            state.gaze_nudge if index == 0 else 0,
            colors[index],
        )

    if state.small_object_visible:
        canvas.rect(subject_x + 20, subject_y - 6, subject_x + 29, subject_y + 6, (48, 53, 62))
        canvas.line(subject_x + 21, subject_y - 6, subject_x + 28, subject_y - 12, (48, 53, 62), 1)
    if state.marker_visible:
        marker_x = subject_x - 77
        canvas.rect(marker_x, subject_y - 16, marker_x + 2, subject_y + 5, (221, 196, 67))
        canvas.polygon(
            [(marker_x + 2, subject_y - 16), (marker_x + 7, subject_y - 14), (marker_x + 2, subject_y - 12)],
            (223, 82, 63),
        )

    pixels = bytes(canvas.pixels)
    if control is not None and control["kind"] == "continuous_pan":
        pixels = shifted_pixels(pixels, continuous_control_offset(progress, 5), 0)
    elif control is not None and control["kind"] == "camera_shake":
        pixels = shifted_pixels(pixels, round(2 * math.sin(progress * math.pi * 10)), round(math.sin(progress * math.pi * 8)))
    elif control is not None and control["kind"] == "exposure_pulse":
        pulse = 1.0 - abs(2.0 * progress - 1.0)
        table = bytes(clamp(round(value * (1.0 + 0.24 * pulse))) for value in range(256))
        pixels = pixels.translate(table)
    return pixels


@dataclass(frozen=True)
class CinematicCameraPose:
    background_x: int
    background_y: int
    foreground_x: int
    foreground_y: int
    dolly: float


def cinematic_control_envelope(progress: float) -> float:
    progress = max(0.0, min(1.0, progress))
    if progress == 0.0 or progress == 1.0:
        return 0.0
    return math.sin(progress * math.pi) ** 2


def cinematic_camera_pose(frame: int, include_control: bool = True) -> CinematicCameraPose:
    # Two low-frequency curves create a steady shoulder-rig drift.  Because the
    # phase uses the global frame, motion remains continuous across every cut;
    # only the authored scene delta can create a boundary.
    base_x = 3.6 * math.sin(frame / 41.0) + 1.4 * math.sin(frame / 13.0)
    base_y = 1.7 * math.sin(frame / 37.0) + 0.8 * math.sin(frame / 11.0)
    dolly = 0.016 * math.sin(frame / 47.0) + 0.006 * math.sin(frame / 19.0)
    foreground_x = base_x * 1.65
    foreground_y = base_y * 1.45

    control = control_at(frame) if include_control else None
    if control is not None:
        progress = control_progress(control, frame)
        envelope = cinematic_control_envelope(progress)
        kind = control["kind"]
        if kind == "continuous_pan":
            pan = continuous_control_offset(progress, 8)
            base_x += pan
            foreground_x += pan * 1.35
        elif kind == "camera_shake":
            shake_x = envelope * 2.2 * math.sin(progress * math.tau * 3)
            shake_y = envelope * 1.2 * math.sin(progress * math.tau * 3)
            base_x += shake_x
            base_y += shake_y
            foreground_x += shake_x * 1.5
            foreground_y += shake_y * 1.5
        elif kind == "continuous_zoom":
            dolly += envelope * 0.055

    return CinematicCameraPose(
        background_x=round(base_x),
        background_y=round(base_y),
        foreground_x=round(foreground_x),
        foreground_y=round(foreground_y),
        dolly=dolly,
    )


def cinematic_ridge_points(
    seed: int,
    shift: int,
    camera_x: int,
    horizon: int,
) -> list[tuple[int, int]]:
    base = ridge_points(
        seed,
        shift,
        camera_x,
        horizon // 2,
        WORK_WIDTH,
    )
    return [(x * 2, y * 2) for x, y in base]


def cinematic_texture_pixel(canvas: Canvas, x: int, y: int, delta: int) -> None:
    if not 0 <= x < canvas.width or not 0 <= y < canvas.height:
        return
    offset = (y * canvas.width + x) * 3
    for channel in range(3):
        canvas.pixels[offset + channel] = clamp(canvas.pixels[offset + channel] + delta)


def cinematic_texture_pass(canvas: Canvas, seed: int, horizon: int) -> None:
    value = (seed * 2654435761 + 1013904223) & 0xFFFFFFFF
    for index in range(16_000):
        value = (1664525 * value + 1013904223) & 0xFFFFFFFF
        x = (value >> 8) % canvas.width
        value = (1664525 * value + 1013904223) & 0xFFFFFFFF
        y = (value >> 8) % canvas.height
        signed = ((value >> 28) & 7) - 3
        delta = signed if y < horizon else signed * 2
        cinematic_texture_pixel(canvas, x, y, delta)
        if index % 7 == 0:
            cinematic_texture_pixel(canvas, x + 1, y, delta)


def make_cinematic_background(state: SceneState) -> bytes:
    canvas = Canvas(CINEMATIC_WORK_WIDTH, CINEMATIC_WORK_HEIGHT)
    sky_top, sky_bottom, ground, far_mountain, near_mountain = (
        graded_color(color, state.color_grade) for color in PALETTES[state.palette]
    )
    horizon = (157 + state.camera_y) * 2
    for y in range(CINEMATIC_WORK_HEIGHT):
        if y < horizon:
            ratio = y / max(1, horizon - 1)
            haze = round(3 * math.sin(ratio * math.pi))
            color = tuple(
                clamp(round(a + (b - a) * ratio) + haze)
                for a, b in zip(sky_top, sky_bottom)
            )
        else:
            depth = (y - horizon) / max(1, CINEMATIC_WORK_HEIGHT - horizon)
            color = adjust_color(ground, round(-12 - 24 * depth))
        canvas.fill_horizontal(y, color)  # type: ignore[arg-type]

    # Warm atmospheric glow and thin high clouds keep the sky photographic
    # enough for compression and edge-flow tests without introducing randomness.
    sun_x = 735 - (state.environment_seed % 70)
    sun_y = 92 + (state.environment_seed % 22)
    for radius, color in (
        (54, adjust_color(sky_bottom, 15)),
        (34, adjust_color(sky_bottom, 28)),
        (18, (244, 229, 188)),
    ):
        canvas.circle(sun_x, sun_y, radius, color)
    for band in range(5):
        cloud_y = 72 + band * 26 + state.environment_seed % 9
        cloud_color = adjust_color(sky_bottom, 8 - band * 2)
        canvas.line(70 + band * 97, cloud_y, 245 + band * 91, cloud_y + 4, cloud_color, 2)

    far = cinematic_ridge_points(
        state.environment_seed + 131,
        state.ridge_shift - 27,
        state.camera_x // 3,
        horizon + 10,
    )
    middle = cinematic_ridge_points(
        state.environment_seed,
        state.ridge_shift - 15,
        state.camera_x // 2,
        horizon + 18,
    )
    near = cinematic_ridge_points(
        state.environment_seed + 71,
        state.ridge_shift,
        state.camera_x,
        horizon + 34,
    )
    canvas.polygon(far, adjust_color(far_mountain, 16))
    canvas.polygon(middle, far_mountain)
    canvas.polygon(near, near_mountain)
    for contour in (10, 22, 36):
        contour_points = [(x, y + contour) for x, y in near[:-2]]
        for left, right in zip(contour_points, contour_points[1:]):
            canvas.line(*left, *right, adjust_color(near_mountain, -7 - contour // 8), 1)

    path_center = CINEMATIC_WORK_WIDTH // 2 + state.path_offset * 2 + state.camera_x // 2
    road_shadow = (54, 59, 55)
    road = (118, 116, 108)
    canvas.polygon(
        [
            (path_center - 15, horizon + 3),
            (path_center + 15, horizon + 3),
            (path_center + 194, CINEMATIC_WORK_HEIGHT),
            (path_center - 208, CINEMATIC_WORK_HEIGHT),
        ],
        road_shadow,
    )
    canvas.polygon(
        [
            (path_center - 10, horizon + 4),
            (path_center + 10, horizon + 4),
            (path_center + 174, CINEMATIC_WORK_HEIGHT),
            (path_center - 188, CINEMATIC_WORK_HEIGHT),
        ],
        road,
    )
    canvas.polygon(
        [
            (path_center - 3, horizon + 5),
            (path_center + 3, horizon + 5),
            (path_center + 34, CINEMATIC_WORK_HEIGHT),
            (path_center - 42, CINEMATIC_WORK_HEIGHT),
        ],
        (130, 134, 132),
    )
    for segment in range(5):
        top_y = horizon + 32 + segment * 38
        bottom_y = top_y + 13 + segment * 3
        half = 2 + segment * 2
        canvas.polygon(
            [
                (path_center - half, top_y),
                (path_center + half, top_y),
                (path_center + half + 2, bottom_y),
                (path_center - half - 2, bottom_y),
            ],
            (224, 215, 175),
        )

    # Mid-ground vegetation, cast shadows and stable anchors establish place
    # identity across angle cuts while environment seeds alter fine topology.
    tree_color = adjust_color(near_mountain, -20)
    trunk = (73, 52, 38)
    for index, base_x in enumerate((45, 118, 205, 307, 650, 748, 851, 930)):
        jitter = ((state.environment_seed * (index + 5)) % 31) - 15
        x = base_x + jitter + state.camera_x * 2
        y = horizon + 64 + ((state.environment_seed + index * 7) % 30)
        canvas.polygon([(x - 24, y + 5), (x + 30, y + 5), (x + 48, y + 12), (x - 38, y + 12)], (52, 58, 49))
        canvas.rect(x - 4, y - 39, x + 5, y + 8, trunk)
        canvas.polygon([(x, y - 108), (x - 34, y - 22), (x + 34, y - 22)], tree_color)
        canvas.polygon([(x, y - 81), (x - 42, y - 4), (x + 42, y - 4)], adjust_color(tree_color, -7))
        canvas.line(x - 14, y - 62, x + 6, y - 91, adjust_color(tree_color, 11), 2)

    anchor_x = 208 + state.camera_x * 2
    anchor_y = horizon + 94
    canvas.polygon([(anchor_x - 43, anchor_y + 10), (anchor_x + 46, anchor_y + 10), (anchor_x + 55, anchor_y + 19), (anchor_x - 52, anchor_y + 19)], (48, 51, 46))
    canvas.rect(anchor_x - 38, anchor_y, anchor_x + 40, anchor_y + 10, (154, 48, 42))
    canvas.rect(anchor_x - 31, anchor_y + 10, anchor_x - 23, anchor_y + 37, (74, 51, 35))
    canvas.rect(anchor_x + 23, anchor_y + 10, anchor_x + 31, anchor_y + 37, (74, 51, 35))
    sign_x = 780 + state.camera_x * 2
    canvas.rect(sign_x - 4, horizon + 60, sign_x + 6, horizon + 132, (78, 55, 39))
    canvas.rect(sign_x - 34, horizon + 48, sign_x + 36, horizon + 78, (47, 101, 163))
    canvas.line(sign_x - 26, horizon + 59, sign_x + 25, horizon + 59, (146, 191, 223), 2)

    cinematic_texture_pass(canvas, state.environment_seed + state.palette * 97, horizon)
    return bytes(canvas.pixels)


def cinematic_shifted_pixels(pixels: bytes, dx: int, dy: int) -> bytes:
    if dx == 0 and dy == 0:
        return pixels
    width = CINEMATIC_WORK_WIDTH
    height = CINEMATIC_WORK_HEIGHT
    stride = width * 3
    output = bytearray(len(pixels))
    for destination_y in range(height):
        source_y = min(height - 1, max(0, destination_y - dy))
        source_row = source_y * stride
        destination_row = destination_y * stride
        if dx >= 0:
            copied = width - dx
            if copied > 0:
                output[destination_row + dx * 3 : destination_row + width * 3] = pixels[
                    source_row : source_row + copied * 3
                ]
            edge = pixels[source_row : source_row + 3]
            output[destination_row : destination_row + min(dx, width) * 3] = edge * min(dx, width)
        else:
            amount = -dx
            copied = width - amount
            if copied > 0:
                output[destination_row : destination_row + copied * 3] = pixels[
                    source_row + amount * 3 : source_row + width * 3
                ]
            edge = pixels[source_row + (width - 1) * 3 : source_row + width * 3]
            output[destination_row + max(0, copied) * 3 : destination_row + width * 3] = edge * min(amount, width)
    return bytes(output)


def draw_cinematic_tree(canvas: Canvas, x: int, y: int, size: int, seed: int) -> None:
    size = max(42, size)
    trunk_half = max(4, size // 13)
    foliage = (35 + seed % 9, 69 + seed % 13, 44 + seed % 7)
    canvas.polygon(
        [(x - size // 2, y + 5), (x + size // 2, y + 5), (x + size, y + 17), (x - size, y + 17)],
        (42, 48, 42),
    )
    canvas.rect(x - trunk_half, y - size, x + trunk_half + 1, y + 8, (72, 48, 31))
    canvas.polygon([(x, y - size * 2), (x - size, y - size // 2), (x + size, y - size // 2)], foliage)
    canvas.polygon([(x, y - size * 3 // 2), (x - size - 12, y - size // 5), (x + size + 12, y - size // 5)], adjust_color(foliage, -9))
    canvas.line(x - size // 3, y - size, x + size // 6, y - size * 3 // 2, adjust_color(foliage, 14), 3)


def draw_cinematic_car(canvas: Canvas, x: int, y: int, size: int, palette: int) -> None:
    half = max(28, size // 2)
    body = ((171, 63, 48), (48, 111, 148), (176, 124, 44), (70, 104, 74), (102, 82, 137))[palette % 5]
    canvas.polygon([(x - half - 12, y + 15), (x + half + 14, y + 15), (x + half + 30, y + 25), (x - half - 28, y + 25)], (39, 43, 44))
    canvas.polygon([(x - half, y - 8), (x + half, y - 8), (x + half + 15, y + 16), (x - half - 18, y + 16)], body)
    canvas.polygon([(x - half // 2, y - 30), (x + half // 2, y - 30), (x + half - 6, y - 8), (x - half + 5, y - 8)], adjust_color(body, -14))
    canvas.polygon([(x - half // 2 + 5, y - 27), (x - 4, y - 27), (x - 7, y - 11), (x - half + 11, y - 11)], (76, 124, 151))
    canvas.polygon([(x + 3, y - 27), (x + half // 2 - 5, y - 27), (x + half - 12, y - 11), (x + 7, y - 11)], (93, 144, 166))
    canvas.line(x - half + 8, y - 3, x + half - 4, y - 3, adjust_color(body, 24), 2)
    wheel_radius = max(7, size // 10)
    for wheel_x in (x - half + 9, x + half - 8):
        canvas.circle(wheel_x, y + 16, wheel_radius, (31, 34, 37))
        canvas.circle(wheel_x, y + 16, max(2, wheel_radius // 2), (116, 120, 119))
    canvas.rect(x + half + 7, y - 2, x + half + 15, y + 5, (241, 222, 155))
    # A narrow road reflection makes compression and edge structure less flat.
    canvas.polygon([(x - half // 2, y + 27), (x + half // 2, y + 27), (x + half // 3, y + 38), (x - half // 3, y + 38)], adjust_color(body, -38))


def render_cinematic_state_frame(
    state: SceneState,
    frame: int,
    background: bytes,
) -> bytes:
    control = control_at(frame)
    progress = control_progress(control, frame) if control is not None else 0.0
    pose = cinematic_camera_pose(frame)
    canvas = Canvas(
        CINEMATIC_WORK_WIDTH,
        CINEMATIC_WORK_HEIGHT,
        cinematic_shifted_pixels(background, pose.background_x, pose.background_y),
    )

    cloud_x = int((frame * 0.75) % (CINEMATIC_WORK_WIDTH + 180)) - 90 + pose.background_x // 3
    cloud_y = 76 + round(7 * math.sin(frame / 52.0)) + pose.background_y // 3
    canvas.circle(cloud_x, cloud_y, 20, (224, 232, 232))
    canvas.circle(cloud_x + 26, cloud_y - 8, 28, (235, 239, 236))
    canvas.circle(cloud_x + 57, cloud_y + 2, 19, (219, 229, 229))
    canvas.line(cloud_x - 5, cloud_y + 22, cloud_x + 71, cloud_y + 22, (191, 205, 208), 3)

    dolly_pixels = round(pose.dolly * 90)
    for index, base_x in enumerate((32, 150, 810, 930)):
        jitter = ((state.environment_seed * (index + 11)) % 35) - 17
        tree_x = base_x + jitter + state.camera_x * 2 + pose.foreground_x
        tree_y = 488 + (index % 2) * 18 + pose.foreground_y + dolly_pixels
        tree_size = 64 + index % 3 * 12 + round(pose.dolly * 70)
        draw_cinematic_tree(canvas, tree_x, tree_y, tree_size, state.environment_seed + index * 17)

    car_x = 700 + round(34 * math.sin(frame / 73.0)) + pose.foreground_x
    car_y = 434 + round(9 * math.sin(frame / 89.0)) + pose.foreground_y + dolly_pixels
    draw_cinematic_car(canvas, car_x, car_y, 86 + round(pose.dolly * 60), state.palette)

    subject_x = state.subject_x * 2 + pose.foreground_x
    subject_y = state.subject_y * 2 + pose.foreground_y + dolly_pixels
    subject_size = state.subject_size * 2 + round(pose.dolly * state.subject_size * 2)
    head_turn = state.head_turn * 2
    if control is not None and control["kind"] == "continuous_subject_walk":
        subject_x += continuous_control_offset(progress, 32)
    motion_strength = prepared_motion_strength(state, frame)
    if motion_strength > 0:
        motion_frame = frame + state.motion_frame_offset
        subject_x += round(motion_strength * 28 * math.sin(motion_frame * 0.09))
        subject_y += round(motion_strength * 16 * math.cos(motion_frame * 0.09))
    if control is not None and control["kind"] == "natural_face_turn":
        head_turn += continuous_control_offset(progress, 6)
    if control is not None and control["kind"] == "continuous_zoom":
        subject_size += round(cinematic_control_envelope(progress) * 5)

    people_positions = [subject_x]
    if state.people_count >= 2:
        people_positions.append(subject_x - 96)
    if state.people_count >= 3:
        people_positions.append(subject_x + 108)
    if state.people_count >= 4:
        people_positions.append(subject_x + 176)
    colors: tuple[Color, ...] = ((208, 70, 58), (53, 96, 174), (220, 159, 48), (106, 71, 145))
    for index, person_x in enumerate(people_positions):
        draw_person(
            canvas,
            person_x,
            subject_y + index % 2 * 2,
            subject_size if index == 0 else max(28, subject_size - 4),
            state.pose + index,
            state.head_offset * 2,
            head_turn if index == 0 else 0,
            state.face_expression if index == 0 else index % 4,
            state.hand_nudge * 2 if index == 0 else 0,
            state.gaze_nudge * 2 if index == 0 else 0,
            colors[index],
        )

    if state.small_object_visible:
        canvas.polygon(
            [
                (subject_x + 38, subject_y - 14),
                (subject_x + 58, subject_y - 14),
                (subject_x + 62, subject_y + 12),
                (subject_x + 36, subject_y + 12),
            ],
            (42, 49, 60),
        )
        canvas.line(subject_x + 42, subject_y - 14, subject_x + 56, subject_y - 26, (42, 49, 60), 2)
    if state.marker_visible:
        marker_x = subject_x - 154
        canvas.rect(marker_x, subject_y - 32, marker_x + 4, subject_y + 10, (221, 196, 67))
        canvas.polygon(
            [(marker_x + 4, subject_y - 32), (marker_x + 15, subject_y - 28), (marker_x + 4, subject_y - 23)],
            (223, 82, 63),
        )

    pixels = bytes(canvas.pixels)
    if control is not None and control["kind"] == "exposure_pulse":
        pulse = cinematic_control_envelope(progress)
        table = bytes(clamp(round(value * (1.0 + 0.18 * pulse))) for value in range(256))
        pixels = pixels.translate(table)
    return pixels


def blend_frames(before: bytes, after: bytes, alpha: float) -> bytes:
    alpha = max(0.0, min(1.0, alpha))
    if alpha <= 0.0:
        return before
    if alpha >= 1.0:
        return after
    inverse = 1.0 - alpha
    return bytes(round(left * inverse + right * alpha) for left, right in zip(before, after))


def dissolve_for_frame(boundaries: list[BoundarySpec], frame: int) -> tuple[int, BoundarySpec] | None:
    for index, boundary in enumerate(boundaries):
        if boundary.transition_range is None:
            continue
        start, end = boundary.transition_range
        if start <= frame <= end:
            return index, boundary
    return None


def iter_rgb_frames(boundaries: list[BoundarySpec], states: list[SceneState]) -> Iterable[bytes]:
    backgrounds = [make_background(state) for state in states]
    for frame in range(FRAME_COUNT):
        dissolve = dissolve_for_frame(boundaries, frame)
        if dissolve is not None:
            boundary_index, boundary = dissolve
            start, end = boundary.transition_range or (frame, frame)
            alpha = (frame - start) / max(1, end - start)
            before = render_state_frame(states[boundary_index], frame, backgrounds[boundary_index])
            after = render_state_frame(states[boundary_index + 1], frame, backgrounds[boundary_index + 1])
            yield blend_frames(before, after, alpha)
        else:
            shot_index = min(len(states) - 1, frame // SHOT_FRAMES)
            yield render_state_frame(states[shot_index], frame, backgrounds[shot_index])


def iter_cinematic_rgb_frames(
    boundaries: list[BoundarySpec],
    states: list[SceneState],
) -> Iterable[bytes]:
    backgrounds = [make_cinematic_background(state) for state in states]
    for frame in range(FRAME_COUNT):
        dissolve = dissolve_for_frame(boundaries, frame)
        if dissolve is not None:
            boundary_index, boundary = dissolve
            start, end = boundary.transition_range or (frame, frame)
            alpha = (frame - start) / max(1, end - start)
            before = render_cinematic_state_frame(
                states[boundary_index],
                frame,
                backgrounds[boundary_index],
            )
            after = render_cinematic_state_frame(
                states[boundary_index + 1],
                frame,
                backgrounds[boundary_index + 1],
            )
            yield blend_frames(before, after, alpha)
        else:
            shot_index = min(len(states) - 1, frame // SHOT_FRAMES)
            yield render_cinematic_state_frame(
                states[shot_index],
                frame,
                backgrounds[shot_index],
            )


def require_tool(name_or_path: str) -> str:
    resolved = shutil.which(name_or_path)
    if resolved is None:
        raise RuntimeError(f"required tool not found: {name_or_path}")
    return resolved


def encode_video(output_path: Path, ffmpeg: str, boundaries: list[BoundarySpec], states: list[SceneState]) -> None:
    command = [
        ffmpeg,
        "-hide_banner",
        "-loglevel",
        "error",
        "-y",
        "-f",
        "rawvideo",
        "-pixel_format",
        "rgb24",
        "-video_size",
        f"{WORK_WIDTH}x{WORK_HEIGHT}",
        "-framerate",
        str(FPS),
        "-i",
        "pipe:0",
        "-f",
        "lavfi",
        "-i",
        f"anullsrc=channel_layout=mono:sample_rate=48000:d={DURATION_SECONDS:.6f}",
        "-map",
        "0:v:0",
        "-map",
        "1:a:0",
        "-vf",
        f"scale={OUTPUT_WIDTH}:{OUTPUT_HEIGHT}:flags=lanczos,format=yuv420p",
        "-frames:v",
        str(FRAME_COUNT),
        "-fps_mode:v",
        "cfr",
        "-c:v",
        "libx264",
        "-preset",
        "veryfast",
        "-crf",
        "18",
        "-threads:v",
        "1",
        "-x264-params",
        "keyint=60:min-keyint=60:scenecut=0",
        "-c:a",
        "aac",
        "-b:a",
        "96k",
        "-map_metadata",
        "-1",
        "-metadata",
        "creation_time=1970-01-01T00:00:00Z",
        "-movflags",
        "+faststart",
        str(output_path),
    ]
    process = subprocess.Popen(command, stdin=subprocess.PIPE, stderr=subprocess.PIPE)
    assert process.stdin is not None
    try:
        for frame_index, frame in enumerate(iter_rgb_frames(boundaries, states)):
            process.stdin.write(frame)
            if (frame_index + 1) % 300 == 0 or frame_index + 1 == FRAME_COUNT:
                print(f"streamed {frame_index + 1}/{FRAME_COUNT} frames", file=sys.stderr)
        process.stdin.close()
        process.stdin = None
        _, stderr = process.communicate()
    except BaseException:
        if process.stdin is not None:
            process.stdin.close()
        process.kill()
        process.wait()
        raise
    if process.returncode != 0:
        raise RuntimeError(f"ffmpeg encode failed ({process.returncode}): {stderr.decode('utf-8', errors='replace')}")


def encode_cinematic_video(
    output_path: Path,
    ffmpeg: str,
    boundaries: list[BoundarySpec],
    states: list[SceneState],
) -> None:
    command = [
        ffmpeg,
        "-hide_banner",
        "-loglevel",
        "error",
        "-y",
        "-f",
        "rawvideo",
        "-pixel_format",
        "rgb24",
        "-video_size",
        f"{CINEMATIC_WORK_WIDTH}x{CINEMATIC_WORK_HEIGHT}",
        "-framerate",
        str(FPS),
        "-i",
        "pipe:0",
        "-f",
        "lavfi",
        "-i",
        f"anullsrc=channel_layout=mono:sample_rate=48000:d={DURATION_SECONDS:.6f}",
        "-map",
        "0:v:0",
        "-map",
        "1:a:0",
        "-vf",
        (
            f"scale={CINEMATIC_OUTPUT_WIDTH}:{CINEMATIC_OUTPUT_HEIGHT}:"
            "flags=lanczos+accurate_rnd+full_chroma_int,format=yuv420p"
        ),
        "-frames:v",
        str(FRAME_COUNT),
        "-fps_mode:v",
        "cfr",
        "-c:v",
        "libx264",
        "-preset",
        "veryfast",
        "-crf",
        "18",
        "-threads:v",
        "0",
        "-x264-params",
        "keyint=60:min-keyint=60:scenecut=0:open-gop=0",
        "-c:a",
        "aac",
        "-b:a",
        "96k",
        "-map_metadata",
        "-1",
        "-metadata",
        "creation_time=1970-01-01T00:00:00Z",
        "-movflags",
        "+faststart",
        str(output_path),
    ]
    process = subprocess.Popen(command, stdin=subprocess.PIPE, stderr=subprocess.PIPE)
    assert process.stdin is not None
    try:
        for frame_index, frame in enumerate(iter_cinematic_rgb_frames(boundaries, states)):
            process.stdin.write(frame)
            if (frame_index + 1) % 150 == 0 or frame_index + 1 == FRAME_COUNT:
                print(
                    f"streamed cinematic frame {frame_index + 1}/{FRAME_COUNT}",
                    file=sys.stderr,
                )
        process.stdin.close()
        process.stdin = None
        _, stderr = process.communicate()
    except BaseException:
        if process.stdin is not None:
            process.stdin.close()
        process.kill()
        process.wait()
        raise
    if process.returncode != 0:
        raise RuntimeError(
            "ffmpeg cinematic encode failed "
            f"({process.returncode}): {stderr.decode('utf-8', errors='replace')}"
        )


def probe_video(video_path: Path, ffprobe: str) -> dict[str, object]:
    command = [
        ffprobe,
        "-v",
        "error",
        "-select_streams",
        "v:0",
        "-show_entries",
        "stream=width,height,r_frame_rate,avg_frame_rate,nb_frames,duration,pix_fmt,codec_name:format=duration",
        "-of",
        "json",
        str(video_path),
    ]
    completed = subprocess.run(command, check=True, capture_output=True, text=True)
    payload = json.loads(completed.stdout)
    streams = payload.get("streams", [])
    if len(streams) != 1:
        raise RuntimeError("ffprobe did not return exactly one selected video stream")
    stream = streams[0]
    rate = Fraction(stream["avg_frame_rate"])
    frame_count = int(stream["nb_frames"])
    duration = float(stream.get("duration", payload["format"]["duration"]))
    if rate != Fraction(FPS, 1):
        raise RuntimeError(f"fixture is not {FPS} fps CFR: {stream['avg_frame_rate']}")
    if Fraction(stream["r_frame_rate"]) != Fraction(FPS, 1):
        raise RuntimeError(f"fixture nominal rate is not {FPS} fps: {stream['r_frame_rate']}")
    if frame_count != FRAME_COUNT:
        raise RuntimeError(f"fixture frame count mismatch: expected {FRAME_COUNT}, got {frame_count}")
    if abs(duration - DURATION_SECONDS) > 1.0 / FPS:
        raise RuntimeError(f"fixture duration mismatch: expected {DURATION_SECONDS}, got {duration}")
    return {
        "filename": video_path.name,
        "fps": float(rate),
        "frame_rate": str(rate.numerator) + "/" + str(rate.denominator),
        "frame_count": frame_count,
        "duration_seconds": duration,
        "width": int(stream["width"]),
        "height": int(stream["height"]),
        "pixel_format": stream["pix_fmt"],
        "codec": stream["codec_name"],
        "sha256": sha256_file(video_path),
    }


def probe_cinematic_video(video_path: Path, ffprobe: str) -> dict[str, object]:
    metadata = probe_video(video_path, ffprobe)
    expected = (CINEMATIC_OUTPUT_WIDTH, CINEMATIC_OUTPUT_HEIGHT)
    actual = (metadata["width"], metadata["height"])
    if actual != expected:
        raise RuntimeError(f"cinematic fixture resolution mismatch: expected {expected}, got {actual}")
    if metadata["codec"] != "h264":
        raise RuntimeError(f"cinematic fixture codec is not H.264: {metadata['codec']}")
    if metadata["pixel_format"] != "yuv420p":
        raise RuntimeError(
            f"cinematic fixture pixel format is not yuv420p: {metadata['pixel_format']}"
        )
    return metadata


def sha256_file(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as handle:
        for chunk in iter(lambda: handle.read(1024 * 1024), b""):
            digest.update(chunk)
    return digest.hexdigest()


def build_ground_truth(boundaries: list[BoundarySpec], video: dict[str, object]) -> dict[str, object]:
    expected_by_level = {
        str(level): [boundary.frame for boundary in boundaries if boundary.minimum_level <= level]
        for level in range(-10, 11)
    }
    return {
        "schema": SCHEMA,
        "video": video,
        "contract": {
            "levels": {"minimum": -10, "maximum": 10, "count": 21},
            "new_boundaries_per_level": 3,
            "boundary_match_tolerance_frames": 0,
            "expected_count_formula": "3 * (level + 11)",
            "monotonic_detection_required": True,
            "plus_10_requires": {"matched": 63, "missed": 0, "extra": 0},
            "timing": "median total time must be non-decreasing by level within measurement tolerance",
        },
        "boundaries": [boundary.as_json() for boundary in boundaries],
        "expected_frames_by_level": expected_by_level,
        "non_boundaries": list(NON_BOUNDARY_CONTROLS),
        "generation": {
            "working_resolution": [WORK_WIDTH, WORK_HEIGHT],
            "output_resolution": [OUTPUT_WIDTH, OUTPUT_HEIGHT],
            "shot_frames": SHOT_FRAMES,
            "audio": "continuous silent AAC; no boundary-correlated audio cue",
            "video_encoding": "H.264 yuv420p CFR; fixed 60-frame GOP; scene-cut keyframes disabled",
            "frame_transport": "RGB24 streamed directly to ffmpeg stdin; no intermediate frame files",
        },
    }


def build_cinematic_ground_truth(
    boundaries: list[BoundarySpec],
    video: dict[str, object],
) -> dict[str, object]:
    payload = build_ground_truth(boundaries, video)
    payload["schema"] = CINEMATIC_SCHEMA
    payload["preset"] = CINEMATIC_PRESET
    payload["generation"] = {
        "working_resolution": [CINEMATIC_WORK_WIDTH, CINEMATIC_WORK_HEIGHT],
        "output_resolution": [CINEMATIC_OUTPUT_WIDTH, CINEMATIC_OUTPUT_HEIGHT],
        "shot_frames": SHOT_FRAMES,
        "shot_seconds": SHOT_FRAMES / FPS,
        "duration_seconds": DURATION_SECONDS,
        "source_texture": "deterministic gradient, contour, terrain grain and reflection detail",
        "scene_layers": [
            "textured_sky_and_atmosphere",
            "three_depth_mountain_ridges",
            "perspective_road_and_markings",
            "midground_place_anchors",
            "foreground_parallax_trees",
            "moving_car_shadow_and_reflection",
            "tracked_people_and_small_objects",
        ],
        "camera_motion": (
            "globally continuous shoulder-rig drift with foreground parallax, "
            "smooth dolly and bounded negative-control pan/shake/zoom curves"
        ),
        "scene_examples": {
            "completely_different": [-10, -9],
            "similar_mountain_environment": [-8, -7, -6],
            "same_place_different_angle": [-5, -4, -3, -2],
        },
        "audio": "continuous silent AAC; no boundary-correlated audio cue",
        "video_encoding": (
            "H.264 yuv420p 3840x2160 CFR30; fixed 60-frame GOP; "
            "scene-cut keyframes disabled"
        ),
        "upscale": "960x540 deterministic RGB source to 3840x2160 Lanczos accurate rounding",
        "frame_transport": "RGB24 streamed directly to ffmpeg stdin; no intermediate frame files",
    }
    return payload


def build_contact_sheet(video_path: Path, output_path: Path, ffmpeg: str, boundaries: list[BoundarySpec]) -> None:
    # The first 61 boundaries are hard transitions on the 45-frame grid.  A
    # compact modular expression avoids ffmpeg's parser-depth limit from 122
    # separately nested eq() additions.  The final two dissolves use their
    # before/after range frames explicitly.
    hard_end = next(
        boundary.frame for boundary in reversed(boundaries) if boundary.transition_range is None
    )
    dissolve_frames: list[int] = []
    for boundary in boundaries:
        if boundary.transition_range is not None:
            start, end = boundary.transition_range
            dissolve_frames.extend([max(0, start - 1), min(FRAME_COUNT - 1, end + 1)])
    expression = (
        f"between(n\\,{SHOT_FRAMES - 1}\\,{hard_end})*"
        f"(eq(mod(n\\,{SHOT_FRAMES})\\,0)+eq(mod(n\\,{SHOT_FRAMES})\\,{SHOT_FRAMES - 1}))"
    )
    if dissolve_frames:
        expression += "+" + "+".join(f"eq(n\\,{frame})" for frame in dissolve_frames)
    video_filter = (
        f"select='{expression}',"
        "scale=316:176:flags=lanczos,"
        "tile=6x21:padding=2:margin=2:color=black"
    )
    subprocess.run(
        [
            ffmpeg,
            "-hide_banner",
            "-loglevel",
            "error",
            "-y",
            "-i",
            str(video_path),
            "-vf",
            video_filter,
            "-frames:v",
            "1",
            str(output_path),
        ],
        check=True,
    )


def write_json(path: Path, payload: dict[str, object]) -> None:
    path.write_text(json.dumps(payload, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")


def ensure_destinations_available(output_dir: Path, force: bool) -> None:
    existing = [
        output_dir / VIDEO_FILENAME,
        output_dir / GROUND_TRUTH_FILENAME,
        output_dir / CONTACT_SHEET_FILENAME,
    ]
    if not force:
        collisions = [str(path) for path in existing if path.exists()]
        if collisions:
            raise FileExistsError("output exists; pass --force to replace exact fixture files: " + ", ".join(collisions))


def ensure_cinematic_destinations_available(output_dir: Path, force: bool) -> None:
    existing = [
        output_dir / CINEMATIC_VIDEO_FILENAME,
        output_dir / CINEMATIC_GROUND_TRUTH_FILENAME,
        output_dir / CINEMATIC_CONTACT_SHEET_FILENAME,
    ]
    if not force:
        collisions = [str(path) for path in existing if path.exists()]
        if collisions:
            raise FileExistsError(
                "output exists; pass --force to replace exact cinematic fixture files: "
                + ", ".join(collisions)
            )


def build_fixture(output_dir: Path, ffmpeg_name: str, ffprobe_name: str, force: bool) -> dict[str, Path]:
    ffmpeg = require_tool(ffmpeg_name)
    ffprobe = require_tool(ffprobe_name)
    output_dir.mkdir(parents=True, exist_ok=True)
    ensure_destinations_available(output_dir, force)
    boundaries = build_boundary_specs()
    states = build_scene_states(boundaries)
    temp_dir = Path(tempfile.mkdtemp(prefix=".taption-cut-ladder-", dir=output_dir))
    try:
        temp_video = temp_dir / VIDEO_FILENAME
        temp_ground_truth = temp_dir / GROUND_TRUTH_FILENAME
        temp_contact_sheet = temp_dir / CONTACT_SHEET_FILENAME
        encode_video(temp_video, ffmpeg, boundaries, states)
        video_metadata = probe_video(temp_video, ffprobe)
        ground_truth = build_ground_truth(boundaries, video_metadata)
        write_json(temp_ground_truth, ground_truth)
        build_contact_sheet(temp_video, temp_contact_sheet, ffmpeg, boundaries)

        destinations = {
            "video": output_dir / VIDEO_FILENAME,
            "ground_truth": output_dir / GROUND_TRUTH_FILENAME,
            "contact_sheet": output_dir / CONTACT_SHEET_FILENAME,
        }
        for key, source in (
            ("video", temp_video),
            ("ground_truth", temp_ground_truth),
            ("contact_sheet", temp_contact_sheet),
        ):
            os.replace(source, destinations[key])
        return destinations
    finally:
        shutil.rmtree(temp_dir, ignore_errors=True)


def build_cinematic_fixture(
    output_dir: Path,
    ffmpeg_name: str,
    ffprobe_name: str,
    force: bool,
) -> dict[str, Path]:
    ffmpeg = require_tool(ffmpeg_name)
    ffprobe = require_tool(ffprobe_name)
    output_dir.mkdir(parents=True, exist_ok=True)
    ensure_cinematic_destinations_available(output_dir, force)
    boundaries = build_boundary_specs()
    states = build_scene_states(boundaries)
    temp_dir = Path(tempfile.mkdtemp(prefix=".taption-cut-cinematic-v2-", dir=output_dir))
    try:
        temp_video = temp_dir / CINEMATIC_VIDEO_FILENAME
        temp_ground_truth = temp_dir / CINEMATIC_GROUND_TRUTH_FILENAME
        temp_contact_sheet = temp_dir / CINEMATIC_CONTACT_SHEET_FILENAME
        encode_cinematic_video(temp_video, ffmpeg, boundaries, states)
        video_metadata = probe_cinematic_video(temp_video, ffprobe)
        ground_truth = build_cinematic_ground_truth(boundaries, video_metadata)
        write_json(temp_ground_truth, ground_truth)
        build_contact_sheet(temp_video, temp_contact_sheet, ffmpeg, boundaries)

        destinations = {
            "video": output_dir / CINEMATIC_VIDEO_FILENAME,
            "ground_truth": output_dir / CINEMATIC_GROUND_TRUTH_FILENAME,
            "contact_sheet": output_dir / CINEMATIC_CONTACT_SHEET_FILENAME,
        }
        for key, source in (
            ("video", temp_video),
            ("ground_truth", temp_ground_truth),
            ("contact_sheet", temp_contact_sheet),
        ):
            os.replace(source, destinations[key])
        return destinations
    finally:
        shutil.rmtree(temp_dir, ignore_errors=True)


def parse_args(argv: list[str] | None = None) -> argparse.Namespace:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "--preset",
        choices=(DEFAULT_PRESET, CINEMATIC_PRESET),
        default=DEFAULT_PRESET,
        help="select the preserved v1 ladder or the 4K cinematic v2 renderer",
    )
    parser.add_argument("--output-dir", type=Path, default=DEFAULT_OUTPUT_DIR)
    parser.add_argument("--ffmpeg", default="ffmpeg")
    parser.add_argument("--ffprobe", default="ffprobe")
    parser.add_argument(
        "--force",
        action="store_true",
        help="replace only the three canonical outputs for the selected preset",
    )
    parser.add_argument(
        "--print-plan",
        action="store_true",
        help="print the deterministic boundary plan without creating media",
    )
    return parser.parse_args(argv)


def main(argv: list[str] | None = None) -> int:
    args = parse_args(argv)
    if args.print_plan:
        boundaries = build_boundary_specs()
        plan: dict[str, object] = {
            "schema": SCHEMA,
            "frame_count": FRAME_COUNT,
            "boundaries": [boundary.as_json() for boundary in boundaries],
        }
        if args.preset == CINEMATIC_PRESET:
            plan["schema"] = CINEMATIC_SCHEMA
            plan["preset"] = CINEMATIC_PRESET
        print(json.dumps(plan, indent=2))
        return 0
    try:
        if args.preset == CINEMATIC_PRESET:
            outputs = build_cinematic_fixture(
                args.output_dir,
                args.ffmpeg,
                args.ffprobe,
                args.force,
            )
        else:
            outputs = build_fixture(args.output_dir, args.ffmpeg, args.ffprobe, args.force)
    except (FileExistsError, RuntimeError, subprocess.CalledProcessError, OSError, ValueError) as error:
        print(f"error: {error}", file=sys.stderr)
        return 1
    print(json.dumps({key: str(path) for key, path in outputs.items()}, ensure_ascii=False, indent=2))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
