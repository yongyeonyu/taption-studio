#!/usr/bin/env python3
"""Audit the Whisper VAD benchmark artifact before VAD can become default."""

from __future__ import annotations

import argparse
import hashlib
import json
from pathlib import Path
import sys
from typing import Any, Sequence


DEFAULT_MANIFEST = Path(
    ".agents/skills/taption-speech-ai/references/whisper-vad-benchmark-gate.json"
)
REQUIRED_VARIANTS = (
    "baseline_no_vad_windows",
    "vad_raw_windows",
    "vad_overlap_merge_windows",
)
VAD_VARIANTS = (
    "vad_raw_windows",
    "vad_overlap_merge_windows",
)
COMPLETE_VARIANT_STATUSES = {"ok", "accepted", "complete"}
IDENTITY_FIELDS = (
    "media_sha256",
    "duration_sec",
    "clip_start_sec",
    "clip_end_sec",
    "language_code",
    "audio_preprocessing_mode",
    "model_id",
    "runtime_variant",
    "device_id",
)
QUALITY_METRICS = (
    "wer",
    "cer",
    "timestamp_drift_p95_sec",
    "timestamp_drift_max_sec",
    "missed_speech_range_count",
    "speech_coverage_ratio",
)
LOWER_IS_BETTER = {
    "wer",
    "cer",
    "timestamp_drift_p95_sec",
    "timestamp_drift_max_sec",
    "missed_speech_range_count",
}
HIGHER_IS_BETTER = {"speech_coverage_ratio"}
METRIC_MISMATCH_TOLERANCE = 1e-6
METRIC_ALIASES = {
    "elapsed_sec": ("elapsed_sec", "final_elapsed_sec", "recognition_elapsed_after_prepare_sec"),
    "first_visible_draft_latency_sec": (
        "first_visible_draft_latency_sec",
        "recognition_first_visible_draft_latency_sec",
    ),
    "runtime_transcription_elapsed_sec": ("runtime_transcription_elapsed_sec",),
    "runtime_window_elapsed_sec": ("runtime_window_elapsed_sec",),
    "whisper_real_time_factor": ("whisper_real_time_factor", "real_time_factor"),
    "recognized_subtitle_count": ("recognized_subtitle_count", "subtitle_count"),
    "process_rss_peak_bytes": ("process_rss_peak_bytes",),
    "peak_memory_mb": ("peak_memory_mb",),
}


def normalize_vad_policy(value: Any) -> str:
    if not isinstance(value, str):
        return ""
    normalized = value.strip().lower().replace("-", "_")
    if normalized in {
        "disabled",
        "no_vad",
        "baseline_no_vad_windows",
        "fixed_windows",
        "duration_windows",
    }:
        return "disabled"
    if normalized in {"raw", "enabled_raw", "vad_raw", "vad_raw_windows", "raw_detector_ranges"}:
        return "raw"
    if normalized in {
        "overlap_merge",
        "enabled_overlap_merge",
        "vad_overlap_merge",
        "vad_overlap_merge_windows",
        "vad_windows_with_overlap_merge",
        "padded_overlap_merge",
        "enabled",
    }:
        return "overlap_merge"
    return ""


def expected_vad_policy(variant_id: str) -> str:
    return {
        "baseline_no_vad_windows": "disabled",
        "vad_raw_windows": "raw",
        "vad_overlap_merge_windows": "overlap_merge",
    }.get(variant_id, "")


def first_policy_value(*payloads: dict[str, Any]) -> str:
    for payload in payloads:
        for key in ("proof_vad_policy", "vad_window_policy", "vad_policy", "vad_stt_window_policy", "window_strategy"):
            policy = normalize_vad_policy(payload.get(key))
            if policy:
                return policy
    return ""


def load_json(path: Path) -> dict[str, Any]:
    try:
        payload = json.loads(path.read_text(encoding="utf-8"))
    except (FileNotFoundError, json.JSONDecodeError):
        return {}
    return payload if isinstance(payload, dict) else {}


