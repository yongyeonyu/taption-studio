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
import re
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

from . import noise_filter
from .catalog import DEFAULT_MODEL_ID, ModelSpec, model_spec


DATASET_SCHEMA = "taption.subtitle_learning_trainer.dataset.v1"
IOS_DATASET_SCHEMA = "taption.subtitle_learning_dataset.v1"
IOS_DATASET_SCHEMA_V2 = noise_filter.DATASET_SCHEMA_V2
STYLE_SCHEMA = "taption.subtitle_learning_style_policy.v1"
BOUNDARY_SCHEMA = "taption.subtitle_learning_boundary_timing.v1"
ADAPTER_SCHEMA = "taption.subtitle_learning_llm_adapter.v1"
MANIFEST_SCHEMA = "taption.subtitle_learning_artifact_manifest.v1"
IOS_ARTIFACT_SCHEMA = "taption.subtitle_learning_artifact.v1"
TRUST_RECEIPT_SCHEMA = "taption.subtitle_learning_manifest_trust_receipt.v1"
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


class TrainerCancelled(TrainerError):
    """A local training process stopped at an operator cancellation marker."""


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
    try:
        directory_fd = os.open(path.parent, os.O_RDONLY | getattr(os, "O_DIRECTORY", 0))
        try:
            os.fsync(directory_fd)
        finally:
            os.close(directory_fd)
    except OSError:
        # Atomic rename is still guaranteed on filesystems that do not expose
        # directory fsync (notably a few mounted Mac volumes).
        pass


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


def _optional_frame(example: dict[str, Any], *keys: str) -> int | None:
    for key in keys:
        if key in example:
            value = example[key]
            try:
                frame = int(value)
            except (TypeError, ValueError) as exc:
                raise TrainerError(f"iPad dataset timing field {key} must be an integer") from exc
            if frame < 0:
                raise TrainerError(f"iPad dataset timing field {key} must not be negative")
            return frame
    for container_key in ("originalTiming", "sourceTiming", "rawTiming"):
        container = example.get(container_key)
        if not isinstance(container, dict):
            continue
        nested_keys = list(keys)
        if any(key.endswith("StartFrame") for key in keys):
            nested_keys.append("startFrame")
        if any(key.endswith("EndFrame") for key in keys):
            nested_keys.append("endFrame")
        for key in nested_keys:
            if key in container:
                value = container[key]
                try:
                    frame = int(value)
                except (TypeError, ValueError) as exc:
                    raise TrainerError(
                        f"iPad dataset timing field {container_key}.{key} must be an integer"
                    ) from exc
                if frame < 0:
                    raise TrainerError(
                        f"iPad dataset timing field {container_key}.{key} must not be negative"
                    )
                return frame
    return None


