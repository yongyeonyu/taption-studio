#!/usr/bin/env python3
"""Evaluate one 21-level TaptionCutLab result against real-video cut truth."""

from __future__ import annotations

import argparse
import csv
import hashlib
import json
import math
import os
import shutil
import sys
import tempfile
import unicodedata
from pathlib import Path
from typing import Any


GROUND_TRUTH_SCHEMA = "taption_real_cut_ground_truth_v1"
RESULTS_SCHEMA = "taption_cut_analysis_results_v1"
EVALUATION_SCHEMA = "taption_real_cut_evaluation_v1"
LEVELS = tuple(range(-10, 11))
JSON_REPORT = "real-cut-analysis-evaluation.json"
CSV_REPORT = "real-cut-analysis-evaluation.csv"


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


def is_integer(value: object) -> bool:
    return isinstance(value, int) and not isinstance(value, bool)


def is_sha256(value: object) -> bool:
    return (
        isinstance(value, str)
        and len(value) == 64
        and all(character in "0123456789abcdef" for character in value)
    )


def positive_number(value: object, field: str) -> float:
    if not isinstance(value, (int, float)) or isinstance(value, bool):
        raise EvaluationError(f"{field} must be numeric")
    number = float(value)
    if not math.isfinite(number) or number <= 0:
        raise EvaluationError(f"{field} must be finite and positive")
    return number


def sha256_file(path: Path) -> str:
    digest = hashlib.sha256()
    try:
        with path.open("rb") as handle:
            for chunk in iter(lambda: handle.read(4 * 1024 * 1024), b""):
                digest.update(chunk)
    except OSError as error:
        raise EvaluationError(f"cannot hash source video {path}: {error}") from error
    return digest.hexdigest()


def validate_ground_truth(payload: dict[str, Any]) -> dict[str, Any]:
    if payload.get("schema") != GROUND_TRUTH_SCHEMA:
        raise EvaluationError(f"ground truth schema must be {GROUND_TRUTH_SCHEMA}")
    filename = payload.get("source_video_filename")
    if not isinstance(filename, str) or not filename:
        raise EvaluationError("ground truth source_video_filename is required")
    source_sha256 = payload.get("source_video_sha256")
    if not is_sha256(source_sha256):
        raise EvaluationError("ground truth source_video_sha256 must be a lowercase SHA-256")

    video = payload.get("video")
    if not isinstance(video, dict):
        raise EvaluationError("ground truth video must be an object")
    numerator = video.get("fps_numerator")
    denominator = video.get("fps_denominator")
    total_frames = video.get("total_frames")
    if not is_integer(numerator) or numerator <= 0:
        raise EvaluationError("ground truth video.fps_numerator must be a positive integer")
    if not is_integer(denominator) or denominator <= 0:
        raise EvaluationError("ground truth video.fps_denominator must be a positive integer")
    if not is_integer(total_frames) or total_frames <= 0:
        raise EvaluationError("ground truth video.total_frames must be a positive integer")
    source_fps = numerator / denominator

    annotation = payload.get("annotation")
    if not isinstance(annotation, dict):
        raise EvaluationError("ground truth annotation must be an object")
    tolerance = annotation.get("exact_frame_tolerance")
    if not is_integer(tolerance) or tolerance < 0:
        raise EvaluationError("annotation.exact_frame_tolerance must be a non-negative integer")
    boundaries = annotation.get("boundaries")
    if not isinstance(boundaries, list) or not boundaries:
        raise EvaluationError("annotation.boundaries must be a non-empty array")
    frames: list[int] = []
    for index, boundary in enumerate(boundaries):
        if not isinstance(boundary, dict):
            raise EvaluationError(f"annotation.boundaries[{index}] must be an object")
        frame = boundary.get("frame")
        if not is_integer(frame) or not 0 < frame < total_frames:
            raise EvaluationError(
                f"annotation.boundaries[{index}].frame must be inside the source video"
            )
        frames.append(frame)
    if frames != sorted(frames):
        raise EvaluationError("ground truth boundary frames must be sorted")
    if len(frames) != len(set(frames)):
        raise EvaluationError("ground truth boundary frames must be unique")
    return {
        "source_video_filename": filename,
        "source_video_sha256": source_sha256,
        "source_fps": source_fps,
        "total_frames": total_frames,
        "tolerance_frames": tolerance,
        "boundary_frames": frames,
    }


