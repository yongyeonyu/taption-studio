#!/usr/bin/env python3
"""Analyzer for the project-open waveform source-reuse device A/B (PR19 rev11).

Consumes the 12 run proof logs produced by run_project_open_waveform_ab.sh plus
the immutable canonical fixture, and fails closed. It does NOT merely echo the
manifest's expected duration / FPS: it derives the ACTUAL duration and nominal
FPS from each run's on-device media-identity evidence and compares them to the
expectation, so a wrong or missing measurement fails.

Fail-closed gates:

  * Immutable-fixture gate — wrong MP4 / SRT SHA-256, wrong subtitle cue count on
    the staged fixture.
  * Matrix-shape gate — the run set is not exactly the 12 cold/warm launches, or
    the single designated ON lifecycle run is missing / duplicated.
  * Zero-execution gate — a run with no decode-count evidence never opened the
    project and cannot count.
  * Required-evidence gate — for EVERY run, each of the required covariates and
    milestones must be present and well-formed: player-ready, waveform-visible,
    heartbeat p50/p95/max, RSS peak, thermal, memory-pressure, clip/subtitle
    count, waveform point/PPS, the raw/source/effective reuse flags, the source
    cache identity, source/composition decode started+completed counts, the reuse
    outcome + cache source, and the source-wait / synthesis / end-to-end timing.
    Null is not proof: a missing value fails.
  * Duration / FPS gate — each run's measured duration must land within one
    60000/1001 frame of the expected duration and its measured nominal FPS must
    equal the expected numerator/denominator exactly.
  * Decode-contradiction gate — a reuse-ON run that still decoded the composition,
    or an OFF cold baseline that never decoded it, contradicts the A/B claim.
  * Reuse-outcome gate — an ON run reporting a disabled/absent reuse outcome, or
    an OFF run reporting a reuse, is contradictory.
  * Exact-once gate — the waveform terminal fires exactly once per run; the single
    designated ON run executes close + project-switch + exit exactly once each and
    every other run performs none of them.

Decode/reuse counts are read straight from the production `nle_waveform_decode_
counts` event (bumped at the real decoder boundary), never inferred from test
intent. It emits a machine-readable JSON plus a compact TSV.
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

# One frame at the canonical 60000/1001 fps, in seconds.
CANONICAL_FRAME_SECONDS = 1001.0 / 60000.0

REUSE_OUTCOME_VALUES = {"reused", "fallback", "no_reuse", "disabled"}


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


def parse_ratio(value) -> tuple[int, int] | None:
    """Parse "60000/1001" into (60000, 1001)."""
    if not isinstance(value, str) or "/" not in value:
        return None
    num, _, den = value.partition("/")
    try:
        return int(num.strip()), int(den.strip())
    except ValueError:
        return None


def analyze_run(run: dict[str, Any], log_path: Path) -> dict[str, Any]:
    decode_counts: dict[str, Any] | None = None
    identity: dict[str, Any] | None = None
    reuse_outcome_event: str | None = None
    player_ready_ms: float | None = None
    waveform_visible_ms: float | None = None
    heartbeat_summary: dict[str, Any] | None = None
    heartbeat_ms: list[float] = []
    rss_peak_kb: float | None = None
    thermal_state: str | None = None
    memory_pressure: str | None = None
    cancellation_count = 0
    terminal_count = 0
    project_closed_count = 0
    project_switched_count = 0
    app_terminate_count = 0

    for event in iter_events(log_path):
        name = event.get("event")
        if name == "nle_waveform_decode_counts":
            decode_counts = event
        elif name in ("project_open_waveform_ab_identity", "project_open_media_identity"):
            identity = event
        elif name == "nle_multisource_waveform_source_reused":
            reuse_outcome_event = "reused"
        elif name == "nle_multisource_waveform_source_reuse_fallback":
            reuse_outcome_event = reuse_outcome_event or "fallback"
        elif name in ("project_open_player_ready", "nle_multisource_player_ready"):
            value = numeric(event.get("wall_ms"))
            if value is None:
                value = numeric(event.get("ready_elapsed_ms"))
            if value is not None:
                player_ready_ms = value
        elif name in ("project_open_waveform_visible", "waveform_visible"):
            value = numeric(event.get("wall_ms"))
            if value is not None:
                waveform_visible_ms = value
        elif name == "ui_heartbeat_summary":
            heartbeat_summary = event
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
        elif name == "project_closed":
            project_closed_count += 1
        elif name == "project_switched":
            project_switched_count += 1
        elif name == "app_will_terminate":
            app_terminate_count += 1

    dc = decode_counts or {}
    ident = identity or {}

    # Prefer the explicit heartbeat summary; otherwise fold raw ui_heartbeat rows.
    if heartbeat_summary is not None:
        heartbeat = {
            "count": heartbeat_summary.get("sample_count"),
            "p50": numeric(heartbeat_summary.get("p50_ms")),
            "p95": numeric(heartbeat_summary.get("p95_ms")),
            "max": numeric(heartbeat_summary.get("max_ms")),
        }
    elif heartbeat_ms:
        heartbeat = summarize(heartbeat_ms)
    else:
        heartbeat = {"count": None, "p50": None, "p95": None, "max": None}

    fps = parse_ratio(ident.get("measured_nominal_fps"))
    if fps is None:
        num = ident.get("measured_nominal_fps_numerator")
        den = ident.get("measured_nominal_fps_denominator")
        if isinstance(num, int) and isinstance(den, int) and den != 0:
            fps = (num, den)

    return {
        "index": run.get("index"),
        "group": run.get("group"),
        "reuse_flag": run.get("reuse_flag"),
        "rep": run.get("rep"),
        "cold": run.get("cold"),
        "lifecycle_assert": bool(run.get("lifecycle_assert")),
        "log": str(log_path),
        "executed": decode_counts is not None,
        "reuse_enabled": dc.get("reuse_enabled"),
        "reuse_flag_raw": dc.get("reuse_flag_raw"),
        "reuse_flag_source": dc.get("reuse_flag_source"),
        "reuse_source_applicable": dc.get("reuse_source_applicable"),
        "reuse_outcome": dc.get("reuse_outcome") or reuse_outcome_event,
        "reuse_cache_source": dc.get("reuse_cache_source"),
        "source_cache_key_present": dc.get("source_cache_key_present"),
        "source_cache_identity_hash": dc.get("source_cache_identity_hash"),
        "source_decode_started": dc.get("source_decode_started"),
        "source_decode_completed": dc.get("source_decode_completed"),
        "composition_decode_started": dc.get("composition_decode_started"),
        "composition_decode_completed": dc.get("composition_decode_completed"),
        "clip_count": dc.get("clip_count"),
        "subtitle_count": dc.get("subtitle_count"),
        "waveform_point_count": dc.get("waveform_point_count"),
        "waveform_points_per_second": dc.get("waveform_points_per_second"),
        "source_wait_ms": numeric(dc.get("source_wait_ms")),
        "synthesis_ms": numeric(dc.get("synthesis_ms")),
        "end_to_end_ms": numeric(dc.get("end_to_end_ms")),
        "identity_present": identity is not None,
        "measured_duration_seconds": numeric(ident.get("measured_duration_seconds")),
        "measured_nominal_fps": fps,
        "identity_media_sha256": ident.get("media_sha256"),
        "identity_subtitle_sha256": ident.get("subtitle_sha256"),
        "identity_subtitle_cue_count": ident.get("subtitle_cue_count"),
        "run_id": ident.get("run_id"),
        "session_id": ident.get("session_id"),
        "player_ready_ms": player_ready_ms,
        "waveform_visible_ms": waveform_visible_ms,
        "heartbeat": heartbeat,
        "rss_peak_kb": rss_peak_kb,
        "thermal_state": thermal_state,
        "memory_pressure": memory_pressure,
        "cancellation_count": cancellation_count,
        "terminal_count": terminal_count,
        "project_closed_count": project_closed_count,
        "project_switched_count": project_switched_count,
        "app_terminate_count": app_terminate_count,
    }


def _is_number(value) -> bool:
    return isinstance(value, (int, float)) and not isinstance(value, bool)


def _is_int(value) -> bool:
    return isinstance(value, int) and not isinstance(value, bool)


def check_run(result: dict[str, Any], manifest: dict[str, Any],
              failures: list[str]) -> None:
    idx = result["index"]
    group = result["group"]
    tag = f"run {idx} ({group})"

    if not result["executed"]:
        failures.append(f"zero-execution: {tag} has no decode-count evidence")
        return

    # --- Required non-null covariates / milestones (null is not proof) --------
    def require_number(field: str, *, positive: bool = False) -> None:
        value = result.get(field)
        if not _is_number(value):
            failures.append(f"missing evidence: {tag} has no numeric {field}")
        elif positive and value <= 0:
            failures.append(f"invalid evidence: {tag} {field}={value} must be > 0")

    def require_int(field: str, *, minimum: int | None = None) -> None:
        value = result.get(field)
        if not _is_int(value):
            failures.append(f"missing evidence: {tag} has no integer {field}")
        elif minimum is not None and value < minimum:
            failures.append(f"invalid evidence: {tag} {field}={value} < {minimum}")

    def require_string(field: str, *, nonempty: bool = True) -> None:
        value = result.get(field)
        if not isinstance(value, str) or (nonempty and not value.strip()):
            failures.append(f"missing evidence: {tag} has no {field}")

    def require_bool(field: str) -> None:
        if not isinstance(result.get(field), bool):
            failures.append(f"missing evidence: {tag} has no boolean {field}")

    # Milestones.
    require_number("player_ready_ms", positive=True)
    require_number("waveform_visible_ms", positive=True)
    # Heartbeat p50/p95/max.
    hb = result["heartbeat"]
    for pct in ("p50", "p95", "max"):
        if not _is_number(hb.get(pct)):
            failures.append(f"missing evidence: {tag} heartbeat {pct} absent")
    if not _is_int(hb.get("count")) or (hb.get("count") or 0) < 1:
        failures.append(f"missing evidence: {tag} heartbeat has no samples")
    # RSS / thermal / memory pressure.
    require_number("rss_peak_kb", positive=True)
    require_string("thermal_state")
    require_string("memory_pressure")
    # Counts.
    require_int("subtitle_count")
    require_int("clip_count", minimum=3)
    require_int("waveform_point_count", minimum=1)
    require_number("waveform_points_per_second", positive=True)
    # Reuse flags (raw / source / effective).
    require_string("reuse_flag_raw")
    require_string("reuse_flag_source")
    require_bool("reuse_enabled")
    require_bool("reuse_source_applicable")
    # Cache identity + decode counts.
    require_string("source_cache_identity_hash")
    require_bool("source_cache_key_present")
    require_int("source_decode_started")
    require_int("source_decode_completed")
    require_int("composition_decode_started")
    require_int("composition_decode_completed")
    # Reuse outcome + cache source.
    require_string("reuse_outcome")
    require_string("reuse_cache_source")
    outcome = result.get("reuse_outcome")
    if isinstance(outcome, str) and outcome not in REUSE_OUTCOME_VALUES:
        failures.append(f"invalid evidence: {tag} reuse_outcome={outcome!r} unknown")
    # Timing.
    require_number("source_wait_ms")
    require_number("synthesis_ms")
    require_number("end_to_end_ms", positive=True)
    # Identity block.
    require_string("run_id")
    require_string("session_id")

    # --- Subtitle cue-count exactness (raw SRT cue count from identity) -----
    # decode_counts.subtitle_count is the loaded subtitle model count (may fold
    # gaps); the immutable-cue contract is the raw parsed cue count carried by the
    # media-identity event, which must equal the expected 1000.
    expected_subs = int(manifest["expected_subtitle_count"])
    cue_count = result.get("identity_subtitle_cue_count")
    if not _is_int(cue_count):
        failures.append(f"missing evidence: {tag} has no measured subtitle cue count")
    elif cue_count != expected_subs:
        failures.append(
            f"count mismatch: {tag} measured cue count={cue_count} want {expected_subs}"
        )

    # --- Duration / FPS derived from actual on-device measurement ----------
    if not result["identity_present"]:
        failures.append(f"missing evidence: {tag} has no media-identity event")
    else:
        expected_duration = numeric(manifest.get("expected_duration_seconds"))
        measured_duration = result.get("measured_duration_seconds")
        if not _is_number(measured_duration):
            failures.append(f"missing evidence: {tag} has no measured_duration_seconds")
        elif expected_duration is not None:
            if abs(measured_duration - expected_duration) > CANONICAL_FRAME_SECONDS:
                failures.append(
                    f"duration mismatch: {tag} measured {measured_duration} vs expected "
                    f"{expected_duration} (> one {CANONICAL_FRAME_SECONDS:.9f}s frame)"
                )
        expected_fps = parse_ratio(manifest.get("expected_source_fps"))
        measured_fps = result.get("measured_nominal_fps")
        if measured_fps is None:
            failures.append(f"missing evidence: {tag} has no measured nominal FPS")
        elif expected_fps is not None and tuple(measured_fps) != tuple(expected_fps):
            failures.append(
                f"fps mismatch: {tag} measured {measured_fps[0]}/{measured_fps[1]} "
                f"vs expected {expected_fps[0]}/{expected_fps[1]}"
            )

    # --- Decode / reuse contradictions -------------------------------------
    is_on = str(result.get("reuse_flag")) == "1"
    comp = result.get("composition_decode_completed")
    if _is_int(comp):
        if is_on and comp != 0:
            failures.append(
                f"decode contradiction: reuse-ON {tag} decoded the composition "
                f"{comp} time(s)"
            )
        if (not is_on) and result.get("cold") and comp < 1:
            failures.append(
                f"decode contradiction: OFF cold baseline {tag} never decoded the "
                f"composition, so the A/B contrast is unproven"
            )
    if isinstance(outcome, str):
        if is_on and outcome == "disabled":
            failures.append(
                f"reuse-outcome contradiction: reuse-ON {tag} reports outcome 'disabled'"
            )
        if (not is_on) and outcome in ("reused", "fallback", "no_reuse"):
            failures.append(
                f"reuse-outcome contradiction: OFF {tag} reports reuse outcome {outcome!r}"
            )

    # --- Exact-once terminal ------------------------------------------------
    if result["terminal_count"] != 1:
        failures.append(
            f"terminal contradiction: {tag} waveform terminal fired "
            f"{result['terminal_count']} time(s), want exactly 1"
        )


def check_lifecycle(analyzed: list[dict[str, Any]], failures: list[str]) -> None:
    designated = [r for r in analyzed if r["lifecycle_assert"]]
    if len(designated) != 1:
        failures.append(
            f"lifecycle contradiction: exactly one designated ON lifecycle run "
            f"required, found {len(designated)}"
        )
    for result in analyzed:
        tag = f"run {result['index']} ({result['group']})"
        closed = result["project_closed_count"]
        switched = result["project_switched_count"]
        terminated = result["app_terminate_count"]
        if result["lifecycle_assert"]:
            for label, count in (("project_closed", closed),
                                 ("project_switched", switched),
                                 ("app_will_terminate", terminated)):
                if count != 1:
                    failures.append(
                        f"lifecycle contradiction: designated {tag} {label} "
                        f"executed {count} time(s), want exactly 1"
                    )
        else:
            if closed or switched or terminated:
                failures.append(
                    f"lifecycle contradiction: non-designated {tag} executed a "
                    f"lifecycle event (closed={closed} switched={switched} "
                    f"terminated={terminated}), want 0"
                )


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

    # ---- Per-run analysis + all fail-closed gates --------------------------
    analyzed: list[dict[str, Any]] = []
    for run in runs:
        log_path = resolve(run["log"])
        if not log_path.exists():
            failures.append(f"run log missing (index {run.get('index')}): {log_path}")
            continue
        result = analyze_run(run, log_path)
        analyzed.append(result)
        check_run(result, manifest, failures)

    if analyzed:
        check_lifecycle(analyzed, failures)

    # ---- Grouped timing / heartbeat -----------------------------------------
    groups: dict[str, Any] = {}
    for group in EXPECTED_GROUPS:
        members = [r for r in analyzed if r["group"] == group]
        e2e = [r["end_to_end_ms"] for r in members if _is_number(r["end_to_end_ms"])]
        hb = [r["heartbeat"]["p95"] for r in members
              if _is_number(r["heartbeat"].get("p95"))]
        groups[group] = {
            "runs": len(members),
            "end_to_end_ms": summarize(e2e),
            "heartbeat_p95_ms": summarize(hb),
            "composition_decode_completed_total": sum(
                r["composition_decode_completed"] for r in members
                if _is_int(r["composition_decode_completed"])
            ),
            "source_decode_completed_total": sum(
                r["source_decode_completed"] for r in members
                if _is_int(r["source_decode_completed"])
            ),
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
        "src_decode", "comp_decode", "reuse_outcome", "cache_source",
        "clips", "subs", "points", "pps",
        "dur_s", "fps", "player_ready_ms", "wave_visible_ms",
        "src_wait_ms", "synth_ms", "e2e_ms",
        "hb_p50", "hb_p95", "hb_max", "rss_peak_kb", "thermal", "mem_pressure",
        "terminal", "lifecycle",
    ]
    lines = ["\t".join(header)]
    for run in report["runs"]:
        fps = run["measured_nominal_fps"]
        fps_str = f"{fps[0]}/{fps[1]}" if fps else None
        lifecycle = (f"{run['project_closed_count']}/{run['project_switched_count']}/"
                     f"{run['app_terminate_count']}")
        lines.append("\t".join(str(x) for x in [
            run["index"], run["group"], run["reuse_flag"], run["cold"], run["executed"],
            run["source_decode_completed"], run["composition_decode_completed"],
            run["reuse_outcome"], run["reuse_cache_source"],
            run["clip_count"], run["subtitle_count"],
            run["waveform_point_count"], run["waveform_points_per_second"],
            run["measured_duration_seconds"], fps_str,
            run["player_ready_ms"], run["waveform_visible_ms"],
            run["source_wait_ms"], run["synthesis_ms"], run["end_to_end_ms"],
            run["heartbeat"].get("p50"), run["heartbeat"].get("p95"),
            run["heartbeat"].get("max"), run["rss_peak_kb"], run["thermal_state"],
            run["memory_pressure"], run["terminal_count"], lifecycle,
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
