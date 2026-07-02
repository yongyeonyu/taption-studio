#!/usr/bin/env python3
from __future__ import annotations

import argparse
import json
from pathlib import Path
from typing import Any

from analyze_whisper_progressive_proof import (
    bool_field,
    field,
    iter_records,
    max_value,
    numeric_float,
    numeric_int,
    string_field,
)


def load_json(path: Path) -> dict[str, Any]:
    with path.open("r", encoding="utf-8") as handle:
        payload = json.load(handle)
    if not isinstance(payload, dict):
        raise ValueError("matrix root must be an object")
    return payload


def resolve_repo_path(repo_root: Path, value: str) -> Path:
    path = Path(value)
    if path.is_absolute():
        return path
    return repo_root / path


def is_missing(value: Any) -> bool:
    return value is None or value == ""


def numeric_value(value: Any) -> float | None:
    if isinstance(value, bool):
        return None
    if isinstance(value, (int, float)):
        return float(value)
    return None


def latest_completed_record(records: list[dict[str, Any]]) -> dict[str, Any] | None:
    completed = [
        record
        for record in records
        if field(record, "event") == "whisper_progressive_proof_completed"
    ]
    return completed[-1] if completed else None


def summarize_proof_log(path: Path) -> dict[str, Any]:
    numbered_records = list(iter_records(path))
    records = [record for _, record in numbered_records]
    completed = [
        record
        for record in records
        if field(record, "event") == "whisper_progressive_proof_completed"
    ]
    failed = [
        record
        for record in records
        if field(record, "event") == "whisper_progressive_proof_failed"
    ]
    invalid = [record for record in records if field(record, "event") == "invalid_json"]
    snapshots = [
        record
        for record in records
        if field(record, "event") == "whisper_progressive_review_snapshot"
    ]
    latest_completed = completed[-1] if completed else None
    one_line_violation_max = max_value(snapshots + completed, "one_line_violation_count")

    completed_fields = dict(latest_completed) if latest_completed else {}
    summary: dict[str, Any] = {
        "log": str(path),
        "record_count": len(records),
        "completed_count": len(completed),
        "completed_status": field(latest_completed, "status", "") if latest_completed else "",
        "failed_event_count": len(failed),
        "invalid_json_record_count": len(invalid),
        "snapshot_count": len(snapshots),
        "final_snapshot_count": len(
            [record for record in snapshots if field(record, "is_final") is True]
        ),
        "completed_progress_visible": bool_field(latest_completed, "progress_visible")
        if latest_completed
        else None,
        "one_line_violation_count_max": one_line_violation_max,
        "subtitle_count": numeric_int(latest_completed, "subtitle_count")
        if latest_completed
        else None,
        "recognized_subtitle_count": numeric_int(
            latest_completed,
            "recognized_subtitle_count",
        )
        if latest_completed
        else None,
        "first_visible_draft_latency_sec": numeric_float(
            latest_completed,
            "first_visible_draft_latency_sec",
        )
        if latest_completed
        else None,
        "recognition_first_visible_draft_latency_sec": numeric_float(
            latest_completed,
            "recognition_first_visible_draft_latency_sec",
        )
        if latest_completed
        else None,
        "elapsed_sec": numeric_float(latest_completed, "elapsed_sec")
        if latest_completed
        else None,
        "model_prepare_elapsed_sec": numeric_float(
            latest_completed,
            "model_prepare_elapsed_sec",
        )
        if latest_completed
        else None,
        "progressive_update_count": numeric_int(
            latest_completed,
            "progressive_update_count",
        )
        if latest_completed
        else None,
        "whisper_real_time_factor": numeric_float(
            latest_completed,
            "whisper_real_time_factor",
        )
        if latest_completed
        else None,
        "runtime_audio_extraction_elapsed_sec": numeric_float(
            latest_completed,
            "runtime_audio_extraction_elapsed_sec",
        )
        if latest_completed
        else None,
        "runtime_transcription_elapsed_sec": numeric_float(
            latest_completed,
            "runtime_transcription_elapsed_sec",
        )
        if latest_completed
        else None,
        "runtime_window_elapsed_sec": numeric_float(
            latest_completed,
            "runtime_window_elapsed_sec",
        )
        if latest_completed
        else None,
        "proof_timing_baseline": string_field(
            latest_completed,
            "proof_timing_baseline",
        )
        if latest_completed
        else "",
        "completed_fields": completed_fields,
    }
    return summary


