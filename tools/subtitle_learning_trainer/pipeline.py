"""Deterministic, network-free subtitle-learning training pipeline.

This module deliberately separates the three releasable artifact families:

* ``style_policy.json`` is a robust statistical subtitle-style fit.
* ``boundary_timing.json`` is a small supervised timing proposal model trained
  from JSONL feature rows.
* ``llm_adapter/`` is an actual MLX LoRA adapter imported from, or trained by,
  the local ``mlx_lm.lora`` command.

The iPad never runs this module. It consumes only the final manifest and an
admitted compatible artifact. No function in this file contacts a server.
"""

from __future__ import annotations

import base64
import hashlib
import hmac
import json
import math
import os
import shutil
import subprocess
import sys
import tempfile
import unicodedata
import time
import uuid
import zipfile
from pathlib import Path
from typing import Any, Iterable, Sequence

from .catalog import DEFAULT_MODEL_ID, ModelSpec, model_spec


DATASET_SCHEMA = "taption.subtitle_learning_trainer.dataset.v1"
IOS_DATASET_SCHEMA = "taption.subtitle_learning_dataset.v1"
STYLE_SCHEMA = "taption.subtitle_learning_style_policy.v1"
BOUNDARY_SCHEMA = "taption.subtitle_learning_boundary_timing.v1"
ADAPTER_SCHEMA = "taption.subtitle_learning_llm_adapter.v1"
MANIFEST_SCHEMA = "taption.subtitle_learning_artifact_manifest.v1"
IOS_ARTIFACT_SCHEMA = "taption.subtitle_learning_artifact.v1"
TRAINER_VERSION = "0.1.0"
DEFAULT_FEATURE_NAMES = (
    "vad_gap_seconds",
    "left_duration_seconds",
    "right_duration_seconds",
    "left_character_count",
    "right_character_count",
    "left_characters_per_second",
    "right_characters_per_second",
    "left_ends_question",
    "left_ends_exclamation",
    "right_starts_dialogue_marker",
)


class TrainerError(RuntimeError):
    """A user-correctable dataset, model, or artifact-contract failure."""


def _canonical_json(value: Any) -> bytes:
    return json.dumps(
        value,
        ensure_ascii=False,
        sort_keys=True,
        separators=(",", ":"),
    ).encode("utf-8")


def _sha256_bytes(value: bytes) -> str:
    return hashlib.sha256(value).hexdigest()


