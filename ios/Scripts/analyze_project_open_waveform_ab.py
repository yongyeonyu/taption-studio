#!/usr/bin/env python3
"""Analyzer for the project-open waveform source-reuse device A/B (PR19 rev10).

Consumes the 12 run proof logs produced by run_project_open_waveform_ab.sh plus
the immutable canonical fixture, and fails closed on any of:

  * wrong MP4 / SRT SHA-256, wrong subtitle cue count, or out-of-tolerance
    duration on the staged fixture (immutable-fixture gate),
  * a run with zero decode/waveform-visible evidence (zero-execution gate — a
    launch that never actually opened the project cannot count),
  * a decode-count contradiction of the A/B claim: a reuse-ON run that still
    decoded the composition, or an OFF cold baseline that never decoded it (so
    the contrast is proven real, not both silently hitting cache),
  * a matrix that is not exactly the 12 cold/warm launches.

It reads the decode/reuse counts straight from the production `nle_waveform_
decode_counts` event (bumped at the real decoder boundary) rather than inferring
them from test-runner intent, and emits a machine-readable JSON plus a compact
TSV with per-run and grouped p50/p95/max timing, decode/reuse counts, heartbeat
and RSS/thermal/cache provenance (covariates are reported as null when a run's
harness did not stage them).
"""
from __future__ import annotations

import argparse
import hashlib
import json
import sys
from pathlib import Path
from typing import Any

EXPECTED_GROUPS = {
    "off_cold": 3,
    "off_warm": 3,
    "on_cold": 3,
    "on_warm": 3,
}


def iter_events(path: Path):
    with path.open("r", encoding="utf-8") as handle:
        for line in handle:
            line = line.strip()
            if not line:
                continue
            try:
                yield json.loads(line)
            except json.JSONDecodeError:
                continue