def summary_value(summary: dict[str, Any], name: str) -> Any:
    if name in summary:
        return summary[name]
    completed_fields = summary.get("completed_fields", {})
    if isinstance(completed_fields, dict):
        return completed_fields.get(name)
    return None


def case_required_fields(
    matrix: dict[str, Any],
    case: dict[str, Any],
) -> list[str]:
    quality = case.get("quality", {})
    if not isinstance(quality, dict):
        quality = {}
    required_fields = quality.get("required_fields")
    if isinstance(required_fields, list):
        return [field_name for field_name in required_fields if isinstance(field_name, str)]
    default_fields = matrix.get("default_required_fields", [])
    if isinstance(default_fields, list):
        return [field_name for field_name in default_fields if isinstance(field_name, str)]
    return []


def analyze_case(
    matrix: dict[str, Any],
    case: dict[str, Any],
    repo_root: Path,
) -> dict[str, Any]:
    case_id = str(case.get("id", "unnamed_case"))
    failures: list[str] = []
    proof_log = case.get("proof_log")
    result: dict[str, Any] = {
        "id": case_id,
        "required": bool(case.get("required", False)),
        "proof_log": proof_log if isinstance(proof_log, str) else "",
        "failures": failures,
    }
    if not isinstance(proof_log, str) or not proof_log:
        if case.get("required", False):
            failures.append(f"case_{case_id}_missing_proof_log")
        return result

    proof_path = resolve_repo_path(repo_root, proof_log)
    result["resolved_proof_log"] = str(proof_path)
    if not proof_path.is_file():
        failures.append(f"case_{case_id}_proof_log_not_found")
        return result

    summary = summarize_proof_log(proof_path)
    result["summary"] = {
        key: value
        for key, value in summary.items()
        if key != "completed_fields"
    }
    if summary["invalid_json_record_count"]:
        failures.append(
            f"case_{case_id}_invalid_json_record_count_{summary['invalid_json_record_count']}"
        )
    if summary["completed_count"] < 1:
        failures.append(f"case_{case_id}_missing_completed_event")
    elif summary["completed_status"] != "ok":
        failures.append(
            f"case_{case_id}_completed_status_{summary['completed_status'] or 'missing'}"
        )
    if summary["failed_event_count"]:
        failures.append(f"case_{case_id}_failed_event_count_{summary['failed_event_count']}")

    for required_field in case_required_fields(matrix, case):
        value = summary_value(summary, required_field)
        if is_missing(value):
            failures.append(f"case_{case_id}_missing_field_{required_field}")

    quality = case.get("quality", {})
    if not isinstance(quality, dict):
        quality = {}
    expected = quality.get("expected", {})
    if isinstance(expected, dict):
        for field_name, expected_value in expected.items():
            actual_value = summary_value(summary, str(field_name))
            if actual_value != expected_value:
                failures.append(
                    f"case_{case_id}_field_{field_name}_expected_{expected_value}_actual_{actual_value}"
                )

    thresholds = quality.get("thresholds", {})
    if isinstance(thresholds, dict):
        for field_name, rule in thresholds.items():
            if not isinstance(rule, dict):
                continue
            value = summary_value(summary, str(field_name))
            number = numeric_value(value)
            if number is None:
                failures.append(f"case_{case_id}_missing_numeric_field_{field_name}")
                continue
            if "min" in rule and number < float(rule["min"]):
                failures.append(
                    f"case_{case_id}_field_{field_name}_below_min_{number}_min_{rule['min']}"
                )
            if "max" in rule and number > float(rule["max"]):
                failures.append(
                    f"case_{case_id}_field_{field_name}_above_max_{number}_max_{rule['max']}"
                )

    result["passed"] = not failures
    return result