def _derive_ios_boundary_rows(
    examples: Sequence[dict[str, Any]],
    language: str,
    fps: float,
) -> tuple[list[dict[str, Any]], dict[str, Any]]:
    """Derive timing rows from adjacent reviewed cues when evidence exists.

    ``startFrame``/``endFrame`` are the reviewed target range.  The export may
    additionally carry ``originalStartFrame``/``originalEndFrame`` (or the
    equivalent nested source-timing fields) for the pre-edit VAD range.  The
    reviewed left cue's target end is then the supervised boundary inside the
    original gap.  A midpoint is never used as a label.
    """
    grouped: dict[str, list[dict[str, Any]]] = {}
    for example in examples:
        ground_truth = str(example.get("groundTruth") or "reviewed").lower()
        split = str(example.get("split") or "train").lower()
        if ground_truth == "reviewed" and split != "rejected":
            grouped.setdefault(str(example.get("sourceID") or ""), []).append(example)

    rows: list[dict[str, Any]] = []
    missing_pair_count = 0
    invalid_pair_count = 0
    for source_id, source_examples in grouped.items():
        source_examples.sort(key=lambda item: (int(item["startFrame"]), int(item["endFrame"])))
        for left, right in zip(source_examples, source_examples[1:]):
            left_original_start = _optional_frame(
                left, "originalStartFrame", "sourceStartFrame", "rawStartFrame"
            )
            left_original_end = _optional_frame(
                left, "originalEndFrame", "sourceEndFrame", "rawEndFrame"
            )
            right_original_start = _optional_frame(
                right, "originalStartFrame", "sourceStartFrame", "rawStartFrame"
            )
            right_original_end = _optional_frame(
                right, "originalEndFrame", "sourceEndFrame", "rawEndFrame"
            )
            if None in (
                left_original_start,
                left_original_end,
                right_original_start,
                right_original_end,
            ):
                missing_pair_count += 1
                continue
            assert left_original_start is not None
            assert left_original_end is not None
            assert right_original_start is not None
            assert right_original_end is not None
            original_gap_frames = right_original_start - left_original_end
            left_original_duration = left_original_end - left_original_start
            right_original_duration = right_original_end - right_original_start
            target_boundary = _optional_frame(
                left,
                "targetBoundaryFrame",
                "reviewedBoundaryFrame",
                "targetEndFrame",
            )
            if target_boundary is None:
                # The ordinary export's endFrame is its reviewed target end.
                target_boundary = int(left["endFrame"])
            if (
                original_gap_frames <= 0
                or left_original_duration <= 0
                or right_original_duration <= 0
                or not left_original_end < target_boundary <= right_original_start
            ):
                invalid_pair_count += 1
                continue
            left_text = str(left.get("rawText") or left.get("targetText") or "")
            right_text = str(right.get("rawText") or right.get("targetText") or "")
            left_target_text = str(left.get("targetText") or left_text)
            left_chars = _compact_chars(left_text)
            right_chars = _compact_chars(right_text)
            left_original_seconds = left_original_duration / fps
            right_original_seconds = right_original_duration / fps
            rows.append(
                {
                    "source_id": source_id,
                    "language": language,
                    "text": left_target_text,
                    "raw_text": str(left.get("rawText") or ""),
                    "start": int(left["startFrame"]) / fps,
                    "end": int(left["endFrame"]) / fps,
                    "fps": fps,
                    "human_reviewed": True,
                    "split": str(left.get("split") or "train").lower(),
                    "boundary_features": {
                        "vad_gap_seconds": original_gap_frames / fps,
                        "left_duration_seconds": left_original_duration / fps,
                        "right_duration_seconds": right_original_duration / fps,
                        "left_character_count": float(left_chars),
                        "right_character_count": float(right_chars),
                        "left_characters_per_second": left_chars / left_original_seconds,
                        "right_characters_per_second": right_chars / right_original_seconds,
                        "left_ends_question": float(left_text.rstrip().endswith(("?", "？"))),
                        "left_ends_exclamation": float(left_text.rstrip().endswith(("!", "！"))),
                        "right_starts_dialogue_marker": float(
                            right_text.lstrip().startswith(("-", "–", "—", "·"))
                        ),
                    },
                    "target_ratio": (target_boundary - left_original_end) / original_gap_frames,
                    "left_end_frame": left_original_end,
                    "right_start_frame": right_original_start,
                }
            )
    return rows, {
        "sample_count": len(rows),
        "missing_pair_count": missing_pair_count,
        "invalid_pair_count": invalid_pair_count,
        "feature_names": list(DEFAULT_FEATURE_NAMES),
        "supervision": "reviewed_target_boundary_with_original_gap",
    }


