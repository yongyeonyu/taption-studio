#!/usr/bin/env python3
"""Score TaptionCutLab runs against the deterministic 21-level ladder."""

from __future__ import annotations

import argparse
import csv
import hashlib
import json
import math
import os
import shutil
import statistics
import sys
import tempfile
from collections import Counter, defaultdict
from pathlib import Path
from typing import Any


GROUND_TRUTH_SCHEMA = "taption_cut_analysis_level_ladder_v1"
CINEMATIC_GROUND_TRUTH_SCHEMA = "taption_cut_analysis_cinematic_4k_v2"
REAL_FLOW_GROUND_TRUTH_SCHEMA = "taption_real_car_4k_flow_ladder_v1"
CONTROLLED_FLOW_V2_GROUND_TRUTH_SCHEMA = "taption_controlled_4k_flow_ladder_v2"
CONTROLLED_FLOW_GROUND_TRUTH_SCHEMA = "taption_controlled_4k_flow_ladder_v3"
CONTROLLED_FLOW_GROUND_TRUTH_SCHEMAS = frozenset(
    {
        CONTROLLED_FLOW_V2_GROUND_TRUTH_SCHEMA,
        CONTROLLED_FLOW_GROUND_TRUTH_SCHEMA,
    }
)
GROUND_TRUTH_SCHEMAS = frozenset(
    {
        GROUND_TRUTH_SCHEMA,
        CINEMATIC_GROUND_TRUTH_SCHEMA,
        REAL_FLOW_GROUND_TRUTH_SCHEMA,
        *CONTROLLED_FLOW_GROUND_TRUTH_SCHEMAS,
    }
)
RESULTS_SCHEMA = "taption_cut_analysis_results_v1"
PROFILE_SCHEMA = "taption_cut_analysis_profile_v1"
EVALUATION_SCHEMA = "taption_cut_analysis_level_ladder_evaluation_v1"
LEVELS = tuple(range(-10, 11))
JSON_REPORT = "cut-analysis-level-ladder-evaluation.json"
CSV_REPORT = "cut-analysis-level-ladder-evaluation.csv"
MARKDOWN_REPORT = "cut-analysis-level-ladder-evaluation.md"
RUN_ORDER_STRATEGY = "balanced_repetition_v1"
PEAK_RSS_SEMANTICS = "process_high_water_mark_bytes_at_run_completion_cumulative_within_invocation"
PHYSICAL_FOOTPRINT_SEMANTICS = (
    "darwin_task_vm_info_phys_footprint_bytes_sampled_every_25ms_"
    "during_each_recorded_analyze_call_start_end_peak_"
    "zero_when_unsupported_or_unavailable"
)
PHASE_TIMING_SEMANTICS = (
    "decode includes feature extraction; analysis includes candidate, refinement, and verification; "
    "total equals decode plus analysis; phase subsets are not additive to total"
)
PHASE_FIELDS = (
    "decode_seconds",
    "feature_extraction_seconds",
    "candidate_seconds",
    "refinement_seconds",
    "verification_seconds",
    "analysis_seconds",
    "total_seconds",
)

CANONICAL_TOLERANCE_FRAMES = 0
CANONICAL_TIMING_RELATIVE_TOLERANCE = 0.05
CANONICAL_TIMING_ABSOLUTE_TOLERANCE_SECONDS = 0.005
CANONICAL_TIMING_REPETITIONS = 7
CANONICAL_TIMING_R_SQUARED = 0.90
CANONICAL_ENDPOINT_RUNTIME_RATIO = 1.20


class EvaluationError(ValueError):
    pass


def load_json(path: Path) -> dict[str, Any]:
    try:
        payload = json.loads(path.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError) as error:
        raise EvaluationError(f"cannot read JSON {path}: {error}") from error
    if not isinstance(payload, dict):
        raise EvaluationError(f"JSON root must be an object: {path}")
    return payload


def finite_nonnegative(value: object, field: str) -> float:
    if not isinstance(value, (int, float)) or isinstance(value, bool):
        raise EvaluationError(f"{field} must be numeric")
    number = float(value)
    if not math.isfinite(number) or number < 0:
        raise EvaluationError(f"{field} must be finite and non-negative")
    return number


def is_sha256(value: object) -> bool:
    return isinstance(value, str) and len(value) == 64 and all(character in "0123456789abcdef" for character in value)


def sha256_file(path: Path) -> str:
    digest = hashlib.sha256()
    try:
        with path.open("rb") as handle:
            for chunk in iter(lambda: handle.read(1024 * 1024), b""):
                digest.update(chunk)
    except OSError as error:
        raise EvaluationError(f"cannot hash {path}: {error}") from error
    return digest.hexdigest()


def package_source_files(package_root: Path) -> list[Path]:
    package_file = package_root / "Package.swift"
    sources = package_root / "Sources"
    if (
        package_root.is_symlink()
        or not package_file.is_file()
        or package_file.is_symlink()
        or not sources.is_dir()
        or sources.is_symlink()
    ):
        raise EvaluationError(f"invalid package root: {package_root}")
    files = [package_file]
    files.extend(
        path
        for path in sources.rglob("*")
        if path.is_file()
        and not path.is_symlink()
        and path.suffix.lower() in (".swift", ".json")
        and not any(part.startswith(".") for part in path.relative_to(package_root).parts)
    )
    return sorted(files, key=lambda path: path.relative_to(package_root).as_posix())


def package_source_sha256(package_root: Path) -> str:
    digest = hashlib.sha256()
    for path in package_source_files(package_root):
        relative = path.relative_to(package_root).as_posix().encode("utf-8")
        digest.update(relative)
        digest.update(b"\0")
        try:
            with path.open("rb") as handle:
                for chunk in iter(lambda: handle.read(1024 * 1024), b""):
                    digest.update(chunk)
        except OSError as error:
            raise EvaluationError(f"cannot hash package source {path}: {error}") from error
        digest.update(b"\0")
    return digest.hexdigest()


def canonical_contract() -> dict[str, Any]:
    return {
        "levels": {"minimum": -10, "maximum": 10, "count": 21},
        "new_boundaries_per_level": 3,
        "boundary_match_tolerance_frames": 0,
        "expected_count_formula": "3 * (level + 11)",
        "monotonic_detection_required": True,
        "plus_10_requires": {"matched": 63, "missed": 0, "extra": 0},
    }