def analyze_comparison(
    comparison: dict[str, Any],
    case_results: dict[str, dict[str, Any]],
) -> dict[str, Any]:
    comparison_id = str(comparison.get("id", "unnamed_comparison"))
    failures: list[str] = []
    baseline_id = str(comparison.get("baseline_case_id", ""))
    candidate_id = str(comparison.get("candidate_case_id", ""))
    result: dict[str, Any] = {
        "id": comparison_id,
        "baseline_case_id": baseline_id,
        "candidate_case_id": candidate_id,
        "failures": failures,
    }
    baseline = case_results.get(baseline_id, {})
    candidate = case_results.get(candidate_id, {})
    baseline_summary = baseline.get("summary")
    candidate_summary = candidate.get("summary")
    if not isinstance(baseline_summary, dict) or not isinstance(candidate_summary, dict):
        failures.append(f"comparison_{comparison_id}_case_unavailable")
        result["passed"] = False
        return result

    metric_results: dict[str, Any] = {}
    metrics = comparison.get("metrics", {})
    if isinstance(metrics, dict):
        for metric_name, rule in metrics.items():
            if not isinstance(rule, dict):
                continue
            baseline_value = numeric_value(summary_value(baseline_summary, str(metric_name)))
            candidate_value = numeric_value(summary_value(candidate_summary, str(metric_name)))
            metric_result: dict[str, Any] = {
                "baseline": baseline_value,
                "candidate": candidate_value,
            }
            metric_results[str(metric_name)] = metric_result
            if baseline_value is None or candidate_value is None:
                failures.append(f"comparison_{comparison_id}_missing_metric_{metric_name}")
                continue
            if "max_delta" in rule:
                delta = abs(candidate_value - baseline_value)
                metric_result["delta"] = delta
                if delta > float(rule["max_delta"]):
                    failures.append(
                        f"comparison_{comparison_id}_{metric_name}_delta_{delta}_max_{rule['max_delta']}"
                    )
            if "max_delta_ratio" in rule:
                denominator = max(abs(baseline_value), 1.0)
                delta_ratio = abs(candidate_value - baseline_value) / denominator
                metric_result["delta_ratio"] = delta_ratio
                if delta_ratio > float(rule["max_delta_ratio"]):
                    failures.append(
                        f"comparison_{comparison_id}_{metric_name}_delta_ratio_{delta_ratio}_max_{rule['max_delta_ratio']}"
                    )
            if "max_regression_ratio" in rule:
                denominator = max(abs(baseline_value), 1.0)
                regression_ratio = (candidate_value - baseline_value) / denominator
                metric_result["regression_ratio"] = regression_ratio
                if regression_ratio > float(rule["max_regression_ratio"]):
                    failures.append(
                        f"comparison_{comparison_id}_{metric_name}_regression_ratio_{regression_ratio}_max_{rule['max_regression_ratio']}"
                    )
    result["metrics"] = metric_results
    result["passed"] = not failures
    return result


