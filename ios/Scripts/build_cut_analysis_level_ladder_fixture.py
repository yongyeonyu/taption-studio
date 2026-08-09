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
            "boundary_match_tolerance_frames": 1,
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


def parse_args(argv: list[str] | None = None) -> argparse.Namespace:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--output-dir", type=Path, default=DEFAULT_OUTPUT_DIR)
    parser.add_argument("--ffmpeg", default="ffmpeg")
    parser.add_argument("--ffprobe", default="ffprobe")
    parser.add_argument("--force", action="store_true", help="replace only the three canonical fixture outputs")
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
        print(json.dumps({"schema": SCHEMA, "frame_count": FRAME_COUNT, "boundaries": [b.as_json() for b in boundaries]}, indent=2))
        return 0
    try:
        outputs = build_fixture(args.output_dir, args.ffmpeg, args.ffprobe, args.force)
    except (FileExistsError, RuntimeError, subprocess.CalledProcessError, OSError, ValueError) as error:
        print(f"error: {error}", file=sys.stderr)
        return 1
    print(json.dumps({key: str(path) for key, path in outputs.items()}, ensure_ascii=False, indent=2))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