def sha256_file(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as handle:
        for chunk in iter(lambda: handle.read(1024 * 1024), b""):
            digest.update(chunk)
    return digest.hexdigest()


def resolve_path(repo_root: Path, manifest_path: Path, value: Any) -> Path | None:
    if not isinstance(value, str) or not value:
        return None
    path = Path(value)
    if path.is_absolute():
        return path
    manifest_relative = manifest_path.parent / path
    if manifest_relative.exists():
        return manifest_relative
    return repo_root / path


def first_value(*payloads: dict[str, Any], keys: tuple[str, ...] | list[str]) -> Any:
    for payload in payloads:
        if not isinstance(payload, dict):
            continue
        for key in keys:
            if key in payload and payload[key] not in ("", None):
                return payload[key]
    return None


def as_float(value: Any) -> float | None:
    if isinstance(value, bool) or value is None:
        return None
    try:
        return float(value)
    except (TypeError, ValueError):
        return None


def as_int(value: Any) -> int | None:
    if isinstance(value, bool) or value is None:
        return None
    try:
        return int(value)
    except (TypeError, ValueError):
        return None


def normalized_transcript_text(value: str) -> str:
    return " ".join(value.casefold().split())


def word_tokens(value: str) -> list[str]:
    return normalized_transcript_text(value).split()


def character_tokens(value: str) -> list[str]:
    return [character for character in normalized_transcript_text(value) if not character.isspace()]


def edit_distance(lhs: Sequence[str], rhs: Sequence[str]) -> int:
    if not lhs:
        return len(rhs)
    if not rhs:
        return len(lhs)

    previous = list(range(len(rhs) + 1))
    for lhs_index, lhs_token in enumerate(lhs, start=1):
        current = [lhs_index]
        for rhs_index, rhs_token in enumerate(rhs, start=1):
            substitution_cost = 0 if lhs_token == rhs_token else 1
            current.append(
                min(
                    previous[rhs_index] + 1,
                    current[rhs_index - 1] + 1,
                    previous[rhs_index - 1] + substitution_cost,
                )
            )
        previous = current
    return previous[-1]


def error_rate(reference_tokens: Sequence[str], hypothesis_tokens: Sequence[str]) -> float | None:
    if not reference_tokens:
        return 0.0 if not hypothesis_tokens else 1.0
    return edit_distance(reference_tokens, hypothesis_tokens) / len(reference_tokens)


def metrics_match(lhs: float, rhs: float) -> bool:
    return abs(lhs - rhs) <= METRIC_MISMATCH_TOLERANCE


def percentile_nearest_rank(values: Sequence[float], percentile: float) -> float | None:
    if not values:
        return None
    ordered = sorted(values)
    rank = max(1, int((percentile / 100.0) * len(ordered) + 0.999999))
    return ordered[min(rank - 1, len(ordered) - 1)]


def load_transcript_payload(path: Path | None) -> Any:
    if path is None or not path.exists():
        return None
    raw_text = path.read_text(encoding="utf-8", errors="ignore")
    if path.suffix.lower() == ".json":
        try:
            return json.loads(raw_text)
        except json.JSONDecodeError:
            return raw_text
    return raw_text


def timed_rows_from_payload(payload: Any) -> list[dict[str, Any]]:
    if isinstance(payload, dict):
        raw_rows = (
            payload.get("rows")
            or payload.get("segments")
            or payload.get("captions")
            or payload.get("subtitles")
        )
    elif isinstance(payload, list):
        raw_rows = payload
    else:
        raw_rows = None
    if not isinstance(raw_rows, list):
        return []

    rows: list[dict[str, Any]] = []
    for item in raw_rows:
        if not isinstance(item, dict):
            continue
        start = as_float(
            item.get("start")
            if "start" in item
            else item.get("start_sec", item.get("startSeconds"))
        )
        end = as_float(
            item.get("end")
            if "end" in item
            else item.get("end_sec", item.get("endSeconds"))
        )
        text = str(item.get("text") or item.get("caption") or item.get("transcript") or "")
        if start is None or end is None or end <= start:
            continue
        rows.append({"start": start, "end": end, "text": text})
    rows.sort(key=lambda row: (row["start"], row["end"], row["text"]))
    return rows


def transcript_text_from_payload(payload: Any) -> str:
    if isinstance(payload, str):
        return payload
    rows = timed_rows_from_payload(payload)
    if rows:
        return "\n".join(str(row.get("text") or "") for row in rows)
    if isinstance(payload, dict):
        text = payload.get("text") or payload.get("transcript")
        if isinstance(text, str):
            return text
    return ""


def range_overlap_duration(lhs: dict[str, Any], rhs: dict[str, Any]) -> float:
    return max(0.0, min(lhs["end"], rhs["end"]) - max(lhs["start"], rhs["start"]))


def total_duration(rows: Sequence[dict[str, Any]]) -> float:
    return sum(max(0.0, row["end"] - row["start"]) for row in rows)


def compute_transcript_scores(
    reference_path: Path | None,
    reference_timed_path: Path | None,
    hypothesis_path: Path | None,
    hypothesis_timed_path: Path | None,
) -> dict[str, Any]:
    reference_payload = load_transcript_payload(reference_timed_path) if reference_timed_path else None
    if reference_payload is None:
        reference_payload = load_transcript_payload(reference_path)
    hypothesis_payload = load_transcript_payload(hypothesis_timed_path) if hypothesis_timed_path else None
    if hypothesis_payload is None:
        hypothesis_payload = load_transcript_payload(hypothesis_path)

    reference_text = transcript_text_from_payload(reference_payload)
    hypothesis_text = transcript_text_from_payload(hypothesis_payload)
    metrics: dict[str, float] = {}
    counts: dict[str, int] = {}

    if reference_payload is not None and hypothesis_payload is not None and (reference_text or hypothesis_text):
        reference_words = word_tokens(reference_text)
        hypothesis_words = word_tokens(hypothesis_text)
        reference_characters = character_tokens(reference_text)
        hypothesis_characters = character_tokens(hypothesis_text)
        word_errors = edit_distance(reference_words, hypothesis_words)
        character_errors = edit_distance(reference_characters, hypothesis_characters)
        counts.update(
            {
                "reference_word_count": len(reference_words),
                "hypothesis_word_count": len(hypothesis_words),
                "word_error_count": word_errors,
                "reference_char_count": len(reference_characters),
                "hypothesis_char_count": len(hypothesis_characters),
                "char_error_count": character_errors,
            }
        )
        wer = error_rate(reference_words, hypothesis_words)
        cer = error_rate(reference_characters, hypothesis_characters)
        if wer is not None:
            metrics["wer"] = wer
        if cer is not None:
            metrics["cer"] = cer

    reference_rows = timed_rows_from_payload(reference_payload)
    hypothesis_rows = timed_rows_from_payload(hypothesis_payload)
    if reference_rows and hypothesis_rows:
        drifts = [
            max(
                abs(reference_row["start"] - hypothesis_row["start"]),
                abs(reference_row["end"] - hypothesis_row["end"]),
            )
            for reference_row, hypothesis_row in zip(reference_rows, hypothesis_rows)
        ]
        drift_p95 = percentile_nearest_rank(drifts, 95.0)
        if drift_p95 is not None:
            metrics["timestamp_drift_p95_sec"] = drift_p95
        if drifts:
            metrics["timestamp_drift_max_sec"] = max(drifts)

        missed_ranges = 0
        covered_duration = 0.0
        for reference_row in reference_rows:
            overlaps = [range_overlap_duration(reference_row, row) for row in hypothesis_rows]
            best_overlap = max(overlaps) if overlaps else 0.0
            if best_overlap <= 0:
                missed_ranges += 1
            covered_duration += min(best_overlap, max(0.0, reference_row["end"] - reference_row["start"]))
        reference_duration = total_duration(reference_rows)
        metrics["missed_speech_range_count"] = float(missed_ranges)
        metrics["speech_coverage_ratio"] = covered_duration / reference_duration if reference_duration > 0 else 0.0
        counts.update(
            {
                "reference_timed_row_count": len(reference_rows),
                "hypothesis_timed_row_count": len(hypothesis_rows),
            }
        )

    return {
        "available": bool(metrics),
        "metrics": metrics,
        "counts": counts,
        "method": "levenshtein_text_and_row_order_timestamp_alignment",
    }


def variant_entries(manifest: dict[str, Any]) -> tuple[list[tuple[str, dict[str, Any]]], list[str]]:
    raw_variants: Any = manifest.get("variants")
    if raw_variants is None:
        raw_variants = manifest.get("runs")

    duplicate_ids: list[str] = []
    entries: list[tuple[str, dict[str, Any]]] = []
    seen: set[str] = set()

    if isinstance(raw_variants, dict):
        iterable = raw_variants.items()
    elif isinstance(raw_variants, list):
        iterable = ((str(item.get("id") or item.get("variant_id") or ""), item) for item in raw_variants)
    else:
        iterable = (
            (variant_id, manifest.get(variant_id))
            for variant_id in REQUIRED_VARIANTS
            if isinstance(manifest.get(variant_id), dict)
        )

    for variant_id, payload in iterable:
        if not isinstance(payload, dict) or not variant_id:
            continue
        if variant_id in seen:
            duplicate_ids.append(variant_id)
        seen.add(variant_id)
        entries.append((variant_id, payload))
    return entries, duplicate_ids


def inspect_proof_log(path: Path | None) -> dict[str, Any]:
    if path is None:
        return {"path": "", "exists": False, "completed_ok": False, "failures": [], "blockers": ["proof_log_missing"]}
    if not path.exists():
        return {"path": str(path), "exists": False, "completed_ok": False, "failures": [], "blockers": ["proof_log_missing"]}

    invalid_lines: list[int] = []
    completed: dict[str, Any] | None = None
    line_count = 0
    for line_number, raw_line in enumerate(path.read_text(encoding="utf-8", errors="ignore").splitlines(), start=1):
        if not raw_line.strip():
            continue
        line_count += 1
        try:
            record = json.loads(raw_line)
        except json.JSONDecodeError:
            invalid_lines.append(line_number)
            continue
        if isinstance(record, dict) and record.get("event") == "whisper_progressive_proof_completed":
            completed = record

    failures: list[str] = []
    blockers: list[str] = []
    if invalid_lines:
        failures.append("proof_log_invalid_json")
    if completed is None:
        blockers.append("proof_log_completed_event_missing")
    elif completed.get("status") != "ok":
        failures.append("proof_log_completed_status_not_ok")
    if isinstance(completed, dict) and completed.get("failures"):
        failures.append("proof_log_completed_failures_not_empty")

    return {
        "path": str(path),
        "exists": True,
        "line_count": line_count,
        "completed_ok": completed is not None and completed.get("status") == "ok" and not completed.get("failures"),
        "completed_record": completed or {},
        "invalid_json_lines": invalid_lines,
        "failures": failures,
        "blockers": blockers,
    }


def inspect_raw_stall_diagnostic_proof_log(path: Path | None) -> dict[str, Any]:
    if path is None:
        return {
            "path": "",
            "exists": False,
            "line_count": 0,
            "invalid_json_lines": [],
            "event_counts": {},
            "requested_seen": False,
            "prewarm_completed_seen": False,
            "placeholder_installed_seen": False,
            "review_snapshot_count": 0,
            "user_edit_simulated_count": 0,
            "simulated_edit_hash_matches": None,
            "completed_seen": False,
            "failures": [],
            "blockers": [],
        }
    if not path.exists():
        return {
            "path": str(path),
            "exists": False,
            "line_count": 0,
            "invalid_json_lines": [],
            "event_counts": {},
            "requested_seen": False,
            "prewarm_completed_seen": False,
            "placeholder_installed_seen": False,
            "review_snapshot_count": 0,
            "user_edit_simulated_count": 0,
            "simulated_edit_hash_matches": None,
            "completed_seen": False,
            "failures": [],
            "blockers": [],
        }

    invalid_lines: list[int] = []
    event_counts: dict[str, int] = {}
    requested: dict[str, Any] | None = None
    last_record: dict[str, Any] | None = None
    simulated_edit_hash_matches: bool | None = None
    max_window_sequence: int | None = None
    max_generated_through_sec: float | None = None
    max_progress_fraction: float | None = None
    max_visible_draft_snapshot_count: int | None = None
    max_recognized_subtitle_count: int | None = None
    max_planned_window_count: int | None = None
    requested_duration_sec: float | None = None
    line_count = 0

    for line_number, raw_line in enumerate(path.read_text(encoding="utf-8", errors="ignore").splitlines(), start=1):
        if not raw_line.strip():
            continue
        line_count += 1
        try:
            record = json.loads(raw_line)
        except json.JSONDecodeError:
            invalid_lines.append(line_number)
            continue
        if not isinstance(record, dict):
            invalid_lines.append(line_number)
            continue
        last_record = record
        event = str(record.get("event") or "")
        event_counts[event] = event_counts.get(event, 0) + 1
        if event == "whisper_progressive_proof_requested":
            requested = record
            requested_duration_sec = as_float(record.get("duration_sec"))
        if event == "whisper_progressive_proof_user_edit_simulated":
            simulated_edit_hash_matches = record.get("edited_text_hash_matches") is True
        if event == "whisper_progressive_review_snapshot":
            window_sequence = as_int(record.get("window_sequence"))
            planned_window_count = as_int(record.get("planned_window_count"))
            generated_through = as_float(record.get("generated_through"))
            progress_fraction = as_float(record.get("progress_fraction"))
            visible_count = as_int(record.get("visible_draft_snapshot_count"))
            recognized_count = as_int(record.get("recognized_subtitle_count"))
            if window_sequence is not None:
                max_window_sequence = max(max_window_sequence or 0, window_sequence)
            if planned_window_count is not None:
                max_planned_window_count = max(max_planned_window_count or 0, planned_window_count)
            if generated_through is not None:
                max_generated_through_sec = max(max_generated_through_sec or 0.0, generated_through)
            if progress_fraction is not None:
                max_progress_fraction = max(max_progress_fraction or 0.0, progress_fraction)
            if visible_count is not None:
                max_visible_draft_snapshot_count = max(max_visible_draft_snapshot_count or 0, visible_count)
            if recognized_count is not None:
                max_recognized_subtitle_count = max(max_recognized_subtitle_count or 0, recognized_count)

    remaining_window_count = (
        max(0, max_planned_window_count - max_window_sequence)
        if max_planned_window_count is not None and max_window_sequence is not None
        else None
    )
    window_completion_ratio = (
        max_window_sequence / max_planned_window_count
        if max_window_sequence is not None and max_planned_window_count
        else None
    )
    generated_through_ratio = (
        max_generated_through_sec / requested_duration_sec
        if max_generated_through_sec is not None and requested_duration_sec and requested_duration_sec > 0
        else None
    )
    planned_windows_per_minute = (
        max_planned_window_count / (requested_duration_sec / 60.0)
        if max_planned_window_count is not None and requested_duration_sec and requested_duration_sec > 0
        else None
    )
    observed_windows_per_generated_minute = (
        max_window_sequence / (max_generated_through_sec / 60.0)
        if max_window_sequence is not None and max_generated_through_sec and max_generated_through_sec > 0
        else None
    )
    fragmentation_status = ""
    if max_planned_window_count is not None:
        if max_planned_window_count >= 100:
            fragmentation_status = "pathological_window_count"
        elif planned_windows_per_minute is not None and planned_windows_per_minute > 12:
            fragmentation_status = "high_window_density"
        else:
            fragmentation_status = "measured"

    return {
        "path": str(path),
        "exists": True,
        "line_count": line_count,
        "invalid_json_lines": invalid_lines,
        "event_counts": event_counts,
        "requested_seen": requested is not None,
        "requested_status": str((requested or {}).get("status") or ""),
        "requested_vad_policy": first_policy_value(requested or {}),
        "requested_variant_id": str((requested or {}).get("vad_benchmark_variant_id") or ""),
        "simulate_user_edit_requested": (requested or {}).get("simulate_user_edit") is True,
        "prewarm_completed_seen": event_counts.get("whisper_progressive_proof_prewarm_completed", 0) > 0,
        "placeholder_installed_seen": event_counts.get("whisper_progressive_placeholder_timeline_installed", 0) > 0,
        "review_snapshot_count": event_counts.get("whisper_progressive_review_snapshot", 0),
        "user_edit_simulated_count": event_counts.get("whisper_progressive_proof_user_edit_simulated", 0),
        "simulated_edit_hash_matches": simulated_edit_hash_matches,
        "completed_seen": event_counts.get("whisper_progressive_proof_completed", 0) > 0,
        "requested_duration_sec": requested_duration_sec,
        "max_planned_window_count": max_planned_window_count,
        "max_window_sequence": max_window_sequence,
        "remaining_window_count": remaining_window_count,
        "window_completion_ratio": window_completion_ratio,
        "max_generated_through_sec": max_generated_through_sec,
        "generated_through_ratio": generated_through_ratio,
        "max_progress_fraction": max_progress_fraction,
        "planned_windows_per_minute": planned_windows_per_minute,
        "observed_windows_per_generated_minute": observed_windows_per_generated_minute,
        "fragmentation_status": fragmentation_status,
        "max_visible_draft_snapshot_count": max_visible_draft_snapshot_count,
        "max_recognized_subtitle_count": max_recognized_subtitle_count,
        "last_event": str((last_record or {}).get("event") or ""),
        "last_status": str((last_record or {}).get("status") or ""),
        "last_timestamp": str((last_record or {}).get("timestamp") or ""),
        "failures": [],
        "blockers": [],
    }


def field_from_variant(
    manifest: dict[str, Any],
    variant: dict[str, Any],
    summary: dict[str, Any],
    proof_record: dict[str, Any],
    key: str,
) -> Any:
    shared = manifest.get("shared_fixture") if isinstance(manifest.get("shared_fixture"), dict) else {}
    media = manifest.get("media") if isinstance(manifest.get("media"), dict) else {}
    model = manifest.get("model") if isinstance(manifest.get("model"), dict) else {}
    root_aliases = {
        "media_sha256": ("media_sha256", "sha256"),
        "duration_sec": ("duration_sec",),
        "clip_start_sec": ("clip_start_sec",),
        "clip_end_sec": ("clip_end_sec",),
        "language_code": ("language_code", "locale"),
        "audio_preprocessing_mode": ("audio_preprocessing_mode", "preprocessing_id"),
        "model_id": ("model_id", "id"),
        "runtime_variant": ("runtime_variant",),
        "device_id": ("device_id",),
    }
    if key in METRIC_ALIASES:
        return first_value(variant, summary, proof_record, keys=METRIC_ALIASES[key])
    if key in root_aliases:
        return first_value(
            variant,
            shared,
            media,
            model,
            proof_record,
            manifest,
            keys=root_aliases[key],
        )
    return first_value(variant, summary, proof_record, keys=(key,))


def file_hash_status(path: Path | None, expected_hash: Any, *, label: str) -> tuple[list[str], list[str], str]:
    failures: list[str] = []
    blockers: list[str] = []
    if path is None:
        blockers.append(f"{label}_path_missing")
        return failures, blockers, ""
    if not path.exists():
        blockers.append(f"{label}_file_missing")
        return failures, blockers, ""
    actual_hash = sha256_file(path)
    if isinstance(expected_hash, str) and expected_hash and expected_hash != actual_hash:
        failures.append(f"{label}_sha256_mismatch")
    return failures, blockers, actual_hash


def optional_file_hash_status(path: Path | None, expected_hash: Any, *, label: str) -> tuple[list[str], list[str], str]:
    if path is None and not expected_hash:
        return [], [], ""
    return file_hash_status(path, expected_hash, label=label)


def audit(repo_root: Path, manifest_path: Path) -> dict[str, Any]:
    repo_root = repo_root.resolve()
    manifest_path = manifest_path if manifest_path.is_absolute() else repo_root / manifest_path
    manifest = load_json(manifest_path)

    failures: list[str] = []
    blockers: list[str] = []
    if not manifest:
        return {
            "status": "fail",
            "accepted": False,
            "safely_blocked": False,
            "manifest_path": str(manifest_path),
            "failures": ["manifest_missing_or_invalid_json"],
            "blockers": [],
        }

    manifest_status = str(manifest.get("status") or "")
    manifest_declares_blocked = manifest_status.startswith("blocked")
    entries, duplicate_ids = variant_entries(manifest)
    variants = dict(entries)
    if duplicate_ids:
        failures.append("duplicate_variant_ids")
    missing_variants = [variant_id for variant_id in REQUIRED_VARIANTS if variant_id not in variants]
    if missing_variants:
        failures.append("required_variant_missing")

    reference = manifest.get("reference") if isinstance(manifest.get("reference"), dict) else {}
    reference_path = resolve_path(
        repo_root,
        manifest_path,
        reference.get("path") or manifest.get("reference_transcript_path"),
    )
    reference_timed_path = resolve_path(
        repo_root,
        manifest_path,
        reference.get("timed_path")
        or reference.get("timed_transcript_path")
        or reference.get("reference_timed_transcript_path")
        or manifest.get("reference_timed_transcript_path"),
    )
    expected_reference_hash = reference.get("sha256") or manifest.get("reference_transcript_sha256")
    expected_reference_timed_hash = (
        reference.get("timed_sha256")
        or reference.get("timed_transcript_sha256")
        or reference.get("reference_timed_transcript_sha256")
        or manifest.get("reference_timed_transcript_sha256")
    )
    reference_failures, reference_blockers, actual_reference_hash = file_hash_status(
        reference_path,
        expected_reference_hash,
        label="reference_transcript",
    )
    reference_timed_failures, reference_timed_blockers, actual_reference_timed_hash = optional_file_hash_status(
        reference_timed_path,
        expected_reference_timed_hash,
        label="reference_timed_transcript",
    )
    reference_status = str(reference.get("status") or manifest.get("reference_status") or "")
    if reference_status and reference_status not in {"accepted", "ok", "complete", "ready"}:
        blockers.append("reference_transcript_not_accepted")
    failures.extend(reference_failures)
    failures.extend(reference_timed_failures)
    blockers.extend(reference_blockers)
    blockers.extend(reference_timed_blockers)

    tolerances = manifest.get("tolerances") if isinstance(manifest.get("tolerances"), dict) else {}
    quality_tolerance = {
        "wer": as_float(tolerances.get("max_wer_regression")) or 0.0,
        "cer": as_float(tolerances.get("max_cer_regression")) or 0.0,
        "timestamp_drift_p95_sec": as_float(tolerances.get("max_timestamp_drift_p95_regression_sec")) or 0.0,
        "timestamp_drift_max_sec": as_float(tolerances.get("max_timestamp_drift_max_regression_sec")) or 0.0,
        "missed_speech_range_count": as_float(tolerances.get("max_missed_speech_range_regression")) or 0.0,
        "speech_coverage_ratio": as_float(tolerances.get("max_speech_coverage_regression")) or 0.0,
    }
    timestamp_hard_ceiling = as_float(tolerances.get("timestamp_drift_max_ceiling_sec"))
    if timestamp_hard_ceiling is None:
        timestamp_hard_ceiling = 0.12

    variant_summaries: dict[str, dict[str, Any]] = {}
    identity_values: dict[str, dict[str, Any]] = {field: {} for field in IDENTITY_FIELDS}

    for variant_id in REQUIRED_VARIANTS:
        variant = variants.get(variant_id) or {}
        variant_status = str(variant.get("status") or manifest.get("status") or "")
        summary_path = resolve_path(repo_root, manifest_path, variant.get("analysis_summary_path") or variant.get("summary_path"))
        summary = load_json(summary_path) if summary_path else {}
        proof_log_path = resolve_path(repo_root, manifest_path, variant.get("proof_log"))
        proof_log = inspect_proof_log(proof_log_path)
        raw_stall_diagnostic_proof_log_path = resolve_path(
            repo_root,
            manifest_path,
            variant.get("raw_stall_diagnostic_proof_log"),
        )
        raw_stall_diagnostic_proof_log = inspect_raw_stall_diagnostic_proof_log(
            raw_stall_diagnostic_proof_log_path
        )
        variant_claims_complete = (
            variant_status in COMPLETE_VARIANT_STATUSES
            and not manifest_declares_blocked
        )
        expected_policy = expected_vad_policy(variant_id)
        row_policy = first_policy_value(variant, summary)
        proof_log_record = proof_log.get("completed_record") if isinstance(proof_log.get("completed_record"), dict) else {}
        proof_log_policy = first_policy_value(proof_log_record)
        policy_issues: list[str] = []
        if not row_policy:
            policy_issues.append("vad_policy_missing_or_unknown")
        elif row_policy != expected_policy:
            policy_issues.append("vad_policy_unexpected")
        if proof_log_record:
            if not proof_log_policy:
                policy_issues.append("proof_log_vad_policy_missing")
            elif row_policy and proof_log_policy != row_policy:
                policy_issues.append("proof_log_vad_policy_mismatch")
        if variant_claims_complete:
            failures.extend(f"{variant_id}:{issue}" for issue in policy_issues)
        else:
            blockers.extend(f"{variant_id}:{issue}" for issue in policy_issues)
        if variant_claims_complete:
            failures.extend(f"{variant_id}:{failure}" for failure in proof_log["failures"])
            blockers.extend(f"{variant_id}:{blocker}" for blocker in proof_log["blockers"])
            if not proof_log["completed_ok"]:
                blockers.append(f"{variant_id}:proof_log_completed_ok_missing")
        else:
            blockers.extend(f"{variant_id}:{blocker}" for blocker in proof_log["blockers"])

        transcript_path = resolve_path(repo_root, manifest_path, variant.get("hypothesis_transcript_path"))
        transcript_failures, transcript_blockers, actual_transcript_hash = file_hash_status(
            transcript_path,
            variant.get("hypothesis_transcript_sha256"),
            label=f"{variant_id}_hypothesis_transcript",
        )
        if variant_claims_complete:
            failures.extend(transcript_failures)
            blockers.extend(transcript_blockers)
        else:
            blockers.extend(transcript_blockers)

        timed_transcript_path = resolve_path(repo_root, manifest_path, variant.get("hypothesis_timed_transcript_path"))
        timed_transcript_failures, timed_transcript_blockers, actual_timed_transcript_hash = optional_file_hash_status(
            timed_transcript_path,
            variant.get("hypothesis_timed_transcript_sha256"),
            label=f"{variant_id}_hypothesis_timed_transcript",
        )
        if variant_claims_complete:
            failures.extend(timed_transcript_failures)
            blockers.extend(timed_transcript_blockers)
        else:
            blockers.extend(timed_transcript_blockers)

        transcript_scores = compute_transcript_scores(
            reference_path,
            reference_timed_path,
            transcript_path,
            timed_transcript_path,
        )

        simulate_user_edit = first_value(
            variant,
            summary,
            proof_log_record,
            keys=("simulate_user_edit",),
        )
        if simulate_user_edit is not False:
            issue = (
                "simulate_user_edit_missing"
                if simulate_user_edit is None
                else "simulate_user_edit_not_false"
            )
            if variant_claims_complete:
                failures.append(f"{variant_id}:{issue}")
            else:
                blockers.append(f"{variant_id}:{issue}")

        fields: dict[str, Any] = {}
        for field in IDENTITY_FIELDS:
            fields[field] = field_from_variant(manifest, variant, summary, proof_log_record, field)
            if fields[field] in ("", None):
                blockers.append(f"{variant_id}:{field}_missing")
            else:
                identity_values[field][variant_id] = fields[field]

        metrics: dict[str, float] = {}
        reported_metrics: dict[str, float] = {}
        computed_metrics: dict[str, float] = {}
        metric_sources: dict[str, str] = {}
        metric_mismatches: list[dict[str, float | str]] = []
        for metric in QUALITY_METRICS:
            reported_value = as_float(field_from_variant(manifest, variant, summary, proof_log_record, metric))
            computed_value = as_float(transcript_scores["metrics"].get(metric))
            value = reported_value
            source = "reported"
            if reported_value is not None:
                reported_metrics[metric] = reported_value
            if computed_value is not None:
                computed_metrics[metric] = computed_value
                value = computed_value
                source = "computed_transcript"
                if reported_value is not None and not metrics_match(reported_value, computed_value):
                    mismatch = f"{metric}_reported_computed_mismatch"
                    metric_mismatches.append(
                        {
                            "metric": metric,
                            "reported": reported_value,
                            "computed": computed_value,
                            "tolerance": METRIC_MISMATCH_TOLERANCE,
                        }
                    )
                    if variant_claims_complete:
                        failures.append(f"{variant_id}:{mismatch}")
                    else:
                        blockers.append(f"{variant_id}:{mismatch}")
            if value is None:
                blockers.append(f"{variant_id}:{metric}_missing")
            else:
                metrics[metric] = value
                metric_sources[metric] = source

        timing: dict[str, float] = {}
        for metric in METRIC_ALIASES:
            value = as_float(field_from_variant(manifest, variant, summary, proof_log_record, metric))
            if value is not None:
                timing[metric] = value

        if variant_id in VAD_VARIANTS:
            vad_status = field_from_variant(manifest, variant, summary, proof_log_record, "vad_status")
            vad_runtime_status = field_from_variant(
                manifest,
                variant,
                summary,
                proof_log_record,
                "vad_runtime_status",
            )
            vad_elapsed = as_float(
                field_from_variant(
                    manifest,
                    variant,
                    summary,
                    proof_log_record,
                    "runtime_vad_elapsed_sec",
                )
            )
            vad_segments = as_int(
                field_from_variant(
                    manifest,
                    variant,
                    summary,
                    proof_log_record,
                    "vad_segment_count",
                )
            )
            vad_issues: list[str] = []
            if vad_status != "complete":
                vad_issues.append("vad_status_not_complete")
            if vad_runtime_status != "complete":
                vad_issues.append("vad_runtime_status_not_complete")
            if vad_elapsed is None or vad_elapsed <= 0:
                vad_issues.append("runtime_vad_elapsed_sec_not_positive")
            if vad_segments is None or vad_segments <= 0:
                vad_issues.append("vad_segment_count_not_positive")
            if variant_claims_complete:
                failures.extend(f"{variant_id}:{issue}" for issue in vad_issues)
            else:
                blockers.extend(f"{variant_id}:{issue}" for issue in vad_issues)

        if "timestamp_drift_max_sec" in metrics and metrics["timestamp_drift_max_sec"] > timestamp_hard_ceiling:
            failures.append(f"{variant_id}:timestamp_drift_max_sec_exceeds_ceiling")

        variant_summaries[variant_id] = {
            "status": variant_status,
            "proof_log": proof_log,
            "raw_stall_diagnostic_proof_log": raw_stall_diagnostic_proof_log,
            "analysis_summary_path": str(summary_path) if summary_path else "",
            "hypothesis_transcript_path": str(transcript_path) if transcript_path else "",
            "hypothesis_transcript_sha256_actual": actual_transcript_hash,
            "hypothesis_timed_transcript_path": str(timed_transcript_path) if timed_transcript_path else "",
            "hypothesis_timed_transcript_sha256_actual": actual_timed_transcript_hash,
            "expected_vad_policy": expected_policy,
            "vad_policy": row_policy,
            "proof_log_vad_policy": proof_log_policy,
            "simulate_user_edit": simulate_user_edit,
            "identity": fields,
            "quality": metrics,
            "quality_reported": reported_metrics,
            "quality_computed": computed_metrics,
            "quality_sources": metric_sources,
            "quality_mismatches": metric_mismatches,
            "transcript_scoring": transcript_scores,
            "timing": timing,
        }

    for field, values in identity_values.items():
        if len(values) == len(REQUIRED_VARIANTS) and len(set(values.values())) > 1:
            failures.append(f"variant_{field}_mismatch")

    baseline = variant_summaries.get("baseline_no_vad_windows", {})
    baseline_quality = baseline.get("quality") if isinstance(baseline.get("quality"), dict) else {}
    baseline_timing = baseline.get("timing") if isinstance(baseline.get("timing"), dict) else {}
    baseline_elapsed = as_float(baseline_timing.get("elapsed_sec"))
    selected_default = str(manifest.get("selected_default_variant") or "")
    if selected_default == "vad_raw_windows":
        failures.append("selected_default_vad_raw_windows_not_allowed")
    comparisons: list[dict[str, Any]] = []

    for variant_id in VAD_VARIANTS:
        candidate = variant_summaries.get(variant_id, {})
        candidate_quality = candidate.get("quality") if isinstance(candidate.get("quality"), dict) else {}
        candidate_timing = candidate.get("timing") if isinstance(candidate.get("timing"), dict) else {}
        candidate_elapsed = as_float(candidate_timing.get("elapsed_sec"))
        candidate_faster = (
            baseline_elapsed is not None
            and candidate_elapsed is not None
            and candidate_elapsed < baseline_elapsed
        )
        regressed_metrics: list[str] = []
        for metric in QUALITY_METRICS:
            baseline_value = as_float(baseline_quality.get(metric))
            candidate_value = as_float(candidate_quality.get(metric))
            if baseline_value is None or candidate_value is None:
                continue
            tolerance = quality_tolerance[metric]
            if metric in LOWER_IS_BETTER and candidate_value > baseline_value + tolerance:
                regressed_metrics.append(metric)
            if metric in HIGHER_IS_BETTER and candidate_value < baseline_value - tolerance:
                regressed_metrics.append(metric)
        if candidate_faster and regressed_metrics:
            failures.append(f"{variant_id}:vad_faster_but_quality_regressed")
        if selected_default == variant_id and regressed_metrics:
            failures.append(f"{variant_id}:selected_default_quality_regressed")
        comparisons.append(
            {
                "variant_id": variant_id,
                "candidate_faster_than_baseline": candidate_faster,
                "regressed_metrics": regressed_metrics,
            }
        )

    accepted = (
        not failures
        and not blockers
        and selected_default in REQUIRED_VARIANTS
        and reference_path is not None
        and reference_path.exists()
    )
    all_required_variants_accounted = not missing_variants and not duplicate_ids
    safely_blocked = not accepted and not failures and all_required_variants_accounted
    status = "accepted" if accepted else ("blocked" if safely_blocked else "fail")

    return {
        "status": status,
        "accepted": accepted,
        "safely_blocked": safely_blocked,
        "all_required_variants_accounted": all_required_variants_accounted,
        "manifest_path": str(manifest_path),
        "selected_default_variant": selected_default,
        "required_variants": list(REQUIRED_VARIANTS),
        "missing_variants": missing_variants,
        "duplicate_variant_ids": duplicate_ids,
        "reference_transcript_path": str(reference_path) if reference_path else "",
        "reference_transcript_sha256_actual": actual_reference_hash,
        "reference_timed_transcript_path": str(reference_timed_path) if reference_timed_path else "",
        "reference_timed_transcript_sha256_actual": actual_reference_timed_hash,
        "timestamp_drift_max_ceiling_sec": timestamp_hard_ceiling,
        "comparisons": comparisons,
        "variant_summaries": variant_summaries,
        "failures": failures,
        "blockers": blockers,
    }


def parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--repo-root", default=".", help="Taption repository root")
    parser.add_argument("--manifest", default=str(DEFAULT_MANIFEST), help="Whisper VAD benchmark manifest")
    parser.add_argument("--require-accounted", action="store_true", help="Require all three benchmark slots to exist")
    parser.add_argument("--require-accepted", action="store_true", help="Require complete transcript-grounded proof")
    parser.add_argument(
        "--require-no-vad-accuracy-regression",
        action="store_true",
        help="Require accepted proof with no faster-VAD quality regression",
    )
    return parser.parse_args()


def main() -> int:
    args = parse_args()
    repo_root = Path(args.repo_root)
    result = audit(repo_root, Path(args.manifest))
    print(json.dumps(result, ensure_ascii=False, indent=2, sort_keys=True))
    if args.require_accounted and not result["all_required_variants_accounted"]:
        return 5
    if args.require_accepted and not result["accepted"]:
        return 5
    if args.require_no_vad_accuracy_regression and not result["accepted"]:
        return 5
    return 0 if result["status"] != "fail" else 5


if __name__ == "__main__":
    sys.exit(main())