def _read_ios_dataset_manifest(path: Path, language: str) -> tuple[list[dict[str, Any]], dict[str, Any]]:
    """Convert the iPad's exported manifest into trainer JSONL rows.

    The app deliberately exports metadata plus frame ranges rather than media.
    The Mac trainer can therefore consume the export without importing the
    user's video or subtitle file.  Timing supervision is retained when the
    manifest supplies it, but is never invented from a frame midpoint.
    """
    manifest = _read_json(path)
    if isinstance(manifest, dict) and manifest.get("schemaVersion") == IOS_DATASET_SCHEMA_V2:
        return _read_ios_dataset_manifest_v2(manifest, language)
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
        canonical_example = {
            "id": str(example.get("id") or ""),
            "sourceID": source_id,
            "rawText": raw_text,
            "targetText": target_text,
            "startFrame": start_frame,
            "endFrame": end_frame,
            "groundTruth": ground_truth,
            "split": split,
        }
        for optional_key in ("originalStartFrame", "originalEndFrame"):
            if example.get(optional_key) is not None:
                try:
                    frame = int(example[optional_key])
                except (TypeError, ValueError) as exc:
                    raise TrainerError(
                        f"iPad dataset timing field {optional_key} must be an integer"
                    ) from exc
                if frame < 0:
                    raise TrainerError(f"iPad dataset timing field {optional_key} must not be negative")
                canonical_example[optional_key] = frame
        original_fields_present = [
            example.get(optional_key) is not None
            for optional_key in ("originalStartFrame", "originalEndFrame")
        ]
        if any(original_fields_present) and not all(original_fields_present):
            raise TrainerError(
                "iPad dataset originalStartFrame and originalEndFrame must be provided together"
            )
        canonical_examples.append(canonical_example)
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

    # Boundary supervision is derived only when the export carries both the
    # pre-edit (VAD/source) timing and the reviewed target timing.  The base
    # iPad schema intentionally has only target cue ranges, so a plain export
    # remains useful for style/LLM fitting but must not receive an invented
    # midpoint label for boundary training.
    boundary_rows, boundary_metadata = _derive_ios_boundary_rows(
        examples=examples,
        language=language,
        fps=fps,
    )
    rows_by_key = {
        (row["source_id"], row["start"], row["end"], row["text"]): row
        for row in rows
    }
    for boundary_row in boundary_rows:
        key = (
            boundary_row["source_id"],
            boundary_row["start"],
            boundary_row["end"],
            boundary_row["text"],
        )
        base_row = rows_by_key.get(key)
        if base_row is not None:
            base_row.update(
                {
                    "boundary_features": boundary_row["boundary_features"],
                    "target_ratio": boundary_row["target_ratio"],
                    "left_end_frame": boundary_row["left_end_frame"],
                    "right_start_frame": boundary_row["right_start_frame"],
                }
            )
    return rows, {
        "dataset_id": dataset_id,
        "source_revision": source_revision,
        "source_kind": manifest.get("sourceKind", "currentProject"),
        "input_schema": IOS_DATASET_SCHEMA,
        "boundary_timing": boundary_metadata,
    }


def _fixed(value: Any, field: str) -> str:
    """Six-decimal form of a float, as the app writes it into the v2 digest."""
    return "%.6f" % _finite_number(value, field)