def validate_ground_truth(payload: dict[str, Any]) -> list[dict[str, Any]]:
    schema = payload.get("schema")
    if schema not in GROUND_TRUTH_SCHEMAS:
        supported = ", ".join(sorted(GROUND_TRUTH_SCHEMAS))
        raise EvaluationError(f"ground truth schema must be one of: {supported}")
    video = payload.get("video")
    if not isinstance(video, dict):
        raise EvaluationError("ground truth video must be an object")
    for field in ("fps", "frame_count", "duration_seconds", "sha256"):
        if field not in video:
            raise EvaluationError(f"ground truth video.{field} is required")
    if finite_nonnegative(video["fps"], "video.fps") <= 0:
        raise EvaluationError("video.fps must be positive")
    if (
        not isinstance(video["frame_count"], int)
        or isinstance(video["frame_count"], bool)
        or video["frame_count"] <= 0
    ):
        raise EvaluationError("video.frame_count must be a positive integer")
    if finite_nonnegative(video["duration_seconds"], "video.duration_seconds") <= 0:
        raise EvaluationError("video.duration_seconds must be positive")
    if not is_sha256(video["sha256"]):
        raise EvaluationError("video.sha256 must be a lowercase SHA-256")
    nominal_duration = float(video["frame_count"]) / float(video["fps"])
    duration_tolerance = 1.0 / float(video["fps"])
    if not math.isclose(
        float(video["duration_seconds"]),
        nominal_duration,
        rel_tol=0,
        abs_tol=duration_tolerance,
    ):
        raise EvaluationError("ground truth duration must agree with frame_count / fps within one frame")

    contract = payload.get("contract")
    if not isinstance(contract, dict):
        raise EvaluationError("ground truth contract is required")
    expected_contract = canonical_contract()
    for key, expected in expected_contract.items():
        if contract.get(key) != expected:
            raise EvaluationError(f"ground truth contract.{key} is not canonical")

    boundaries = payload.get("boundaries")
    if not isinstance(boundaries, list) or len(boundaries) != 63:
        raise EvaluationError("ground truth must contain exactly 63 boundaries")
    normalized: list[dict[str, Any]] = []
    seen_frames: set[int] = set()
    for index, row in enumerate(boundaries):
        if not isinstance(row, dict):
            raise EvaluationError(f"boundaries[{index}] must be an object")
        frame = row.get("frame")
        if schema == REAL_FLOW_GROUND_TRUTH_SCHEMA or schema in CONTROLLED_FLOW_GROUND_TRUTH_SCHEMAS:
            frame = row.get("output_frame")
        level = row.get("minimum_level")
        if (
            not isinstance(frame, int)
            or isinstance(frame, bool)
            or not 0 < frame < video["frame_count"]
        ):
            raise EvaluationError(f"boundaries[{index}].frame must be inside the video")
        if not isinstance(level, int) or isinstance(level, bool) or level not in LEVELS:
            raise EvaluationError(f"boundaries[{index}].minimum_level must be -10...10")
        if frame in seen_frames:
            raise EvaluationError(f"duplicate boundary frame: {frame}")
        seen_frames.add(frame)
        if schema == REAL_FLOW_GROUND_TRUTH_SCHEMA:
            removed_frames = row.get("removed_frames")
            if not isinstance(removed_frames, int) or isinstance(removed_frames, bool) or removed_frames <= 0:
                raise EvaluationError(
                    f"boundaries[{index}].removed_frames must be a positive integer"
                )
            row = {
                **row,
                "frame": frame,
                "kind": "real_continuous_flow_skip",
                "variant": f"removed_{removed_frames}_frames",
            }
        elif schema in CONTROLLED_FLOW_GROUND_TRUTH_SCHEMAS:
            variant_name = row.get("variant_name")
            if not isinstance(variant_name, str) or not variant_name:
                raise EvaluationError(
                    f"boundaries[{index}].variant_name must be a non-empty string"
                )
            if row.get("source_frames_removed") != 0:
                raise EvaluationError(
                    f"boundaries[{index}].source_frames_removed must be zero"
                )
            row = {
                **row,
                "frame": frame,
                "kind": "controlled_affine_flow_step",
                "variant": variant_name,
            }
        elif not isinstance(row.get("kind"), str) or not isinstance(row.get("variant"), str):
            raise EvaluationError(f"boundaries[{index}] requires kind and variant strings")
        transition_range = row.get("transition_range")
        if transition_range is not None:
            if (
                not isinstance(transition_range, list)
                or len(transition_range) != 2
                or not all(isinstance(item, int) and not isinstance(item, bool) for item in transition_range)
                or not 0 <= transition_range[0] <= frame <= transition_range[1] < video["frame_count"]
            ):
                raise EvaluationError(f"boundaries[{index}].transition_range must contain its frame inside the video")
        normalized.append(row)
    normalized.sort(key=lambda row: row["frame"])
    expected_frames_by_level = payload.get("expected_frames_by_level")
    if not isinstance(expected_frames_by_level, dict):
        raise EvaluationError("ground truth expected_frames_by_level is required")
    for level in LEVELS:
        owned = sum(row["minimum_level"] == level for row in normalized)
        expected_frames = [row["frame"] for row in normalized if row["minimum_level"] <= level]
        if owned != 3 or len(expected_frames) != 3 * (level + 11):
            raise EvaluationError(f"ground truth violates the three-per-level contract at {level:+d}")
        if expected_frames_by_level.get(str(level)) != expected_frames:
            raise EvaluationError(f"ground truth expected_frames_by_level disagrees at {level:+d}")
    return normalized


def validate_profile_manifest(manifest: object, expected_sha256: object) -> dict[str, Any]:
    if not isinstance(manifest, str) or not is_sha256(expected_sha256):
        raise EvaluationError("results profile manifest and SHA-256 are required")
    if hashlib.sha256(manifest.encode("utf-8")).hexdigest() != expected_sha256:
        raise EvaluationError("results profile manifest SHA-256 does not match")
    try:
        payload = json.loads(manifest)
    except json.JSONDecodeError as error:
        raise EvaluationError(f"results profile manifest is invalid JSON: {error}") from error
    if not isinstance(payload, dict) or payload.get("schema") != PROFILE_SCHEMA:
        raise EvaluationError("results profile manifest schema is invalid")
    levels = payload.get("levels")
    if not isinstance(levels, list) or len(levels) != len(LEVELS):
        raise EvaluationError("results profile manifest must contain 21 levels")
    for index, row in enumerate(levels):
        if not isinstance(row, dict) or row.get("level") != LEVELS[index] or row.get("cost_units") != index + 1:
            raise EvaluationError(f"results profile manifest level {index} is invalid")
    return payload


def validate_provenance(
    payload: dict[str, Any],
    *,
    expected_video: dict[str, Any],
    exploratory: bool,
) -> dict[str, Any]:
    source_video = payload.get("source_video")
    if not isinstance(source_video, str):
        raise EvaluationError("results.source_video is required")
    source_video_path = Path(source_video)
    actual_video_sha256 = sha256_file(source_video_path)
    if payload.get("source_video_sha256") != actual_video_sha256 or actual_video_sha256 != expected_video["sha256"]:
        raise EvaluationError("results source video SHA-256 does not match the file and ground truth")

    package_root_text = payload.get("package_root")
    if not isinstance(package_root_text, str):
        raise EvaluationError("results.package_root is required")
    package_root = Path(package_root_text)
    actual_package_sha256 = package_source_sha256(package_root)
    if payload.get("package_source_sha256") != actual_package_sha256:
        raise EvaluationError("results package source SHA-256 does not match the current package tree")

    executable_text = payload.get("executable_path")
    if not isinstance(executable_text, str):
        raise EvaluationError("results.executable_path is required")
    actual_executable_sha256 = sha256_file(Path(executable_text))
    if payload.get("executable_sha256") != actual_executable_sha256:
        raise EvaluationError("results executable SHA-256 does not match the executable file")

    profile_origin = payload.get("profile_origin")
    if profile_origin not in ("bundled", "custom"):
        raise EvaluationError("results.profile_origin must be bundled or custom")
    validate_profile_manifest(payload.get("profile_manifest"), payload.get("profile_sha256"))
    build_configuration = payload.get("build_configuration")
    if build_configuration not in ("debug", "release"):
        raise EvaluationError("results.build_configuration must be debug or release")
    if not exploratory and profile_origin != "bundled":
        raise EvaluationError("the canonical seal requires the bundled profile")
    if not exploratory and build_configuration != "release":
        raise EvaluationError("the canonical seal requires a release executable")
    return {
        "source_video_sha256": actual_video_sha256,
        "package_root": str(package_root),
        "package_source_sha256": actual_package_sha256,
        "executable_path": executable_text,
        "executable_sha256": actual_executable_sha256,
        "profile_origin": profile_origin,
        "profile_sha256": payload["profile_sha256"],
        "build_configuration": build_configuration,
    }


