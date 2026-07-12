#!/usr/bin/env python3
"""Fail-closed gate for AV1 transcode/cancel and HEVC playback peak memory."""

import argparse
import json
import sys
from pathlib import Path


def _check(name, passed, **fields):
    return {"check": name, "passed": bool(passed), **fields}


def evaluate_av1(completed, *, cancellation=False, minimum_samples=3):
    sample_count = int(completed.get("memory_sample_count") or 0)
    start = int(completed.get("memory_rss_start_bytes") or 0)
    peak = int(completed.get("memory_rss_peak_bytes") or 0)
    end = int(completed.get("memory_rss_end_bytes") or 0)
    checks = [
        _check("completed_ok", completed.get("status") == "ok"),
        _check("sample_count", sample_count >= minimum_samples, value=sample_count),
        _check(
            "peak_is_observed",
            peak > 0 and peak >= start and peak >= end,
            start_bytes=start,
            peak_bytes=peak,
            end_bytes=end,
        ),
        _check(
            "codec_route_explicit",
            completed.get("codec_route_decode_backend") == "av1_software_decode"
            and completed.get("codec_route_encode_backend") == "apple_videotoolbox"
            and completed.get("codec_route_execution_kind") == "mixed",
            decode=completed.get("codec_route_decode_backend"),
            encode=completed.get("codec_route_encode_backend"),
            execution=completed.get("codec_route_execution_kind"),
        ),
    ]
    if cancellation:
        checks.append(
            _check(
                "cancel_cleanup",
                int(
                    completed.get("new_temp_file_count_after_cancel")
                    if completed.get("new_temp_file_count_after_cancel") is not None
                    else -1
                ) == 0,
                new_temp_file_count=completed.get("new_temp_file_count_after_cancel"),
            )
        )
    else:
        checks.append(
            _check(
                "hevc_output_loaded",
                completed.get("output_codec_fourcc") in {"hvc1", "hev1"}
                and completed.get("player_ready") is True,
                codec=completed.get("output_codec_fourcc"),
                player_ready=completed.get("player_ready"),
            )
        )
    return {
        "passed": all(item["passed"] for item in checks),
        "checks": checks,
        "metrics": {
            "sample_count": sample_count,
            "rss_start_bytes": start,
            "rss_peak_bytes": peak,
            "rss_peak_mb": round(peak / 1_048_576.0, 1),
            "rss_end_bytes": end,
            "available_min_bytes": int(completed.get("memory_available_min_bytes") or 0),
            "pressure_peak_stage": completed.get("memory_pressure_peak_stage", ""),
            "elapsed_sec": completed.get("transcode_elapsed_sec", completed.get("elapsed_sec")),
            "thermal_state_end": completed.get("thermal_state_end", ""),
        },
    }


def evaluate_hevc(completed, playback_samples, *, minimum_samples=3):
    rss = [int(item.get("process_rss_bytes") or 0) for item in playback_samples]
    peak = max(rss, default=0)
    checks = [
        _check("completed_ok", completed.get("status") == "ok"),
        _check("sample_count", len(rss) >= minimum_samples, value=len(rss)),
        _check("peak_is_observed", peak > 0, peak_bytes=peak),
        _check(
            "playback_ready",
            completed.get("player_ready") is True
            and completed.get("item_status") == "ready_to_play"
            and completed.get("item_likely_to_keep_up") is True,
        ),
        _check("subtitle_fixture_clean", int(completed.get("anomaly_count") or 0) == 0),
    ]
    return {
        "passed": all(item["passed"] for item in checks),
        "checks": checks,
        "metrics": {
            "sample_count": len(rss),
            "rss_min_bytes": min(rss, default=0),
            "rss_peak_bytes": peak,
            "rss_peak_mb": round(peak / 1_048_576.0, 1),
            "pressure_stages": sorted(
                {str(item.get("pressure_stage") or "") for item in playback_samples}
            ),
            "cpu_peak_percent": max(
                (float(item.get("process_cpu_percent") or 0) for item in playback_samples),
                default=0,
            ),
            "elapsed_sec": completed.get("elapsed_sec"),
        },
    }


def _read_jsonl(path):
    records = []
    for line in Path(path).read_text(encoding="utf-8").splitlines():
        if not line.strip():
            continue
        records.append(json.loads(line))
    return records


def _report_records(directory):
    root = Path(directory)
    proof_candidates = [
        root / "collected" / "beta-device-test.jsonl",
        root / "beta-device-test.jsonl",
    ]
    proof_path = next((path for path in proof_candidates if path.is_file()), None)
    automation_path = root / "automation-latest.jsonl"
    if proof_path is None:
        raise ValueError(f"missing beta-device proof log: {root}")
    proof = _read_jsonl(proof_path)
    automation = _read_jsonl(automation_path) if automation_path.is_file() else proof
    completed = [item for item in proof if item.get("event") == "beta_device_test_completed"]
    if not completed:
        raise ValueError(f"missing beta_device_test_completed: {root}")
    return completed[-1], automation


def analyze_reports(*, av1_cold, av1_warm, av1_cancel, hevc_cold, hevc_warm):
    results = {}
    for name, directory, cancellation in [
        ("av1_cold", av1_cold, False),
        ("av1_warm", av1_warm, False),
        ("av1_cancel", av1_cancel, True),
    ]:
        completed, _ = _report_records(directory)
        results[name] = evaluate_av1(completed, cancellation=cancellation)
    for name, directory in [("hevc_cold", hevc_cold), ("hevc_warm", hevc_warm)]:
        completed, automation = _report_records(directory)
        samples = [item for item in automation if item.get("event") == "playback_performance_sample"]
        results[name] = evaluate_hevc(completed, samples)
    return {"passed": all(item["passed"] for item in results.values()), "runs": results}


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--av1-cold", required=True)
    parser.add_argument("--av1-warm", required=True)
    parser.add_argument("--av1-cancel", required=True)
    parser.add_argument("--hevc-cold", required=True)
    parser.add_argument("--hevc-warm", required=True)
    parser.add_argument("--output")
    args = parser.parse_args(argv)
    try:
        result = analyze_reports(
            av1_cold=args.av1_cold,
            av1_warm=args.av1_warm,
            av1_cancel=args.av1_cancel,
            hevc_cold=args.hevc_cold,
            hevc_warm=args.hevc_warm,
        )
    except (OSError, ValueError, json.JSONDecodeError) as error:
        result = {"passed": False, "error": str(error)}
    payload = json.dumps(result, indent=2, sort_keys=True) + "\n"
    if args.output:
        Path(args.output).write_text(payload, encoding="utf-8")
    sys.stdout.write(payload)
    return 0 if result.get("passed") else 5


if __name__ == "__main__":
    raise SystemExit(main())