def _read_ios_dataset_manifest_v2(
    manifest: dict[str, Any], language: str
) -> tuple[list[dict[str, Any]], dict[str, Any]]:
    """Convert the app's schema v2 edit-pair manifest into trainer rows.

    The rows keep their edit history, so `prepare_dataset` runs the 4.3 hard
    exclusions on them again: a pair the app marked rejected stays rejected,
    and a pair the app should have rejected is still caught here.
    """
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
    if isinstance(source_revision, bool) or not isinstance(source_revision, int) or source_revision < 0:
        raise TrainerError("iPad dataset manifest has an invalid sourceRevision")
    examples = manifest.get("examples")
    if not isinstance(examples, list) or not examples:
        raise TrainerError("iPad dataset manifest has no examples")
    fps_value = manifest.get("mediaFPS")
    fps = _finite_number(fps_value, "mediaFPS") if fps_value is not None else 1.0
    if fps <= 0:
        raise TrainerError("iPad dataset manifest mediaFPS must be positive")
    timebase = manifest.get("timebase") or {"numerator": 1, "denominator": 1}
    if not isinstance(timebase, dict):
        raise TrainerError("iPad dataset manifest has invalid timebase metadata")

    def integer(example: dict[str, Any], key: str, index: int) -> int:
        value = example.get(key)
        if isinstance(value, bool) or not isinstance(value, int) or value < 0:
            raise TrainerError(f"iPad dataset example {index} has an invalid {key}")
        return value

    def text(example: dict[str, Any], key: str, index: int) -> str:
        value = example.get(key)
        if not isinstance(value, str):
            raise TrainerError(f"iPad dataset example {index} has an invalid {key}")
        return value

    canonical_examples: list[dict[str, Any]] = []
    rows: list[dict[str, Any]] = []
    for index, example in enumerate(examples, 1):
        if not isinstance(example, dict):
            raise TrainerError(f"iPad dataset example {index} is not an object")
        source_id = text(example, "sourceID", index).strip()
        raw_text = text(example, "rawText", index)
        target_text = text(example, "targetText", index)
        start_frame = integer(example, "startFrame", index)
        end_frame = integer(example, "endFrame", index)
        if not source_id or end_frame <= start_frame:
            raise TrainerError(f"iPad dataset example {index} has invalid source or frame range")
        project_id = text(example, "projectID", index)
        if len(project_id) != 64 or any(c not in "0123456789abcdef" for c in project_id):
            raise TrainerError(f"iPad dataset example {index} has an invalid projectID")
        split = text(example, "split", index)
        review_state = text(example, "reviewState", index)
        if split not in {"train", "validation", "test", "rejected"} or review_state not in {
            "reviewed", "weak", "rejected"
        }:
            raise TrainerError(f"iPad dataset example {index} has an invalid split or reviewState")
        if not isinstance(example.get("reverted"), bool):
            raise TrainerError(f"iPad dataset example {index} has an invalid reverted flag")
        distance, ratio = noise_filter.edit_metrics(raw_text, target_text)
        if integer(example, "editDistance", index) != distance or _fixed(
            example.get("editRatio"), "editRatio"
        ) != "%.6f" % ratio:
            raise TrainerError(f"iPad dataset example {index} edit metrics do not match its text")
        words = example.get("rawWords")
        glossary = example.get("glossaryHits")
        if not isinstance(words, list) or not isinstance(glossary, list) or not all(
            isinstance(item, str) for item in glossary
        ):
            raise TrainerError(f"iPad dataset example {index} has invalid rawWords or glossaryHits")
        canonical_words = []
        for word in words:
            if not isinstance(word, dict) or not isinstance(word.get("text"), str):
                raise TrainerError(f"iPad dataset example {index} has an invalid raw word")
            canonical_word = {
                "text": word["text"],
                "start": _fixed(word.get("start"), "rawWords.start"),
                "end": _fixed(word.get("end"), "rawWords.end"),
            }
            if word.get("prob") is not None:
                canonical_word["prob"] = _fixed(word["prob"], "rawWords.prob")
            canonical_words.append(canonical_word)
        canonical: dict[str, Any] = {
            "id": text(example, "id", index),
            "sourceID": source_id,
            "rawText": raw_text,
            "targetText": target_text,
            "startFrame": start_frame,
            "endFrame": end_frame,
            "split": split,
            "pairID": text(example, "pairID", index),
            "projectID": project_id,
            "language": text(example, "language", index),
            "sttEngine": text(example, "sttEngine", index),
            "sttModelVersion": text(example, "sttModelVersion", index),
            "rawWords": canonical_words,
            "editCount": integer(example, "editCount", index),
            "undoCount": integer(example, "undoCount", index),
            "reverted": example["reverted"],
            "editDistance": distance,
            "editRatio": "%.6f" % ratio,
            "glossaryHits": glossary,
            "reviewState": review_state,
        }
        for key in ("originalStartFrame", "originalEndFrame"):
            if example.get(key) is not None:
                canonical[key] = integer(example, key, index)
        if ("originalStartFrame" in canonical) != ("originalEndFrame" in canonical):
            raise TrainerError(
                "iPad dataset originalStartFrame and originalEndFrame must be provided together"
            )
        for key in ("speakerTag", "domainTag", "rejectReason"):
            if example.get(key) is not None:
                canonical[key] = text(example, key, index)
        for key in ("avgLogprob", "editSessionSeconds"):
            if example.get(key) is not None:
                canonical[key] = _fixed(example[key], key)
        if split == "rejected" and not str(canonical.get("rejectReason") or "").strip():
            raise TrainerError(f"iPad dataset example {index} is rejected without a reason")
        try:
            uuid.UUID(canonical["id"])
            uuid.UUID(canonical["pairID"])
        except ValueError as exc:
            raise TrainerError(f"iPad dataset example {index} has an invalid id") from exc
        canonical_examples.append(canonical)
        row: dict[str, Any] = {
            "schema": IOS_DATASET_SCHEMA_V2,
            "source_id": source_id,
            "language": language,
            "raw_text": raw_text,
            "text": target_text,
            "start": start_frame / fps,
            "end": end_frame / fps,
            "fps": fps,
            "pairID": canonical["pairID"],
            "editCount": canonical["editCount"],
            "undoCount": canonical["undoCount"],
            "reverted": canonical["reverted"],
            "reviewState": review_state,
            "sttEngine": canonical["sttEngine"],
        }
        for key in ("avgLogprob", "editSessionSeconds"):
            if example.get(key) is not None:
                row[key] = float(example[key])
        if split == "rejected":
            row["rejectReason"] = canonical["rejectReason"].strip()
        rows.append(row)

    rejected_count = manifest.get("rejectedExampleCount")
    if rejected_count != sum(1 for example in canonical_examples if example["split"] == "rejected"):
        raise TrainerError("iPad dataset manifest rejectedExampleCount does not match its examples")
    canonical_payload: dict[str, Any] = {
        "schemaVersion": IOS_DATASET_SCHEMA_V2,
        "datasetID": dataset_id,
        "language": language,
        "sourceRevision": source_revision,
        "examples": canonical_examples,
        "sourceKind": str(manifest.get("sourceKind") or "currentProject"),
        "timebase": {
            "numerator": int(timebase.get("numerator", 1)),
            "denominator": int(timebase.get("denominator", 1)),
        },
        "rejectedExampleCount": rejected_count,
    }
    if fps_value is not None:
        canonical_payload["mediaFPS"] = "%.6f" % fps
    if str(manifest.get("manifestDigest") or "") != _sha256_bytes(_canonical_json(canonical_payload)):
        raise TrainerError("iPad dataset manifest digest mismatch")
    # Boundary supervision, exactly as for a v1 export: only from adjacent
    # reviewed cues that carry both the original and the target range.
    boundary_rows, boundary_metadata = _derive_ios_boundary_rows(
        examples=[
            {
                **example,
                "groundTruth": "reviewed"
                if example["reviewState"] == "reviewed" and example["split"] != "rejected"
                else "weak",
            }
            for example in examples
        ],
        language=language,
        fps=fps,
    )
    rows_by_key = {(row["source_id"], row["start"], row["end"], row["text"]): row for row in rows}
    for boundary_row in boundary_rows:
        base_row = rows_by_key.get(
            (boundary_row["source_id"], boundary_row["start"], boundary_row["end"], boundary_row["text"])
        )
        if base_row is not None:
            for key in ("boundary_features", "target_ratio", "left_end_frame", "right_start_frame"):
                base_row[key] = boundary_row[key]
    return rows, {
        "dataset_id": dataset_id,
        "source_revision": source_revision,
        "source_kind": canonical_payload["sourceKind"],
        "input_schema": IOS_DATASET_SCHEMA_V2,
        "boundary_timing": boundary_metadata,
    }