def balanced_level_order(levels: list[int], repetition: int) -> list[int]:
    if len(levels) <= 1:
        return levels
    pair_index = (repetition - 1) // 2
    rotation_stride = max(1, len(levels) // 3)
    shift = (pair_index * rotation_stride) % len(levels)
    rotated = levels[shift:] + levels[:shift]
    return list(reversed(rotated)) if repetition % 2 == 0 else rotated


def validate_results(
    payload: dict[str, Any],
    *,
    expected_video: dict[str, Any],
    expected_fixture_identity: str,
    exploratory: bool,
) -> tuple[list[dict[str, Any]], str, dict[str, Any]]:
    if payload.get("schema") != RESULTS_SCHEMA:
        raise EvaluationError(f"results schema must be {RESULTS_SCHEMA}")
    mode = payload.get("mode")
    if mode not in ("tune", "cold"):
        raise EvaluationError("results.mode must be tune or cold")
    shared_feature_cache = payload.get("shared_feature_cache")
    if not isinstance(shared_feature_cache, bool) or shared_feature_cache != (mode == "tune"):
        raise EvaluationError("results mode and shared_feature_cache disagree")
    if payload.get("fixture_identity") != expected_fixture_identity:
        raise EvaluationError("results.fixture_identity does not match ground truth identity")
    source_fps = finite_nonnegative(payload.get("source_fps"), "results.source_fps")
    # AVFoundation may expose a nominal 30 fps track as 29.999998... after
    # CMTime conversion. Keep the tolerance narrow enough to reject 29.97.
    if not math.isclose(source_fps, float(expected_video["fps"]), rel_tol=1e-6, abs_tol=1e-6):
        raise EvaluationError("results source FPS does not match ground truth")
    if payload.get("total_frames") != expected_video["frame_count"]:
        raise EvaluationError("results total frame count does not match ground truth")
    provenance = validate_provenance(payload, expected_video=expected_video, exploratory=exploratory)

    measurement_repetitions = payload.get("measurement_repetitions")
    if not isinstance(measurement_repetitions, int) or isinstance(measurement_repetitions, bool) or measurement_repetitions < 1:
        raise EvaluationError("results.measurement_repetitions must be positive")
    if not exploratory and measurement_repetitions != CANONICAL_TIMING_REPETITIONS:
        raise EvaluationError(
            f"the canonical seal requires exactly {CANONICAL_TIMING_REPETITIONS} measurement repetitions"
        )
    expected_warmups = 1 if mode == "cold" else 0
    if payload.get("unrecorded_warmup_runs") != expected_warmups:
        raise EvaluationError(f"results.unrecorded_warmup_runs must be {expected_warmups} for {mode}")
    if payload.get("run_order_strategy") != RUN_ORDER_STRATEGY:
        raise EvaluationError(f"results.run_order_strategy must be {RUN_ORDER_STRATEGY}")
    if payload.get("peak_rss_semantics") != PEAK_RSS_SEMANTICS:
        raise EvaluationError("results.peak_rss_semantics is not recognized")
    if payload.get("physical_footprint_semantics") != PHYSICAL_FOOTPRINT_SEMANTICS:
        raise EvaluationError("results.physical_footprint_semantics is not recognized")

    runs = payload.get("runs")
    if not isinstance(runs, list) or not runs:
        raise EvaluationError("results.runs must be a non-empty array")
    normalized: list[dict[str, Any]] = []
    for index, run in enumerate(runs):
        if not isinstance(run, dict):
            raise EvaluationError(f"runs[{index}] must be an object")
        level = run.get("level")
        if not isinstance(level, int) or isinstance(level, bool) or level not in LEVELS:
            raise EvaluationError(f"runs[{index}].level must be -10...10")
        detected = run.get("detected_frames")
        if not isinstance(detected, list) or not all(
            isinstance(frame, int)
            and not isinstance(frame, bool)
            and 0 <= frame < expected_video["frame_count"]
            for frame in detected
        ):
            raise EvaluationError(f"runs[{index}].detected_frames must be frames inside the video")
        expected_cache_mode = "shared" if mode == "tune" else "cold"
        if run.get("cache_mode") != expected_cache_mode:
            raise EvaluationError(f"runs[{index}].cache_mode must be {expected_cache_mode}")
        if run.get("cost_units") != level + 11:
            raise EvaluationError(f"runs[{index}].cost_units must equal level + 11")
        repetition = run.get("repetition")
        run_order = run.get("run_order")
        if not isinstance(repetition, int) or isinstance(repetition, bool) or repetition < 1:
            raise EvaluationError(f"runs[{index}].repetition must be a positive integer")
        if not isinstance(run_order, int) or isinstance(run_order, bool) or run_order < 1:
            raise EvaluationError(f"runs[{index}].run_order must be a positive integer")
        for field in (*PHASE_FIELDS, "peak_rss_bytes"):
            value = finite_nonnegative(run.get(field), f"runs[{index}].{field}")
            if field in ("decode_seconds", "analysis_seconds", "total_seconds", "peak_rss_bytes") and value <= 0:
                raise EvaluationError(f"runs[{index}].{field} must be positive")
        footprint_fields = (
            "physical_footprint_start_bytes",
            "physical_footprint_end_bytes",
            "physical_footprint_peak_bytes",
        )
        footprint = {
            field: finite_nonnegative(run.get(field), f"runs[{index}].{field}")
            for field in footprint_fields
        }
        footprint_values = tuple(footprint.values())
        if any(footprint_values) and (
            not all(footprint_values)
            or footprint["physical_footprint_peak_bytes"]
                < max(
                    footprint["physical_footprint_start_bytes"],
                    footprint["physical_footprint_end_bytes"],
                )
        ):
            raise EvaluationError(
                f"runs[{index}] physical footprint must be all zero or start/end <= peak"
            )
        if not math.isclose(
            float(run["total_seconds"]),
            float(run["decode_seconds"]) + float(run["analysis_seconds"]),
            rel_tol=1e-6,
            abs_tol=1e-6,
        ):
            raise EvaluationError(f"runs[{index}].total_seconds must equal decode + analysis")
        normalized.append(run)

    levels = sorted({run["level"] for run in normalized})
    expected_run_count = len(levels) * measurement_repetitions
    if len(normalized) != expected_run_count:
        raise EvaluationError("results run count does not match levels * measurement_repetitions")
    if sorted(run["run_order"] for run in normalized) != list(range(1, len(normalized) + 1)):
        raise EvaluationError("results run_order must be unique and contiguous from 1")
    for level in levels:
        repetitions = sorted(run["repetition"] for run in normalized if run["level"] == level)
        if repetitions != list(range(1, measurement_repetitions + 1)):
            raise EvaluationError(f"level {level:+d} repetitions must be unique and contiguous")
    expected_sequence = [
        (repetition, level)
        for repetition in range(1, measurement_repetitions + 1)
        for level in balanced_level_order(levels, repetition)
    ]
    actual_sequence = [
        (run["repetition"], run["level"])
        for run in sorted(normalized, key=lambda row: row["run_order"])
    ]
    if actual_sequence != expected_sequence:
        raise EvaluationError("results run order does not match the balanced repetition strategy")
    return normalized, mode, provenance


def match_frames(expected: list[int], detected: list[int], tolerance: int) -> dict[str, Any]:
    candidate_pairs = sorted(
        (
            (abs(expected_frame - detected_frame), expected_index, detected_index)
            for expected_index, expected_frame in enumerate(expected)
            for detected_index, detected_frame in enumerate(detected)
            if abs(expected_frame - detected_frame) <= tolerance
        ),
        key=lambda item: (item[0], expected[item[1]], detected[item[2]]),
    )
    used_expected: set[int] = set()
    used_detected: set[int] = set()
    matches: list[dict[str, int]] = []
    for error, expected_index, detected_index in candidate_pairs:
        if expected_index in used_expected or detected_index in used_detected:
            continue
        used_expected.add(expected_index)
        used_detected.add(detected_index)
        matches.append(
            {
                "expected_frame": expected[expected_index],
                "detected_frame": detected[detected_index],
                "error_frames": error,
            }
        )
    matches.sort(key=lambda row: row["expected_frame"])
    return {
        "matches": matches,
        "missed_frames": [frame for index, frame in enumerate(expected) if index not in used_expected],
        "extra_frames": [frame for index, frame in enumerate(detected) if index not in used_detected],
    }


def detection_scores(matched: int, missed: int, extra: int) -> dict[str, float]:
    """Precision, recall and F1 for one ladder level.

    ``matched`` counts true positives, ``extra`` false positives and ``missed``
    false negatives, which is exactly what ``match_frames`` already returns.

    An empty denominator means nothing was expected or nothing was detected. It
    scores as 1.0 rather than 0.0 so a level cannot fail on a division artefact.
    F1 is the harmonic mean and is 0.0 only when precision and recall are both
    0.0.
    """
    predicted = matched + extra
    expected = matched + missed
    precision = 1.0 if predicted == 0 else matched / predicted
    recall = 1.0 if expected == 0 else matched / expected
    total = precision + recall
    f1 = 0.0 if total == 0 else 2.0 * precision * recall / total
    return {"precision": precision, "recall": recall, "f1": f1}


def canonical_detections(runs: list[dict[str, Any]]) -> tuple[list[int], bool, int]:
    sequences = [tuple(run["detected_frames"]) for run in runs]
    counts = Counter(sequences)
    canonical_tuple, frequency = counts.most_common(1)[0]
    return list(canonical_tuple), len(counts) == 1, frequency


def linear_fit(values: list[float]) -> dict[str, float]:
    xs = list(range(len(values)))
    mean_x = statistics.fmean(xs)
    mean_y = statistics.fmean(values)
    denominator = sum((x - mean_x) ** 2 for x in xs)
    slope = sum((x - mean_x) * (y - mean_y) for x, y in zip(xs, values)) / denominator
    intercept = mean_y - slope * mean_x
    predicted = [intercept + slope * x for x in xs]
    total = sum((value - mean_y) ** 2 for value in values)
    residual = sum((value - estimate) ** 2 for value, estimate in zip(values, predicted))
    r_squared = 1.0 if total == 0 else max(0.0, 1.0 - residual / total)
    return {"slope_seconds_per_level": slope, "intercept_seconds": intercept, "r_squared": r_squared}


def percentile(values: list[float], fraction: float) -> float:
    ordered = sorted(values)
    if len(ordered) == 1:
        return ordered[0]
    position = (len(ordered) - 1) * fraction
    lower = math.floor(position)
    upper = math.ceil(position)
    if lower == upper:
        return ordered[lower]
    weight = position - lower
    return ordered[lower] * (1 - weight) + ordered[upper] * weight


def canonical_settings_tuple() -> tuple[float | int, ...]:
    return (
        CANONICAL_TOLERANCE_FRAMES,
        CANONICAL_TIMING_RELATIVE_TOLERANCE,
        CANONICAL_TIMING_ABSOLUTE_TOLERANCE_SECONDS,
        CANONICAL_TIMING_REPETITIONS,
        CANONICAL_TIMING_R_SQUARED,
        CANONICAL_ENDPOINT_RUNTIME_RATIO,
    )


def evaluate(
    ground_truth: dict[str, Any],
    results: dict[str, Any],
    *,
    exploratory: bool = False,
    tolerance_frames: int = CANONICAL_TOLERANCE_FRAMES,
    timing_relative_tolerance: float = CANONICAL_TIMING_RELATIVE_TOLERANCE,
    timing_absolute_tolerance_seconds: float = CANONICAL_TIMING_ABSOLUTE_TOLERANCE_SECONDS,
    minimum_timing_repetitions: int = CANONICAL_TIMING_REPETITIONS,
    minimum_timing_r_squared: float = CANONICAL_TIMING_R_SQUARED,
    minimum_endpoint_runtime_ratio: float = CANONICAL_ENDPOINT_RUNTIME_RATIO,
) -> dict[str, Any]:
    selected_settings = (
        tolerance_frames,
        timing_relative_tolerance,
        timing_absolute_tolerance_seconds,
        minimum_timing_repetitions,
        minimum_timing_r_squared,
        minimum_endpoint_runtime_ratio,
    )
    if not exploratory and selected_settings != canonical_settings_tuple():
        raise EvaluationError("non-canonical thresholds require exploratory mode")
    if tolerance_frames < 0:
        raise EvaluationError("tolerance_frames must be non-negative")
    if timing_relative_tolerance < 0 or timing_absolute_tolerance_seconds < 0:
        raise EvaluationError("timing tolerances must be non-negative")
    if minimum_timing_repetitions < 1:
        raise EvaluationError("minimum_timing_repetitions must be positive")
    if not 0 <= minimum_timing_r_squared <= 1:
        raise EvaluationError("minimum_timing_r_squared must be 0...1")
    if minimum_endpoint_runtime_ratio < 1:
        raise EvaluationError("minimum_endpoint_runtime_ratio must be at least 1")

    boundaries = validate_ground_truth(ground_truth)
    runs, result_mode, provenance = validate_results(
        results,
        expected_video=ground_truth["video"],
        expected_fixture_identity=ground_truth.get(
            "fixture_identity",
            ground_truth["schema"],
        ),
        exploratory=exploratory,
    )
    grouped: dict[int, list[dict[str, Any]]] = defaultdict(list)
    for run in runs:
        grouped[run["level"]].append(run)
    missing_levels = [level for level in LEVELS if not grouped[level]]
    if missing_levels:
        raise EvaluationError("results are missing levels: " + ", ".join(f"{level:+d}" for level in missing_levels))

    duration_seconds = float(ground_truth["video"]["duration_seconds"])
    per_level: list[dict[str, Any]] = []
    canonical_by_level: dict[int, list[int]] = {}
    for level in LEVELS:
        level_runs = grouped[level]
        detected, consistent, canonical_frequency = canonical_detections(level_runs)
        expected = [row["frame"] for row in boundaries if row["minimum_level"] <= level]
        matching = match_frames(expected, detected, tolerance_frames)
        errors = [row["error_frames"] for row in matching["matches"]]
        canonical_by_level[level] = detected
        row: dict[str, Any] = {
            "level": level,
            "expected": len(expected),
            "detected": len(detected),
            "matched": len(matching["matches"]),
            "missed": len(matching["missed_frames"]),
            "extra": len(matching["extra_frames"]),
            **detection_scores(
                len(matching["matches"]),
                len(matching["missed_frames"]),
                len(matching["extra_frames"]),
            ),
            "expected_frames": expected,
            "detected_frames": detected,
            "matched_expected_frames": [item["expected_frame"] for item in matching["matches"]],
            "matches": matching["matches"],
            "missed_frames": matching["missed_frames"],
            "extra_frames": matching["extra_frames"],
            "mean_abs_error_frames": statistics.fmean(errors) if errors else None,
            "max_abs_error_frames": max(errors) if errors else None,
            "run_count": len(level_runs),
            "detection_consistent_across_runs": consistent,
            "canonical_detection_frequency": canonical_frequency,
        }
        for field in PHASE_FIELDS:
            values = [float(run[field]) for run in level_runs]
            row[f"p50_{field}"] = percentile(values, 0.50)
            row[f"p95_{field}"] = percentile(values, 0.95)
        total_values = [float(run["total_seconds"]) for run in level_runs]
        rss_values = [float(run["peak_rss_bytes"]) for run in level_runs]
        footprint_values = [
            float(run["physical_footprint_peak_bytes"])
            for run in level_runs
        ]
        row["p50_rtf"] = percentile([value / duration_seconds for value in total_values], 0.50)
        row["p95_rtf"] = percentile([value / duration_seconds for value in total_values], 0.95)
        row["p50_peak_rss_bytes"] = round(percentile(rss_values, 0.50))
        row["p95_peak_rss_bytes"] = round(percentile(rss_values, 0.95))
        row["p50_peak_physical_footprint_bytes"] = round(
            percentile(footprint_values, 0.50)
        )
        row["p95_peak_physical_footprint_bytes"] = round(
            percentile(footprint_values, 0.95)
        )
        row["accuracy_pass"] = (
            row["matched"] == row["expected"]
            and row["missed"] == 0
            and row["extra"] == 0
            and consistent
        )
        row["precision_pass"] = row["precision"] >= 1.0
        row["recall_pass"] = row["recall"] >= 1.0
        row["f1_pass"] = row["f1"] >= 1.0
        per_level.append(row)

    detection_monotonic_steps: list[dict[str, Any]] = []
    for lower_level, upper_level in zip(LEVELS, LEVELS[1:]):
        raw_missing = match_frames(
            canonical_by_level[lower_level], canonical_by_level[upper_level], 0
        )["missed_frames"]
        lower_expected = set(per_level[lower_level + 10]["matched_expected_frames"])
        upper_expected = set(per_level[upper_level + 10]["matched_expected_frames"])
        expected_missing = sorted(lower_expected - upper_expected)
        detection_monotonic_steps.append(
            {
                "from_level": lower_level,
                "to_level": upper_level,
                "pass": not raw_missing and not expected_missing,
                "lower_detected_frames_missing_from_upper": raw_missing,
                "lower_expected_matches_missing_from_upper": expected_missing,
            }
        )

    timing_basis = "total_seconds" if result_mode == "cold" else "analysis_seconds"
    timing_key = "p50_total_seconds" if result_mode == "cold" else "p50_analysis_seconds"
    timing_medians = [float(row[timing_key]) for row in per_level]
    timing_steps: list[dict[str, Any]] = []
    for index in range(1, len(per_level)):
        previous = timing_medians[index - 1]
        current = timing_medians[index]
        allowed_drop = max(timing_absolute_tolerance_seconds, previous * timing_relative_tolerance)
        timing_steps.append(
            {
                "from_level": per_level[index - 1]["level"],
                "to_level": per_level[index]["level"],
                "previous_p50_seconds": previous,
                "current_p50_seconds": current,
                "delta_seconds": current - previous,
                "allowed_drop_seconds": allowed_drop,
                "pass": current >= previous - allowed_drop,
            }
        )
    fit = linear_fit(timing_medians)
    repetitions_pass = all(row["run_count"] >= minimum_timing_repetitions for row in per_level)
    minus_ten_tolerance = max(timing_absolute_tolerance_seconds, timing_medians[0] * timing_relative_tolerance)
    plus_ten_tolerance = max(timing_absolute_tolerance_seconds, timing_medians[-1] * timing_relative_tolerance)
    minus_ten_fastest = timing_medians[0] <= min(timing_medians[1:]) + minus_ten_tolerance
    plus_ten_slowest = timing_medians[-1] >= max(timing_medians[:-1]) - plus_ten_tolerance
    endpoint_runtime_ratio = timing_medians[-1] / max(1e-12, timing_medians[0])
    cold_timing_evidence = result_mode == "cold"
    timing_linearity_pass = fit["r_squared"] >= minimum_timing_r_squared
    endpoint_runtime_ratio_pass = endpoint_runtime_ratio >= minimum_endpoint_runtime_ratio
    timing_pass = (
        cold_timing_evidence
        and repetitions_pass
        and all(step["pass"] for step in timing_steps)
        and fit["slope_seconds_per_level"] > 0
        and timing_linearity_pass
        and endpoint_runtime_ratio_pass
        and minus_ten_fastest
        and plus_ten_slowest
    )

    accuracy_pass = all(bool(row["accuracy_pass"]) for row in per_level)
    detection_monotonic_pass = all(bool(step["pass"]) for step in detection_monotonic_steps)
    plus_ten = per_level[-1]
    plus_ten_pass = plus_ten["matched"] == 63 and plus_ten["missed"] == 0 and plus_ten["extra"] == 0
    precision_pass = all(bool(row["precision_pass"]) for row in per_level)
    recall_pass = all(bool(row["recall_pass"]) for row in per_level)
    f1_pass = all(bool(row["f1_pass"]) for row in per_level)
    macro_precision = statistics.fmean(row["precision"] for row in per_level)
    macro_recall = statistics.fmean(row["recall"] for row in per_level)
    macro_f1 = statistics.fmean(row["f1"] for row in per_level)
    plus_ten_precision = plus_ten["precision"]
    plus_ten_recall = plus_ten["recall"]
    plus_ten_f1 = plus_ten["f1"]
    quality_pass = (
        accuracy_pass
        and precision_pass
        and recall_pass
        and f1_pass
        and detection_monotonic_pass
        and plus_ten_pass
        and timing_pass
    )
    seal_pass = quality_pass and not exploratory
    status = "passed" if seal_pass else ("exploratory_passed" if exploratory and quality_pass else "failed")

    return {
        "schema": EVALUATION_SCHEMA,
        "status": status,
        "inputs": {
            "ground_truth_schema": ground_truth["schema"],
            "results_schema": results["schema"],
            "video": ground_truth["video"],
            "provenance": provenance,
        },
        "settings": {
            "evaluation_mode": "exploratory" if exploratory else "canonical_seal",
            "boundary_tolerance_frames": tolerance_frames,
            "timing_relative_tolerance": timing_relative_tolerance,
            "timing_absolute_tolerance_seconds": timing_absolute_tolerance_seconds,
            "minimum_timing_repetitions": minimum_timing_repetitions,
            "minimum_timing_r_squared": minimum_timing_r_squared,
            "minimum_endpoint_runtime_ratio": minimum_endpoint_runtime_ratio,
            "timing_basis": timing_basis,
        },
        "summary": {
            "accuracy_pass": accuracy_pass,
            "detection_monotonic_pass": detection_monotonic_pass,
            "plus_ten_63_of_63_extra_zero_pass": plus_ten_pass,
            "precision_pass": precision_pass,
            "recall_pass": recall_pass,
            "f1_pass": f1_pass,
            "macro_precision": macro_precision,
            "macro_recall": macro_recall,
            "macro_f1": macro_f1,
            "precision_at_plus_ten": plus_ten_precision,
            "recall_at_plus_ten": plus_ten_recall,
            "f1_at_plus_ten": plus_ten_f1,
            "timing_pass": timing_pass,
            "minus_ten_fastest_with_tolerance": minus_ten_fastest,
            "plus_ten_slowest_with_tolerance": plus_ten_slowest,
            "timing_minimum_repetitions_pass": repetitions_pass,
            "cold_timing_evidence_pass": cold_timing_evidence,
            "timing_linearity_pass": timing_linearity_pass,
            "endpoint_runtime_ratio": endpoint_runtime_ratio,
            "endpoint_runtime_ratio_pass": endpoint_runtime_ratio_pass,
            "quality_pass": quality_pass,
            "seal_pass": seal_pass,
            "overall_pass": seal_pass,
        },
        "peak_rss_semantics": results["peak_rss_semantics"],
        "physical_footprint_semantics": results["physical_footprint_semantics"],
        "phase_timing_semantics": PHASE_TIMING_SEMANTICS,
        "timing_linearity_diagnostic": fit,
        "timing_steps": timing_steps,
        "detection_monotonic_steps": detection_monotonic_steps,
        "levels": per_level,
    }


REFERENCE_GATE_SCHEMA = "taption_cut_analysis_reference_gate_v2"
# v2 timing rule (CUT015E). The v1 rule compared median wall time across every
# adjacent engine level. On the synthetic ladder, levels -10...-2 perform
# identical measured work (the same Vision request count and the same decoded
# frames), so their wall-time order is pure host noise: on a shared Mac every
# cold run failed one such pair by a few percent. Levels that do identical work
# are not distinguishable by wall time, so v2 splits the rule:
#   1. every adjacent engine level must be WORK-monotonic on the deterministic
#      counters the lab records; a pair with identical counters is classed
#      "equal_work" and its wall time is not compared;
#   2. median wall time must not drop by more than the jitter band between
#      consecutive PRODUCT ladder levels (the app's six steps), whose work
#      differences are far outside host noise; a product pair with identical
#      work is also "equal_work" and not compared.
# Accuracy, the cumulative-boundary ladder and the negative control are
# unchanged. The v1 all-adjacent wall-time steps and endpoint checks are still
# reported, as diagnostics only.
REFERENCE_GATE_TIMING_RULE = "work_monotonic_all_levels_wall_time_product_pairs_v2"
PRODUCT_LADDER_ENGINE_LEVELS = (-8, -3, 5, 6, 8, 9)
WORK_COUNTER_FIELDS = ("vision_request_count", "decoded_frame_count")


def run_work_counters(run: dict[str, Any]) -> tuple[int, int] | None:
    """Deterministic work counters of one lab run, or None when absent."""
    telemetry = run.get("tuning_telemetry")
    vision = telemetry.get("vision_request_count") if isinstance(telemetry, dict) else None
    decoded = run.get("decoded_frame_count")
    counters = (vision, decoded)
    if not all(
        isinstance(value, int) and not isinstance(value, bool) and value >= 0
        for value in counters
    ):
        return None
    return counters  # type: ignore[return-value]


def level_work_counters(results: dict[str, Any]) -> dict[int, dict[str, Any]]:
    """Per level: the shared work counters, or the reason they are unusable.

    Counters must be present on every run and identical across repetitions;
    anything else fails closed rather than guessing a level's work."""
    grouped: dict[int, list[tuple[int, int] | None]] = defaultdict(list)
    for run in results["runs"]:
        grouped[run["level"]].append(run_work_counters(run))
    levels: dict[int, dict[str, Any]] = {}
    for level in LEVELS:
        samples = grouped.get(level, [])
        if not samples or any(sample is None for sample in samples):
            levels[level] = {"counters": None, "problem": "missing_work_counters"}
        elif len(set(samples)) != 1:
            levels[level] = {"counters": None, "problem": "work_counters_differ_across_repetitions"}
        else:
            levels[level] = {"counters": samples[0], "problem": None}
    return levels


def compare_work(lower: tuple[int, int] | None, upper: tuple[int, int] | None) -> str:
    if lower is None or upper is None:
        return "unknown"
    if lower == upper:
        return "equal_work"
    if all(high >= low for low, high in zip(lower, upper)):
        return "increasing_work"
    return "decreasing_work"


def work_and_wall_time_conditions(
    evaluation: dict[str, Any],
    results: dict[str, Any],
) -> dict[str, Any] | None:
    """The v2 timing rule; None when the run is not cold timing evidence."""
    if evaluation["settings"]["timing_basis"] != "total_seconds":
        return None
    work = level_work_counters(results)

    def counters_record(level: int) -> dict[str, Any]:
        counters = work[level]["counters"]
        return {
            "level": level,
            **(
                dict(zip(WORK_COUNTER_FIELDS, counters))
                if counters is not None
                else {field: None for field in WORK_COUNTER_FIELDS}
            ),
            "problem": work[level]["problem"],
        }

    work_steps = []
    for lower, upper in zip(LEVELS, LEVELS[1:]):
        classification = compare_work(work[lower]["counters"], work[upper]["counters"])
        work_steps.append(
            {
                "from_level": lower,
                "to_level": upper,
                "classification": classification,
                "pass": classification in ("equal_work", "increasing_work"),
            }
        )
    medians = {row["level"]: float(row["p50_total_seconds"]) for row in evaluation["levels"]}
    relative = float(evaluation["settings"]["timing_relative_tolerance"])
    absolute = float(evaluation["settings"]["timing_absolute_tolerance_seconds"])
    product_steps = []
    for lower, upper in zip(PRODUCT_LADDER_ENGINE_LEVELS, PRODUCT_LADDER_ENGINE_LEVELS[1:]):
        classification = compare_work(work[lower]["counters"], work[upper]["counters"])
        previous = medians[lower]
        current = medians[upper]
        allowed_drop = max(absolute, previous * relative)
        compared = classification == "increasing_work"
        if classification == "equal_work":
            verdict = "equal_work_not_compared"
        elif compared:
            verdict = "pass" if current >= previous - allowed_drop else "fail"
        else:
            verdict = "fail"
        product_steps.append(
            {
                "from_level": lower,
                "to_level": upper,
                "work_classification": classification,
                "wall_time_compared": compared,
                "previous_p50_seconds": previous,
                "current_p50_seconds": current,
                "delta_seconds": current - previous,
                "allowed_drop_seconds": allowed_drop,
                "verdict": verdict,
                "pass": verdict != "fail",
            }
        )
    first = work[LEVELS[0]]["counters"]
    last = work[LEVELS[-1]]["counters"]
    work_monotonic_pass = all(step["pass"] for step in work_steps)
    # A completely flat ladder would make every pair equal_work and compare no
    # wall time at all; the top level must do strictly more work than the
    # bottom level.
    work_range_pass = (
        first is not None and last is not None
        and compare_work(first, last) == "increasing_work"
    )
    product_wall_time_pass = all(step["pass"] for step in product_steps)
    return {
        "timing_rule": REFERENCE_GATE_TIMING_RULE,
        "product_ladder_engine_levels": list(PRODUCT_LADDER_ENGINE_LEVELS),
        "work_counter_fields": list(WORK_COUNTER_FIELDS),
        "level_work_counters": [counters_record(level) for level in LEVELS],
        "work_steps": work_steps,
        "equal_work_pairs": [
            [step["from_level"], step["to_level"]]
            for step in work_steps
            if step["classification"] == "equal_work"
        ],
        "work_monotonic_pass": work_monotonic_pass,
        "work_range_pass": work_range_pass,
        "product_wall_time_steps": product_steps,
        "product_wall_time_pass": product_wall_time_pass,
        "timing_pass": work_monotonic_pass and work_range_pass and product_wall_time_pass,
    }


def reference_gate_conditions(
    evaluation: dict[str, Any],
    reference: dict[str, Any],
    enforced_levels: set[int] | None = None,
    results: dict[str, Any] | None = None,
) -> dict[str, Any]:
    """CUT015E gate for a fixture whose canonical 63/63 encode is unavailable.

    Every level must be exact (tolerance 0), report zero additional
    boundaries, be consistent across runs, keep the cumulative ladder, and
    retain every boundary the frozen reference engine matched at that level.
    Cold timing follows the v2 rule above (``work_and_wall_time_conditions``):
    work-monotonic across every adjacent level, wall-time-monotonic within the
    jitter band across the product ladder, with equal-work pairs recorded and
    not wall-time compared. No linear-fit or endpoint-ratio requirement: those
    rewarded artificial work.
    """
    reference_by_level = {row["level"]: row for row in reference["levels"]}
    enforced = set(LEVELS) if enforced_levels is None else set(enforced_levels)
    level_rows = []
    for row in evaluation["levels"]:
        kept = set(row["matched_expected_frames"])
        required = set(reference_by_level[row["level"]]["matched_expected_frames"])
        lost = sorted(required - kept)
        exact = row["max_abs_error_frames"] in (None, 0)
        reference_enforced = row["level"] in enforced
        level_rows.append(
            {
                "level": row["level"],
                "matched": row["matched"],
                "reference_matched": len(required),
                "extra": row["extra"],
                "exact": exact,
                "consistent": row["detection_consistent_across_runs"],
                "lost_reference_frames": lost,
                "reference_enforced": reference_enforced,
                "pass": exact and row["extra"] == 0
                and not (lost and reference_enforced)
                and row["detection_consistent_across_runs"],
            }
        )
    summary = evaluation["summary"]
    cold = evaluation["settings"]["timing_basis"] == "total_seconds"
    if cold and results is None:
        raise EvaluationError("the v2 timing rule needs the run payload for its work counters")
    timing = work_and_wall_time_conditions(evaluation, results) if cold else None
    timing_pass = timing["timing_pass"] if timing is not None else None
    accuracy_pass = all(row["pass"] for row in level_rows)
    monotonic_pass = summary["detection_monotonic_pass"]
    return {
        "levels": level_rows,
        "unenforced_reference_losses": {
            str(row["level"]): row["lost_reference_frames"]
            for row in level_rows
            if row["lost_reference_frames"] and not row["reference_enforced"]
        },
        "accuracy_pass": accuracy_pass,
        "detection_monotonic_pass": monotonic_pass,
        "timing_rule": REFERENCE_GATE_TIMING_RULE if cold else None,
        "timing": timing,
        "work_monotonic_pass": timing["work_monotonic_pass"] if timing is not None else None,
        "product_wall_time_pass": timing["product_wall_time_pass"] if timing is not None else None,
        "timing_pass": timing_pass,
        # v1 rule, kept for transparency only; it does not decide the gate.
        "v1_adjacent_wall_time_diagnostic": {
            "all_adjacent_steps_pass": all(step["pass"] for step in evaluation["timing_steps"]),
            "failed_adjacent_steps": [
                [step["from_level"], step["to_level"]]
                for step in evaluation["timing_steps"]
                if not step["pass"]
            ],
            "minus_ten_fastest_with_tolerance": summary["minus_ten_fastest_with_tolerance"],
            "plus_ten_slowest_with_tolerance": summary["plus_ten_slowest_with_tolerance"],
        } if cold else None,
        "gate_pass": accuracy_pass and monotonic_pass and timing_pass is not False,
    }


def evaluate_reference_gate(
    ground_truth: dict[str, Any],
    results: dict[str, Any],
    reference_results: dict[str, Any],
    negative_control_results: dict[str, Any],
    enforced_levels: set[int] | None = None,
) -> dict[str, Any]:
    """The gate passes only when the candidate passes and the negative control
    (a deliberately corrupted detector run on the same fixture) fails.

    ``enforced_levels`` limits the no-lost-reference-boundary condition (for
    example to the product ladder); losses elsewhere are reported, never
    hidden. Exactness, zero extras and the cumulative ladder apply to all."""
    def evaluated(payload: dict[str, Any]) -> dict[str, Any]:
        return evaluate(
            ground_truth,
            payload,
            exploratory=True,
            minimum_timing_repetitions=1,
        )

    reference = evaluated(reference_results)
    candidate_evaluation = evaluated(results)
    candidate = reference_gate_conditions(
        candidate_evaluation, reference, enforced_levels, results
    )
    control = reference_gate_conditions(
        evaluated(negative_control_results),
        reference,
        enforced_levels,
        negative_control_results,
    )
    negative_control_rejected = not control["gate_pass"]
    return {
        "schema": REFERENCE_GATE_SCHEMA,
        "status": "passed" if candidate["gate_pass"] and negative_control_rejected else "failed",
        "inputs": candidate_evaluation["inputs"],
        "reference_provenance": reference["inputs"]["provenance"],
        "candidate_timing_basis": candidate_evaluation["settings"]["timing_basis"],
        "timing_rule": REFERENCE_GATE_TIMING_RULE,
        "reference_enforced_levels": sorted(set(LEVELS) if enforced_levels is None else enforced_levels),
        "candidate": candidate,
        "negative_control": control,
        "negative_control_rejected": negative_control_rejected,
        "reference_matched_per_level": {
            str(row["level"]): row["matched"] for row in reference["levels"]
        },
    }


def markdown_report(evaluation: dict[str, Any]) -> str:
    summary = evaluation["summary"]
    provenance = evaluation["inputs"]["provenance"]
    lines = [
        "# Taption cut-analysis level-ladder evaluation",
        "",
        f"Status: **{evaluation['status'].upper()}**",
        "",
        f"- Canonical seal: {'PASS' if summary['seal_pass'] else 'FAIL'}",
        f"- Accuracy ladder: {'PASS' if summary['accuracy_pass'] else 'FAIL'}",
        f"- Precision: {'PASS' if summary['precision_pass'] else 'FAIL'} (macro {summary['macro_precision']:.4f})",
        f"- Recall: {'PASS' if summary['recall_pass'] else 'FAIL'} (macro {summary['macro_recall']:.4f})",
        f"- F1: {'PASS' if summary['f1_pass'] else 'FAIL'} (macro {summary['macro_f1']:.4f})",
        f"- Detection monotonicity: {'PASS' if summary['detection_monotonic_pass'] else 'FAIL'}",
        f"- +10 63/63, extra 0: {'PASS' if summary['plus_ten_63_of_63_extra_zero_pass'] else 'FAIL'}",
        f"- Cold timing progression: {'PASS' if summary['timing_pass'] else 'FAIL'}",
        "",
        "## Provenance",
        "",
        f"- Video SHA-256: `{provenance['source_video_sha256']}`",
        f"- Package source SHA-256: `{provenance['package_source_sha256']}`",
        f"- Executable SHA-256: `{provenance['executable_sha256']}`",
        f"- Profile SHA-256: `{provenance['profile_sha256']}` ({provenance['profile_origin']})",
        f"- Build configuration: `{provenance['build_configuration']}`",
        "",
        "## Accuracy",
        "",
        "| Level | Expected | Detected | Matched | Missed | Extra | P | R | F1 | Max error (f) | Runs | Verdict |",
        "|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|:---:|",
    ]
    for row in evaluation["levels"]:
        max_error = "-" if row["max_abs_error_frames"] is None else str(row["max_abs_error_frames"])
        lines.append(
            f"| {row['level']:+d} | {row['expected']} | {row['detected']} | {row['matched']} | "
            f"{row['missed']} | {row['extra']} | {row['precision']:.4f} | {row['recall']:.4f} | "
            f"{row['f1']:.4f} | {max_error} | {row['run_count']} | "
            f"{'PASS' if row['accuracy_pass'] else 'FAIL'} |"
        )
    lines.extend(
        [
            "",
            "## Runtime (p50 / p95)",
            "",
            "| Level | Decode s | Feature s | Candidate s | Refine s | Verify s | Analysis s | Total s | RTF | Process peak RSS MiB | Peak physical footprint MiB |",
            "|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|",
        ]
    )
    phase_names = ("decode", "feature_extraction", "candidate", "refinement", "verification", "analysis", "total")
    for row in evaluation["levels"]:
        phase_cells = [
            f"{row[f'p50_{name}_seconds']:.6f} / {row[f'p95_{name}_seconds']:.6f}"
            for name in phase_names
        ]
        rss_p50 = row["p50_peak_rss_bytes"] / (1024 * 1024)
        rss_p95 = row["p95_peak_rss_bytes"] / (1024 * 1024)
        footprint_p50 = row["p50_peak_physical_footprint_bytes"] / (1024 * 1024)
        footprint_p95 = row["p95_peak_physical_footprint_bytes"] / (1024 * 1024)
        lines.append(
            f"| {row['level']:+d} | " + " | ".join(phase_cells)
            + f" | {row['p50_rtf']:.6f} / {row['p95_rtf']:.6f}"
            + f" | {rss_p50:.2f} / {rss_p95:.2f}"
            + f" | {footprint_p50:.2f} / {footprint_p95:.2f} |"
        )
    fit = evaluation["timing_linearity_diagnostic"]
    lines.extend(
        [
            "",
            f"Timing basis: `{evaluation['settings']['timing_basis']}`; slope: `{fit['slope_seconds_per_level']:.9f}` s/level; R²: `{fit['r_squared']:.6f}`; +10/-10 ratio: `{summary['endpoint_runtime_ratio']:.3f}`.",
            "",
            f"Phase timing meaning: {evaluation['phase_timing_semantics']}.",
            "",
            f"Peak RSS meaning: `{evaluation['peak_rss_semantics']}`. It is a process-wide cumulative high-water mark, not an isolated per-run memory delta.",
            "",
            f"Physical footprint meaning: `{evaluation['physical_footprint_semantics']}`.",
            "",
        ]
    )
    return "\n".join(lines)


def csv_fields() -> tuple[str, ...]:
    phase_fields = tuple(
        field
        for phase in PHASE_FIELDS
        for field in (f"p50_{phase}", f"p95_{phase}")
    )
    return (
        "level",
        "expected",
        "detected",
        "matched",
        "missed",
        "extra",
        "precision",
        "recall",
        "f1",
        "max_abs_error_frames",
        "run_count",
        "detection_consistent_across_runs",
        *phase_fields,
        "p50_rtf",
        "p95_rtf",
        "p50_peak_rss_bytes",
        "p95_peak_rss_bytes",
        "p50_peak_physical_footprint_bytes",
        "p95_peak_physical_footprint_bytes",
        "accuracy_pass",
    )


def write_reports(output_dir: Path, evaluation: dict[str, Any]) -> dict[str, Path]:
    output_dir = output_dir.resolve()
    output_dir.parent.mkdir(parents=True, exist_ok=True)
    if output_dir.exists():
        raise FileExistsError(f"report set already exists; choose a new output directory: {output_dir}")
    staging = Path(tempfile.mkdtemp(prefix=f".{output_dir.name}.", dir=output_dir.parent))
    try:
        (staging / JSON_REPORT).write_text(
            json.dumps(evaluation, ensure_ascii=False, indent=2) + "\n",
            encoding="utf-8",
        )
        with (staging / CSV_REPORT).open("w", encoding="utf-8", newline="") as handle:
            writer = csv.DictWriter(handle, fieldnames=csv_fields())
            writer.writeheader()
            for row in evaluation["levels"]:
                writer.writerow({field: row[field] for field in writer.fieldnames})
        (staging / MARKDOWN_REPORT).write_text(markdown_report(evaluation), encoding="utf-8")
        os.rename(staging, output_dir)
    finally:
        if staging.exists():
            shutil.rmtree(staging, ignore_errors=True)
    return {
        "json": output_dir / JSON_REPORT,
        "csv": output_dir / CSV_REPORT,
        "markdown": output_dir / MARKDOWN_REPORT,
    }


def parse_args(argv: list[str] | None = None) -> argparse.Namespace:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("ground_truth", type=Path)
    parser.add_argument("results", type=Path)
    parser.add_argument("--output-dir", type=Path)
    parser.add_argument("--exploratory", action="store_true")
    parser.add_argument("--tolerance-frames", type=int)
    parser.add_argument("--timing-relative-tolerance", type=float)
    parser.add_argument("--timing-absolute-tolerance-seconds", type=float)
    parser.add_argument("--minimum-timing-repetitions", type=int)
    parser.add_argument("--minimum-timing-r-squared", type=float)
    parser.add_argument("--minimum-endpoint-runtime-ratio", type=float)
    parser.add_argument(
        "--reference-results",
        type=Path,
        help="frozen reference-engine results; enables the CUT015E reference gate",
    )
    parser.add_argument(
        "--reference-levels",
        help="comma-separated levels where reference non-regression is enforced (default: all)",
    )
    parser.add_argument(
        "--negative-control-results",
        type=Path,
        help="corrupted-detector results that the reference gate must reject",
    )
    return parser.parse_args(argv)


def resolved_cli_settings(args: argparse.Namespace) -> dict[str, float | int]:
    overrides = {
        "tolerance_frames": args.tolerance_frames,
        "timing_relative_tolerance": args.timing_relative_tolerance,
        "timing_absolute_tolerance_seconds": args.timing_absolute_tolerance_seconds,
        "minimum_timing_repetitions": args.minimum_timing_repetitions,
        "minimum_timing_r_squared": args.minimum_timing_r_squared,
        "minimum_endpoint_runtime_ratio": args.minimum_endpoint_runtime_ratio,
    }
    if not args.exploratory and any(value is not None for value in overrides.values()):
        raise EvaluationError("threshold overrides require --exploratory")
    defaults = {
        "tolerance_frames": CANONICAL_TOLERANCE_FRAMES,
        "timing_relative_tolerance": CANONICAL_TIMING_RELATIVE_TOLERANCE,
        "timing_absolute_tolerance_seconds": CANONICAL_TIMING_ABSOLUTE_TOLERANCE_SECONDS,
        "minimum_timing_repetitions": CANONICAL_TIMING_REPETITIONS,
        "minimum_timing_r_squared": CANONICAL_TIMING_R_SQUARED,
        "minimum_endpoint_runtime_ratio": CANONICAL_ENDPOINT_RUNTIME_RATIO,
    }
    return {key: defaults[key] if value is None else value for key, value in overrides.items()}


def main(argv: list[str] | None = None) -> int:
    args = parse_args(argv)
    output_dir = args.output_dir or args.results.parent / "level-ladder-evaluation"
    if args.reference_results is not None:
        if args.negative_control_results is None:
            print("error: the reference gate requires --negative-control-results", file=sys.stderr)
            return 2
        try:
            gate = evaluate_reference_gate(
                load_json(args.ground_truth),
                load_json(args.results),
                load_json(args.reference_results),
                load_json(args.negative_control_results),
                None if not args.reference_levels
                else {int(value) for value in args.reference_levels.split(",")},
            )
            output_dir.mkdir(parents=True, exist_ok=True)
            target = output_dir / "cut-analysis-reference-gate.json"
            if target.exists():
                raise EvaluationError(f"output already exists: {target}")
            target.write_text(json.dumps(gate, indent=2, sort_keys=True) + "\n", encoding="utf-8")
        except (EvaluationError, OSError) as error:
            print(f"error: {error}", file=sys.stderr)
            return 2
        print(json.dumps({"status": gate["status"],
                          "negative_control_rejected": gate["negative_control_rejected"],
                          "report": str(target)}, indent=2))
        return 0 if gate["status"] == "passed" else 1
    try:
        settings = resolved_cli_settings(args)
        ground_truth = load_json(args.ground_truth)
        results = load_json(args.results)
        evaluation = evaluate(ground_truth, results, exploratory=args.exploratory, **settings)
        outputs = write_reports(output_dir, evaluation)
    except (EvaluationError, OSError) as error:
        print(f"error: {error}", file=sys.stderr)
        return 2
    print(
        json.dumps(
            {
                "status": evaluation["status"],
                "quality_pass": evaluation["summary"]["quality_pass"],
                "seal_pass": evaluation["summary"]["seal_pass"],
                **{key: str(path) for key, path in outputs.items()},
            },
            indent=2,
        )
    )
    return 0 if evaluation["summary"]["quality_pass"] else 1


if __name__ == "__main__":
    raise SystemExit(main())
