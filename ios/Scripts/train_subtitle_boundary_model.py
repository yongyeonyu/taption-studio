#!/usr/bin/env python3
"""Train Taption's first-party VAD-gap subtitle boundary network.

The tool derives labels only from adjacent human-authored cues that share one
canonical boundary and whose boundary is strictly inside a production Taption
VAD silence gap. Media identity, not individual rows, owns train/validation/test
splits so alternate subtitle captures of the same source cannot leak.

The emitted JSON contains a small, fully connected MLP. The shipping Swift
runtime evaluates those weights directly; PyTorch is an offline training-only
dependency and is not linked into the app.
"""

from __future__ import annotations

import argparse
import concurrent.futures
import ctypes
import hashlib
import json
import math
import os
import statistics
import subprocess
import tempfile
import unicodedata
from dataclasses import dataclass
from pathlib import Path
from typing import Any, Iterable, Sequence

try:
    import numpy as np
except ImportError:  # Unit-contract tests do not need the offline numeric stack.
    np = None  # type: ignore[assignment]


SCHEMA = "taption.subtitle_boundary_mlp.v1"
MODEL_ID = "taption.subtitle_boundary_mlp"
MODEL_VERSION = "1.0.0"
MODEL_PURPOSE = "subtitle_boundary_dl"
TIMING_DOMAIN = "canonical_integer_frames"
DEFAULT_MAXIMUM_GAP_SECONDS = 0.65
FEATURE_NAMES = (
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


@dataclass(frozen=True)
class MediaRows:
    media_key: str
    media_id: str
    media_path: str
    rows: tuple[dict[str, Any], ...]


@dataclass(frozen=True)
class BoundaryExample:
    media_key: str
    features: tuple[float, ...]
    target_ratio: float
    target_frame: int
    left_end_frame: int
    right_start_frame: int

    def as_json(self) -> dict[str, Any]:
        return {
            "media_key": self.media_key,
            "features": list(self.features),
            "target_ratio": self.target_ratio,
            "target_frame": self.target_frame,
            "left_end_frame": self.left_end_frame,
            "right_start_frame": self.right_start_frame,
        }

    @staticmethod
    def from_json(value: dict[str, Any]) -> "BoundaryExample":
        return BoundaryExample(
            media_key=str(value["media_key"]),
            features=tuple(float(item) for item in value["features"]),
            target_ratio=float(value["target_ratio"]),
            target_frame=int(value["target_frame"]),
            left_end_frame=int(value["left_end_frame"]),
            right_start_frame=int(value["right_start_frame"]),
        )


def compact_character_count(text: str) -> int:
    normalized = unicodedata.normalize("NFC", str(text or ""))
    return sum(1 for character in normalized if not character.isspace())


def boundary_feature_vector(
    *,
    gap_duration_frames: int,
    source_fps: float,
    left_duration_frames: int,
    right_duration_frames: int,
    left_text: str,
    right_text: str,
) -> tuple[float, ...]:
    if not math.isfinite(source_fps) or source_fps <= 0:
        raise ValueError("source_fps must be finite and positive")
    gap_seconds = max(0, gap_duration_frames) / source_fps
    left_seconds = max(1, left_duration_frames) / source_fps
    right_seconds = max(1, right_duration_frames) / source_fps
    left_count = compact_character_count(left_text)
    right_count = compact_character_count(right_text)
    left_trimmed = str(left_text or "").rstrip()
    right_trimmed = str(right_text or "").lstrip()
    return (
        gap_seconds,
        left_seconds,
        right_seconds,
        float(left_count),
        float(right_count),
        float(left_count) / left_seconds,
        float(right_count) / right_seconds,
        1.0 if left_trimmed.endswith(("?", "？")) else 0.0,
        1.0 if left_trimmed.endswith(("!", "！")) else 0.0,
        1.0 if right_trimmed.startswith(("-", "–", "—")) else 0.0,
    )


def nearest_frame(seconds: float, fps: float) -> int:
    if not math.isfinite(seconds) or not math.isfinite(fps) or fps <= 0:
        return 0
    return max(0, int(math.floor((seconds * fps) + 0.5)))


def _canonical_media_path(path: str) -> str:
    return unicodedata.normalize("NFC", os.path.normpath(path)).casefold()


def _deduplicated_rows(rows: Iterable[dict[str, Any]]) -> tuple[dict[str, Any], ...]:
    selected: list[dict[str, Any]] = []
    seen: set[tuple[float, float, str]] = set()
    for row in sorted(
        rows,
        key=lambda item: (
            float(item.get("start_sec") or 0),
            float(item.get("end_sec") or 0),
            int(item.get("subtitle_index") or 0),
            str(item.get("dedupe_hash") or ""),
        ),
    ):
        key = (
            round(float(row.get("start_sec") or 0), 6),
            round(float(row.get("end_sec") or 0), 6),
            str(row.get("speech_training_text") or row.get("raw_ground_truth_text") or ""),
        )
        if key in seen:
            continue
        seen.add(key)
        selected.append(row)
    return tuple(selected)


def load_media_rows(truth_table: Path) -> list[MediaRows]:
    by_capture: dict[str, list[dict[str, Any]]] = {}
    with truth_table.open("r", encoding="utf-8") as handle:
        for raw_line in handle:
            line = raw_line.strip()
            if not line:
                continue
            row = json.loads(line)
            media_id = str(row.get("media_id") or "").strip()
            media_path = str(row.get("media_path") or "").strip()
            if media_id and media_path:
                by_capture.setdefault(media_id, []).append(row)

    captures: list[tuple[str, str, tuple[dict[str, Any], ...]]] = []
    for media_id, rows in by_capture.items():
        unique_rows = _deduplicated_rows(rows)
        if unique_rows:
            captures.append((media_id, str(unique_rows[0]["media_path"]), unique_rows))

    def path_exists(capture: tuple[str, str, tuple[dict[str, Any], ...]]) -> bool:
        return os.path.isfile(capture[1])

    with concurrent.futures.ThreadPoolExecutor(max_workers=32) as executor:
        existing = [
            capture
            for capture, exists in zip(captures, executor.map(path_exists, captures))
            if exists
        ]

    by_physical_path: dict[str, list[tuple[str, str, tuple[dict[str, Any], ...]]]] = {}
    for capture in existing:
        by_physical_path.setdefault(_canonical_media_path(capture[1]), []).append(capture)

    media: list[MediaRows] = []
    for canonical_path, alternatives in sorted(by_physical_path.items()):
        media_id, media_path, rows = sorted(
            alternatives,
            key=lambda item: (-len(item[2]), item[0]),
        )[0]
        stat = os.stat(media_path)
        media_key = hashlib.sha256(
            f"{canonical_path}|{stat.st_size}".encode("utf-8")
        ).hexdigest()
        media.append(
            MediaRows(
                media_key=media_key,
                media_id=media_id,
                media_path=media_path,
                rows=rows,
            )
        )
    return media


_VAD_WRAPPER_SOURCE = r"""
#include <stddef.h>
#include <stdint.h>
#include "fvad.h"

int taption_fvad_process_frames(
    const int16_t *samples,
    size_t frame_length,
    size_t frame_count,
    int sample_rate,
    int mode,
    uint8_t *results
) {
    Fvad *vad = fvad_new();
    if (vad == NULL) return -1;
    if (fvad_set_sample_rate(vad, sample_rate) != 0 || fvad_set_mode(vad, mode) != 0) {
        fvad_free(vad);
        return -2;
    }
    for (size_t index = 0; index < frame_count; index++) {
        int result = fvad_process(vad, samples + (index * frame_length), frame_length);
        if (result < 0) {
            fvad_free(vad);
            return -3;
        }
        results[index] = (uint8_t)(result > 0);
    }
    fvad_free(vad);
    return 0;
}
"""


def compile_vad_library(repo_root: Path, output_directory: Path) -> Path:
    source_root = (
        repo_root
        / "ios/Packages/TaptionVADRuntime/Sources/CTaptionVADRuntime/libfvad"
    )
    wrapper = output_directory / "taption_vad_batch.c"
    wrapper.write_text(_VAD_WRAPPER_SOURCE, encoding="utf-8")
    output = output_directory / "libtaption_training_vad.dylib"
    sources = sorted((source_root / "src").rglob("*.c"))
    command = [
        "/usr/bin/clang",
        "-O3",
        "-dynamiclib",
        f"-I{source_root / 'include'}",
        f"-I{source_root / 'src'}",
        str(wrapper),
        *(str(path) for path in sources),
        "-o",
        str(output),
    ]
    subprocess.run(command, check=True)
    return output


def _normalize_ranges(
    ranges: Iterable[tuple[float, float]],
    *,
    duration: float,
    merge_gap_tolerance: float,
) -> list[tuple[float, float]]:
    normalized = sorted(
        (max(0.0, start), min(duration, max(start, end)))
        for start, end in ranges
        if min(duration, max(start, end)) > max(0.0, start)
    )
    merged: list[tuple[float, float]] = []
    for start, end in normalized:
        if merged and start <= merged[-1][1] + merge_gap_tolerance:
            merged[-1] = (merged[-1][0], max(merged[-1][1], end))
        else:
            merged.append((start, end))
    return merged


def _decision_ranges(
    decisions: Sequence[bool],
    frame_sample_counts: Sequence[int],
    *,
    sample_rate: int,
    duration: float,
    minimum_speech_duration: float,
    silence_hold_duration: float,
    leading_padding: float,
    trailing_padding: float,
) -> list[tuple[float, float]]:
    minimum_speech_duration = max(0.1, minimum_speech_duration)
    silence_hold_duration = max(0.12, silence_hold_duration)
    pending_start: float | None = None
    active_start: float | None = None
    last_detected: float | None = None
    ranges: list[tuple[float, float]] = []
    processed_samples = 0
    for detected, frame_count in zip(decisions, frame_sample_counts):
        start = processed_samples / sample_rate
        processed_samples += frame_count
        end = processed_samples / sample_rate
        if detected:
            if pending_start is None:
                pending_start = start
            last_detected = end
            if active_start is None and end - pending_start >= minimum_speech_duration:
                active_start = max(0.0, pending_start - leading_padding)
            continue
        if active_start is not None and last_detected is not None:
            if start - last_detected >= silence_hold_duration:
                ranges.append((active_start, last_detected + trailing_padding))
                pending_start = None
                active_start = None
                last_detected = None
            continue
        if (
            last_detected is not None
            and pending_start is not None
            and end - last_detected >= silence_hold_duration
        ):
            pending_start = None
            last_detected = None
    if active_start is not None:
        ranges.append((active_start, max(last_detected or active_start, duration) + trailing_padding))
    return ranges


def _energy_ranges(
    amplitudes: np.ndarray,
    frame_sample_counts: Sequence[int],
    *,
    sample_rate: int,
    duration: float,
) -> list[tuple[float, float]]:
    if amplitudes.size == 0:
        return []
    sorted_amplitudes = np.sort(amplitudes)

    def percentile(ratio: float) -> float:
        index = int(math.floor(((len(sorted_amplitudes) - 1) * ratio) + 0.5))
        return float(sorted_amplitudes[index])

    threshold = max(0.045, percentile(0.35) * 2.1, percentile(0.9) * 0.205)
    decisions = amplitudes > threshold
    return _decision_ranges(
        decisions.tolist(),
        frame_sample_counts,
        sample_rate=sample_rate,
        duration=duration,
        minimum_speech_duration=0.11,
        silence_hold_duration=0.055,
        leading_padding=0.01,
        trailing_padding=0.0125,
    )


def _intersections(
    left: Sequence[tuple[float, float]],
    right: Sequence[tuple[float, float]],
    minimum_duration: float,
) -> list[tuple[float, float]]:
    result: list[tuple[float, float]] = []
    left_index = 0
    right_index = 0
    while left_index < len(left) and right_index < len(right):
        start = max(left[left_index][0], right[right_index][0])
        end = min(left[left_index][1], right[right_index][1])
        if end - start >= minimum_duration:
            result.append((start, end))
        if left[left_index][1] < right[right_index][1]:
            left_index += 1
        else:
            right_index += 1
    return result


def production_speech_ranges(media_path: str, vad_library: str) -> tuple[list[tuple[float, float]], float]:
    if np is None:
        raise RuntimeError("NumPy is required only for offline model training")
    sample_rate = 16_000
    frame_sample_count = 320
    completed = subprocess.run(
        [
            "/opt/homebrew/bin/ffmpeg",
            "-v",
            "error",
            "-i",
            media_path,
            "-vn",
            "-ac",
            "1",
            "-ar",
            str(sample_rate),
            "-f",
            "s16le",
            "pipe:1",
        ],
        check=True,
        stdout=subprocess.PIPE,
    )
    samples = np.frombuffer(completed.stdout, dtype="<i2")
    if samples.size == 0:
        return [], 0.0
    actual_sample_count = int(samples.size)
    frame_count = int(math.ceil(actual_sample_count / frame_sample_count))
    padded = np.zeros(frame_count * frame_sample_count, dtype=np.int16)
    padded[:actual_sample_count] = samples
    frames = padded.reshape(frame_count, frame_sample_count)
    frame_counts = [frame_sample_count] * frame_count
    frame_counts[-1] = actual_sample_count - ((frame_count - 1) * frame_sample_count)
    duration = actual_sample_count / sample_rate

    library = ctypes.CDLL(vad_library)
    process = library.taption_fvad_process_frames
    process.argtypes = [
        ctypes.POINTER(ctypes.c_int16),
        ctypes.c_size_t,
        ctypes.c_size_t,
        ctypes.c_int,
        ctypes.c_int,
        ctypes.POINTER(ctypes.c_uint8),
    ]
    process.restype = ctypes.c_int
    decisions = np.zeros(frame_count, dtype=np.uint8)
    status = process(
        padded.ctypes.data_as(ctypes.POINTER(ctypes.c_int16)),
        frame_sample_count,
        frame_count,
        sample_rate,
        2,
        decisions.ctypes.data_as(ctypes.POINTER(ctypes.c_uint8)),
    )
    if status != 0:
        raise RuntimeError(f"libfvad batch processing failed: {status}")

    normalized = frames.astype(np.float64) / 32767.0
    amplitudes = np.sqrt(np.mean(normalized * normalized, axis=1))
    vad_ranges = _normalize_ranges(
        _decision_ranges(
            decisions.astype(bool).tolist(),
            frame_counts,
            sample_rate=sample_rate,
            duration=duration,
            minimum_speech_duration=0.235,
            silence_hold_duration=0.1175,
            leading_padding=0.0125,
            trailing_padding=0.03,
        ),
        duration=duration,
        merge_gap_tolerance=0.011,
    )
    energy_ranges = _normalize_ranges(
        _energy_ranges(
            amplitudes,
            frame_counts,
            sample_rate=sample_rate,
            duration=duration,
        ),
        duration=duration,
        merge_gap_tolerance=0.011,
    )
    if not vad_ranges:
        return [], duration
    if not energy_ranges:
        return vad_ranges, duration
    intersections = _intersections(vad_ranges, energy_ranges, minimum_duration=0.05)
    return (intersections if intersections else energy_ranges), duration


def examples_for_media(media: MediaRows, vad_library: str) -> list[BoundaryExample]:
    speech_ranges, _ = production_speech_ranges(media.media_path, vad_library)
    if len(speech_ranges) < 2:
        return []
    rows = media.rows
    examples: list[BoundaryExample] = []
    for left, right in zip(rows, rows[1:]):
        fps = float(left.get("media_fps") or right.get("media_fps") or 0)
        if not math.isfinite(fps) or fps <= 0:
            continue
        left_start_frame = nearest_frame(float(left.get("start_sec") or 0), fps)
        left_cue_end_frame = nearest_frame(float(left.get("end_sec") or 0), fps)
        right_cue_start_frame = nearest_frame(float(right.get("start_sec") or 0), fps)
        right_end_frame = nearest_frame(float(right.get("end_sec") or 0), fps)
        if abs(right_cue_start_frame - left_cue_end_frame) > 1:
            continue
        target_frame = nearest_frame(
            (float(left.get("end_sec") or 0) + float(right.get("start_sec") or 0)) / 2,
            fps,
        )
        frame_ranges = sorted(
            (nearest_frame(start, fps), nearest_frame(end, fps))
            for start, end in speech_ranges
            if nearest_frame(end, fps) > nearest_frame(start, fps)
        )
        merged: list[tuple[int, int]] = []
        for start, end in frame_ranges:
            if merged and start <= merged[-1][1]:
                merged[-1] = (merged[-1][0], max(merged[-1][1], end))
            else:
                merged.append((start, end))
        maximum_gap_frames = max(1, int(math.ceil(DEFAULT_MAXIMUM_GAP_SECONDS * fps)))
        candidates: list[tuple[int, int, int]] = []
        cue_midpoint = left_cue_end_frame + ((right_cue_start_frame - left_cue_end_frame) // 2)
        for current, following in zip(merged, merged[1:]):
            gap_start = current[1]
            gap_end = following[0]
            gap_duration = gap_end - gap_start
            if (
                gap_duration <= 0
                or gap_duration > maximum_gap_frames
                or gap_start <= left_start_frame
                or gap_end >= right_end_frame
            ):
                continue
            if cue_midpoint < gap_start:
                distance = gap_start - cue_midpoint
            elif cue_midpoint > gap_end:
                distance = cue_midpoint - gap_end
            else:
                distance = 0
            if distance <= maximum_gap_frames:
                candidates.append((distance, gap_start, gap_end))
        if not candidates:
            continue
        _, gap_start, gap_end = min(candidates)
        if not (gap_start < target_frame <= gap_end):
            continue
        gap_duration = gap_end - gap_start
        left_text = str(
            left.get("speech_training_text")
            or left.get("raw_ground_truth_text")
            or ""
        )
        right_text = str(
            right.get("speech_training_text")
            or right.get("raw_ground_truth_text")
            or ""
        )
        examples.append(
            BoundaryExample(
                media_key=media.media_key,
                features=boundary_feature_vector(
                    gap_duration_frames=gap_duration,
                    source_fps=fps,
                    left_duration_frames=max(1, left_cue_end_frame - left_start_frame),
                    right_duration_frames=max(1, right_end_frame - right_cue_start_frame),
                    left_text=left_text,
                    right_text=right_text,
                ),
                target_ratio=(target_frame - gap_start) / gap_duration,
                target_frame=target_frame,
                left_end_frame=gap_start,
                right_start_frame=gap_end,
            )
        )
    return examples


def _worker_examples(argument: tuple[MediaRows, str]) -> tuple[str, list[dict[str, Any]], str | None]:
    media, vad_library = argument
    try:
        examples = examples_for_media(media, vad_library)
        return media.media_key, [example.as_json() for example in examples], None
    except Exception as error:  # worker failures are retained in the report
        return media.media_key, [], f"{type(error).__name__}:{error}"


def extract_examples(
    media: Sequence[MediaRows],
    vad_library: Path,
    workers: int,
) -> tuple[list[BoundaryExample], dict[str, str]]:
    examples: list[BoundaryExample] = []
    failures: dict[str, str] = {}
    arguments = [(item, str(vad_library)) for item in media]
    with concurrent.futures.ProcessPoolExecutor(max_workers=max(1, workers)) as executor:
        for media_key, raw_examples, error in executor.map(_worker_examples, arguments):
            if error is not None:
                failures[media_key] = error
                continue
            examples.extend(BoundaryExample.from_json(value) for value in raw_examples)
    return examples, failures


def split_media_keys(media_keys: Sequence[str], seed: int) -> dict[str, set[str]]:
    ordered = sorted(
        set(media_keys),
        key=lambda key: hashlib.sha256(f"{seed}:{key}".encode("utf-8")).hexdigest(),
    )
    if len(ordered) < 5:
        raise ValueError("at least five labeled media sources are required")
    test_count = max(1, int(round(len(ordered) * 0.15)))
    validation_count = max(1, int(round(len(ordered) * 0.15)))
    test = set(ordered[:test_count])
    validation = set(ordered[test_count : test_count + validation_count])
    train = set(ordered[test_count + validation_count :])
    if not train:
        raise ValueError("training split is empty")
    return {"train": train, "validation": validation, "test": test}


def _weighted_mean_absolute_error(predictions: np.ndarray, targets: np.ndarray) -> float:
    return float(np.mean(np.abs(predictions.reshape(-1) - targets.reshape(-1))))


def _frame_mae(predictions: np.ndarray, examples: Sequence[BoundaryExample]) -> float:
    errors: list[int] = []
    for ratio, example in zip(predictions.reshape(-1), examples):
        gap = example.right_start_frame - example.left_end_frame
        predicted = min(
            example.right_start_frame,
            example.left_end_frame + max(1, int(math.floor((float(ratio) * gap) + 0.5))),
        )
        errors.append(abs(predicted - example.target_frame))
    return statistics.mean(errors) if errors else math.inf


def promotion_is_eligible(
    *,
    test_example_count: int,
    test_media_count: int,
    model_test_mae_ratio: float,
    ratio_baseline_test_mae_ratio: float,
    median_baseline_test_mae_ratio: float,
    model_test_mae_frames: float,
    ratio_baseline_test_mae_frames: float,
    median_baseline_test_mae_frames: float,
    model_validation_mae_ratio: float,
    median_baseline_validation_mae_ratio: float,
    model_validation_mae_frames: float,
    median_baseline_validation_mae_frames: float,
) -> bool:
    return (
        test_example_count >= 100
        and test_media_count >= 3
        and model_test_mae_ratio <= ratio_baseline_test_mae_ratio * 0.90
        and model_test_mae_ratio < median_baseline_test_mae_ratio
        and model_test_mae_frames <= median_baseline_test_mae_frames * 0.98
        and model_test_mae_frames < ratio_baseline_test_mae_frames
        and model_validation_mae_ratio < median_baseline_validation_mae_ratio
        and model_validation_mae_frames < median_baseline_validation_mae_frames
    )


def example_source_revision(examples: Sequence[BoundaryExample]) -> str:
    rows = [
        json.dumps(
            example.as_json(),
            ensure_ascii=False,
            separators=(",", ":"),
            sort_keys=True,
        )
        for example in examples
    ]
    return hashlib.sha256("\n".join(sorted(rows)).encode("utf-8")).hexdigest()


def train_model(
    examples: Sequence[BoundaryExample],
    split_seed: int,
    training_seed: int,
) -> tuple[dict[str, Any], dict[str, Any]]:
    if np is None:
        raise RuntimeError("NumPy is required only for offline model training")
    try:
        import torch
    except ImportError as error:
        raise RuntimeError("PyTorch is required only for offline model training") from error

    split_keys = split_media_keys([example.media_key for example in examples], split_seed)
    split_examples = {
        name: [example for example in examples if example.media_key in keys]
        for name, keys in split_keys.items()
    }
    if any(not values for values in split_examples.values()):
        raise ValueError("every data split must contain labeled examples")

    train_x = np.asarray([example.features for example in split_examples["train"]], dtype=np.float32)
    train_y = np.asarray([example.target_ratio for example in split_examples["train"]], dtype=np.float32)
    mean = train_x.mean(axis=0)
    scale = train_x.std(axis=0)
    scale[scale < 1e-6] = 1.0

    def tensors(name: str):
        values = split_examples[name]
        x = np.asarray([example.features for example in values], dtype=np.float32)
        y = np.asarray([example.target_ratio for example in values], dtype=np.float32)
        return (
            torch.tensor((x - mean) / scale, dtype=torch.float32),
            torch.tensor(y.reshape(-1, 1), dtype=torch.float32),
        )

    train_tensor_x, train_tensor_y = tensors("train")
    validation_tensor_x, validation_tensor_y = tensors("validation")
    test_tensor_x, test_tensor_y = tensors("test")

    torch.manual_seed(training_seed)
    torch.set_num_threads(1)
    model = torch.nn.Sequential(
        torch.nn.Linear(len(FEATURE_NAMES), 32),
        torch.nn.ReLU(),
        torch.nn.Linear(32, 16),
        torch.nn.ReLU(),
        torch.nn.Linear(16, 8),
        torch.nn.ReLU(),
        torch.nn.Linear(8, 1),
        torch.nn.Sigmoid(),
    )
    optimizer = torch.optim.Adam(model.parameters(), lr=0.01, weight_decay=1e-4)
    best_state: dict[str, Any] | None = None
    best_validation = math.inf
    best_epoch = 0
    stale_epochs = 0
    for epoch in range(2_000):
        model.train()
        optimizer.zero_grad()
        prediction = model(train_tensor_x)
        element_loss = torch.nn.functional.smooth_l1_loss(
            prediction,
            train_tensor_y,
            reduction="none",
            beta=0.04,
        )
        loss = element_loss.mean()
        loss.backward()
        optimizer.step()

        model.eval()
        with torch.no_grad():
            validation_prediction = model(validation_tensor_x)
            validation_mae = float(
                torch.mean(torch.abs(validation_prediction - validation_tensor_y)).item()
            )
        if validation_mae + 1e-7 < best_validation:
            best_validation = validation_mae
            best_epoch = epoch
            best_state = {key: value.detach().clone() for key, value in model.state_dict().items()}
            stale_epochs = 0
        else:
            stale_epochs += 1
        if epoch >= 300 and stale_epochs >= 300:
            break
    if best_state is None:
        raise RuntimeError("training did not produce a model state")
    model.load_state_dict(best_state)
    model.eval()
    with torch.no_grad():
        train_predictions = model(train_tensor_x).numpy().reshape(-1)
        validation_predictions = model(validation_tensor_x).numpy().reshape(-1)
        test_predictions = model(test_tensor_x).numpy().reshape(-1)

    test_targets = np.asarray(
        [example.target_ratio for example in split_examples["test"]],
        dtype=np.float32,
    )
    validation_targets = np.asarray(
        [example.target_ratio for example in split_examples["validation"]],
        dtype=np.float32,
    )
    training_median = float(np.median(train_y))
    ratio_baseline_predictions = np.full_like(test_targets, 0.3)
    median_baseline_predictions = np.full_like(test_targets, training_median)
    validation_median_predictions = np.full_like(validation_targets, training_median)
    model_mae = _weighted_mean_absolute_error(test_predictions, test_targets)
    ratio_baseline_mae = _weighted_mean_absolute_error(ratio_baseline_predictions, test_targets)
    median_baseline_mae = _weighted_mean_absolute_error(median_baseline_predictions, test_targets)
    model_frame_mae = _frame_mae(test_predictions, split_examples["test"])
    ratio_baseline_frame_mae = _frame_mae(ratio_baseline_predictions, split_examples["test"])
    median_baseline_frame_mae = _frame_mae(median_baseline_predictions, split_examples["test"])
    validation_model_mae = _weighted_mean_absolute_error(
        validation_predictions,
        validation_targets,
    )
    validation_median_mae = _weighted_mean_absolute_error(
        validation_median_predictions,
        validation_targets,
    )
    validation_model_frame_mae = _frame_mae(
        validation_predictions,
        split_examples["validation"],
    )
    validation_median_frame_mae = _frame_mae(
        validation_median_predictions,
        split_examples["validation"],
    )
    promotion_eligible = promotion_is_eligible(
        test_example_count=len(split_examples["test"]),
        test_media_count=len(split_keys["test"]),
        model_test_mae_ratio=model_mae,
        ratio_baseline_test_mae_ratio=ratio_baseline_mae,
        median_baseline_test_mae_ratio=median_baseline_mae,
        model_test_mae_frames=model_frame_mae,
        ratio_baseline_test_mae_frames=ratio_baseline_frame_mae,
        median_baseline_test_mae_frames=median_baseline_frame_mae,
        model_validation_mae_ratio=validation_model_mae,
        median_baseline_validation_mae_ratio=validation_median_mae,
        model_validation_mae_frames=validation_model_frame_mae,
        median_baseline_validation_mae_frames=validation_median_frame_mae,
    )

    layers: list[dict[str, Any]] = []
    modules = list(model)
    for index, module in enumerate(modules):
        if not isinstance(module, torch.nn.Linear):
            continue
        following = modules[index + 1] if index + 1 < len(modules) else None
        activation = "relu" if isinstance(following, torch.nn.ReLU) else "sigmoid"
        layers.append(
            {
                "activation": activation,
                "weights": module.weight.detach().numpy().astype(float).tolist(),
                "bias": module.bias.detach().numpy().astype(float).tolist(),
            }
        )

    confidence = max(0.0, min(1.0, 1.0 - (model_mae / 0.5)))
    artifact = {
        "schema": SCHEMA,
        "model_id": MODEL_ID,
        "model_version": MODEL_VERSION,
        "purpose": MODEL_PURPOSE,
        "timing_domain": TIMING_DOMAIN,
        "offline": True,
        "code_license": "taption-proprietary",
        "model_license": "taption-proprietary",
        "feature_names": list(FEATURE_NAMES),
        "normalization": {
            "mean": mean.astype(float).tolist(),
            "scale": scale.astype(float).tolist(),
        },
        "layers": layers,
        "confidence": confidence,
        "training": {
            "split_seed": split_seed,
            "training_seed": training_seed,
            "best_epoch": best_epoch,
            "loss": "smooth_l1_beta_0.04",
            "example_weighting": "uniform_boundary",
            "media_count": len(set(example.media_key for example in examples)),
            "example_count": len(examples),
            "split_media_count": {name: len(keys) for name, keys in split_keys.items()},
            "split_example_count": {
                name: len(values) for name, values in split_examples.items()
            },
            "source_revision": example_source_revision(examples),
        },
        "validation": {
            "model_test_mae_ratio": model_mae,
            "model_test_mae_frames": model_frame_mae,
            "ratio_30_70_test_mae_ratio": ratio_baseline_mae,
            "ratio_30_70_test_mae_frames": ratio_baseline_frame_mae,
            "training_median_ratio": training_median,
            "training_median_test_mae_ratio": median_baseline_mae,
            "training_median_test_mae_frames": median_baseline_frame_mae,
            "validation_mae_ratio": validation_model_mae,
            "training_median_validation_mae_ratio": validation_median_mae,
            "validation_mae_frames": validation_model_frame_mae,
            "training_median_validation_mae_frames": validation_median_frame_mae,
            "promotion_eligible": promotion_eligible,
        },
    }
    report = {
        "artifact": artifact,
        "split_keys": {name: sorted(keys) for name, keys in split_keys.items()},
        "metrics": {
            "train_mae_ratio": _weighted_mean_absolute_error(train_predictions, train_y),
            "validation_mae_ratio": validation_model_mae,
            "test_mae_ratio": model_mae,
        },
    }
    return artifact, report


def _write_json(path: Path, value: Any) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(
        json.dumps(value, ensure_ascii=False, indent=2, sort_keys=True) + "\n",
        encoding="utf-8",
    )


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--truth-table", type=Path, required=True)
    parser.add_argument("--repo-root", type=Path, default=Path(__file__).resolve().parents[2])
    parser.add_argument("--artifact", type=Path, required=True)
    parser.add_argument("--report", type=Path, required=True)
    parser.add_argument("--example-cache", type=Path)
    parser.add_argument("--workers", type=int, default=max(1, min(8, os.cpu_count() or 1)))
    parser.add_argument("--max-media", type=int, default=0)
    parser.add_argument("--split-seed", type=int, default=20260811)
    parser.add_argument("--training-seed", type=int, default=20260812)
    parser.add_argument("--allow-unpromoted-artifact", action="store_true")
    args = parser.parse_args()

    failures: dict[str, str] = {}
    if args.example_cache and args.example_cache.is_file():
        cache = json.loads(args.example_cache.read_text(encoding="utf-8"))
        examples = [BoundaryExample.from_json(value) for value in cache["examples"]]
        media_count = int(cache.get("media_count") or 0)
    else:
        media = load_media_rows(args.truth_table)
        if args.max_media > 0:
            media = sorted(media, key=lambda item: item.media_key)[: args.max_media]
        media_count = len(media)
        with tempfile.TemporaryDirectory(prefix="taption-boundary-training-") as temporary:
            vad_library = compile_vad_library(args.repo_root, Path(temporary))
            examples, failures = extract_examples(media, vad_library, args.workers)
        if args.example_cache:
            _write_json(
                args.example_cache,
                {
                    "schema": "taption.subtitle_boundary_training_examples.v1",
                    "media_count": media_count,
                    "failure_count": len(failures),
                    "failures": failures,
                    "feature_names": list(FEATURE_NAMES),
                    "examples": [example.as_json() for example in examples],
                },
            )

    artifact, report = train_model(
        examples,
        split_seed=args.split_seed,
        training_seed=args.training_seed,
    )
    report.update(
        {
            "schema": "taption.subtitle_boundary_training_report.v1",
            "input_media_count": media_count,
            "labeled_media_count": len(set(example.media_key for example in examples)),
            "failure_count": len(failures),
            "failures": failures,
        }
    )
    _write_json(args.report, report)
    eligible = bool(artifact["validation"]["promotion_eligible"])
    if eligible or args.allow_unpromoted_artifact:
        _write_json(args.artifact, artifact)
    print(
        json.dumps(
            {
                "media_count": media_count,
                "labeled_media_count": report["labeled_media_count"],
                "example_count": len(examples),
                "failure_count": len(failures),
                "model_test_mae_ratio": artifact["validation"]["model_test_mae_ratio"],
                "ratio_30_70_test_mae_ratio": artifact["validation"]["ratio_30_70_test_mae_ratio"],
                "training_median_test_mae_ratio": artifact["validation"]["training_median_test_mae_ratio"],
                "model_test_mae_frames": artifact["validation"]["model_test_mae_frames"],
                "promotion_eligible": eligible,
                "artifact_written": eligible or args.allow_unpromoted_artifact,
            },
            sort_keys=True,
        )
    )
    return 0 if eligible else 2


if __name__ == "__main__":
    raise SystemExit(main())