def analyze_evidence_gate(gate: dict[str, Any], repo_root: Path) -> dict[str, Any]:
    gate_id = str(gate.get("id", "unnamed_gate"))
    failures: list[str] = []
    result: dict[str, Any] = {
        "id": gate_id,
        "required": bool(gate.get("required", False)),
        "failures": failures,
    }
    raw_paths = gate.get("evidence_paths", [])
    paths = [path for path in raw_paths if isinstance(path, str) and path] if isinstance(raw_paths, list) else []
    result["evidence_paths"] = paths
    if gate.get("required", False) and not paths:
        failures.append(f"gate_{gate_id}_missing_evidence_path")
        result["passed"] = False
        return result

    combined_text = ""
    json_documents: list[dict[str, Any]] = []
    for path_value in paths:
        path = resolve_repo_path(repo_root, path_value)
        if not path.exists():
            failures.append(f"gate_{gate_id}_evidence_not_found_{path_value}")
            continue
        if path.is_file():
            evidence_text = path.read_text(encoding="utf-8", errors="replace")
            combined_text += evidence_text
            if path.suffix.lower() == ".json":
                try:
                    payload = json.loads(evidence_text)
                except json.JSONDecodeError:
                    failures.append(f"gate_{gate_id}_invalid_json_evidence_{path_value}")
                else:
                    if isinstance(payload, dict):
                        json_documents.append(payload)
                    else:
                        failures.append(f"gate_{gate_id}_json_evidence_not_object_{path_value}")

    expected_tokens = gate.get("expected_text_tokens", [])
    if isinstance(expected_tokens, list):
        for token in expected_tokens:
            if isinstance(token, str) and token and token not in combined_text:
                failures.append(f"gate_{gate_id}_missing_text_token_{token}")

    expected_json = gate.get("expected_json")
    if isinstance(expected_json, dict):
        for field_name, expected_value in expected_json.items():
            if not isinstance(field_name, str) or not field_name:
                continue
            found = False
            actual_value: Any = None
            for document in json_documents:
                value = json_path_value(document, field_name)
                if value is not None:
                    found = True
                    actual_value = value
                    break
            if not found:
                failures.append(f"gate_{gate_id}_missing_json_field_{field_name}")
            elif actual_value != expected_value:
                failures.append(
                    f"gate_{gate_id}_json_field_{field_name}_expected_{expected_value}_actual_{actual_value}"
                )

    result["passed"] = not failures
    return result


def json_path_value(document: dict[str, Any], path: str) -> Any:
    value: Any = document
    for component in path.split("."):
        if isinstance(value, dict) and component in value:
            value = value[component]
        else:
            return None
    return value


def main() -> int:
    parser = argparse.ArgumentParser(description="Analyze Taption STT release quality matrix.")
    parser.add_argument("--matrix", required=True, type=Path)
    parser.add_argument("--repo-root", type=Path, default=Path.cwd())
    parser.add_argument("--summary", type=Path)
    args = parser.parse_args()

    matrix = load_json(args.matrix)
    repo_root = args.repo_root.resolve()
    cases = matrix.get("cases", [])
    if not isinstance(cases, list):
        raise ValueError("matrix cases must be a list")
    case_results_list = [
        analyze_case(matrix, case, repo_root)
        for case in cases
        if isinstance(case, dict)
    ]
    case_results = {str(result["id"]): result for result in case_results_list}

    comparisons = matrix.get("comparisons", [])
    if not isinstance(comparisons, list):
        comparisons = []
    comparison_results = [
        analyze_comparison(comparison, case_results)
        for comparison in comparisons
        if isinstance(comparison, dict)
    ]

    evidence_gates = matrix.get("evidence_gates", [])
    if not isinstance(evidence_gates, list):
        evidence_gates = []
    evidence_results = [
        analyze_evidence_gate(gate, repo_root)
        for gate in evidence_gates
        if isinstance(gate, dict)
    ]

    failures: list[str] = []
    for result in case_results_list + comparison_results + evidence_results:
        failures.extend(result.get("failures", []))

    summary = {
        "matrix": str(args.matrix),
        "schema": matrix.get("schema", ""),
        "case_count": len(case_results_list),
        "case_passed_count": len([result for result in case_results_list if result.get("passed")]),
        "comparison_count": len(comparison_results),
        "comparison_passed_count": len(
            [result for result in comparison_results if result.get("passed")]
        ),
        "evidence_gate_count": len(evidence_results),
        "evidence_gate_passed_count": len(
            [result for result in evidence_results if result.get("passed")]
        ),
        "cases": case_results_list,
        "comparisons": comparison_results,
        "evidence_gates": evidence_results,
        "failures": failures,
    }
    output = json.dumps(summary, ensure_ascii=False, indent=2, sort_keys=True)
    if args.summary:
        args.summary.parent.mkdir(parents=True, exist_ok=True)
        args.summary.write_text(output + "\n", encoding="utf-8")
    print(output)
    return 5 if failures else 0


if __name__ == "__main__":
    raise SystemExit(main())