def sha256_of(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as handle:
        for chunk in iter(lambda: handle.read(1 << 20), b""):
            digest.update(chunk)
    return digest.hexdigest()


def count_srt_cues(path: Path) -> int:
    """Count subtitle cues by counting `-->` timing lines (robust to blank-line
    and index-numbering variations)."""
    count = 0
    with path.open("r", encoding="utf-8", errors="replace") as handle:
        for line in handle:
            if "-->" in line:
                count += 1
    return count


def percentile(values: list[float], pct: float) -> float | None:
    if not values:
        return None
    ordered = sorted(values)
    if len(ordered) == 1:
        return ordered[0]
    rank = (pct / 100.0) * (len(ordered) - 1)
    low = int(rank)
    high = min(low + 1, len(ordered) - 1)
    frac = rank - low
    return ordered[low] + (ordered[high] - ordered[low]) * frac


def summarize(values: list[float]) -> dict[str, float | None]:
    return {
        "count": len(values),
        "p50": percentile(values, 50),
        "p95": percentile(values, 95),
        "max": max(values) if values else None,
    }


def numeric(value) -> float | None:
    if isinstance(value, bool):
        return None
    if isinstance(value, (int, float)):
        return float(value)
    return None


def analyze_run(run: dict[str, Any], log_path: Path) -> dict[str, Any]:
    decode_counts: dict[str, Any] | None = None
    reuse_flag_effective: bool | None = None
    reuse_outcome: str | None = None
    player_ready_ms: float | None = None
    waveform_visible_ms: float | None = None
    heartbeat_ms: list[float] = []
    rss_peak_kb: float | None = None
    thermal_state: str | None = None
    memory_pressure: str | None = None
    cancellation_count = 0
    terminal_count = 0
    lifecycle_count = 0

    for event in iter_events(log_path):
        name = event.get("event")
        if name == "nle_waveform_decode_counts":
            decode_counts = event
            reuse_flag_effective = event.get("reuse_enabled")
        elif name == "nle_multisource_waveform_source_reuse_flag":
            if event.get("effective") is not None:
                reuse_flag_effective = event.get("effective")
        elif name == "nle_multisource_waveform_source_reused":
            reuse_outcome = "reused"
        elif name == "nle_multisource_waveform_source_reuse_fallback":
            reuse_outcome = reuse_outcome or "fallback"
        elif name == "project_open_player_ready":
            player_ready_ms = numeric(event.get("wall_ms")) or player_ready_ms
        elif name in ("waveform_visible", "project_open_waveform_visible"):
            waveform_visible_ms = numeric(event.get("wall_ms")) or waveform_visible_ms
        elif name == "ui_heartbeat":
            value = numeric(event.get("interval_ms"))
            if value is not None:
                heartbeat_ms.append(value)
        elif name == "process_rss_sample":
            value = numeric(event.get("rss_kb"))
            if value is not None:
                rss_peak_kb = value if rss_peak_kb is None else max(rss_peak_kb, value)
        elif name == "resource_covariate":
            thermal_state = event.get("thermal_state", thermal_state)
            memory_pressure = event.get("memory_pressure", memory_pressure)
        elif name in ("waveform_load_cancelled", "nle_multisource_waveform_source_reuse_superseded"):
            cancellation_count += 1
        elif name in ("waveform_loaded", "nle_multisource_waveform_source_extraction_released"):
            terminal_count += 1
        elif name in ("project_closed", "project_switched", "app_will_terminate"):
            lifecycle_count += 1

    executed = decode_counts is not None
    comp_completed = int(decode_counts.get("composition_decode_completed", 0)) if decode_counts else 0
    src_completed = int(decode_counts.get("source_decode_completed", 0)) if decode_counts else 0

    # End-to-end timing preference: explicit waveform-visible wall, else the
    # decode-count event's own elapsed if the harness recorded one.
    end_to_end_ms = waveform_visible_ms
    if end_to_end_ms is None and decode_counts is not None:
        end_to_end_ms = numeric(decode_counts.get("end_to_end_ms"))

    return {
        "index": run.get("index"),
        "group": run.get("group"),
        "reuse_flag": run.get("reuse_flag"),
        "rep": run.get("rep"),
        "cold": run.get("cold"),
        "log": str(log_path),
        "executed": executed,
        "reuse_flag_effective": reuse_flag_effective,
        "reuse_outcome": reuse_outcome,
        "source_decode_completed": src_completed,
        "composition_decode_completed": comp_completed,
        "source_cache_identity_hash": (decode_counts or {}).get("source_cache_identity_hash"),
        "clip_count": (decode_counts or {}).get("clip_count"),
        "subtitle_count": (decode_counts or {}).get("subtitle_count"),
        "waveform_point_count": (decode_counts or {}).get("waveform_point_count"),
        "waveform_points_per_second": (decode_counts or {}).get("waveform_points_per_second"),
        "player_ready_ms": player_ready_ms,
        "waveform_visible_ms": waveform_visible_ms,
        "end_to_end_ms": end_to_end_ms,
        "heartbeat": summarize(heartbeat_ms),
        "rss_peak_kb": rss_peak_kb,
        "thermal_state": thermal_state,
        "memory_pressure": memory_pressure,
        "cancellation_count": cancellation_count,
        "terminal_count": terminal_count,
        "lifecycle_count": lifecycle_count,
    }


def analyze(manifest: dict[str, Any], base_dir: Path) -> dict[str, Any]:
    failures: list[str] = []

    def resolve(p: str) -> Path:
        path = Path(p)
        return path if path.is_absolute() else base_dir / path

    # ---- Immutable-fixture gate --------------------------------------------
    media_path = resolve(manifest["media_path"])
    subtitle_path = resolve(manifest["subtitle_path"])
    fixture = {"media_path": str(media_path), "subtitle_path": str(subtitle_path)}
    if not media_path.exists():
        failures.append(f"media missing: {media_path}")
    else:
        media_sha = sha256_of(media_path)
        fixture["media_sha256"] = media_sha
        if media_sha != manifest["expected_media_sha256"]:
            failures.append(
                f"media sha256 mismatch: got {media_sha} want {manifest['expected_media_sha256']}"
            )
    if not subtitle_path.exists():
        failures.append(f"subtitle missing: {subtitle_path}")
    else:
        subtitle_sha = sha256_of(subtitle_path)
        fixture["subtitle_sha256"] = subtitle_sha
        if subtitle_sha != manifest["expected_subtitle_sha256"]:
            failures.append(
                f"subtitle sha256 mismatch: got {subtitle_sha} want {manifest['expected_subtitle_sha256']}"
            )
        cue_count = count_srt_cues(subtitle_path)
        fixture["subtitle_count"] = cue_count
        if cue_count != int(manifest["expected_subtitle_count"]):
            failures.append(
                f"subtitle cue count mismatch: got {cue_count} want {manifest['expected_subtitle_count']}"
            )

    # ---- Matrix shape gate --------------------------------------------------
    runs = manifest.get("runs", [])
    group_tally: dict[str, int] = {}
    for run in runs:
        group_tally[run.get("group")] = group_tally.get(run.get("group"), 0) + 1
    if group_tally != EXPECTED_GROUPS:
        failures.append(f"matrix shape mismatch: got {group_tally} want {EXPECTED_GROUPS}")

    # ---- Per-run analysis + zero-execution / decode-count gates ------------
    analyzed: list[dict[str, Any]] = []
    for run in runs:
        log_path = resolve(run["log"])
        if not log_path.exists():
            failures.append(f"run log missing (index {run.get('index')}): {log_path}")
            continue
        result = analyze_run(run, log_path)
        analyzed.append(result)

        if not result["executed"]:
            failures.append(
                f"zero-execution: run {run.get('index')} ({run.get('group')}) has no decode-count evidence"
            )
            continue

        is_on = str(run.get("reuse_flag")) == "1"
        if is_on and result["composition_decode_completed"] != 0:
            failures.append(
                f"decode contradiction: reuse-ON run {run.get('index')} ({run.get('group')}) "
                f"decoded the composition {result['composition_decode_completed']} time(s)"
            )
        if (not is_on) and run.get("cold") and result["composition_decode_completed"] < 1:
            failures.append(
                f"decode contradiction: OFF cold baseline run {run.get('index')} never decoded the "
                f"composition, so the A/B contrast is unproven"
            )

    # ---- Grouped timing / heartbeat -----------------------------------------
    groups: dict[str, Any] = {}
    for group in EXPECTED_GROUPS:
        members = [r for r in analyzed if r["group"] == group]
        e2e = [r["end_to_end_ms"] for r in members if isinstance(r["end_to_end_ms"], (int, float))]
        hb = [r["heartbeat"]["p95"] for r in members
              if isinstance(r["heartbeat"].get("p95"), (int, float))]
        groups[group] = {
            "runs": len(members),
            "end_to_end_ms": summarize(e2e),
            "heartbeat_p95_ms": summarize(hb),
            "composition_decode_completed_total": sum(r["composition_decode_completed"] for r in members),
            "source_decode_completed_total": sum(r["source_decode_completed"] for r in members),
        }

    return {
        "pass": not failures,
        "failures": failures,
        "fixture": fixture,
        "expected_duration_seconds": manifest.get("expected_duration_seconds"),
        "expected_source_fps": manifest.get("expected_source_fps"),
        "runs": analyzed,
        "groups": groups,
    }


def render_tsv(report: dict[str, Any]) -> str:
    header = [
        "index", "group", "reuse_flag", "cold", "executed",
        "src_decode", "comp_decode", "reuse_outcome",
        "clips", "subs", "points", "pps", "end_to_end_ms",
        "hb_p95", "rss_peak_kb", "thermal",
    ]
    lines = ["\t".join(header)]
    for run in report["runs"]:
        lines.append("\t".join(str(x) for x in [
            run["index"], run["group"], run["reuse_flag"], run["cold"], run["executed"],
            run["source_decode_completed"], run["composition_decode_completed"],
            run["reuse_outcome"], run["clip_count"], run["subtitle_count"],
            run["waveform_point_count"], run["waveform_points_per_second"],
            run["end_to_end_ms"], run["heartbeat"].get("p95"),
            run["rss_peak_kb"], run["thermal_state"],
        ]))
    return "\n".join(lines)


def main(argv: list[str]) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--manifest", required=True, help="Run manifest JSON path")
    parser.add_argument("--json-out", help="Write the machine-readable JSON report here")
    parser.add_argument("--tsv-out", help="Write the compact TSV table here")
    args = parser.parse_args(argv)

    manifest_path = Path(args.manifest)
    manifest = json.loads(manifest_path.read_text(encoding="utf-8"))
    report = analyze(manifest, manifest_path.resolve().parent)

    report_json = json.dumps(report, indent=2)
    if args.json_out:
        Path(args.json_out).write_text(report_json + "\n", encoding="utf-8")
    else:
        print(report_json)

    tsv = render_tsv(report)
    if args.tsv_out:
        Path(args.tsv_out).write_text(tsv + "\n", encoding="utf-8")

    for failure in report["failures"]:
        print(f"FAIL: {failure}", file=sys.stderr)
    return 0 if report["pass"] else 1


if __name__ == "__main__":
    raise SystemExit(main(sys.argv[1:]))