def _read_dataset_input(path: Path, language: str) -> tuple[list[dict[str, Any]], dict[str, Any]]:
    if path.suffix.lower() == ".json":
        return _read_ios_dataset_manifest(path, language)
    # JSONL has no producer-owned dataset UUID.  Derive one from the exact
    # bytes so a job can detect a changed dataset when it is resumed.
    dataset_digest = _sha256_file(path)
    return _read_jsonl(path), {
        "dataset_id": str(uuid.uuid5(uuid.NAMESPACE_URL, f"{DATASET_SCHEMA}:{dataset_digest}")),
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


def _raw_text(row: dict[str, Any]) -> str:
    for key in ("raw_text", "source_text", "rawText"):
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
    # Schema v2 rows carry edit history; they pass the 4.3 hard exclusions
    # before anything else. Rows without it are prepared exactly as before.
    has_edit_history = any(
        isinstance(row, dict) and noise_filter.is_v2_row(row) for row in input_rows
    )
    seen_pair_ids: set[str] = set()
    numeric_key_counts = noise_filter.numeric_symbol_key_counts(
        language,
        (
            (_raw_text(row), _text(row))
            for row in input_rows
            if isinstance(row, dict) and noise_filter.is_v2_row(row)
        ),
    )
    filter_reasons: dict[str, int] = {}
    last_cue_by_source: dict[str, tuple[float, float]] = {}
    fps_by_source: dict[str, float] = {}
    for index, row in enumerate(input_rows, 1):
        try:
            normalized = _normalize_row(row, language)
            if noise_filter.is_v2_row(row):
                if "reviewState" not in row:
                    row = {**row, "reviewState": "reviewed" if normalized["human_reviewed"] else "weak"}
                reason = (
                    "raw_text_missing"
                    if not _raw_text(row).strip()
                    else noise_filter.hard_exclusion(
                        row,
                        language=language,
                        raw_text=_raw_text(row),
                        target_text=normalized["text"],
                        seen_pair_ids=seen_pair_ids,
                        numeric_key_counts=numeric_key_counts,
                    )
                )
                if reason is not None:
                    filter_reasons[reason] = filter_reasons.get(reason, 0) + 1
                    entry: dict[str, Any] = {"line": index, "reason": reason}
                    if reason in noise_filter.DICTIONARY_CANDIDATE_REASONS:
                        entry["dictionary_candidate"] = True
                    rejected.append(entry)
                    continue
                normalized["human_reviewed"] = True
                pair_id = str(row.get("pairID") or "").strip().lower()
                if pair_id:
                    normalized["pair_id"] = pair_id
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
    if "boundary_timing" in input_metadata:
        metadata["boundary_timing"] = input_metadata["boundary_timing"]
    if has_edit_history:
        metadata["noise_filter"] = {
            "schema": noise_filter.FILTER_SCHEMA,
            "rejected_by_reason": dict(sorted(filter_reasons.items())),
            "dictionary_candidate_count": sum(
                count
                for reason, count in filter_reasons.items()
                if reason in noise_filter.DICTIONARY_CANDIDATE_REASONS
            ),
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
    cancel_marker: Path | None = None,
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
    if cancel_marker is not None and cancel_marker.exists():
        raise TrainerCancelled("job cancellation requested")
    try:
        if cancel_marker is None:
            subprocess.run(command, check=True, env=environment)
        else:
            process = subprocess.Popen(
                command,
                env=environment,
                stdout=subprocess.DEVNULL,
                stderr=subprocess.DEVNULL,
            )
            while process.poll() is None:
                if cancel_marker.exists():
                    process.terminate()
                    try:
                        process.wait(timeout=5)
                    except subprocess.TimeoutExpired:
                        process.kill()
                        process.wait()
                    raise TrainerCancelled("job cancellation requested")
                time.sleep(0.1)
            if process.returncode:
                raise subprocess.CalledProcessError(process.returncode, command)
    except FileNotFoundError as exc:
        raise TrainerError("MLX LM is not installed; install it in the Mac trainer environment") from exc
    except subprocess.CalledProcessError as exc:
        raise TrainerError(f"local MLX LoRA training failed with exit code {exc.returncode}") from exc
    if cancel_marker is not None and cancel_marker.exists():
        raise TrainerCancelled("job cancellation requested")
    return _adapter_files(destination)


def _parse_mlx_test_metrics(output: str) -> dict[str, float]:
    number = r"[+-]?(?:\d+(?:\.\d*)?|\.\d+)(?:[eE][+-]?\d+)?"
    matches = re.findall(
        rf"Test\s+loss\s+({number})\s*,\s*Test\s+ppl\s+({number})",
        output,
        flags=re.IGNORECASE,
    )
    if not matches:
        raise TrainerError("MLX held-out evaluation did not report test loss and perplexity")
    loss, perplexity = (float(value) for value in matches[-1])
    if not math.isfinite(loss) or loss < 0 or not math.isfinite(perplexity) or perplexity <= 0:
        raise TrainerError("MLX held-out evaluation reported invalid metrics")
    return {"loss": loss, "perplexity": perplexity}


def _run_mlx_test(
    prepared_dir: Path,
    model_dir: Path,
    adapter_dir: Path | None,
    batch_size: int,
    cancel_marker: Path | None = None,
) -> dict[str, float]:
    command = [
        sys.executable,
        "-m",
        "mlx_lm.lora",
        "--model",
        str(model_dir),
        "--adapter-path",
        str(adapter_dir) if adapter_dir is not None else "",
        "--data",
        str(prepared_dir / "llm"),
        "--test",
        "--test-batches",
        "-1",
        "--batch-size",
        str(batch_size),
    ]
    environment = os.environ.copy()
    environment["HF_HUB_OFFLINE"] = "1"
    environment["TRANSFORMERS_OFFLINE"] = "1"
    environment["HF_DATASETS_OFFLINE"] = "1"
    if cancel_marker is not None and cancel_marker.exists():
        raise TrainerCancelled("job cancellation requested")
    try:
        with tempfile.TemporaryFile() as output:
            process = subprocess.Popen(
                command,
                env=environment,
                stdout=output,
                stderr=subprocess.STDOUT,
            )
            if cancel_marker is None:
                process.wait()
            else:
                while process.poll() is None:
                    if cancel_marker.exists():
                        process.terminate()
                        try:
                            process.wait(timeout=5)
                        except subprocess.TimeoutExpired:
                            process.kill()
                            process.wait()
                        raise TrainerCancelled("job cancellation requested")
                    time.sleep(0.1)
            output.seek(0)
            command_output = output.read().decode("utf-8", errors="replace")
    except FileNotFoundError as exc:
        raise TrainerError("MLX LM is not installed; install it in the Mac trainer environment") from exc
    if process.returncode:
        raise TrainerError(
            f"local MLX held-out evaluation failed with exit code {process.returncode}"
        )
    if cancel_marker is not None and cancel_marker.exists():
        raise TrainerCancelled("job cancellation requested")
    return _parse_mlx_test_metrics(command_output)


def _llm_adapter_validation(
    prepared_dir: Path,
    model_dir: Path,
    adapter_dir: Path,
    batch_size: int,
    require_evaluation: bool,
    cancel_marker: Path | None = None,
) -> dict[str, Any]:
    test_path = prepared_dir / "llm" / "test.jsonl"
    test_rows = _read_jsonl(test_path)
    validation: dict[str, Any] = {
        "status": "development_not_evaluated",
        "split": "source_media_disjoint",
        "metric": "cross_entropy_loss",
        "comparison": "adapter_loss_lte_base_loss",
        "test_sample_count": len(test_rows),
        "test_dataset_sha256": _sha256_file(test_path),
        "promotion_eligible": False,
    }
    if not require_evaluation:
        return validation
    if not test_rows:
        raise TrainerError("LLM adapter needs a non-empty source-disjoint held-out test split")
    base = _run_mlx_test(
        prepared_dir,
        model_dir,
        adapter_dir=None,
        batch_size=batch_size,
        cancel_marker=cancel_marker,
    )
    adapted = _run_mlx_test(
        prepared_dir,
        model_dir,
        adapter_dir=adapter_dir,
        batch_size=batch_size,
        cancel_marker=cancel_marker,
    )
    return {
        **validation,
        "status": "evaluated",
        "base_loss": base["loss"],
        "base_perplexity": base["perplexity"],
        "adapter_loss": adapted["loss"],
        "adapter_perplexity": adapted["perplexity"],
        "promotion_eligible": adapted["loss"] <= base["loss"],
    }


def _has_llm_held_out_evidence(validation: Any) -> bool:
    if not isinstance(validation, dict):
        return False
    try:
        sample_count = int(validation.get("test_sample_count", 0))
        base_loss = float(validation["base_loss"])
        base_perplexity = float(validation["base_perplexity"])
        adapter_loss = float(validation["adapter_loss"])
        adapter_perplexity = float(validation["adapter_perplexity"])
    except (KeyError, TypeError, ValueError):
        return False
    digest = str(validation.get("test_dataset_sha256") or "").lower()
    return (
        validation.get("status") == "evaluated"
        and validation.get("split") == "source_media_disjoint"
        and validation.get("metric") == "cross_entropy_loss"
        and validation.get("comparison") == "adapter_loss_lte_base_loss"
        and sample_count > 0
        and len(digest) == 64
        and all(character in "0123456789abcdef" for character in digest)
        and math.isfinite(base_loss)
        and base_loss >= 0
        and math.isfinite(base_perplexity)
        and base_perplexity > 0
        and math.isfinite(adapter_loss)
        and adapter_loss >= 0
        and math.isfinite(adapter_perplexity)
        and adapter_perplexity > 0
        and bool(validation.get("promotion_eligible")) == (adapter_loss <= base_loss)
    )


def _adapter_descriptor(
    adapter_files: Sequence[Path],
    adapter_root: Path,
    model: ModelSpec,
    provenance: dict[str, Any],
    validation: dict[str, Any],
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
            "validation": validation,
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
    if signing_key is not None and not _has_llm_held_out_evidence(
        metadata.get("llm_adapter_validation")
    ):
        raise TrainerError("signed manifest requires source-disjoint LLM held-out validation evidence")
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
    signing_secret: bytes | None = None,
) -> dict[str, Any]:
    """Package one verified trainer role into the iPad import envelope.

    Verification happens before packaging, so a failed signature or file hash
    cannot produce an importable payload.  The app's artifact store accepts one
    payload, therefore adapter files are placed in a deterministic ZIP while
    single-file policy roles retain their canonical JSON bytes. The envelope
    also records the verified manifest identity and role provenance.
    """
    manifest = _read_json(manifest_path)
    verify_manifest(
        manifest_path,
        public_key=public_key,
        signing_secret=signing_secret,
        allow_unsigned=allow_unsigned,
    )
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
    signature_algorithm = str(manifest.get("signature", {}).get("algorithm") or "unknown")
    signature_status = {
        "none-dev-only": "development_unsigned",
        "hmac-sha256": "development_hmac",
        "openssl-sha256-rsa-or-ecdsa": "verified_signed",
    }.get(signature_algorithm, "unknown")
    manifest_metadata = manifest.get("metadata")
    if not isinstance(manifest_metadata, dict):
        raise TrainerError("manifest metadata is missing")
    manifest_model = manifest.get("model")
    if not isinstance(manifest_model, dict):
        raise TrainerError("manifest model metadata is missing")
    promotion_eligibility = {
        "style_policy": bool(manifest_metadata.get("style_promotion_eligible", False)),
        "boundary_timing": bool(manifest_metadata.get("boundary_promotion_eligible", False)),
        "llm_adapter": bool(manifest_metadata.get("llm_adapter_promotion_eligible", False)),
    }
    trust_receipt = {
        "schema": TRUST_RECEIPT_SCHEMA,
        "version": "1.0.0",
        "manifest_sha256": str(manifest.get("manifest_sha256") or ""),
        "signature_algorithm": signature_algorithm,
        "signature_status": signature_status,
        "model_id": str(manifest_model.get("id") or ""),
        "model_revision": str(manifest_model.get("revision") or ""),
        "model": {
            "id": str(manifest_model.get("id") or ""),
            "revision": str(manifest_model.get("revision") or ""),
        },
        "role": role,
        "role_payload": {
            "sha256": descriptor["sha256"],
            "byte_count": descriptor["byteCount"],
        },
        "role_payload_sha256": descriptor["sha256"],
        "role_payload_byte_count": descriptor["byteCount"],
        "promotion_eligibility": promotion_eligibility,
        "promotion_eligible": promotion_eligibility[role],
        "network_access": False,
        "external_transfer": False,
    }
    envelope = {
        "descriptor": descriptor,
        "payloadBase64": base64.b64encode(payload).decode("ascii"),
        "trustReceipt": trust_receipt,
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
    cancel_marker: Path | None = None,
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

    if cancel_marker is not None and cancel_marker.exists():
        raise TrainerCancelled("job cancellation requested")
    if (
        metadata.get("input_schema") in {IOS_DATASET_SCHEMA, IOS_DATASET_SCHEMA_V2}
        and not any(row.get("boundary_features") and "target_ratio" in row for row in rows)
    ):
        raise TrainerError(
            "iPad dataset lacks original/target timing pairs required for boundary/timing training"
        )
    style = fit_style_policy(rows, minimum_samples=minimum_style_samples)
    if cancel_marker is not None and cancel_marker.exists():
        raise TrainerCancelled("job cancellation requested")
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
        if cancel_marker is not None and cancel_marker.exists():
            raise TrainerCancelled("job cancellation requested")
        adapter_files = _copy_adapter(adapter_dir, adapter_output)
    elif run_mlx:
        adapter_files = _run_mlx_lora(
            prepared_dir,
            model_dir,
            adapter_output,
            iterations=iterations,
            batch_size=batch_size,
            cancel_marker=cancel_marker,
        )
    else:
        raise TrainerError("a real adapter is required: provide --adapter-dir or --run-mlx")
    llm_validation = _llm_adapter_validation(
        prepared_dir,
        model_dir,
        adapter_output,
        batch_size=batch_size,
        require_evaluation=signing_key is not None,
        cancel_marker=cancel_marker,
    )
    training_source_ids = sorted(
        {
            row["source_id"]
            for row in rows
            if row.get("split") == "train" and str(row.get("raw_text") or "").strip()
        }
    )
    adapter_descriptor = _adapter_descriptor(
        adapter_files,
        adapter_output,
        spec,
        {**provenance, "source_media_ids": training_source_ids},
        llm_validation,
    )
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
            "llm_adapter_validation": llm_validation,
            "llm_adapter_promotion_eligible": llm_validation["promotion_eligible"],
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
        "llm_adapter_promotion_eligible": llm_validation["promotion_eligible"],
        "release_eligible": bool(
            style["validation"]["promotion_eligible"]
            and boundary["validation"]["promotion_eligible"]
            and llm_validation["promotion_eligible"]
        ),
        "llm_adapter": str(adapter_output),
    }
