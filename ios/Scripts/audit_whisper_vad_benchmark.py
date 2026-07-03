#!/usr/bin/env python3
"""Audit the Whisper VAD benchmark artifact before VAD can become default."""

from __future__ import annotations

import argparse
import hashlib
import json
from pathlib import Path
import sys
from typing import Any


DEFAULT_MANIFEST = Path("docs/speech_stt/whisper_vad_benchmark_20260703.json")
REQUIRED_VARIANTS = (
    "baseline_no_vad_windows",
    "vad_raw_windows",
    "vad_overlap_merge_windows",
)
VAD_VARIANTS = (
    "vad_raw_windows",
    "vad_overlap_merge_windows",
)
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
    expected_reference_hash = reference.get("sha256") or manifest.get("reference_transcript_sha256")
    reference_failures, reference_blockers, actual_reference_hash = file_hash_status(
        reference_path,
        expected_reference_hash,
        label="reference_transcript",
    )
    reference_status = str(reference.get("status") or manifest.get("reference_status") or "")
    if reference_status and reference_status not in {"accepted", "ok", "complete", "ready"}:
        blockers.append("reference_transcript_not_accepted")
    failures.extend(reference_failures)
    blockers.extend(reference_blockers)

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
        if variant_status in {"ok", "accepted", "complete"}:
            failures.extend(f"{variant_id}:{issue}" for issue in policy_issues)
        else:
            blockers.extend(f"{variant_id}:{issue}" for issue in policy_issues)
        if variant_status in {"ok", "accepted", "complete"}:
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
        if variant_status in {"ok", "accepted", "complete"}:
            failures.extend(transcript_failures)
            blockers.extend(transcript_blockers)
        else:
            blockers.extend(transcript_blockers)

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
            if variant_status in {"ok", "accepted", "complete"}:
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
        for metric in QUALITY_METRICS:
            value = as_float(field_from_variant(manifest, variant, summary, proof_log_record, metric))
            if value is None:
                blockers.append(f"{variant_id}:{metric}_missing")
            else:
                metrics[metric] = value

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
            if variant_status in {"ok", "accepted", "complete"}:
                failures.extend(f"{variant_id}:{issue}" for issue in vad_issues)
            else:
                blockers.extend(f"{variant_id}:{issue}" for issue in vad_issues)

        if "timestamp_drift_max_sec" in metrics and metrics["timestamp_drift_max_sec"] > timestamp_hard_ceiling:
            failures.append(f"{variant_id}:timestamp_drift_max_sec_exceeds_ceiling")

        variant_summaries[variant_id] = {
            "status": variant_status,
            "proof_log": proof_log,
            "analysis_summary_path": str(summary_path) if summary_path else "",
            "hypothesis_transcript_path": str(transcript_path) if transcript_path else "",
            "hypothesis_transcript_sha256_actual": actual_transcript_hash,
            "expected_vad_policy": expected_policy,
            "vad_policy": row_policy,
            "proof_log_vad_policy": proof_log_policy,
            "simulate_user_edit": simulate_user_edit,
            "identity": fields,
            "quality": metrics,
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
