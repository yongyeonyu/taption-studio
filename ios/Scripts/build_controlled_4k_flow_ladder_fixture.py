#!/usr/bin/env python3
"""Build the frame-index-correct v3 controlled 4K whole-field flow ladder.

The fixture repeats one decoded real-car frame from a direct 4K camera source.
It does not read detector output, scores, profiles, or thresholds.  Instead,
its manifest is the truth owner: every
90-frame shot after the first begins with a known subpixel affine sampling step
and eases smoothly back to the continuous base trajectory.

There are exactly three boundaries per level from -10 through +10.  Adjacent
tier strengths are separated by 23 percent in the 320x180 analysis lattice.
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
from dataclasses import dataclass
from fractions import Fraction
from pathlib import Path
from typing import Callable, Iterable, Sequence


SCHEMA = "taption_controlled_4k_flow_ladder_v3"
FIXTURE_IDENTITY = "taption-controlled-4k-flow-ladder-v3"
SOURCE_PATH = Path(
    "/Users/u_mo_c/Library/Mobile Documents/com~apple~CloudDocs/AI_EDIT/"
    "타이칸_자막입힘.mp4"
)
SOURCE_KIND = "direct_real_4k_anchor"
SOURCE_FILENAME = "타이칸_자막입힘.mp4"
SOURCE_SHA256 = "56a3f6e946227698d16a10bb51f02d809be09b39ae5bb8cea965cf10a76a2fce"
SOURCE_WIDTH = 3_840
SOURCE_HEIGHT = 2_160
SOURCE_FRAME_RATE = Fraction(60_000, 1_001)
SOURCE_FRAME_COUNT = 27_923

# Around 30 seconds, frame 1800 is a sharp outdoor presenter view with strong
# face, glasses, cap, vehicle, road and horizon edges.
ANCHOR_FRAME = 1_800
SHOT_FRAMES = 90
SHOT_COUNT = 64
BOUNDARY_COUNT = SHOT_COUNT - 1
OUTPUT_FRAME_COUNT = SHOT_COUNT * SHOT_FRAMES
LEVELS = tuple(range(-10, 11))

ANALYSIS_WIDTH = 320
ANALYSIS_HEIGHT = 180
FULL_RESOLUTION_PER_LATTICE_PIXEL = SOURCE_WIDTH / ANALYSIS_WIDTH
TIER_RATIO = 1.23
# Preserve the 23 percent tier spacing while absorbing subpixel interpolation
# and 10-bit encode/decode quantization across all three authored directions.
MINIMUM_STRENGTH_LATTICE_PX = 0.32
RECOVERY_LAST_FRAME = SHOT_FRAMES - 1
MINIMUM_FREE_SPACE_BYTES = math.ceil(2.2 * 1024 ** 3)

# The pad is filled by mirroring real edge pixels.  The original 3840x2160
# center remains 1:1 rather than being zoomed or upscaled.
PAD_LEFT = 384
PAD_RIGHT = 384
PAD_TOP = 216
PAD_BOTTOM = 216
PAD_WIDTH = SOURCE_WIDTH + PAD_LEFT + PAD_RIGHT
PAD_HEIGHT = SOURCE_HEIGHT + PAD_TOP + PAD_BOTTOM

VIDEO_FILENAME = f"{FIXTURE_IDENTITY}.mp4"
GROUND_TRUTH_FILENAME = f"{FIXTURE_IDENTITY}.ground-truth.json"
CONTACT_SHEET_FILENAME = f"{FIXTURE_IDENTITY}.contact-sheet.png"
DEFAULT_OUTPUT_DIR = Path("/Users/u_mo_c/Documents/테스트영상/Taption 컷 분석")

# Each level uses all three variants.  Rotation is expressed as a fraction of
# the target RMS whole-field displacement; translation supplies the remainder.
VARIANTS = (
    {"name": "right_12deg_cw", "direction_degrees": 12.0, "rotation_fraction": 0.08, "rotation_sign": 1.0},
    {"name": "left_12deg_ccw", "direction_degrees": 168.0, "rotation_fraction": 0.10, "rotation_sign": -1.0},
    {"name": "right_up_28deg_cw", "direction_degrees": -28.0, "rotation_fraction": 0.12, "rotation_sign": 1.0},
)

# These windows stay late inside selected shots, where the cosine recovery is
# smooth and far from either adjacent boundary pair.
NEGATIVE_CONTROL_SHOT_INDEXES = (0, 8, 16, 24, 32, 40, 48, 56, 63)
NEGATIVE_CONTROL_LOCAL_START = 79
NEGATIVE_CONTROL_LOCAL_END_EXCLUSIVE = 89

# FFmpeg's perspective ``in`` counter is one-based.  The manifest and every
# other fixture frame number are zero-based, so authored output frame t must be
# evaluated as perspective counter ``in == t + 1``.  Keep the subtraction in
# the base trajectory too, otherwise its recorded Python and rendered phases
# would differ by one frame.
PERSPECTIVE_OUTPUT_FRAME_EXPRESSION = "(in-1)"
BASE_DX_EXPRESSION_LATTICE = "0.041*sin(2*PI*mod((in-1)\\,90)/89)"
BASE_DY_EXPRESSION_LATTICE = "0.025*(1-cos(2*PI*mod((in-1)\\,90)/89))"
BASE_ROTATION_EXPRESSION = "0.00003*sin(4*PI*mod((in-1)\\,90)/89)"


@dataclass(frozen=True)
class AffineStep:
    strength_lattice_px: float
    dx_lattice_px: float
    dy_lattice_px: float
    rotation_radians: float
    edge_disocclusion_fraction: float
    matrix_analysis_lattice: tuple[tuple[float, float, float], ...]

    def as_json(self) -> dict[str, object]:
        return {
            "strength_lattice_px": self.strength_lattice_px,
            "translation_lattice_px": {
                "x": self.dx_lattice_px,
                "y": self.dy_lattice_px,
                "magnitude": math.hypot(self.dx_lattice_px, self.dy_lattice_px),
            },
            "translation_full_resolution_px": {
                "x": self.dx_lattice_px * FULL_RESOLUTION_PER_LATTICE_PIXEL,
                "y": self.dy_lattice_px * FULL_RESOLUTION_PER_LATTICE_PIXEL,
            },
            "rotation_radians": self.rotation_radians,
            "rotation_degrees": math.degrees(self.rotation_radians),
            "edge_disocclusion_fraction": self.edge_disocclusion_fraction,
            "matrix_analysis_lattice": [list(row) for row in self.matrix_analysis_lattice],
        }


@dataclass(frozen=True)
class Boundary:
    boundary_index: int
    minimum_level: int
    variant_index: int
    variant_name: str
    output_frame: int
    source_before_frame: int
    source_after_frame: int
    step: AffineStep

    @property
    def output_time(self) -> Fraction:
        return Fraction(self.output_frame, 1) / SOURCE_FRAME_RATE

    def as_json(self) -> dict[str, object]:
        timestamp = self.output_time
        return {
            "boundary_index": self.boundary_index,
            "minimum_level": self.minimum_level,
            "variant_index": self.variant_index,
            "variant_name": self.variant_name,
            "output_frame": self.output_frame,
            "output_time_seconds": float(timestamp),
            "output_time_rational": f"{timestamp.numerator}/{timestamp.denominator}",
            "output_timecode": format_seconds(timestamp),
            "source_before_frame": self.source_before_frame,
            "source_after_frame": self.source_after_frame,
            "source_frames_removed": 0,
            "source_frame_changes_at_boundary": False,
            "impulse_pair": [self.output_frame - 1, self.output_frame],
            "recovery_output_frames_inclusive": [
                self.output_frame,
                self.output_frame + RECOVERY_LAST_FRAME,
            ],
            "step": self.step.as_json(),
        }


@dataclass(frozen=True)
class FixturePlan:
    boundaries: tuple[Boundary, ...]
    negative_control_windows: tuple[dict[str, object], ...]


def format_seconds(value: Fraction) -> str:
    total_microseconds = round(float(value) * 1_000_000)
    hours, remainder = divmod(total_microseconds, 3_600_000_000)
    minutes, remainder = divmod(remainder, 60_000_000)
    seconds, microseconds = divmod(remainder, 1_000_000)
    return f"{hours:02d}:{minutes:02d}:{seconds:02d}.{microseconds:06d}"


def lattice_rms_radius() -> float:
    return math.sqrt((ANALYSIS_WIDTH ** 2 + ANALYSIS_HEIGHT ** 2) / 12.0)


def strength_for_level(level: int) -> float:
    if level not in LEVELS:
        raise ValueError(f"level out of range: {level}")
    return MINIMUM_STRENGTH_LATTICE_PX * TIER_RATIO ** (10 - level)


def affine_matrix(dx: float, dy: float, angle: float) -> tuple[tuple[float, float, float], ...]:
    cosine = math.cos(angle)
    sine = math.sin(angle)
    center_x = ANALYSIS_WIDTH / 2.0
    center_y = ANALYSIS_HEIGHT / 2.0
    return (
        (cosine, -sine, center_x - cosine * center_x + sine * center_y + dx),
        (sine, cosine, center_y - sine * center_x - cosine * center_y + dy),
        (0.0, 0.0, 1.0),
    )


def transform_point(
    matrix: tuple[tuple[float, float, float], ...], point: tuple[float, float]
) -> tuple[float, float]:
    x, y = point
    return (
        matrix[0][0] * x + matrix[0][1] * y + matrix[0][2],
        matrix[1][0] * x + matrix[1][1] * y + matrix[1][2],
    )


def polygon_area(points: Sequence[tuple[float, float]]) -> float:
    return abs(
        sum(
            x1 * y2 - x2 * y1
            for (x1, y1), (x2, y2) in zip(points, (*points[1:], points[0]))
        )
    ) / 2.0


def clip_polygon_axis(
    polygon: Sequence[tuple[float, float]],
    axis: int,
    bound: float,
    keep_greater: bool,
) -> list[tuple[float, float]]:
    if not polygon:
        return []

    def inside(point: tuple[float, float]) -> bool:
        return point[axis] >= bound if keep_greater else point[axis] <= bound

    def intersection(
        first: tuple[float, float], second: tuple[float, float]
    ) -> tuple[float, float]:
        delta = second[axis] - first[axis]
        ratio = 0.0 if abs(delta) < 1e-15 else (bound - first[axis]) / delta
        return (
            first[0] + ratio * (second[0] - first[0]),
            first[1] + ratio * (second[1] - first[1]),
        )

    output: list[tuple[float, float]] = []
    previous = polygon[-1]
    previous_inside = inside(previous)
    for current in polygon:
        current_inside = inside(current)
        if current_inside != previous_inside:
            output.append(intersection(previous, current))
        if current_inside:
            output.append(current)
        previous = current
        previous_inside = current_inside
    return output


def edge_disocclusion_fraction(
    matrix: tuple[tuple[float, float, float], ...]
) -> float:
    transformed = [
        transform_point(matrix, point)
        for point in (
            (0.0, 0.0),
            (float(ANALYSIS_WIDTH), 0.0),
            (float(ANALYSIS_WIDTH), float(ANALYSIS_HEIGHT)),
            (0.0, float(ANALYSIS_HEIGHT)),
        )
    ]
    clipped: Sequence[tuple[float, float]] = transformed
    clipped = clip_polygon_axis(clipped, 0, 0.0, True)
    clipped = clip_polygon_axis(clipped, 0, float(ANALYSIS_WIDTH), False)
    clipped = clip_polygon_axis(clipped, 1, 0.0, True)
    clipped = clip_polygon_axis(clipped, 1, float(ANALYSIS_HEIGHT), False)
    overlap = polygon_area(clipped) if clipped else 0.0
    return max(0.0, min(1.0, 1.0 - overlap / (ANALYSIS_WIDTH * ANALYSIS_HEIGHT)))


def build_affine_step(level: int, variant_index: int) -> AffineStep:
    variant = VARIANTS[variant_index]
    strength = strength_for_level(level)
    rotation_rms = strength * float(variant["rotation_fraction"])
    translation = math.sqrt(max(0.0, strength * strength - rotation_rms * rotation_rms))
    direction = math.radians(float(variant["direction_degrees"]))
    dx = translation * math.cos(direction)
    dy = translation * math.sin(direction)
    angle = float(variant["rotation_sign"]) * rotation_rms / lattice_rms_radius()
    matrix = affine_matrix(dx, dy, angle)
    return AffineStep(
        strength_lattice_px=strength,
        dx_lattice_px=dx,
        dy_lattice_px=dy,
        rotation_radians=angle,
        edge_disocclusion_fraction=edge_disocclusion_fraction(matrix),
        matrix_analysis_lattice=matrix,
    )


def base_parameters(frame: int) -> tuple[float, float, float]:
    local_frame = frame % SHOT_FRAMES
    dx = 0.041 * math.sin(2 * math.pi * local_frame / RECOVERY_LAST_FRAME)
    dy = 0.025 * (1 - math.cos(2 * math.pi * local_frame / RECOVERY_LAST_FRAME))
    angle = 0.00003 * math.sin(4 * math.pi * local_frame / RECOVERY_LAST_FRAME)
    return dx, dy, angle


def recovery_weight(local_frame: int) -> float:
    if not 0 <= local_frame <= RECOVERY_LAST_FRAME:
        raise ValueError(f"local recovery frame out of range: {local_frame}")
    return 0.5 + 0.5 * math.cos(math.pi * local_frame / RECOVERY_LAST_FRAME)


def parameters_at_output_frame(
    frame: int, boundaries_by_shot: dict[int, Boundary]
) -> tuple[float, float, float]:
    dx, dy, angle = base_parameters(frame)
    shot_index, local_frame = divmod(frame, SHOT_FRAMES)
    boundary = boundaries_by_shot.get(shot_index)
    if boundary is not None:
        weight = recovery_weight(local_frame)
        dx += boundary.step.dx_lattice_px * weight
        dy += boundary.step.dy_lattice_px * weight
        angle += boundary.step.rotation_radians * weight
    return dx, dy, angle


def parameter_delta_strength(
    before: tuple[float, float, float], after: tuple[float, float, float]
) -> float:
    dx = after[0] - before[0]
    dy = after[1] - before[1]
    rotation_displacement = (after[2] - before[2]) * lattice_rms_radius()
    return math.sqrt(dx * dx + dy * dy + rotation_displacement * rotation_displacement)


def actual_boundary_impulse_strength(
    boundary: Boundary, boundaries_by_shot: dict[int, Boundary]
) -> float:
    return parameter_delta_strength(
        parameters_at_output_frame(boundary.output_frame - 1, boundaries_by_shot),
        parameters_at_output_frame(boundary.output_frame, boundaries_by_shot),
    )


def build_fixture_plan() -> FixturePlan:
    boundaries: list[Boundary] = []
    for boundary_index in range(BOUNDARY_COUNT):
        minimum_level = -10 + boundary_index // 3
        variant_index = boundary_index % 3
        output_frame = (boundary_index + 1) * SHOT_FRAMES
        boundaries.append(
            Boundary(
                boundary_index=boundary_index,
                minimum_level=minimum_level,
                variant_index=variant_index,
                variant_name=str(VARIANTS[variant_index]["name"]),
                output_frame=output_frame,
                source_before_frame=ANCHOR_FRAME,
                source_after_frame=ANCHOR_FRAME,
                step=build_affine_step(minimum_level, variant_index),
            )
        )

    by_shot = {boundary.boundary_index + 1: boundary for boundary in boundaries}
    controls: list[dict[str, object]] = []
    for control_index, shot_index in enumerate(NEGATIVE_CONTROL_SHOT_INDEXES):
        start = shot_index * SHOT_FRAMES + NEGATIVE_CONTROL_LOCAL_START
        end = shot_index * SHOT_FRAMES + NEGATIVE_CONTROL_LOCAL_END_EXCLUSIVE
        deltas = [
            parameter_delta_strength(
                parameters_at_output_frame(frame - 1, by_shot),
                parameters_at_output_frame(frame, by_shot),
            )
            for frame in range(start + 1, end)
        ]
        controls.append(
            {
                "control_index": control_index,
                "shot_index": shot_index,
                "start_frame": start,
                "end_frame_exclusive": end,
                "maximum_synthetic_delta_lattice_px": max(deltas, default=0.0),
                "contains_boundary_pair": False,
            }
        )

    plan = FixturePlan(tuple(boundaries), tuple(controls))
    validate_fixture_plan(plan)
    return plan


def validate_fixture_plan(plan: FixturePlan) -> None:
    if len(plan.boundaries) != BOUNDARY_COUNT:
        raise ValueError(f"expected {BOUNDARY_COUNT} boundaries")
    if not 0 <= ANCHOR_FRAME < SOURCE_FRAME_COUNT:
        raise ValueError("controlled derivative anchor is outside its parent video")

    expected_frames = list(range(SHOT_FRAMES, OUTPUT_FRAME_COUNT, SHOT_FRAMES))
    if [boundary.output_frame for boundary in plan.boundaries] != expected_frames:
        raise ValueError("boundary frames are not exact 90-frame intervals")

    for level in LEVELS:
        owned = [boundary for boundary in plan.boundaries if boundary.minimum_level == level]
        if len(owned) != 3:
            raise ValueError(f"level {level:+d} must own exactly three boundaries")
        if {boundary.variant_index for boundary in owned} != {0, 1, 2}:
            raise ValueError(f"level {level:+d} does not contain all variants")

    for boundary in plan.boundaries:
        if boundary.source_before_frame != ANCHOR_FRAME or boundary.source_after_frame != ANCHOR_FRAME:
            raise ValueError("every controlled boundary must use the one frozen anchor frame")
        expected_strength = strength_for_level(boundary.minimum_level)
        if not math.isclose(boundary.step.strength_lattice_px, expected_strength, rel_tol=1e-12):
            raise ValueError("boundary strength does not match its independent tier")

    for stronger, weaker in zip(LEVELS, LEVELS[1:]):
        ratio = strength_for_level(stronger) / strength_for_level(weaker)
        if ratio < 1.20:
            raise ValueError("adjacent strength tiers require at least 20 percent separation")

    by_shot = {boundary.boundary_index + 1: boundary for boundary in plan.boundaries}
    by_level_variant = {
        (boundary.minimum_level, boundary.variant_index): boundary
        for boundary in plan.boundaries
    }
    for stronger, weaker in zip(LEVELS, LEVELS[1:]):
        for variant_index in range(len(VARIANTS)):
            stronger_actual = actual_boundary_impulse_strength(
                by_level_variant[(stronger, variant_index)], by_shot
            )
            weaker_actual = actual_boundary_impulse_strength(
                by_level_variant[(weaker, variant_index)], by_shot
            )
            if stronger_actual / weaker_actual < TIER_RATIO - 1e-10:
                raise ValueError("actual authored boundary deltas lost their 23 percent margin")

    if len(plan.negative_control_windows) < 6:
        raise ValueError("at least six continuous negative-control windows are required")
    boundary_pairs = {(frame - 1, frame) for frame in expected_frames}
    for control in plan.negative_control_windows:
        start = int(control["start_frame"])
        end = int(control["end_frame_exclusive"])
        if any(start <= before and after < end for before, after in boundary_pairs):
            raise ValueError("negative-control window contains a boundary pair")

    maximum_control = max(
        float(control["maximum_synthetic_delta_lattice_px"])
        for control in plan.negative_control_windows
    )
    if strength_for_level(10) < maximum_control * 4.0:
        raise ValueError("+10 step needs at least 4x synthetic margin over controls")


def recovery_expression(boundary: Boundary) -> str:
    # perspective ``in`` is one-based; output/ground-truth frames are zero-based.
    start = boundary.output_frame + 1
    end = start + RECOVERY_LAST_FRAME
    return (
        f"between(in\\,{start}\\,{end})*"
        f"(0.5+0.5*cos(PI*(in-{start})/{RECOVERY_LAST_FRAME}))"
    )


def weighted_step_expression(plan: FixturePlan, attribute: str, scale: float = 1.0) -> str:
    terms = []
    for boundary in plan.boundaries:
        value = float(getattr(boundary.step, attribute)) * scale
        terms.append(f"({value:.17g})*({recovery_expression(boundary)})")
    return "+".join(terms) if terms else "0"


def perspective_corner_expression(
    x: str,
    y: str,
    dx_expression: str,
    dy_expression: str,
    angle_expression: str,
) -> tuple[str, str]:
    transformed_x = (
        f"W/2+cos({angle_expression})*({x}-W/2)-"
        f"sin({angle_expression})*({y}-H/2)+({dx_expression})"
    )
    transformed_y = (
        f"H/2+sin({angle_expression})*({x}-W/2)+"
        f"cos({angle_expression})*({y}-H/2)+({dy_expression})"
    )
    return transformed_x, transformed_y


def build_video_filter(plan: FixturePlan) -> str:
    scale = FULL_RESOLUTION_PER_LATTICE_PIXEL
    step_dx = weighted_step_expression(plan, "dx_lattice_px", scale)
    step_dy = weighted_step_expression(plan, "dy_lattice_px", scale)
    step_angle = weighted_step_expression(plan, "rotation_radians")
    dx = f"({scale:.17g})*({BASE_DX_EXPRESSION_LATTICE})+({step_dx})"
    dy = f"({scale:.17g})*({BASE_DY_EXPRESSION_LATTICE})+({step_dy})"
    angle = f"({BASE_ROTATION_EXPRESSION})+({step_angle})"

    corners = [
        perspective_corner_expression("0", "0", dx, dy, angle),
        perspective_corner_expression("W", "0", dx, dy, angle),
        perspective_corner_expression("0", "H", dx, dy, angle),
        perspective_corner_expression("W", "H", dx, dy, angle),
    ]
    perspective_options = ":".join(
        option
        for index, (corner_x, corner_y) in enumerate(corners)
        for option in (f"x{index}='{corner_x}'", f"y{index}='{corner_y}'")
    )
    return ",".join(
        (
            f"trim=start_frame={ANCHOR_FRAME}:end_frame={ANCHOR_FRAME + 1}",
            f"loop=loop={OUTPUT_FRAME_COUNT - 1}:size=1:start=0",
            "setpts=N*1001/(60000*TB)",
            f"pad={PAD_WIDTH}:{PAD_HEIGHT}:{PAD_LEFT}:{PAD_TOP}:color=black",
            (
                f"fillborders=left={PAD_LEFT}:right={PAD_RIGHT}:top={PAD_TOP}:"
                f"bottom={PAD_BOTTOM}:mode=mirror"
            ),
            (
                f"perspective={perspective_options}:sense=source:eval=frame:"
                "interpolation=cubic"
            ),
            f"crop={SOURCE_WIDTH}:{SOURCE_HEIGHT}:{PAD_LEFT}:{PAD_TOP}",
        )
    )


def contact_sheet_frame_indexes(boundaries: Sequence[Boundary]) -> list[int]:
    selected: list[int] = []
    for boundary in boundaries:
        selected.extend((boundary.output_frame - 1, boundary.output_frame))
    return selected


def contact_sheet_select_expression(boundaries: Sequence[Boundary]) -> str:
    if not boundaries:
        raise ValueError("contact sheet requires at least one boundary")
    first = boundaries[0].output_frame - 1
    last = boundaries[-1].output_frame
    return (
        f"gte(n\\,{first})*lte(n\\,{last})*"
        f"(eq(mod(n\\,{SHOT_FRAMES})\\,{SHOT_FRAMES - 1})+"
        f"eq(mod(n\\,{SHOT_FRAMES})\\,0))"
    )


def require_tool(name_or_path: str) -> str:
    resolved = shutil.which(name_or_path)
    if resolved is None:
        raise RuntimeError(f"required tool not found: {name_or_path}")
    return resolved


def sha256_file(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as handle:
        for chunk in iter(lambda: handle.read(8 * 1024 * 1024), b""):
            digest.update(chunk)
    return digest.hexdigest()


def run_checked(command: Sequence[str]) -> subprocess.CompletedProcess[str]:
    return subprocess.run(command, check=True, capture_output=True, text=True)


def probe_media(path: Path, ffprobe: str) -> dict[str, object]:
    completed = run_checked(
        [
            ffprobe,
            "-v", "error",
            "-show_entries",
            (
                "stream=index,codec_type,codec_name,profile,width,height,pix_fmt,"
                "r_frame_rate,avg_frame_rate,nb_frames,duration,color_space,"
                "color_transfer,color_primaries:format=duration,size"
            ),
            "-of", "json",
            str(path),
        ]
    )
    return json.loads(completed.stdout)


def build_decoded_anchor_hash_command(path: Path, ffmpeg: str) -> list[str]:
    return [
        ffmpeg,
        "-hide_banner",
        "-loglevel", "error",
        "-i", str(path),
        "-map", "0:v:0",
        "-an",
        "-vf", f"select=eq(n\\,{ANCHOR_FRAME})",
        "-frames:v", "1",
        "-c:v", "rawvideo",
        "-pix_fmt", "yuv420p10le",
        "-f", "hash",
        "-hash", "sha256",
        "-",
    ]


def decoded_anchor_sha256(path: Path, ffmpeg: str) -> str:
    completed = run_checked(build_decoded_anchor_hash_command(path, ffmpeg))
    prefix = "SHA256="
    line = completed.stdout.strip()
    if not line.startswith(prefix) or len(line) != len(prefix) + 64:
        raise RuntimeError(f"unexpected decoded anchor hash output: {line!r}")
    return line[len(prefix):]


def validate_source(path: Path, ffprobe: str, ffmpeg: str) -> dict[str, object]:
    if not path.is_file():
        raise FileNotFoundError(f"source video does not exist: {path}")
    actual_hash = sha256_file(path)
    if actual_hash != SOURCE_SHA256:
        raise RuntimeError(f"source SHA-256 mismatch: expected {SOURCE_SHA256}, got {actual_hash}")
    payload = probe_media(path, ffprobe)
    videos = [stream for stream in payload.get("streams", []) if stream.get("codec_type") == "video"]
    if len(videos) != 1:
        raise RuntimeError("source must contain exactly one video stream")
    stream = videos[0]
    expected = {
        "codec_name": "hevc",
        "width": SOURCE_WIDTH,
        "height": SOURCE_HEIGHT,
        "nb_frames": str(SOURCE_FRAME_COUNT),
    }
    for key, value in expected.items():
        if stream.get(key) != value:
            raise RuntimeError(f"source {key} mismatch: expected {value}, got {stream.get(key)}")
    for key in ("r_frame_rate", "avg_frame_rate"):
        if Fraction(str(stream.get(key))) != SOURCE_FRAME_RATE:
            raise RuntimeError(f"source {key} mismatch")
    return {
        "source_kind": SOURCE_KIND,
        "filename": SOURCE_FILENAME,
        "path": str(path),
        "sha256": actual_hash,
        "codec": stream["codec_name"],
        "profile": stream.get("profile"),
        "pixel_format": stream.get("pix_fmt"),
        "width": int(stream["width"]),
        "height": int(stream["height"]),
        "frame_rate": f"{SOURCE_FRAME_RATE.numerator}/{SOURCE_FRAME_RATE.denominator}",
        "fps": float(SOURCE_FRAME_RATE),
        "frame_count": int(stream["nb_frames"]),
        "base_source_mode": "single_real_4k_anchor",
        "parent_video_sha256": actual_hash,
        "parent_frame_index": ANCHOR_FRAME,
        "anchor_decoded_pixel_format": "yuv420p10le",
        "anchor_decoded_frame_sha256": decoded_anchor_sha256(path, ffmpeg),
        "dynamic_source_motion": False,
    }


def encoder_arguments(encoder: str) -> list[str]:
    if encoder == "hevc_videotoolbox":
        return [
            "-c:v", encoder,
            "-profile:v", "main10",
            "-pix_fmt", "p010le",
            "-b:v", "80M",
            "-maxrate", "120M",
            "-bufsize", "160M",
            "-realtime", "0",
            "-allow_sw", "0",
            "-g", "120",
            "-tag:v", "hvc1",
        ]
    if encoder == "libx265":
        return [
            "-c:v", encoder,
            "-preset", "medium",
            "-crf", "16",
            "-pix_fmt", "yuv420p10le",
            "-x265-params", "keyint=120:min-keyint=120:scenecut=0:open-gop=0",
            "-tag:v", "hvc1",
        ]
    raise ValueError(f"unsupported encoder: {encoder}")


def build_encode_command(
    source_path: Path,
    output_path: Path,
    filter_script_path: Path,
    ffmpeg: str,
    encoder: str,
) -> list[str]:
    return [
        ffmpeg,
        "-hide_banner",
        "-loglevel", "warning",
        "-n",
        "-i", str(source_path),
        "-map", "0:v:0",
        "-an",
        "-filter_script:v", str(filter_script_path),
        "-frames:v", str(OUTPUT_FRAME_COUNT),
        "-r", f"{SOURCE_FRAME_RATE.numerator}/{SOURCE_FRAME_RATE.denominator}",
        "-fps_mode:v", "cfr",
        *encoder_arguments(encoder),
        "-color_primaries", "bt709",
        "-color_trc", "bt709",
        "-colorspace", "bt709",
        "-map_metadata", "-1",
        "-metadata", "creation_time=1970-01-01T00:00:00Z",
        "-movflags", "+faststart",
        str(output_path),
    ]


def encode_video(
    source_path: Path,
    output_path: Path,
    filter_script_path: Path,
    ffmpeg: str,
    encoder: str,
) -> None:
    process = subprocess.run(
        build_encode_command(source_path, output_path, filter_script_path, ffmpeg, encoder)
    )
    if process.returncode != 0:
        raise RuntimeError(f"ffmpeg video encode failed with exit code {process.returncode}")


def validate_output_video(path: Path, ffprobe: str) -> dict[str, object]:
    payload = probe_media(path, ffprobe)
    streams = payload.get("streams", [])
    videos = [stream for stream in streams if stream.get("codec_type") == "video"]
    audios = [stream for stream in streams if stream.get("codec_type") == "audio"]
    if len(videos) != 1 or audios:
        raise RuntimeError("fixture must contain exactly one video stream and no audio")
    stream = videos[0]
    if (int(stream["width"]), int(stream["height"])) != (SOURCE_WIDTH, SOURCE_HEIGHT):
        raise RuntimeError("fixture output resolution is not 3840x2160")
    for key in ("r_frame_rate", "avg_frame_rate"):
        if Fraction(stream[key]) != SOURCE_FRAME_RATE:
            raise RuntimeError(f"fixture {key} does not match the source")
    if int(stream["nb_frames"]) != OUTPUT_FRAME_COUNT:
        raise RuntimeError("fixture frame count mismatch")
    expected_duration = Fraction(OUTPUT_FRAME_COUNT, 1) / SOURCE_FRAME_RATE
    actual_duration = Fraction(str(stream.get("duration", payload["format"]["duration"])))
    if abs(actual_duration - expected_duration) > Fraction(1, 1) / SOURCE_FRAME_RATE:
        raise RuntimeError("fixture duration mismatch")
    return {
        "filename": path.name,
        "sha256": sha256_file(path),
        "codec": stream["codec_name"],
        "profile": stream.get("profile"),
        "pixel_format": stream.get("pix_fmt"),
        "width": int(stream["width"]),
        "height": int(stream["height"]),
        "frame_rate": f"{SOURCE_FRAME_RATE.numerator}/{SOURCE_FRAME_RATE.denominator}",
        "fps": float(SOURCE_FRAME_RATE),
        "frame_count": int(stream["nb_frames"]),
        "duration_seconds": float(actual_duration),
        "duration_rational": f"{expected_duration.numerator}/{expected_duration.denominator}",
        "audio_stream_count": 0,
        "size_bytes": int(payload["format"]["size"]),
    }


def build_contact_sheet(video_path: Path, output_path: Path, ffmpeg: str, plan: FixturePlan) -> None:
    expression = contact_sheet_select_expression(plan.boundaries)
    video_filter = (
        f"select='{expression}',scale=320:180:flags=lanczos,"
        "tile=14x9:padding=2:margin=4:color=black"
    )
    command = [
        ffmpeg,
        "-hide_banner",
        "-loglevel", "warning",
        "-n",
        "-i", str(video_path),
        "-vf", video_filter,
        "-frames:v", "1",
        "-update", "1",
        str(output_path),
    ]
    process = subprocess.run(command)
    if process.returncode != 0:
        raise RuntimeError(f"ffmpeg contact sheet failed with exit code {process.returncode}")


def validate_contact_sheet(path: Path, ffprobe: str) -> dict[str, object]:
    payload = probe_media(path, ffprobe)
    streams = [stream for stream in payload.get("streams", []) if stream.get("codec_type") == "video"]
    if len(streams) != 1 or streams[0].get("codec_name") != "png":
        raise RuntimeError("contact sheet is not one PNG image")
    return {
        "filename": path.name,
        "sha256": sha256_file(path),
        "width": int(streams[0]["width"]),
        "height": int(streams[0]["height"]),
        "tile_count": 126,
        "layout": {"columns": 14, "rows": 9, "pair_order": "before_then_after"},
    }


def build_ground_truth(
    plan: FixturePlan,
    source: dict[str, object],
    video: dict[str, object],
    contact_sheet: dict[str, object],
    encoder: str,
) -> dict[str, object]:
    expected_by_level = {
        str(level): [
            boundary.output_frame
            for boundary in plan.boundaries
            if boundary.minimum_level <= level
        ]
        for level in LEVELS
    }
    boundaries_by_shot = {
        boundary.boundary_index + 1: boundary for boundary in plan.boundaries
    }
    actual_impulses = {
        boundary.boundary_index: actual_boundary_impulse_strength(
            boundary, boundaries_by_shot
        )
        for boundary in plan.boundaries
    }
    boundary_rows = []
    for boundary in plan.boundaries:
        row = boundary.as_json()
        row["actual_authored_pair_delta_lattice_px"] = actual_impulses[
            boundary.boundary_index
        ]
        boundary_rows.append(row)

    tier_rows = []
    for level in LEVELS:
        strength = strength_for_level(level)
        tier_rows.append(
            {
                "minimum_level": level,
                "strength_lattice_px": strength,
                "strength_full_resolution_px": strength * FULL_RESOLUTION_PER_LATTICE_PIXEL,
                "ratio_to_next_weaker_tier": TIER_RATIO if level < 10 else None,
                "actual_authored_pair_delta_lattice_px": [
                    actual_impulses[boundary.boundary_index]
                    for boundary in plan.boundaries
                    if boundary.minimum_level == level
                ],
                "boundary_frames": [
                    boundary.output_frame
                    for boundary in plan.boundaries
                    if boundary.minimum_level == level
                ],
            }
        )
    maximum_control = max(
        float(control["maximum_synthetic_delta_lattice_px"])
        for control in plan.negative_control_windows
    )
    actual_adjacent_ratios = []
    by_level_variant = {
        (boundary.minimum_level, boundary.variant_index): boundary
        for boundary in plan.boundaries
    }
    for stronger, weaker in zip(LEVELS, LEVELS[1:]):
        for variant_index in range(len(VARIANTS)):
            stronger_boundary = by_level_variant[(stronger, variant_index)]
            weaker_boundary = by_level_variant[(weaker, variant_index)]
            actual_adjacent_ratios.append(
                actual_impulses[stronger_boundary.boundary_index]
                / actual_impulses[weaker_boundary.boundary_index]
            )
    return {
        "schema": SCHEMA,
        "fixture_identity": FIXTURE_IDENTITY,
        "source": source,
        "video": video,
        "contact_sheet": contact_sheet,
        "contract": {
            "levels": {"minimum": -10, "maximum": 10, "count": 21},
            "new_boundaries_per_level": 3,
            "expected_count_formula": "3 * (level + 11)",
            "monotonic_detection_required": True,
            "plus_10_requires": {"matched": 63, "missed": 0, "extra": 0},
            "boundary_match_tolerance_frames": 0,
            "continuous_negative_control_windows_minimum": 6,
        },
        "truth_ownership": {
            "owner": "generation_manifest_affine_geometry",
            "independent_of_shipping_detector": True,
            "forbidden_inputs": [
                "shipping detector scores",
                "shipping thresholds",
                "shipping profile output",
            ],
            "difficulty_basis": (
                "known RMS whole-field affine step in the 320x180 analysis lattice, "
                "including translation, rotation, and geometric edge disocclusion"
            ),
        },
        "generation": {
            "method": "direct_real_4k_anchor_plus_controlled_affine_step",
            "source_kind": SOURCE_KIND,
            "base_source_mode": "single_real_4k_anchor",
            "parent_video_filename": source["filename"],
            "parent_video_sha256": source["parent_video_sha256"],
            "parent_frame_index": source["parent_frame_index"],
            "anchor_decoded_frame_sha256": source["anchor_decoded_frame_sha256"],
            "dynamic_source_motion": False,
            "every_output_frame_uses_the_same_anchor": True,
            "source_frames_removed_at_boundaries": 0,
            "shot_count": SHOT_COUNT,
            "shot_frames": SHOT_FRAMES,
            "output_frame_count": OUTPUT_FRAME_COUNT,
            "output_duration_rational": video["duration_rational"],
            "analysis_lattice": {"width": ANALYSIS_WIDTH, "height": ANALYSIS_HEIGHT},
            "full_resolution_pixels_per_lattice_pixel": FULL_RESOLUTION_PER_LATTICE_PIXEL,
            "tier_ratio": TIER_RATIO,
            "minimum_strength_lattice_px": MINIMUM_STRENGTH_LATTICE_PX,
            "boundary_step": "present only on previous/current boundary pair",
            "frame_indexing": {
                "manifest_and_output_frames": "zero_based",
                "ffmpeg_perspective_in": "one_based",
                "conversion": "output_frame = perspective_in - 1",
                "raw_frame_hash_contract": (
                    "perspective in=91 first changes zero-based output frame 90"
                ),
            },
            "recovery": {
                "curve": "0.5 + 0.5*cos(pi*local_frame/89)",
                "frames_inclusive": [0, RECOVERY_LAST_FRAME],
                "start_weight": 1.0,
                "end_weight": 0.0,
                "subpixel_interpolation": "perspective cubic",
            },
            "continuous_base_flow": {
                "dx_lattice_expression": BASE_DX_EXPRESSION_LATTICE,
                "dy_lattice_expression": BASE_DY_EXPRESSION_LATTICE,
                "rotation_expression": BASE_ROTATION_EXPRESSION,
            },
            "edge_extension": {
                "method": "mirror",
                "padded_dimensions": [PAD_WIDTH, PAD_HEIGHT],
                "original_center_pixels_preserved_1_to_1": True,
            },
            "encoder": encoder,
            "audio": "removed",
        },
        "design_gates": {
            "minimum_adjacent_tier_ratio": 1.20,
            "target_adjacent_tier_ratio": TIER_RATIO,
            "minimum_actual_authored_adjacent_tier_ratio": min(actual_adjacent_ratios),
            "maximum_continuous_control_synthetic_delta_lattice_px": maximum_control,
            "plus_10_step_to_control_ratio": strength_for_level(10) / maximum_control,
        },
        "tiers": tier_rows,
        "boundaries": boundary_rows,
        "expected_frames_by_level": expected_by_level,
        "continuous_negative_control_windows": list(plan.negative_control_windows),
    }


def write_json(path: Path, payload: dict[str, object]) -> None:
    with path.open("x", encoding="utf-8") as handle:
        json.dump(payload, handle, ensure_ascii=False, indent=2, sort_keys=True)
        handle.write("\n")
        handle.flush()
        os.fsync(handle.fileno())


def destination_paths(output_dir: Path) -> tuple[Path, Path, Path]:
    return (
        output_dir / VIDEO_FILENAME,
        output_dir / GROUND_TRUTH_FILENAME,
        output_dir / CONTACT_SHEET_FILENAME,
    )


def ensure_destinations_absent(destinations: Iterable[Path]) -> None:
    existing = [path for path in destinations if path.exists()]
    if existing:
        raise FileExistsError(
            "refusing to overwrite existing fixture output: "
            + ", ".join(str(path) for path in existing)
        )


def ensure_free_space(
    path: Path,
    minimum_bytes: int = MINIMUM_FREE_SPACE_BYTES,
    disk_usage: Callable[[Path], object] = shutil.disk_usage,
) -> int:
    free_bytes = int(getattr(disk_usage(path), "free"))
    if free_bytes < minimum_bytes:
        raise RuntimeError(
            "insufficient free space for atomic 4K fixture generation: "
            f"required at least {minimum_bytes} bytes, found {free_bytes}"
        )
    return free_bytes


def publish_staged(
    staged_and_destination: Sequence[tuple[Path, Path]],
    link: Callable[[Path, Path], None] = os.link,
) -> None:
    published: list[tuple[Path, Path]] = []
    try:
        for staged, destination in staged_and_destination:
            link(staged, destination)
            published.append((staged, destination))
    except BaseException:
        for staged, destination in reversed(published):
            try:
                if destination.exists() and os.path.samefile(staged, destination):
                    destination.unlink()
            except FileNotFoundError:
                pass
        raise


def build_fixture(
    source_path: Path,
    output_dir: Path,
    ffmpeg_name: str,
    ffprobe_name: str,
    encoder: str,
) -> dict[str, object]:
    output_dir.mkdir(parents=True, exist_ok=True)
    destinations = destination_paths(output_dir)
    ensure_destinations_absent(destinations)
    initial_free_bytes = ensure_free_space(output_dir)
    ffmpeg = require_tool(ffmpeg_name)
    ffprobe = require_tool(ffprobe_name)
    plan = build_fixture_plan()
    source = validate_source(source_path, ffprobe, ffmpeg)

    with tempfile.TemporaryDirectory(prefix=f".{FIXTURE_IDENTITY}-", dir=output_dir) as temporary:
        staging = Path(temporary)
        staged_video = staging / VIDEO_FILENAME
        staged_truth = staging / GROUND_TRUTH_FILENAME
        staged_sheet = staging / CONTACT_SHEET_FILENAME
        filter_script = staging / "controlled-affine-filter.txt"
        filter_script.write_text(build_video_filter(plan) + "\n", encoding="utf-8")

        encode_video(source_path, staged_video, filter_script, ffmpeg, encoder)
        video = validate_output_video(staged_video, ffprobe)
        build_contact_sheet(staged_video, staged_sheet, ffmpeg, plan)
        contact_sheet = validate_contact_sheet(staged_sheet, ffprobe)
        truth = build_ground_truth(plan, source, video, contact_sheet, encoder)
        final_free_bytes = ensure_free_space(output_dir)
        truth["generation"]["free_space_gate"] = {
            "minimum_bytes": MINIMUM_FREE_SPACE_BYTES,
            "initial_free_bytes": initial_free_bytes,
            "before_publish_free_bytes": final_free_bytes,
        }
        write_json(staged_truth, truth)

        ensure_destinations_absent(destinations)
        ensure_free_space(output_dir)
        publish_staged(
            (
                (staged_video, destinations[0]),
                (staged_truth, destinations[1]),
                (staged_sheet, destinations[2]),
            )
        )

    return {
        "video": str(destinations[0]),
        "ground_truth": str(destinations[1]),
        "contact_sheet": str(destinations[2]),
        "video_metadata": video,
        "contact_sheet_metadata": contact_sheet,
    }


def parse_args(argv: Sequence[str] | None = None) -> argparse.Namespace:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--source", type=Path, default=SOURCE_PATH)
    parser.add_argument("--output-dir", type=Path, default=DEFAULT_OUTPUT_DIR)
    parser.add_argument("--ffmpeg", default="ffmpeg")
    parser.add_argument("--ffprobe", default="ffprobe")
    parser.add_argument(
        "--encoder",
        choices=("hevc_videotoolbox", "libx265"),
        default="hevc_videotoolbox",
    )
    return parser.parse_args(argv)


def main(argv: Sequence[str] | None = None) -> int:
    args = parse_args(argv)
    try:
        result = build_fixture(
            source_path=args.source,
            output_dir=args.output_dir,
            ffmpeg_name=args.ffmpeg,
            ffprobe_name=args.ffprobe,
            encoder=args.encoder,
        )
    except (FileNotFoundError, FileExistsError, RuntimeError, ValueError) as error:
        print(f"error: {error}", file=sys.stderr)
        return 1
    print(json.dumps(result, ensure_ascii=False, indent=2, sort_keys=True))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