def validate_results(
    payload: dict[str, Any],
    *,
    identity: dict[str, Any],
    ground_truth_path: Path,
) -> tuple[dict[int, list[int]], Path]:
    if payload.get("schema") != RESULTS_SCHEMA:
        raise EvaluationError(f"results schema must be {RESULTS_SCHEMA}")
    source_video_text = payload.get("source_video")
    if not isinstance(source_video_text, str) or not source_video_text:
        raise EvaluationError("results source_video is required")
    source_video = Path(source_video_text).expanduser()
    try:
        resolved_video = source_video.resolve(strict=True)
        beside_ground_truth = os.path.samefile(resolved_video.parent, ground_truth_path.resolve().parent)
    except OSError as error:
        raise EvaluationError(f"cannot resolve source video identity: {error}") from error
    if not beside_ground_truth:
        raise EvaluationError("ground truth JSON must be beside the source video")
    expected_name = unicodedata.normalize("NFC", identity["source_video_filename"])
    actual_name = unicodedata.normalize("NFC", resolved_video.name)
    if actual_name != expected_name:
        raise EvaluationError("ground truth source filename does not match results source_video")

    results_sha256 = payload.get("source_video_sha256")
    if results_sha256 != identity["source_video_sha256"]:
        raise EvaluationError("results and ground truth source SHA-256 disagree")
    actual_sha256 = sha256_file(resolved_video)
    if actual_sha256 != identity["source_video_sha256"]:
        raise EvaluationError("source video file SHA-256 does not match results and ground truth")
    source_fps = positive_number(payload.get("source_fps"), "results.source_fps")
    if not math.isclose(source_fps, identity["source_fps"], rel_tol=1e-6, abs_tol=1e-6):
        raise EvaluationError("results source FPS does not match ground truth")
    if payload.get("total_frames") != identity["total_frames"]:
        raise EvaluationError("results total_frames does not match ground truth")

    runs = payload.get("runs")
    if not isinstance(runs, list):
        raise EvaluationError("results.runs must be an array")
    detected_by_level: dict[int, list[int]] = {}
    for index, run in enumerate(runs):
        if not isinstance(run, dict):
            raise EvaluationError(f"runs[{index}] must be an object")
        level = run.get("level")
        if not is_integer(level) or level not in LEVELS:
            raise EvaluationError(f"runs[{index}].level must be -10...+10")
        if level in detected_by_level:
            raise EvaluationError(f"duplicate result level: {level:+d}")
        detected = run.get("detected_frames")
        if not isinstance(detected, list) or not all(
            is_integer(frame) and 0 <= frame < identity["total_frames"] for frame in detected
        ):
            raise EvaluationError(f"runs[{index}].detected_frames must be source frames")
        if detected != sorted(detected):
            raise EvaluationError(f"runs[{index}].detected_frames must be sorted")
        if len(detected) != len(set(detected)):
            raise EvaluationError(f"runs[{index}].detected_frames must be unique")
        boundaries = run.get("boundaries")
        if boundaries is not None:
            if not isinstance(boundaries, list) or not all(isinstance(row, dict) for row in boundaries):
                raise EvaluationError(f"runs[{index}].boundaries must be an object array")
            if [row.get("frame") for row in boundaries] != detected:
                raise EvaluationError(f"runs[{index}] boundaries and detected_frames disagree")
        detected_by_level[level] = detected

    missing = [level for level in LEVELS if level not in detected_by_level]
    if missing:
        raise EvaluationError(
            "results are missing levels: " + ", ".join(f"{level:+d}" for level in missing)
        )
    for lower, upper in zip(LEVELS, LEVELS[1:]):
        removed = sorted(set(detected_by_level[lower]) - set(detected_by_level[upper]))
        if removed:
            raise EvaluationError(
                f"cumulative violation from {lower:+d} to {upper:+d}; removed frames: {removed}"
            )
    return detected_by_level, resolved_video


def match_frames(expected: list[int], detected: list[int], tolerance: int) -> dict[str, Any]:
    pairs = sorted(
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
    for error, expected_index, detected_index in pairs:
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
        "missed_frames": [
            frame for index, frame in enumerate(expected) if index not in used_expected
        ],
        "false_frames": [
            frame for index, frame in enumerate(detected) if index not in used_detected
        ],
    }


def ratio(numerator: int, denominator: int) -> float:
    return numerator / denominator if denominator else 0.0