def _sha256_file(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as handle:
        for chunk in iter(lambda: handle.read(1024 * 1024), b""):
            digest.update(chunk)
    return digest.hexdigest()


def _write_bytes(path: Path, value: bytes) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.NamedTemporaryFile(
        mode="wb",
        dir=path.parent,
        prefix=f".{path.name}.",
        delete=False,
    ) as handle:
        temporary = Path(handle.name)
        handle.write(value)
        handle.flush()
        os.fsync(handle.fileno())
    os.replace(temporary, path)


def _write_json(path: Path, value: Any) -> None:
    _write_bytes(path, _canonical_json(value) + b"\n")


def _read_json(path: Path) -> Any:
    try:
        return json.loads(path.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError) as exc:
        raise TrainerError(f"cannot read JSON: {path}: {exc}") from exc


def _read_jsonl(path: Path) -> list[dict[str, Any]]:
    rows: list[dict[str, Any]] = []
    try:
        lines = path.read_text(encoding="utf-8").splitlines()
    except OSError as exc:
        raise TrainerError(f"cannot read JSONL: {path}: {exc}") from exc
    for line_number, line in enumerate(lines, 1):
        if not line.strip():
            continue
        try:
            value = json.loads(line)
        except json.JSONDecodeError as exc:
            raise TrainerError(f"invalid JSONL at {path}:{line_number}: {exc}") from exc
        if not isinstance(value, dict):
            raise TrainerError(f"JSONL row {path}:{line_number} is not an object")
        rows.append(value)
    return rows


def _read_ios_dataset_manifest(path: Path, language: str) -> tuple[list[dict[str, Any]], dict[str, Any]]:
    """Convert the iPad's exported manifest into trainer JSONL rows.

    The app deliberately exports metadata plus frame ranges rather than media.
    The Mac trainer can therefore consume the export without importing the
    user's video or subtitle file.  Timing supervision is retained when the
    manifest supplies it, but is never invented from a frame midpoint.
    """
    manifest = _read_json(path)
    if manifest.get("schemaVersion") != IOS_DATASET_SCHEMA:
        raise TrainerError(f"unsupported JSON dataset schema: {path}")
    manifest_language = str(manifest.get("language") or "").strip().lower()
    if manifest_language != language:
        raise TrainerError(
            f"language mismatch: expected {language}, got {manifest_language or 'missing'}"
        )
    dataset_id = str(manifest.get("datasetID") or "").strip()
    try:
        uuid.UUID(dataset_id)
    except (ValueError, AttributeError):
        raise TrainerError("iPad dataset manifest has an invalid datasetID")
    source_revision = manifest.get("sourceRevision")
    if not isinstance(source_revision, int) or source_revision < 0:
        raise TrainerError("iPad dataset manifest has an invalid sourceRevision")
    examples = manifest.get("examples")
    if not isinstance(examples, list) or not examples:
        raise TrainerError("iPad dataset manifest has no examples")
    fps_value = manifest.get("mediaFPS")
    fps = _finite_number(fps_value, "mediaFPS") if fps_value is not None else 1.0
    if fps <= 0:
        raise TrainerError("iPad dataset manifest mediaFPS must be positive")
    manifest_digest = str(manifest.get("manifestDigest") or "").lower()
    if len(manifest_digest) != 64 or any(
        character not in "0123456789abcdef" for character in manifest_digest
    ):
        raise TrainerError("iPad dataset manifest has an invalid manifestDigest")
    timebase = manifest.get("timebase") or {"numerator": 1, "denominator": 1}
    if not isinstance(timebase, dict):
        raise TrainerError("iPad dataset manifest has invalid timebase metadata")
    canonical_examples: list[dict[str, Any]] = []
    rows: list[dict[str, Any]] = []
    for index, example in enumerate(examples, 1):
        if not isinstance(example, dict):
            raise TrainerError(f"iPad dataset example {index} is not an object")
        source_id = str(example.get("sourceID") or "").strip()
        raw_text = example.get("rawText")
        target_text = example.get("targetText")
        if not source_id or not isinstance(raw_text, str) or not isinstance(target_text, str):
            raise TrainerError(f"iPad dataset example {index} is incomplete")
        try:
            start_frame = int(example["startFrame"])
            end_frame = int(example["endFrame"])
        except (KeyError, TypeError, ValueError) as exc:
            raise TrainerError(f"iPad dataset example {index} has invalid frame range") from exc
        if start_frame < 0 or end_frame <= start_frame:
            raise TrainerError(f"iPad dataset example {index} has invalid frame range")
        ground_truth = str(example.get("groundTruth") or "reviewed").lower()
        split = str(example.get("split") or "train").lower()
        canonical_examples.append(
            {
                "id": str(example.get("id") or ""),
                "sourceID": source_id,
                "rawText": raw_text,
                "targetText": target_text,
                "startFrame": start_frame,
                "endFrame": end_frame,
                "groundTruth": ground_truth,
                "split": split,
            }
        )
        rows.append(
            {
                "source_id": source_id,
                "language": language,
                "raw_text": raw_text,
                "text": target_text,
                "start": start_frame / fps,
                "end": end_frame / fps,
                "fps": fps,
                "human_reviewed": ground_truth == "reviewed" and split != "rejected",
                "split": split,
            }
        )
    canonical_payload = {
        "schemaVersion": IOS_DATASET_SCHEMA,
        "datasetID": dataset_id,
        "language": language,
        "sourceRevision": source_revision,
        "examples": canonical_examples,
        "sourceKind": str(manifest.get("sourceKind") or "currentProject"),
        "mediaFPS": fps,
        "timebase": {
            "numerator": int(timebase.get("numerator", 1)),
            "denominator": int(timebase.get("denominator", 1)),
        },
        "rejectedExampleCount": max(0, int(manifest.get("rejectedExampleCount") or 0)),
    }
    digest_candidates = {_sha256_bytes(_canonical_json(canonical_payload))}
    # Foundation JSONEncoder may omit a trailing .0 for an integral Double.
    if isinstance(canonical_payload["mediaFPS"], float) and canonical_payload["mediaFPS"].is_integer():
        integral_payload = {**canonical_payload, "mediaFPS": int(canonical_payload["mediaFPS"])}
        digest_candidates.add(_sha256_bytes(_canonical_json(integral_payload)))
    if manifest_digest not in digest_candidates:
        raise TrainerError("iPad dataset manifest digest mismatch")
    return rows, {
        "dataset_id": dataset_id,
        "source_revision": source_revision,
        "source_kind": manifest.get("sourceKind", "currentProject"),
        "input_schema": IOS_DATASET_SCHEMA,
    }


def _read_dataset_input(path: Path, language: str) -> tuple[list[dict[str, Any]], dict[str, Any]]:
    if path.suffix.lower() == ".json":
        return _read_ios_dataset_manifest(path, language)
    return _read_jsonl(path), {
        "dataset_id": str(uuid.uuid4()),
        "source_revision": 0,
        "source_kind": "external_jsonl",
        "input_schema": DATASET_SCHEMA,
    }


def _write_jsonl(path: Path, rows: Iterable[dict[str, Any]]) -> None:
    payload = b"".join(_canonical_json(row) + b"\n" for row in rows)
    _write_bytes(path, payload)


def _finite_number(value: Any, field: str) -> float:
    try:
        number = float(value)
    except (TypeError, ValueError) as exc:
        raise TrainerError(f"{field} must be numeric") from exc
    if not math.isfinite(number):
        raise TrainerError(f"{field} must be finite")
    return number


def _compact_chars(text: str) -> int:
    normalized = unicodedata.normalize("NFC", str(text or ""))
    count = 0
    regional_indicator_run = 0
    join_next = False
    has_cluster = False
    for character in normalized:
        codepoint = ord(character)
        if character.isspace():
            regional_indicator_run = 0
            join_next = False
            has_cluster = False
            continue
        if character == "\u200d":
            join_next = has_cluster
            regional_indicator_run = 0
            continue
        category = unicodedata.category(character)
        is_extension = (
            category in {"Mn", "Mc", "Me"}
            or 0xFE00 <= codepoint <= 0xFE0F
            or 0xE0100 <= codepoint <= 0xE01EF
            or 0x1F3FB <= codepoint <= 0x1F3FF
        )
        if is_extension and has_cluster:
            continue
        if 0x1F1E6 <= codepoint <= 0x1F1FF:
            if regional_indicator_run % 2 == 0:
                count += 1
            regional_indicator_run += 1
            join_next = False
            has_cluster = True
            continue
        regional_indicator_run = 0
        if not join_next:
            count += 1
        join_next = False
        has_cluster = True
    return count


def _quantile(values: Sequence[float], ratio: float) -> float:
    if not values:
        raise TrainerError("cannot fit an empty sample set")
    ordered = sorted(values)
    index = int(round((len(ordered) - 1) * min(1.0, max(0.0, ratio))))
    return ordered[index]


def _source_id(row: dict[str, Any]) -> str:
    for key in ("source_id", "media_id", "project_id", "media_path"):
        value = str(row.get(key) or "").strip()
        if value:
            return value
    return ""


def _language(row: dict[str, Any]) -> str:
    return str(row.get("language") or row.get("language_tag") or "").strip().lower()


def _text(row: dict[str, Any]) -> str:
    for key in ("target_text", "subtitle_text", "text"):
        value = row.get(key)
        if isinstance(value, str):
            return value
    return ""


def _human_reviewed(row: dict[str, Any]) -> bool:
    value = row.get("human_reviewed", row.get("ground_truth", False))
    return value is True or str(value).strip().lower() in {"1", "true", "yes"}


def _boundary_features(row: dict[str, Any]) -> dict[str, float]:
    candidate = row.get("boundary_features", row.get("features", {}))
    if not isinstance(candidate, dict):
        return {}
    result: dict[str, float] = {}
    for key, value in candidate.items():
        try:
            number = float(value)
        except (TypeError, ValueError):
            continue
        if math.isfinite(number):
            result[str(key)] = number
    return result


def _target_ratio(row: dict[str, Any]) -> float | None:
    for key in ("target_ratio", "boundary_ratio"):
        if key in row:
            value = _finite_number(row[key], key)
            if 0 <= value <= 1:
                return value
            raise TrainerError(f"{key} must be between 0 and 1")
    if all(key in row for key in ("target_frame", "left_end_frame", "right_start_frame")):
        left = int(row["left_end_frame"])
        right = int(row["right_start_frame"])
        if right <= left:
            raise TrainerError("right_start_frame must be after left_end_frame")
        target = int(row["target_frame"])
        return min(1.0, max(0.0, (target - left) / (right - left)))
    return None


def _validate_source_media(row: dict[str, Any]) -> None:
    media_path = str(row.get("media_path") or "").strip()
    if media_path and not Path(media_path).is_file():
        raise TrainerError(f"media_path is unreadable: {media_path}")


def _normalize_row(row: dict[str, Any], language: str) -> dict[str, Any]:
    source = _source_id(row)
    if not source:
        raise TrainerError("source_id/media_id/project_id/media_path is required")
    row_language = _language(row)
    if row_language and row_language != language:
        raise TrainerError(f"language mismatch: expected {language}, got {row_language}")
    text = _text(row)
    if not text.strip():
        raise TrainerError("subtitle text is empty")
    start = _finite_number(row.get("start", row.get("start_sec")), "start")
    end = _finite_number(row.get("end", row.get("end_sec")), "end")
    if start < 0 or end <= start:
        raise TrainerError("subtitle start/end range is invalid")
    fps_value = row.get("fps", row.get("media_fps"))
    fps = _finite_number(fps_value, "fps") if fps_value is not None else None
    if fps is not None and fps <= 0:
        raise TrainerError("fps must be positive")
    _validate_source_media(row)

    result: dict[str, Any] = {
        "source_id": source,
        "language": language,
        "text": text,
        "start": start,
        "end": end,
        "human_reviewed": _human_reviewed(row),
    }
    if fps is not None:
        result["fps"] = fps
    for key in ("target_frame", "left_end_frame", "right_start_frame"):
        if key in row:
            try:
                result[key] = int(row[key])
            except (TypeError, ValueError) as exc:
                raise TrainerError(f"{key} must be an integer") from exc
    features = _boundary_features(row)
    if features:
        result["boundary_features"] = dict(sorted(features.items()))
    ratio = _target_ratio(row)
    if ratio is not None:
        result["target_ratio"] = ratio
    raw_text = row.get("raw_text", row.get("source_text"))
    if isinstance(raw_text, str) and raw_text.strip():
        result["raw_text"] = raw_text
    return result


def _assign_splits(rows: list[dict[str, Any]]) -> None:
    sources = sorted({row["source_id"] for row in rows})
    if len(sources) < 3:
        raise TrainerError(
            "at least three distinct source_id values are required for a "
            "media-disjoint train/validation/test split"
        )
    assignments = {source: "train" for source in sources}
    assignments[sources[0]] = "test"
    assignments[sources[1]] = "validation"
    for row in rows:
        row["split"] = assignments[row["source_id"]]


def _split_rows(prepared_dir: Path) -> list[dict[str, Any]]:
    rows = _read_jsonl(prepared_dir / "dataset.jsonl")
    if not rows:
        raise TrainerError("prepared dataset is empty")
    return rows


def prepare_dataset(
    input_path: Path,
    output_dir: Path,
    language: str,
    model_id: str = DEFAULT_MODEL_ID,
) -> dict[str, Any]:
    """Validate and split JSONL by source media/project, without network I/O."""

    language = language.strip().lower()
    if not language:
        raise TrainerError("language is required")
    try:
        spec = model_spec(model_id)
    except ValueError as exc:
        raise TrainerError(str(exc)) from exc

    input_rows, input_metadata = _read_dataset_input(input_path, language)
    accepted: list[dict[str, Any]] = []
    rejected: list[dict[str, Any]] = []
    seen: set[tuple[str, float, float, str]] = set()
    last_cue_by_source: dict[str, tuple[float, float]] = {}
    fps_by_source: dict[str, float] = {}
    for index, row in enumerate(input_rows, 1):
        try:
            normalized = _normalize_row(row, language)
            if not normalized["human_reviewed"]:
                rejected.append({"line": index, "reason": "weak_ground_truth"})
                continue
            previous_cue = last_cue_by_source.get(normalized["source_id"])
            current_cue = (normalized["start"], normalized["end"])
            if previous_cue is not None and current_cue < previous_cue:
                rejected.append({"line": index, "reason": "cue_order_not_monotonic"})
                continue
            last_cue_by_source[normalized["source_id"]] = current_cue
            if "fps" in normalized:
                source_fps = fps_by_source.setdefault(normalized["source_id"], normalized["fps"])
                if abs(source_fps - normalized["fps"]) > 1e-9:
                    raise TrainerError(
                        f"mixed FPS within source {normalized['source_id']}: "
                        f"{source_fps} and {normalized['fps']}"
                    )
            key = (
                normalized["source_id"],
                normalized["start"],
                normalized["end"],
                normalized["text"],
            )
            if key in seen:
                rejected.append({"line": index, "reason": "duplicate_source_cue"})
                continue
            seen.add(key)
            accepted.append(normalized)
        except TrainerError as exc:
            if str(exc).startswith("mixed FPS within source"):
                raise
            rejected.append({"line": index, "reason": str(exc)})

    if not accepted:
        raise TrainerError("no eligible human-reviewed rows remain after validation")
    accepted.sort(key=lambda row: (row["source_id"], row["start"], row["end"], row["text"]))
    _assign_splits(accepted)

    output_dir.mkdir(parents=True, exist_ok=True)
    _write_jsonl(output_dir / "dataset.jsonl", accepted)
    _write_jsonl(output_dir / "rejected.jsonl", rejected)
    llm_rows: dict[str, list[dict[str, Any]]] = {"train": [], "validation": [], "test": []}
    for row in accepted:
        raw_text = row.get("raw_text")
        if isinstance(raw_text, str) and raw_text.strip():
            llm_rows[row["split"]].append(
                {
                    "messages": [
                        {"role": "user", "content": raw_text},
                        {"role": "assistant", "content": row["text"]},
                    ]
                }
            )
    for split, name in (("train", "train"), ("validation", "valid"), ("test", "test")):
        _write_jsonl(output_dir / "llm" / f"{name}.jsonl", llm_rows[split])

    counts = {
        split: sum(1 for row in accepted if row["split"] == split)
        for split in ("train", "validation", "test")
    }
    source_counts = {
        split: len({row["source_id"] for row in accepted if row["split"] == split})
        for split in ("train", "validation", "test")
    }
    metadata = {
        "schema": DATASET_SCHEMA,
        "trainer_version": TRAINER_VERSION,
        "language": language,
        "model": {
            "id": spec.id,
            "repository": spec.repository,
            "revision": spec.revision,
            "model_license": spec.model_license,
        },
        "sample_count": len(accepted),
        "rejected_count": len(rejected),
        "split_sample_count": counts,
        "split_source_count": source_counts,
        "source_ids": sorted({row["source_id"] for row in accepted}),
        "dataset_id": input_metadata["dataset_id"],
        "source_revision": input_metadata["source_revision"],
        "source_kind": input_metadata["source_kind"],
        "input_schema": input_metadata["input_schema"],
        "external_transfer": False,
        "network_access": False,
    }
    _write_json(output_dir / "dataset_manifest.json", metadata)
    return metadata


def fit_style_policy(
    rows: Sequence[dict[str, Any]],
    minimum_samples: int = 20,
    validation_threshold: float = 0.85,
) -> dict[str, Any]:
    train = [row for row in rows if row.get("split") == "train"]
    test = [row for row in rows if row.get("split") == "test"]
    usable = [row for row in train if str(row.get("text", "")).strip() and row["end"] > row["start"]]
    if len(usable) < minimum_samples:
        raise TrainerError(f"style policy needs {minimum_samples} training rows; got {len(usable)}")
    chars = [float(_compact_chars(row["text"])) for row in usable]
    durations = [float(row["end"] - row["start"]) for row in usable]
    cps = [chars[index] / durations[index] for index in range(len(usable))]
    minimum_duration = max(0.3, _quantile(durations, 0.05))
    policy = {
        "target_compact_chars_min": int(_quantile(chars, 0.25)),
        "target_compact_chars_max": int(_quantile(chars, 0.75)),
        "hard_max_compact_chars": min(60, int(max(_quantile(chars, 0.95), _quantile(chars, 0.75) + 2))),
        "min_duration_sec": round(minimum_duration, 2),
        "hard_max_duration_sec": round(
            min(10.0, max(minimum_duration + 0.1, _quantile(durations, 0.90))),
            2,
        ),
        "max_cps": round(min(25.0, max(5.0, _quantile(cps, 0.90))), 2),
        "max_display_lines": max(1, round(_quantile([float(max(1, row["text"].count("\n") + 1)) for row in usable], 0.5))),
        "orphan_line_max_chars": 4,
        "word_gap_break_sec": 0.65,
        "sample_count": len(usable),
    }
    covered = 0
    for row in test:
        count = _compact_chars(row["text"])
        duration = row["end"] - row["start"]
        row_cps = count / duration if duration > 0 else 0
        if (
            policy["target_compact_chars_min"] <= count <= policy["hard_max_compact_chars"]
            and duration >= policy["min_duration_sec"]
            and duration <= policy["hard_max_duration_sec"]
            and row_cps <= policy["max_cps"]
        ):
            covered += 1
    coverage = covered / len(test) if test else 0.0
    return {
        "schema": STYLE_SCHEMA,
        "artifact_type": "subtitle_style_policy",
        "language": rows[0]["language"],
        "version": "1.0.0",
        "source_media_ids": sorted({row["source_id"] for row in usable}),
        "fit": policy,
        "validation": {
            "test_sample_count": len(test),
            "covered_count": covered,
            "coverage": coverage,
            "threshold": validation_threshold,
            "promotion_eligible": bool(test) and coverage >= validation_threshold,
        },
        "training": {
            "split": "source_media_disjoint",
            "external_transfer": False,
        },
    }


def _solve_linear_system(matrix: list[list[float]], values: list[float]) -> list[float]:
    size = len(values)
    augmented = [matrix[index][:] + [values[index]] for index in range(size)]
    for column in range(size):
        pivot = max(range(column, size), key=lambda row: abs(augmented[row][column]))
        if abs(augmented[pivot][column]) < 1e-12:
            raise TrainerError("boundary feature matrix is singular; add varied examples")
        augmented[column], augmented[pivot] = augmented[pivot], augmented[column]
        divisor = augmented[column][column]
        augmented[column] = [value / divisor for value in augmented[column]]
        for row in range(size):
            if row == column:
                continue
            factor = augmented[row][column]
            if factor:
                augmented[row] = [
                    augmented[row][index] - factor * augmented[column][index]
                    for index in range(size + 1)
                ]
    return [augmented[index][-1] for index in range(size)]


def _boundary_prediction(model: dict[str, Any], features: dict[str, float]) -> float:
    names = model["feature_names"]
    normalized = []
    for index, name in enumerate(names):
        value = float(features.get(name, 0.0))
        normalized.append((value - model["normalization"]["mean"][index]) / model["normalization"]["scale"][index])
    prediction = model["weights"][0]
    prediction += sum(weight * value for weight, value in zip(model["weights"][1:], normalized))
    return min(1.0, max(0.0, prediction))


def _boundary_metrics(model: dict[str, Any], rows: Sequence[dict[str, Any]]) -> dict[str, Any]:
    errors = [abs(_boundary_prediction(model, row.get("boundary_features", {})) - row["target_ratio"]) for row in rows]
    frame_errors: list[float] = []
    for row in rows:
        if "fps" in row and "left_end_frame" in row and "right_start_frame" in row:
            gap = int(row["right_start_frame"]) - int(row["left_end_frame"])
            frame_errors.append(abs(_boundary_prediction(model, row.get("boundary_features", {})) * gap - row["target_ratio"] * gap))
    baseline_errors = [abs(0.5 - row["target_ratio"]) for row in rows]
    return {
        "sample_count": len(rows),
        "mae_ratio": sum(errors) / len(errors) if errors else None,
        "baseline_mae_ratio": sum(baseline_errors) / len(baseline_errors) if baseline_errors else None,
        "mae_frames": sum(frame_errors) / len(frame_errors) if frame_errors else None,
    }


def fit_boundary_timing(
    rows: Sequence[dict[str, Any]],
    minimum_samples: int = 3,
    ridge: float = 1e-6,
) -> dict[str, Any]:
    train = [row for row in rows if row.get("split") == "train" and row.get("boundary_features") and "target_ratio" in row]
    test = [row for row in rows if row.get("split") == "test" and row.get("boundary_features") and "target_ratio" in row]
    if len(train) < minimum_samples:
        raise TrainerError(f"boundary/timing model needs {minimum_samples} training rows; got {len(train)}")
    feature_names = sorted({name for row in train for name in row["boundary_features"]})
    if not feature_names:
        raise TrainerError("boundary/timing rows contain no numeric features")
    vectors = [[float(row["boundary_features"].get(name, 0.0)) for name in feature_names] for row in train]
    targets = [float(row["target_ratio"]) for row in train]
    means = [sum(vector[index] for vector in vectors) / len(vectors) for index in range(len(feature_names))]
    scales = []
    for index in range(len(feature_names)):
        variance = sum((vector[index] - means[index]) ** 2 for vector in vectors) / len(vectors)
        scales.append(math.sqrt(variance) if variance > 1e-12 else 1.0)
    normalized = [[(vector[index] - means[index]) / scales[index] for index in range(len(feature_names))] for vector in vectors]
    dimension = len(feature_names) + 1
    matrix = [[0.0 for _ in range(dimension)] for _ in range(dimension)]
    rhs = [0.0 for _ in range(dimension)]
    for vector, target in zip(normalized, targets):
        augmented = [1.0] + vector
        for row_index in range(dimension):
            rhs[row_index] += augmented[row_index] * target
            for column_index in range(dimension):
                matrix[row_index][column_index] += augmented[row_index] * augmented[column_index]
    for index in range(1, dimension):
        matrix[index][index] += ridge
    weights = _solve_linear_system(matrix, rhs)
    model = {
        "schema": BOUNDARY_SCHEMA,
        "artifact_type": "boundary_timing_model",
        "model_type": "normalized_ridge_linear_v1",
        "language": rows[0]["language"],
        "version": "1.0.0",
        "feature_names": feature_names,
        "normalization": {"mean": means, "scale": scales},
        "weights": weights,
        "source_media_ids": sorted({row["source_id"] for row in train}),
        "training": {"sample_count": len(train), "split": "source_media_disjoint", "ridge": ridge},
    }
    validation = _boundary_metrics(model, test)
    model["validation"] = {
        **validation,
        "promotion_eligible": bool(test)
        and validation["mae_ratio"] is not None
        and validation["baseline_mae_ratio"] is not None
        and validation["mae_ratio"] <= validation["baseline_mae_ratio"],
    }
    return model


def _load_model_provenance(model_dir: Path, spec: ModelSpec) -> dict[str, Any]:
    if not model_dir.is_dir():
        raise TrainerError(f"local model directory does not exist: {model_dir}")
    path = model_dir / "model_provenance.json"
    if not path.is_file():
        raise TrainerError(f"local model is missing provenance receipt: {path}")
    provenance = _read_json(path)
    required = {
        "model_id": spec.id,
        "repository": spec.repository,
        "revision": spec.revision,
        "model_license": spec.model_license,
        "code_license": spec.code_license,
    }
    for key, expected in required.items():
        if provenance.get(key) != expected:
            raise TrainerError(f"model provenance mismatch for {key}: expected {expected!r}")
    return provenance


def _adapter_files(adapter_dir: Path) -> list[Path]:
    if not adapter_dir.is_dir():
        raise TrainerError(f"adapter directory does not exist: {adapter_dir}")
    files = sorted(path for path in adapter_dir.rglob("*") if path.is_file())
    if not files:
        raise TrainerError("adapter directory is empty")
    if any(path.is_symlink() for path in files):
        raise TrainerError("MLX adapter must not contain symbolic links")
    if not any(path.suffix == ".safetensors" for path in files):
        raise TrainerError("MLX adapter must contain at least one .safetensors file")
    if not any(path.name in {"adapter_config.json", "config.json"} for path in files):
        raise TrainerError("MLX adapter must contain adapter_config.json or config.json")
    config_path = next(path for path in files if path.name in {"adapter_config.json", "config.json"})
    config = _read_json(config_path)
    if isinstance(config, dict) and "fine_tune_type" in config:
        if str(config["fine_tune_type"]).lower() != "lora":
            raise TrainerError("MLX adapter config is not a LoRA adapter")
    return files


def _copy_adapter(adapter_dir: Path, destination: Path) -> list[Path]:
    files = _adapter_files(adapter_dir)
    copied: list[Path] = []
    for source in files:
        relative = source.relative_to(adapter_dir)
        if ".." in relative.parts:
            raise TrainerError(f"invalid adapter path: {relative}")
        target = destination / relative
        target.parent.mkdir(parents=True, exist_ok=True)
        if source.resolve() != target.resolve():
            shutil.copy2(source, target)
        copied.append(target)
    return copied


def _run_mlx_lora(
    prepared_dir: Path,
    model_dir: Path,
    destination: Path,
    iterations: int,
    batch_size: int,
) -> list[Path]:
    train_data = prepared_dir / "llm" / "train.jsonl"
    if not train_data.is_file() or not train_data.read_text(encoding="utf-8").strip():
        raise TrainerError("at least one raw_text/target pair is required for LLM adapter training")
    destination.mkdir(parents=True, exist_ok=True)
    command = [
        sys.executable,
        "-m",
        "mlx_lm.lora",
        "--model",
        str(model_dir),
        "--train",
        "--data",
        str(prepared_dir / "llm"),
        "--adapter-path",
        str(destination),
        "--iters",
        str(iterations),
        "--batch-size",
        str(batch_size),
    ]
    environment = os.environ.copy()
    environment["HF_HUB_OFFLINE"] = "1"
    environment["TRANSFORMERS_OFFLINE"] = "1"
    environment["HF_DATASETS_OFFLINE"] = "1"
    try:
        subprocess.run(command, check=True, env=environment)
    except FileNotFoundError as exc:
        raise TrainerError("MLX LM is not installed; install it in the Mac trainer environment") from exc
    except subprocess.CalledProcessError as exc:
        raise TrainerError(f"local MLX LoRA training failed with exit code {exc.returncode}") from exc
    return _adapter_files(destination)


def _adapter_descriptor(
    adapter_files: Sequence[Path],
    adapter_root: Path,
    model: ModelSpec,
    provenance: dict[str, Any],
) -> dict[str, Any]:
    return {
        "schema": ADAPTER_SCHEMA,
        "artifact_type": "llm_adapter",
        "adapter_format": "mlx_lora_peft",
        "language": provenance["language"],
        "base_model": {
            "id": model.id,
            "repository": model.repository,
            "upstream_repository": model.upstream_repository,
            "revision": model.revision,
            "model_license": model.model_license,
        },
        "runtime": {
            "name": model.runtime,
            "mlx_swift_version": model.mlx_swift_version,
            "mlx_swift_lm_version": model.mlx_swift_lm_version,
        },
        "training": {
            "environment": "mac_local",
            "network_access": False,
            "source_media_ids": provenance.get(
                "source_media_ids", provenance.get("source_ids", [])
            ),
            "split": "source_media_disjoint",
        },
        "files": [
            {
                "path": str(path.relative_to(adapter_root)),
                "size": path.stat().st_size,
                "sha256": _sha256_file(path),
            }
            for path in sorted(adapter_files)
        ],
    }


def _openssl_sign(payload: bytes, private_key: Path) -> str:
    try:
        result = subprocess.run(
            ["openssl", "dgst", "-sha256", "-sign", str(private_key)],
            input=payload,
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            check=True,
        )
    except (FileNotFoundError, subprocess.CalledProcessError) as exc:
        raise TrainerError(f"unable to sign manifest with openssl: {exc}") from exc
    return base64.b64encode(result.stdout).decode("ascii")


def _hmac_sign(payload: bytes, secret: bytes) -> str:
    return hmac.new(secret, payload, hashlib.sha256).hexdigest()


def build_manifest(
    output_dir: Path,
    language: str,
    model: ModelSpec,
    artifact_paths: dict[str, Path | Sequence[Path]],
    metadata: dict[str, Any],
    signing_key: Path | None = None,
    signing_secret: bytes | None = None,
    allow_unsigned: bool = False,
) -> dict[str, Any]:
    required_roles = {"style_policy", "boundary_timing", "llm_adapter"}
    if set(artifact_paths) != required_roles:
        raise TrainerError(f"manifest must cover exactly {sorted(required_roles)}")
    artifacts = []
    for role, value in sorted(artifact_paths.items()):
        paths = [value] if isinstance(value, Path) else list(value)
        if not paths:
            raise TrainerError(f"artifact has no files: {role}")
        files = []
        for path in sorted(paths):
            if not path.is_file():
                raise TrainerError(f"artifact path is not a file: {path}")
            try:
                relative_path = str(path.relative_to(output_dir))
            except ValueError as exc:
                raise TrainerError(f"artifact is outside output directory: {path}") from exc
            files.append(
                {
                    "path": relative_path,
                    "size": path.stat().st_size,
                    "sha256": _sha256_file(path),
                }
            )
        artifact = {"role": role, "files": files}
        if len(files) == 1:
            artifact.update(files[0])
        artifacts.append(artifact)
    payload = {
        "schema": MANIFEST_SCHEMA,
        "trainer_version": TRAINER_VERSION,
        "language": language,
        "model": {
            "id": model.id,
            "repository": model.repository,
            "revision": model.revision,
            "model_license": model.model_license,
            "code_license": model.code_license,
        },
        "artifacts": artifacts,
        "metadata": metadata,
        "network_access": False,
        "external_transfer": False,
    }
    canonical = _canonical_json(payload)
    digest = _sha256_bytes(canonical)
    if signing_key is not None:
        signature = {
            "algorithm": "openssl-sha256-rsa-or-ecdsa",
            "manifest_sha256": digest,
            "value_base64": _openssl_sign(canonical, signing_key),
        }
    elif signing_secret is not None:
        signature = {
            "algorithm": "hmac-sha256",
            "manifest_sha256": digest,
            "value_hex": _hmac_sign(canonical, signing_secret),
        }
    elif allow_unsigned:
        signature = {
            "algorithm": "none-dev-only",
            "manifest_sha256": digest,
            "value": "",
        }
    else:
        raise TrainerError("a signing key/secret is required; use --allow-unsigned only for local tests")
    manifest = {**payload, "manifest_sha256": digest, "signature": signature}
    path = output_dir / "manifest.json"
    _write_json(path, manifest)
    return manifest


def _verify_signature(
    manifest: dict[str, Any],
    public_key: Path | None,
    signing_secret: bytes | None,
    allow_unsigned: bool,
) -> None:
    signature = manifest.get("signature")
    if not isinstance(signature, dict):
        raise TrainerError("manifest signature is missing")
    payload = {key: value for key, value in manifest.items() if key not in {"manifest_sha256", "signature"}}
    canonical = _canonical_json(payload)
    expected_digest = _sha256_bytes(canonical)
    if manifest.get("manifest_sha256") != expected_digest or signature.get("manifest_sha256") != expected_digest:
        raise TrainerError("manifest SHA-256 does not match canonical payload")
    algorithm = signature.get("algorithm")
    if algorithm == "none-dev-only":
        if not allow_unsigned:
            raise TrainerError("unsigned development manifest; provide a public key or --allow-unsigned")
        return
    if algorithm == "hmac-sha256":
        if signing_secret is None:
            raise TrainerError("HMAC manifest requires the matching signing secret")
        actual = _hmac_sign(canonical, signing_secret)
        if not hmac.compare_digest(actual, str(signature.get("value_hex", ""))):
            raise TrainerError("manifest HMAC signature is invalid")
        return
    if algorithm == "openssl-sha256-rsa-or-ecdsa":
        if public_key is None:
            raise TrainerError("signed manifest requires --public-key for verification")
        try:
            encoded = base64.b64decode(str(signature.get("value_base64", "")), validate=True)
        except (ValueError, base64.binascii.Error) as exc:
            raise TrainerError(f"unable to verify openssl signature: {exc}") from exc
        # openssl's -signature expects a file, not stdin on all macOS builds;
        # use a short-lived file for a portable verification call.
        with tempfile.NamedTemporaryFile() as signature_file:
            signature_file.write(encoded)
            signature_file.flush()
            result = subprocess.run(
                ["openssl", "dgst", "-sha256", "-verify", str(public_key), "-signature", signature_file.name],
                input=canonical,
                stdout=subprocess.PIPE,
                stderr=subprocess.PIPE,
                check=False,
            )
        if result.returncode != 0 or b"Verified OK" not in result.stdout:
            raise TrainerError("manifest OpenSSL signature is invalid")
        return
    raise TrainerError(f"unsupported manifest signature algorithm: {algorithm}")


def verify_manifest(
    manifest_path: Path,
    public_key: Path | None = None,
    signing_secret: bytes | None = None,
    allow_unsigned: bool = False,
) -> dict[str, Any]:
    manifest = _read_json(manifest_path)
    if manifest.get("schema") != MANIFEST_SCHEMA:
        raise TrainerError("unsupported artifact manifest schema")
    _verify_signature(manifest, public_key, signing_secret, allow_unsigned)
    root = manifest_path.parent
    for artifact in manifest.get("artifacts", []):
        files = artifact.get("files")
        if not isinstance(files, list):
            files = [artifact]
        for file_entry in files:
            relative = Path(str(file_entry.get("path", "")))
            if (
                not str(relative)
                or relative.is_absolute()
                or ".." in relative.parts
            ):
                raise TrainerError(f"manifest artifact path escapes its root: {relative}")
            path = (root / relative).resolve()
            try:
                path.relative_to(root.resolve())
            except ValueError as exc:
                raise TrainerError(f"manifest artifact path escapes its root: {relative}") from exc
            if not path.is_file() or path.is_symlink():
                raise TrainerError(f"manifest artifact is missing: {path}")
            actual_size = path.stat().st_size
            if actual_size != file_entry.get("size"):
                raise TrainerError(f"artifact size mismatch: {path}")
            if _sha256_file(path) != file_entry.get("sha256"):
                raise TrainerError(f"artifact SHA-256 mismatch: {path}")
    return {
        "status": "verified",
        "manifest_sha256": manifest["manifest_sha256"],
        "artifact_count": len(manifest.get("artifacts", [])),
        "signature_algorithm": manifest["signature"]["algorithm"],
    }


def _zip_artifact_files(root: Path, paths: Sequence[Path]) -> bytes:
    """Build a reproducible, storage-only payload for a multi-file adapter."""
    with tempfile.NamedTemporaryFile(suffix=".zip") as temporary:
        with zipfile.ZipFile(temporary.name, "w", compression=zipfile.ZIP_STORED) as archive:
            for path in sorted(paths):
                relative = path.relative_to(root)
                info = zipfile.ZipInfo(str(relative))
                info.date_time = (1980, 1, 1, 0, 0, 0)
                info.compress_type = zipfile.ZIP_STORED
                info.external_attr = 0o600 << 16
                archive.writestr(info, path.read_bytes())
        temporary.seek(0)
        return temporary.read()


def package_artifact(
    manifest_path: Path,
    output_path: Path,
    role: str = "llm_adapter",
    public_key: Path | None = None,
    allow_unsigned: bool = False,
) -> dict[str, Any]:
    """Package one verified trainer role into the iPad import envelope.

    Verification happens before packaging, so a failed signature or file hash
    cannot produce an importable payload.  The app's artifact store accepts one
    payload, therefore adapter files are placed in a deterministic ZIP while
    single-file policy roles retain their canonical JSON bytes.
    """
    manifest = _read_json(manifest_path)
    verify_manifest(manifest_path, public_key=public_key, allow_unsigned=allow_unsigned)
    roles = {"style_policy", "boundary_timing", "llm_adapter"}
    if role not in roles:
        raise TrainerError(f"unsupported artifact role: {role}")
    artifact = next((item for item in manifest.get("artifacts", []) if item.get("role") == role), None)
    if not isinstance(artifact, dict):
        raise TrainerError(f"manifest artifact role is missing: {role}")
    file_entries = artifact.get("files")
    if not isinstance(file_entries, list) or not file_entries:
        raise TrainerError(f"manifest artifact role has no files: {role}")
    root = manifest_path.parent
    files: list[Path] = []
    for entry in file_entries:
        relative = Path(str(entry.get("path", "")))
        if not str(relative) or relative.is_absolute() or ".." in relative.parts:
            raise TrainerError(f"manifest artifact path escapes its root: {relative}")
        path = (root / relative).resolve()
        try:
            path.relative_to(root.resolve())
        except ValueError as exc:
            raise TrainerError(f"manifest artifact path escapes its root: {relative}") from exc
        if not path.is_file() or path.is_symlink():
            raise TrainerError(f"manifest artifact is not a regular file: {path}")
        files.append(path)

    payload = files[0].read_bytes() if len(files) == 1 else _zip_artifact_files(root.resolve(), files)
    metadata = manifest.get("metadata")
    if not isinstance(metadata, dict):
        raise TrainerError("manifest metadata is missing")
    dataset_id = str(metadata.get("dataset_id") or "").strip()
    try:
        uuid.UUID(dataset_id)
    except (ValueError, AttributeError) as exc:
        raise TrainerError("manifest metadata has an invalid dataset_id") from exc
    source_revision = metadata.get("source_revision", 0)
    if not isinstance(source_revision, int) or source_revision < 0:
        raise TrainerError("manifest metadata has an invalid source_revision")
    kind = {
        "style_policy": "packaging_policy",
        "boundary_timing": "boundary_timing_model",
        "llm_adapter": "llm_adapter",
    }[role]
    descriptor = {
        "schemaVersion": IOS_ARTIFACT_SCHEMA,
        "artifactID": str(uuid.uuid4()),
        "datasetID": dataset_id,
        "language": str(manifest.get("language") or ""),
        "kind": kind,
        "sourceRevision": source_revision,
        "byteCount": len(payload),
        "sha256": _sha256_bytes(payload),
        "createdAtMillis": int(time.time() * 1_000),
    }
    envelope = {
        "descriptor": descriptor,
        "payloadBase64": base64.b64encode(payload).decode("ascii"),
    }
    _write_json(output_path, envelope)
    return {
        "status": "packaged",
        "role": role,
        "output": str(output_path),
        "artifact_id": descriptor["artifactID"],
        "byte_count": descriptor["byteCount"],
        "sha256": descriptor["sha256"],
    }


def train_pipeline(
    prepared_dir: Path,
    output_dir: Path,
    model_id: str = DEFAULT_MODEL_ID,
    model_dir: Path | None = None,
    adapter_dir: Path | None = None,
    run_mlx: bool = False,
    iterations: int = 100,
    batch_size: int = 1,
    minimum_style_samples: int = 20,
    minimum_boundary_samples: int = 3,
    signing_key: Path | None = None,
    signing_secret: bytes | None = None,
    allow_unsigned: bool = False,
) -> dict[str, Any]:
    """Fit all three artifact families and emit one signed manifest."""

    rows = _split_rows(prepared_dir)
    metadata = _read_json(prepared_dir / "dataset_manifest.json")
    try:
        spec = model_spec(model_id)
    except ValueError as exc:
        raise TrainerError(str(exc)) from exc
    if metadata.get("model", {}).get("revision") != spec.revision:
        raise TrainerError("prepared dataset model revision does not match the selected model")
    if model_dir is None:
        raise TrainerError("--model-dir is required for a real MLX adapter")
    provenance = _load_model_provenance(model_dir, spec)
    provenance = {**metadata, **provenance}

    style = fit_style_policy(rows, minimum_samples=minimum_style_samples)
    boundary = fit_boundary_timing(rows, minimum_samples=minimum_boundary_samples)
    output_dir.mkdir(parents=True, exist_ok=True)
    style_path = output_dir / "style_policy.json"
    boundary_path = output_dir / "boundary_timing.json"
    _write_json(style_path, style)
    _write_json(boundary_path, boundary)

    adapter_output = output_dir / "llm_adapter"
    if adapter_dir is not None and run_mlx:
        raise TrainerError("choose one of --adapter-dir or --run-mlx")
    if adapter_dir is not None:
        adapter_files = _copy_adapter(adapter_dir, adapter_output)
    elif run_mlx:
        adapter_files = _run_mlx_lora(
            prepared_dir,
            model_dir,
            adapter_output,
            iterations=iterations,
            batch_size=batch_size,
        )
    else:
        raise TrainerError("a real adapter is required: provide --adapter-dir or --run-mlx")
    adapter_descriptor = _adapter_descriptor(adapter_files, adapter_output, spec, provenance)
    adapter_descriptor_path = output_dir / "llm_adapter_descriptor.json"
    _write_json(adapter_descriptor_path, adapter_descriptor)

    manifest = build_manifest(
        output_dir=output_dir,
        language=metadata["language"],
        model=spec,
        artifact_paths={
            "style_policy": style_path,
            "boundary_timing": boundary_path,
            "llm_adapter": [adapter_descriptor_path, *adapter_files],
        },
        metadata={
            "dataset_manifest_sha256": _sha256_file(prepared_dir / "dataset_manifest.json"),
            "dataset_id": metadata.get("dataset_id"),
            "source_revision": metadata.get("source_revision", 0),
            "style_promotion_eligible": style["validation"]["promotion_eligible"],
            "boundary_promotion_eligible": boundary["validation"]["promotion_eligible"],
            "llm_adapter_format": adapter_descriptor["adapter_format"],
            "source_media_ids": metadata["source_ids"],
        },
        signing_key=signing_key,
        signing_secret=signing_secret,
        allow_unsigned=allow_unsigned,
    )
    return {
        "status": "trained",
        "output_dir": str(output_dir),
        "manifest_sha256": manifest["manifest_sha256"],
        "style_promotion_eligible": style["validation"]["promotion_eligible"],
        "boundary_promotion_eligible": boundary["validation"]["promotion_eligible"],
        "release_eligible": bool(
            style["validation"]["promotion_eligible"]
            and boundary["validation"]["promotion_eligible"]
        ),
        "llm_adapter": str(adapter_output),
    }