def evaluate(
    ground_truth: dict[str, Any],
    results: dict[str, Any],
    *,
    ground_truth_path: Path,
    tolerance_frames: int | None = None,
) -> dict[str, Any]:
    identity = validate_ground_truth(ground_truth)
    tolerance = identity["tolerance_frames"] if tolerance_frames is None else tolerance_frames
    if not is_integer(tolerance) or tolerance < 0:
        raise EvaluationError("tolerance_frames must be a non-negative integer")
    detected_by_level, source_video = validate_results(
        results,
        identity=identity,
        ground_truth_path=ground_truth_path,
    )
    expected = identity["boundary_frames"]
    levels: list[dict[str, Any]] = []
    for level in LEVELS:
        detected = detected_by_level[level]
        matching = match_frames(expected, detected, tolerance)
        true_positive = len(matching["matches"])
        false_positive = len(matching["false_frames"])
        false_negative = len(matching["missed_frames"])
        precision = ratio(true_positive, true_positive + false_positive)
        recall = ratio(true_positive, true_positive + false_negative)
        f1 = ratio(2 * true_positive, 2 * true_positive + false_positive + false_negative)
        levels.append(
            {
                "level": level,
                "ground_truth_count": len(expected),
                "detected_count": len(detected),
                "true_positive": true_positive,
                "false_positive": false_positive,
                "false_negative": false_negative,
                "precision": precision,
                "recall": recall,
                "f1": f1,
                "detected_frames": detected,
                "matches": matching["matches"],
                "false_frames": matching["false_frames"],
                "missed_frames": matching["missed_frames"],
            }
        )

    best_score = max(row["f1"] for row in levels)
    best_rows = [row for row in levels if math.isclose(row["f1"], best_score)]
    full_recall = next((row for row in levels if row["recall"] == 1.0), None)
    plus_ten = levels[-1]
    plus_ten_exact = (
        plus_ten["true_positive"] == len(expected)
        and plus_ten["false_positive"] == 0
        and plus_ten["false_negative"] == 0
    )
    return {
        "schema": EVALUATION_SCHEMA,
        "status": "passed" if plus_ten_exact else "failed",
        "inputs": {
            "ground_truth_schema": ground_truth["schema"],
            "results_schema": results["schema"],
            "source_video": str(source_video),
            "source_video_sha256": identity["source_video_sha256"],
            "source_fps": identity["source_fps"],
            "total_frames": identity["total_frames"],
            "ground_truth_frames": expected,
        },
        "settings": {"tolerance_frames": tolerance},
        "summary": {
            "ground_truth_count": len(expected),
            "best_f1": {
                "score": best_score,
                "levels": [row["level"] for row in best_rows],
                "first_level": best_rows[0]["level"],
            },
            "first_full_recall": None
            if full_recall is None
            else {
                "level": full_recall["level"],
                "precision": full_recall["precision"],
                "f1": full_recall["f1"],
                "false_positive": full_recall["false_positive"],
                "false_frames": full_recall["false_frames"],
            },
            "plus_10": {
                key: plus_ten[key]
                for key in (
                    "detected_count",
                    "true_positive",
                    "false_positive",
                    "false_negative",
                    "precision",
                    "recall",
                    "f1",
                    "false_frames",
                    "missed_frames",
                )
            },
            "plus_10_exact_pass": plus_ten_exact,
        },
        "levels": levels,
    }


def csv_fields() -> tuple[str, ...]:
    return (
        "level",
        "ground_truth_count",
        "detected_count",
        "true_positive",
        "false_positive",
        "false_negative",
        "precision",
        "recall",
        "f1",
        "false_frames",
        "missed_frames",
    )


def write_reports(output_dir: Path, evaluation: dict[str, Any]) -> dict[str, Path]:
    output_dir = output_dir.resolve()
    output_dir.parent.mkdir(parents=True, exist_ok=True)
    if output_dir.exists():
        raise FileExistsError(f"report set already exists: {output_dir}")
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
                csv_row = {field: row[field] for field in writer.fieldnames}
                csv_row["precision"] = f"{row['precision']:.9f}"
                csv_row["recall"] = f"{row['recall']:.9f}"
                csv_row["f1"] = f"{row['f1']:.9f}"
                csv_row["false_frames"] = ";".join(map(str, row["false_frames"]))
                csv_row["missed_frames"] = ";".join(map(str, row["missed_frames"]))
                writer.writerow(csv_row)
        os.rename(staging, output_dir)
    finally:
        if staging.exists():
            shutil.rmtree(staging, ignore_errors=True)
    return {
        "json": output_dir / JSON_REPORT,
        "csv": output_dir / CSV_REPORT,
    }


def parse_args(argv: list[str] | None = None) -> argparse.Namespace:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("results", type=Path)
    parser.add_argument("ground_truth", type=Path)
    parser.add_argument("--output-dir", type=Path)
    parser.add_argument("--tolerance-frames", type=int)
    return parser.parse_args(argv)


def main(argv: list[str] | None = None) -> int:
    args = parse_args(argv)
    output_dir = args.output_dir or args.results.parent / "real-cut-evaluation"
    try:
        evaluation = evaluate(
            load_json(args.ground_truth),
            load_json(args.results),
            ground_truth_path=args.ground_truth,
            tolerance_frames=args.tolerance_frames,
        )
        outputs = write_reports(output_dir, evaluation)
    except (EvaluationError, OSError) as error:
        print(f"error: {error}", file=sys.stderr)
        return 2
    print(
        json.dumps(
            {
                "status": evaluation["status"],
                **{key: str(path) for key, path in outputs.items()},
            },
            indent=2,
        )
    )
    return 0 if evaluation["summary"]["plus_10_exact_pass"] else 1


if __name__ == "__main__":
    raise SystemExit(main())
