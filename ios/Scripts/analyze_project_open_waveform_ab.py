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
  * Duration / FPS gate — each run's measured VIDEO-TIMELINE duration
    (AVURLAsset.duration, what the NLE timeline uses) must land within one
    60000/1001 frame of the expected video-timeline duration, and its measured
    nominal FPS must equal the expected numerator/denominator exactly. The
    container/audio duration is a DIFFERENT meaning, recorded as separate evidence
    and cross-checked only within a tolerant multi-frame bound.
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
import math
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

# The three DISTINCT canonical durations of the immutable 30-minute / 1000-cue
# fixture, each a different meaning that must be verified within its own allowed
# frame bound (never one value stretched by a wider tolerance to hide a conflation):
#   * video-timeline = AVURLAsset.duration (what the NLE timeline uses) — 1800.003s,
#   * video-track    = the video track's own CMTimeRange duration     — 1800.002300s,
#   * container/audio = the audio track's duration (~0.018s longer)    — 1800.021333s.
CANONICAL_VIDEO_TIMELINE_DURATION = 1800.003
CANONICAL_VIDEO_TRACK_DURATION = 1800.002300
CANONICAL_CONTAINER_DURATION = 1800.021333
# Two field values are the same AVURLAsset.duration meaning, so they must match to a
# tight numeric epsilon (not a frame): a divergence means one was faked.
DURATION_EQUALITY_EPSILON = 1e-6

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
    decode_counts_all: list[dict[str, Any]] = []
    identity: dict[str, Any] | None = None
    reuse_outcome_event: str | None = None
    player_ready_ms: float | None = None
    waveform_visible_ms: float | None = None
    stall_summary: dict[str, Any] | None = None
    rss_peak_kb: float | None = None
    thermal_state: str | None = None
    memory_pressure: str | None = None
    cancellation_count = 0
    terminals: list[dict[str, Any]] = []
    completions: list[dict[str, Any]] = []
    failed_rows = 0
    project_closed: list[dict[str, Any]] = []
    project_switched: list[dict[str, Any]] = []
    app_terminated: list[dict[str, Any]] = []

    for event in iter_events(log_path):
        name = event.get("event")
        if name == "nle_waveform_decode_counts":
            # Keep every decode-counts row: a lifecycle run carries a second one for
            # the project-switch load. The FIRST row describes the initial open (the
            # A/B decode/reuse gates read it); all rows feed the exact terminal↔decode
            # (generation, requestID) correlation.
            decode_counts_all.append(event)
            if decode_counts is None:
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
        elif name == "ui_heartbeat_stall_summary" and event.get("phase") == "during_load":
            stall_summary = event
            peak = numeric(event.get("rss_peak_kb"))
            if peak is not None:
                rss_peak_kb = peak if rss_peak_kb is None else max(rss_peak_kb, peak)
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
            terminals.append(event)
        elif name == "beta_device_test_completed":
            completions.append(event)
        elif name == "beta_device_test_failed":
            failed_rows += 1
        elif name == "project_closed":
            project_closed.append(event)
        elif name == "project_switched":
            project_switched.append(event)
        elif name == "app_will_terminate":
            app_terminated.append(event)

    dc = decode_counts or {}
    ident = identity or {}

    # Heartbeat comes ONLY from the during-load stall summary: an idle-after-load
    # summary is not proof of behavior during the open. Null when the run never
    # streamed a during-load stall summary (a fail-closed condition downstream).
    if stall_summary is not None:
        heartbeat = {
            "count": stall_summary.get("sample_count"),
            "p50": numeric(stall_summary.get("p50_ms")),
            "p95": numeric(stall_summary.get("p95_ms")),
            "max": numeric(stall_summary.get("max_ms")),
        }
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
        # Video-timeline duration (AVURLAsset.duration) — the acceptance gate value.
        "measured_duration_seconds": numeric(ident.get("measured_duration_seconds")),
        "measured_video_timeline_duration_seconds": numeric(
            ident.get("measured_video_timeline_duration_seconds")
        ),
        # The other two meanings, recorded as SEPARATE evidence (not the gate).
        "measured_video_track_duration_seconds": numeric(
            ident.get("measured_video_track_duration_seconds")
        ),
        "measured_audio_track_duration_seconds": numeric(
            ident.get("measured_audio_track_duration_seconds")
        ),
        "expected_video_timeline_duration_seconds": numeric(
            ident.get("expected_video_timeline_duration_seconds")
        ),
        "expected_container_duration_seconds": numeric(
            ident.get("expected_container_duration_seconds")
        ),
        "measured_nominal_fps": fps,
        "identity_media_sha256": ident.get("media_sha256"),
        "identity_subtitle_sha256": ident.get("subtitle_sha256"),
        "identity_subtitle_cue_count": ident.get("subtitle_cue_count"),
        "run_id": ident.get("run_id"),
        "session_id": ident.get("session_id"),
        "identity_app_version": ident.get("app_version"),
        "identity_app_build": ident.get("app_build"),
        "identity_commit_sha": ident.get("commit_sha"),
        "identity_reuse_flag_requested": ident.get("reuse_flag_requested"),
        "identity_host_run_index": ident.get("host_run_index"),
        # Launch meta folded from the manifest run entry (not the proof log).
        "launch_exit_status": run.get("launch_exit_status"),
        "expected_run_id": run.get("expected_run_id"),
        # Actual host-side outcomes folded from the manifest (rev13 gates 4/5/7).
        "host_terminate": run.get("host_terminate"),
        "actual_execution": run.get("actual_execution"),
        "remote_namespace_precheck": run.get("remote_namespace_precheck"),
        "skip_build": run.get("skip_build"),
        "skip_media_copy": run.get("skip_media_copy"),
        "remote_test_dir": run.get("remote_test_dir"),
        "media_namespace": run.get("media_namespace"),
        "player_ready_ms": player_ready_ms,
        "waveform_visible_ms": waveform_visible_ms,
        "heartbeat": heartbeat,
        "rss_peak_kb": rss_peak_kb,
        "thermal_state": thermal_state,
        "memory_pressure": memory_pressure,
        "cancellation_count": cancellation_count,
        "terminal_count": len(terminals),
        "terminals": terminals,
        "decode_counts_all": decode_counts_all,
        "completions": completions,
        "failed_rows": failed_rows,
        "project_closed": project_closed,
        "project_switched": project_switched,
        "app_terminated": app_terminated,
        "project_closed_count": len(project_closed),
        "project_switched_count": len(project_switched),
        "app_terminate_count": len(app_terminated),
    }


def _is_number(value) -> bool:
    return isinstance(value, (int, float)) and not isinstance(value, bool)


def _is_int(value) -> bool:
    return isinstance(value, int) and not isinstance(value, bool)


def _is_finite_positive(value) -> bool:
    return _is_number(value) and math.isfinite(value) and value > 0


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

    # --- Explicit duration evidence (rev16: all required, finite, positive) ----
    # Every explicit duration meaning is REQUIRED, must be finite and > 0, and is
    # cross-checked. rev15 gated only the legacy `measured_duration_seconds`, so the
    # explicit video-timeline / video-track / audio-track fields could be missing,
    # zero, nonfinite or contradictory and still pass. Now:
    #   * measured_video_timeline_duration_seconds == measured_duration_seconds alias,
    #   * event expected_video_timeline / expected_container == the manifest's,
    #   * each of the three canonical meanings within its allowed frame bound,
    #   * video-timeline within one frame of the manifest expectation (acceptance),
    #   * no collapse/inversion between the video-timeline and the container value.
    frame = CANONICAL_FRAME_SECONDS
    if not result["identity_present"]:
        failures.append(f"missing evidence: {tag} has no media-identity event")
    else:
        def require_duration(field: str):
            value = result.get(field)
            if not _is_finite_positive(value):
                failures.append(
                    f"missing evidence: {tag} {field}={value!r} must be a finite positive duration"
                )
                return None
            return value

        vt_timeline = require_duration("measured_video_timeline_duration_seconds")
        vt_legacy = require_duration("measured_duration_seconds")
        vt_track = require_duration("measured_video_track_duration_seconds")
        vt_audio = require_duration("measured_audio_track_duration_seconds")
        ev_expected_timeline = require_duration("expected_video_timeline_duration_seconds")
        ev_expected_container = require_duration("expected_container_duration_seconds")

        manifest_timeline = numeric(manifest.get("expected_video_timeline_duration_seconds"))
        if manifest_timeline is None:
            manifest_timeline = numeric(manifest.get("expected_duration_seconds"))
        manifest_container = numeric(manifest.get("expected_container_duration_seconds"))

        # The legacy alias and the explicit video-timeline field are the same
        # AVURLAsset.duration meaning: they must match to a tight epsilon.
        if _is_number(vt_timeline) and _is_number(vt_legacy) \
                and abs(vt_timeline - vt_legacy) > DURATION_EQUALITY_EPSILON:
            failures.append(
                f"duration contradiction: {tag} measured_duration_seconds={vt_legacy} != "
                f"measured_video_timeline_duration_seconds={vt_timeline}"
            )
        # The event's expected video-timeline / container must equal the manifest's.
        if _is_number(ev_expected_timeline) and manifest_timeline is not None \
                and abs(ev_expected_timeline - manifest_timeline) > DURATION_EQUALITY_EPSILON:
            failures.append(
                f"duration contradiction: {tag} event expected_video_timeline_duration_seconds="
                f"{ev_expected_timeline} != manifest {manifest_timeline}"
            )
        if _is_number(ev_expected_container) and manifest_container is not None \
                and abs(ev_expected_container - manifest_container) > DURATION_EQUALITY_EPSILON:
            failures.append(
                f"duration contradiction: {tag} event expected_container_duration_seconds="
                f"{ev_expected_container} != manifest {manifest_container}"
            )
        # Acceptance gate: video-timeline within one frame of the manifest expectation.
        if _is_number(vt_timeline) and manifest_timeline is not None \
                and abs(vt_timeline - manifest_timeline) > frame:
            failures.append(
                f"video-timeline duration mismatch: {tag} measured {vt_timeline} vs "
                f"expected {manifest_timeline} (> one {frame:.9f}s frame)"
            )
        # Each canonical meaning within its own allowed frame bound.
        if _is_number(vt_timeline) \
                and abs(vt_timeline - CANONICAL_VIDEO_TIMELINE_DURATION) > frame:
            failures.append(
                f"video-timeline duration mismatch: {tag} measured {vt_timeline} vs "
                f"canonical {CANONICAL_VIDEO_TIMELINE_DURATION} (> one frame)"
            )
        if _is_number(vt_track) \
                and abs(vt_track - CANONICAL_VIDEO_TRACK_DURATION) > frame:
            failures.append(
                f"video-track duration mismatch: {tag} measured {vt_track} vs "
                f"canonical {CANONICAL_VIDEO_TRACK_DURATION} (> one frame)"
            )
        if _is_number(vt_audio) \
                and abs(vt_audio - CANONICAL_CONTAINER_DURATION) > (3.0 * frame):
            failures.append(
                f"container duration evidence mismatch: {tag} measured container "
                f"{vt_audio} vs canonical {CANONICAL_CONTAINER_DURATION} (> three frames)"
            )
        # Contradiction: the container/audio duration must be strictly greater than
        # the video-timeline duration (the trailing audio runs ~0.018s past the last
        # video frame). Collapsing them to one value (the rev14 conflation) or
        # inverting them is a contradictory measurement.
        if _is_number(vt_timeline) and _is_number(vt_audio) and vt_audio <= vt_timeline:
            failures.append(
                f"duration contradiction: {tag} audio/container duration {vt_audio} is not "
                f"greater than the video-timeline {vt_timeline}"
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

    # --- Launch exit status (folded from the manifest, not the proof log) ---
    launch = result.get("launch_exit_status")
    if not _is_int(launch):
        failures.append(f"missing evidence: {tag} has no integer launch_exit_status in the manifest")
    elif launch != 0:
        failures.append(f"launch failure: {tag} launch_exit_status={launch} is nonzero")

    # --- Unique per-launch run identity + build identity binding -------------
    expected_run_id = result.get("expected_run_id")
    run_id = result.get("run_id")
    if isinstance(expected_run_id, str):
        if run_id != expected_run_id:
            failures.append(
                f"identity mismatch: {tag} run_id={run_id!r} != expected {expected_run_id!r}"
            )
    for field, key, label in (
        ("identity_app_version", "expected_app_version", "app_version"),
        ("identity_app_build", "expected_app_build", "app_build"),
        ("identity_commit_sha", "expected_commit_sha", "commit_sha"),
    ):
        expected = manifest.get(key)
        if expected is not None and result.get(field) != str(expected):
            failures.append(
                f"identity mismatch: {tag} {label}={result.get(field)!r} != expected {str(expected)!r}"
            )
    # The in-app media / subtitle identity hashes must equal the pinned canonical
    # fixture (Dex rev11 #4: rev11 collected them but never compared, so a
    # WRONG-DEVICE-MEDIA identity passed).
    if result.get("identity_media_sha256") != manifest["expected_media_sha256"]:
        failures.append(
            f"identity mismatch: {tag} identity media_sha256={result.get('identity_media_sha256')!r} "
            f"!= pinned {manifest['expected_media_sha256']!r}"
        )
    if result.get("identity_subtitle_sha256") != manifest["expected_subtitle_sha256"]:
        failures.append(
            f"identity mismatch: {tag} identity subtitle_sha256={result.get('identity_subtitle_sha256')!r} "
            f"!= pinned {manifest['expected_subtitle_sha256']!r}"
        )

    # --- Requested / raw / effective flag agreement -------------------------
    expected_flag = str(result.get("reuse_flag"))
    if result.get("identity_reuse_flag_requested") != expected_flag:
        failures.append(
            f"flag mismatch: {tag} reuse_flag_requested="
            f"{result.get('identity_reuse_flag_requested')!r} != manifest flag {expected_flag!r}"
        )
    if result.get("reuse_flag_raw") != expected_flag:
        failures.append(
            f"flag mismatch: {tag} reuse_flag_raw={result.get('reuse_flag_raw')!r} "
            f"!= manifest flag {expected_flag!r}"
        )
    enabled = result.get("reuse_enabled")
    if isinstance(enabled, bool) and enabled != (expected_flag == "1"):
        failures.append(
            f"flag mismatch: {tag} reuse_enabled={enabled} disagrees with manifest flag {expected_flag}"
        )

    # --- Decode started == completed (no partial/aborted decodes) -----------
    # Checked across EVERY decode-counts row (a lifecycle run carries a second one for
    # the switch load), so a partial/aborted decode in any row fails closed.
    for dc_row in (result.get("decode_counts_all") or []):
        for started_f, completed_f, label in (
            ("source_decode_started", "source_decode_completed", "source"),
            ("composition_decode_started", "composition_decode_completed", "composition"),
        ):
            started = dc_row.get(started_f)
            completed = dc_row.get(completed_f)
            if _is_int(started) and _is_int(completed) and started != completed:
                failures.append(
                    f"decode incomplete: {tag} {label} started={started} != completed={completed}"
                )

    # --- Honest completion (Dex rev11 #3/#4): exactly one completion, ok, no
    # failures, and no beta_device_test_failed rows ---------------------------
    completions = result.get("completions") or []
    if len(completions) != 1:
        failures.append(
            f"completion contradiction: {tag} has {len(completions)} completion row(s), want exactly 1"
        )
    else:
        comp = completions[0]
        if comp.get("status") != "ok":
            failures.append(
                f"completion contradiction: {tag} completion status={comp.get('status')!r} is not ok"
            )
        fc = comp.get("failure_count")
        if not _is_int(fc):
            failures.append(f"completion contradiction: {tag} completion has no integer failure_count")
        elif fc != 0:
            failures.append(f"completion contradiction: {tag} completion failure_count={fc} is nonzero")
    if result.get("failed_rows"):
        failures.append(
            f"completion contradiction: {tag} emitted {result['failed_rows']} "
            f"beta_device_test_failed row(s)"
        )

    # --- Real correlated terminals (Dex rev11 #5): the initial open produces one
    # terminal; the designated lifecycle run produces a distinct second terminal on
    # the project switch. Each terminal carries its own load generation and run id.
    terminals = result.get("terminals") or []
    expected_terminals = 2 if result["lifecycle_assert"] else 1
    if len(terminals) != expected_terminals:
        failures.append(
            f"terminal contradiction: {tag} waveform terminal fired {len(terminals)} "
            f"time(s), want exactly {expected_terminals}"
        )
    generations = [t.get("load_generation") for t in terminals]
    if any(not _is_int(g) for g in generations):
        failures.append(f"terminal contradiction: {tag} a waveform terminal has no integer load_generation")
    elif len(set(generations)) != len(generations):
        failures.append(f"terminal contradiction: {tag} duplicate terminal load_generation {generations}")
    # Fail-closed terminal semantics (rev13 gate 6): a terminal that fired is not
    # proof of a loaded waveform unless it reports status ok, a positive peak count,
    # a loaded waveform state, a valid cache source, and correlates to this run's
    # identity + decode/cache evidence. The rev12 analyzer counted terminals only, so
    # mutating all 13 to status=empty/peak_count=0 still passed; these checks make
    # that reproduction fail.
    run_cache_identity = result.get("source_cache_identity_hash")
    run_has_cache_identity = (isinstance(run_cache_identity, str)
                              and bool(run_cache_identity.strip())
                              and run_cache_identity != "none")
    for terminal in terminals:
        if terminal.get("run_id") != run_id:
            failures.append(
                f"terminal contradiction: {tag} terminal run_id={terminal.get('run_id')!r} "
                f"!= run identity {run_id!r}"
            )
        if terminal.get("status") != "ok":
            failures.append(
                f"terminal contradiction: {tag} terminal status={terminal.get('status')!r} is not ok"
            )
        peak = terminal.get("peak_count")
        if not _is_int(peak) or peak <= 0:
            failures.append(
                f"terminal contradiction: {tag} terminal peak_count={terminal.get('peak_count')!r} must be > 0"
            )
        state = terminal.get("waveform_state")
        if not isinstance(state, str) or not state.startswith("loaded"):
            failures.append(
                f"terminal contradiction: {tag} terminal waveform_state={state!r} is not a loaded state"
            )
        cache_source = terminal.get("cache_source")
        if not isinstance(cache_source, str) or not cache_source.strip() or cache_source == "none":
            failures.append(
                f"terminal contradiction: {tag} terminal has no valid cache_source ({cache_source!r})"
            )
        # Correlation with decode/cache identity: a real terminal belongs to a run
        # that actually resolved its source-cache identity seam.
        if not run_has_cache_identity:
            failures.append(
                f"terminal contradiction: {tag} terminal is not correlated to a decode/cache identity"
            )

    # --- Exact (generation, requestID) terminal↔decode correlation (rev16) ----
    # Every terminal must pair with a decode-counts row that shares its EXACT
    # (load_generation, request id). Correlating by generation alone would let an
    # earlier source/placeholder/composition/retry terminal be cross-assembled with a
    # later request's decode counts inside one generation. The initial open and the
    # lifecycle switch obey the identical contract (a lifecycle run carries two
    # terminals and two exactly-correlated decode rows).
    decode_pairs: set[tuple[int, str]] = set()
    for dc in (result.get("decode_counts_all") or []):
        gen = dc.get("load_generation")
        rid = dc.get("waveform_request_id")
        if _is_int(gen) and isinstance(rid, str) and rid.strip():
            decode_pairs.add((gen, rid))
    for terminal in terminals:
        gen = terminal.get("load_generation")
        rid = terminal.get("load_request_id")
        if not _is_int(gen) or not isinstance(rid, str) or not rid.strip():
            failures.append(
                f"terminal contradiction: {tag} terminal has no (load_generation, load_request_id) identity"
            )
        elif (gen, rid) not in decode_pairs:
            failures.append(
                f"terminal contradiction: {tag} terminal (generation={gen}, request={rid}) has no "
                f"exactly-correlated decode-counts row"
            )

    # --- Host process termination bound to acceptance (rev13 gate 5) ----------
    # The in-app app_will_terminate marker is NOT host termination. Every run must
    # carry a real devicectl terminate acknowledgement folded from the manifest.
    host_terminate = result.get("host_terminate")
    if not isinstance(host_terminate, dict):
        failures.append(f"terminate contradiction: {tag} has no host_terminate acknowledgement in the manifest")
    else:
        if host_terminate.get("status") != "terminated":
            failures.append(
                f"terminate contradiction: {tag} host terminate status={host_terminate.get('status')!r} is not 'terminated'"
            )
        if host_terminate.get("acknowledged") is not True:
            failures.append(
                f"terminate contradiction: {tag} host termination was not acknowledged"
            )
        if not _is_int(host_terminate.get("pid")):
            failures.append(
                f"terminate contradiction: {tag} host terminate has no integer pid acknowledgement"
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
            # Postconditions, not markers: the close must actually tear the timeline
            # down, the switch must have become visible (awaited), and the exit must
            # have released the player. A status that is not ok fails too.
            close = (result["project_closed"] or [{}])[0]
            if close.get("status") != "ok":
                failures.append(f"lifecycle contradiction: designated {tag} project_closed status not ok")
            if close.get("clip_count_after_close") not in (0,):
                failures.append(
                    f"lifecycle contradiction: designated {tag} close postcondition "
                    f"clip_count_after_close={close.get('clip_count_after_close')!r}, want 0"
                )
            switch = (result["project_switched"] or [{}])[0]
            if switch.get("status") != "ok":
                failures.append(f"lifecycle contradiction: designated {tag} project_switched status not ok")
            if switch.get("switch_waveform_visible") is not True:
                failures.append(
                    f"lifecycle contradiction: designated {tag} project switch never became visible "
                    f"(switch_waveform_visible={switch.get('switch_waveform_visible')!r})"
                )
            if not _is_int(switch.get("clip_count_after_switch")) or (switch.get("clip_count_after_switch") or 0) < 1:
                failures.append(
                    f"lifecycle contradiction: designated {tag} project switch produced no clips "
                    f"(clip_count_after_switch={switch.get('clip_count_after_switch')!r})"
                )
            # rev16: the switch must have reached its OWN production terminal, and the
            # explicit switch terminal / decode identity evidence must be present and
            # mutually consistent (same generation + request id). A switch that found a
            # terminal but never its correlated decode counts (or reached no production
            # terminal at all) fails here — it can no longer pass on any new terminal.
            if switch.get("switch_production_terminal_reached") is not True:
                failures.append(
                    f"lifecycle contradiction: designated {tag} switch did not reach its production "
                    f"terminal (switch_production_terminal_reached={switch.get('switch_production_terminal_reached')!r})"
                )
            switch_term_gen = switch.get("switch_terminal_generation")
            switch_term_rid = switch.get("switch_terminal_request_id")
            switch_dec_gen = switch.get("switch_decode_generation")
            switch_dec_rid = switch.get("switch_decode_request_id")
            if not _is_int(switch_term_gen) or not isinstance(switch_term_rid, str) or not switch_term_rid.strip():
                failures.append(
                    f"lifecycle contradiction: designated {tag} switch has no (terminal generation, "
                    f"request id) identity (generation={switch_term_gen!r}, request={switch_term_rid!r})"
                )
            if not _is_int(switch_dec_gen) or not isinstance(switch_dec_rid, str) or not switch_dec_rid.strip():
                failures.append(
                    f"lifecycle contradiction: designated {tag} switch has no (decode generation, "
                    f"request id) identity (generation={switch_dec_gen!r}, request={switch_dec_rid!r})"
                )
            if (_is_int(switch_term_gen) and _is_int(switch_dec_gen)
                    and isinstance(switch_term_rid, str) and isinstance(switch_dec_rid, str)):
                if switch_term_gen != switch_dec_gen or switch_term_rid != switch_dec_rid:
                    failures.append(
                        f"lifecycle contradiction: designated {tag} switch terminal identity "
                        f"({switch_term_gen},{switch_term_rid}) != decode identity "
                        f"({switch_dec_gen},{switch_dec_rid})"
                    )
            terminate = (result["app_terminated"] or [{}])[0]
            if terminate.get("status") != "ok":
                failures.append(f"lifecycle contradiction: designated {tag} app_will_terminate status not ok")
            if terminate.get("player_present_after_terminate") is not False:
                failures.append(
                    f"lifecycle contradiction: designated {tag} exit did not release the player "
                    f"(player_present_after_terminate={terminate.get('player_present_after_terminate')!r})"
                )
        else:
            if closed or switched or terminated:
                failures.append(
                    f"lifecycle contradiction: non-designated {tag} executed a "
                    f"lifecycle event (closed={closed} switched={switched} "
                    f"terminated={terminated}), want 0"
                )


def check_unique_identities(analyzed: list[dict[str, Any]], failures: list[str]) -> None:
    """Every launch must carry a present, unique run id AND session id. A shared id
    (rev11: cold/warm pairs derived the same directory-based run id) means two logs
    cannot be told apart, so stale/duplicated proof could masquerade as distinct."""
    for field in ("run_id", "session_id"):
        seen: dict[str, int] = {}
        for result in analyzed:
            value = result.get(field)
            tag = f"run {result['index']} ({result['group']})"
            if not isinstance(value, str) or not value.strip():
                failures.append(f"missing evidence: {tag} has no {field}")
                continue
            seen[value] = seen.get(value, 0) + 1
        for value, count in seen.items():
            if count > 1:
                failures.append(
                    f"identity contradiction: {field}={value!r} appears on {count} runs, want unique per launch"
                )


def check_topology(analyzed: list[dict[str, Any]], failures: list[str]) -> None:
    """Prove the ACTUAL 12-run topology, not requested plan metadata (rev13 gate 7):
    exactly indices 1..N, exactly one real build/install on run 1, the other N-1 real
    skips, each cold actually staging a unique remote namespace, each warm actually
    skipping the copy and sharing ONLY its paired cold's namespace, no cross-pair
    reuse. Enforced against each run's persisted actual execution result."""
    n = len(analyzed)
    indices = sorted(r.get("index") for r in analyzed)
    if indices != list(range(1, n + 1)):
        failures.append(f"topology: run indices {indices} are not exactly 1..{n}")

    built_indices: list[Any] = []
    for result in analyzed:
        tag = f"run {result['index']} ({result['group']})"
        actual = result.get("actual_execution")
        if not isinstance(actual, dict):
            failures.append(f"topology: {tag} has no actual_execution result in the manifest")
            continue
        is_build_run = result.get("index") == 1
        built = bool(actual.get("built"))
        installed = bool(actual.get("installed"))
        if built:
            built_indices.append(result.get("index"))
        # Exactly run 1 builds + installs; every other run must be a real skip.
        if is_build_run:
            if not (built and installed):
                failures.append(f"topology: build run {tag} did not actually build+install")
            if result.get("skip_build") is not False:
                failures.append(f"topology: build run {tag} skip_build must be false")
        else:
            if built or installed:
                failures.append(f"topology: {tag} unexpectedly built/installed (want a skip)")
            if result.get("skip_build") is not True:
                failures.append(f"topology: {tag} skip_build must be true")

        # Cold stages fresh media; warm reuses without a copy.
        cold = bool(result.get("cold"))
        staged = bool(actual.get("staged_media"))
        if cold:
            if not staged:
                failures.append(f"topology: cold {tag} did not actually stage media")
            if result.get("skip_media_copy") is not False:
                failures.append(f"topology: cold {tag} skip_media_copy must be false")
        else:
            if staged:
                failures.append(f"topology: warm {tag} unexpectedly staged media (want reuse)")
            if result.get("skip_media_copy") is not True:
                failures.append(f"topology: warm {tag} skip_media_copy must be true")

    if len(built_indices) != 1 or (built_indices and built_indices[0] != 1):
        failures.append(
            f"topology: exactly one actual build/install on run 1 required, found {sorted(built_indices)}"
        )

    # Cold namespaces must be unique; each cold/warm pair shares exactly one remote
    # namespace and no other pair reuses it.
    cold_namespaces = [r.get("media_namespace") for r in analyzed if r.get("cold")]
    if len(cold_namespaces) != len(set(cold_namespaces)):
        failures.append(f"topology: cold media namespaces are not unique: {cold_namespaces}")

    remote_by_pair: dict[tuple[Any, Any], set] = {}
    remote_owner: dict[Any, set] = {}
    for result in analyzed:
        pair = (result.get("reuse_flag"), result.get("rep"))
        remote = result.get("remote_test_dir")
        remote_by_pair.setdefault(pair, set()).add(remote)
        remote_owner.setdefault(remote, set()).add(pair)
    for pair, remotes in remote_by_pair.items():
        if len(remotes) != 1:
            failures.append(
                f"topology: pair reuse_flag={pair[0]} rep={pair[1]} used multiple remote dirs {sorted(map(str, remotes))}"
            )
    for remote, pairs in remote_owner.items():
        if len(pairs) != 1:
            failures.append(
                f"topology: remote namespace {remote!r} reused across pairs {sorted(map(str, pairs))} (cross-pair reuse)"
            )


def check_cache_identity_pairing(analyzed: list[dict[str, Any]], failures: list[str]) -> None:
    """Each cold launch and its paired warm launch (same reuse flag + rep) reuse the
    exact staged media, so they must share one present, non-null source-cache
    identity hash. A mismatch means the warm launch did not actually reuse the
    cold's media; a missing hash means the identity seam never resolved."""
    pairs: dict[tuple[Any, Any], list[dict[str, Any]]] = {}
    for result in analyzed:
        pairs.setdefault((result.get("reuse_flag"), result.get("rep")), []).append(result)
    for (flag, rep), members in pairs.items():
        hashes = set()
        for result in members:
            value = result.get("source_cache_identity_hash")
            tag = f"run {result['index']} ({result['group']})"
            if not isinstance(value, str) or not value.strip() or value == "none":
                failures.append(f"cache identity: {tag} has no source_cache_identity_hash")
            else:
                hashes.add(value)
        if len(hashes) > 1:
            failures.append(
                f"cache identity pairing: reuse_flag={flag} rep={rep} cold/warm disagree "
                f"on source_cache_identity_hash {sorted(hashes)}"
            )


def _median(values: list[float]) -> float | None:
    return percentile(values, 50)


def check_ab_acceptance(analyzed: list[dict[str, Any]], failures: list[str]) -> dict[str, Any]:
    """Explicit A/B acceptance appropriate to the canonical 30m/1000 gate: reuse ON
    must measurably improve the cold end-to-end load and must not regress the warm
    path, the during-load UI stall (heartbeat p95), or the RSS peak."""
    def e2e(group: str) -> list[float]:
        return [r["end_to_end_ms"] for r in analyzed
                if r["group"] == group and _is_number(r["end_to_end_ms"])]

    def hb_p95(prefix: str) -> list[float]:
        return [r["heartbeat"]["p95"] for r in analyzed
                if r["group"].startswith(prefix) and _is_number(r["heartbeat"].get("p95"))]

    def rss(prefix: str) -> list[float]:
        return [r["rss_peak_kb"] for r in analyzed
                if r["group"].startswith(prefix) and _is_number(r["rss_peak_kb"])]

    result: dict[str, Any] = {}
    off_cold, on_cold = _median(e2e("off_cold")), _median(e2e("on_cold"))
    off_warm, on_warm = _median(e2e("off_warm")), _median(e2e("on_warm"))
    off_hb, on_hb = _median(hb_p95("off")), _median(hb_p95("on"))
    off_rss, on_rss = (max(rss("off")) if rss("off") else None), (max(rss("on")) if rss("on") else None)
    result["off_cold_e2e_p50"] = off_cold
    result["on_cold_e2e_p50"] = on_cold
    result["off_warm_e2e_p50"] = off_warm
    result["on_warm_e2e_p50"] = on_warm
    result["off_heartbeat_p95_p50"] = off_hb
    result["on_heartbeat_p95_p50"] = on_hb
    result["off_rss_peak_max_kb"] = off_rss
    result["on_rss_peak_max_kb"] = on_rss

    if off_cold is None or on_cold is None:
        failures.append("a/b acceptance: missing cold end-to-end timing for OFF or ON")
    elif not (on_cold < off_cold):
        failures.append(
            f"a/b acceptance: reuse ON did not improve cold load (on_cold={on_cold} !< off_cold={off_cold})"
        )
    result["cold_improved"] = (off_cold is not None and on_cold is not None and on_cold < off_cold)

    # No warm regression: ON warm must be within 10% + 25ms of OFF warm.
    if off_warm is not None and on_warm is not None:
        warm_ceiling = off_warm * 1.10 + 25.0
        result["warm_ceiling_ms"] = warm_ceiling
        if on_warm > warm_ceiling:
            failures.append(
                f"a/b acceptance: reuse ON regressed the warm load (on_warm={on_warm} > {warm_ceiling:.1f})"
            )

    # No UI regression: ON during-load stall p95 within 5ms of OFF.
    if off_hb is not None and on_hb is not None and on_hb > off_hb + 5.0:
        failures.append(
            f"a/b acceptance: reuse ON regressed UI stall p95 (on={on_hb} > off={off_hb} + 5ms)"
        )

    # No RSS regression: ON peak within 15% + 50MB of OFF peak.
    if off_rss is not None and on_rss is not None:
        rss_ceiling = off_rss * 1.15 + 51200
        result["rss_ceiling_kb"] = rss_ceiling
        if on_rss > rss_ceiling:
            failures.append(
                f"a/b acceptance: reuse ON regressed RSS peak (on={on_rss}kb > {rss_ceiling:.0f}kb)"
            )
    return result


def _find_device_entry(listing_json: Any, device_id: str) -> dict[str, Any] | None:
    """Locate the connected-device record for device_id inside a parsed
    `devicectl list devices --json-output` payload. Match on any identity string field
    (identifier / udid / serial), robust to minor devicectl schema variance."""
    if not isinstance(listing_json, dict):
        return None
    devices = (listing_json.get("result") or {}).get("devices")
    if not isinstance(devices, list):
        return None
    for entry in devices:
        if not isinstance(entry, dict):
            continue
        candidates = [
            entry.get("identifier"),
            (entry.get("hardwareProperties") or {}).get("udid"),
            (entry.get("hardwareProperties") or {}).get("serialNumber"),
            (entry.get("deviceProperties") or {}).get("ecid"),
        ]
        if any(isinstance(c, str) and c == device_id for c in candidates):
            return entry
    return None


def _devicectl_outcome(payload: Any) -> str | None:
    """The structured success marker shared by every `devicectl ... --json-output`
    receipt (jsonVersion 3): info.outcome. A successful operation reports 'success'."""
    if not isinstance(payload, dict):
        return None
    outcome = (payload.get("info") or {}).get("outcome")
    return outcome if isinstance(outcome, str) else None


def _devicectl_device(payload: Any) -> Any:
    """result.deviceIdentifier — the exact device the operation ran against."""
    if not isinstance(payload, dict):
        return None
    return (payload.get("result") or {}).get("deviceIdentifier")


def check_physical_provenance(manifest: dict[str, Any], resolve, failures: list[str]) -> dict[str, Any]:
    """rev18 physical-USB gate. In production the run must carry STRUCTURED devicectl JSON
    receipts bound to the connected device and this run — a plain text echo or a merely
    non-empty file cannot satisfy it:

      * the connected DEVICE_ID confirmed in BOTH the raw text `devicectl list devices`
        capture AND the parsed `--json-output` device record, whose host USB transport
        evidence (connectionProperties.transportType) must be present (fail closed if not);
      * per-launch parsed `device-launch.json` with an integer processIdentifier (PID),
        and — bound to the same run — a host terminate acknowledgement whose PID matches
        the launch PID and whose bundle id is the acceptance bundle;
      * the build launch's parsed installed-app readback (bundle id + exact version) plus
        the raw `device-build.log` / `device-install.log` build/install outcomes.

    The parsed evidence is returned and preserved in the report. In the internal test
    harness there is no USB, so harness_mode=="test" skips this gate and the run is marked
    non-production; a synthetic analysis can therefore never present itself as a production
    acceptance PASS."""
    harness_mode = manifest.get("harness_mode", "production")
    evidence: dict[str, Any] = {"harness_mode": harness_mode, "runs": {}}
    if harness_mode != "production":
        evidence["skipped"] = "non-production harness"
        return evidence

    bundle_id = str(manifest.get("bundle_id") or "com.taption.app")
    evidence["bundle_id"] = bundle_id

    device = manifest.get("device_identity")
    if not isinstance(device, dict) or not device.get("device_id"):
        failures.append("physical provenance: no connected device identity recorded in the manifest")
        return evidence
    device_id = str(device["device_id"])
    evidence["device_id"] = device_id

    # (1) Raw text listing — the device id must appear in the raw capture.
    listing_rel = device.get("listing_log")
    listing = resolve(listing_rel) if listing_rel else None
    if device.get("listing_present") is not True or listing is None or not listing.exists():
        failures.append(
            "physical provenance: the connected device was not confirmed in the raw "
            "`xcrun devicectl list devices` output"
        )
    elif device_id not in listing.read_text(encoding="utf-8", errors="replace"):
        failures.append(
            f"physical provenance: device id {device_id!r} absent from the raw device listing"
        )

    # (2) Structured listing JSON — parse the connected-device record and require host USB
    # transport evidence. Unavailable transport evidence fails closed.
    listing_json_rel = device.get("listing_json")
    listing_json_path = resolve(listing_json_rel) if listing_json_rel else None
    if device.get("listing_json_present") is not True or listing_json_path is None \
            or not listing_json_path.exists():
        failures.append(
            "physical provenance: missing the structured `devicectl list devices "
            "--json-output` capture required to prove host USB transport"
        )
    else:
        try:
            listing_json = json.loads(listing_json_path.read_text(encoding="utf-8", errors="replace"))
        except (OSError, json.JSONDecodeError):
            listing_json = None
            failures.append(
                "physical provenance: the structured device listing JSON could not be parsed"
            )
        entry = _find_device_entry(listing_json, device_id)
        if entry is None:
            failures.append(
                f"physical provenance: device id {device_id!r} absent from the structured "
                "device listing JSON"
            )
        else:
            # rev19: a non-empty transportType string is NOT enough — a network/companion
            # link, a disconnected tunnel or a SIMULATED device could all carry one. The
            # connected acceptance device must be a WIRED, CONNECTED, PHYSICAL device.
            conn = entry.get("connectionProperties") or {}
            hw = entry.get("hardwareProperties") or {}
            transport = conn.get("transportType")
            tunnel = conn.get("tunnelState")
            reality = hw.get("reality")
            evidence["transport_type"] = transport
            evidence["tunnel_state"] = tunnel
            evidence["reality"] = reality
            # Preserve the exact matched structured record so the report retains the
            # provenance evidence rather than a boolean.
            evidence["device_record"] = {
                "identifier": entry.get("identifier"),
                "connectionProperties": conn,
                "hardwareProperties": {
                    k: hw.get(k) for k in ("reality", "udid", "serialNumber", "deviceType")
                    if hw.get(k) is not None
                },
                "deviceProperties": entry.get("deviceProperties"),
            }
            if not isinstance(transport, str) or transport.strip().lower() != "wired":
                failures.append(
                    "physical provenance: connected device transportType="
                    f"{transport!r} is not host USB 'wired'"
                )
            if not isinstance(tunnel, str) or tunnel.strip().lower() != "connected":
                failures.append(
                    "physical provenance: connected device tunnelState="
                    f"{tunnel!r} is not 'connected'"
                )
            if not isinstance(reality, str) or reality.strip().lower() != "physical":
                failures.append(
                    "physical provenance: connected device hardwareProperties.reality="
                    f"{reality!r} is not 'physical' (a simulated device is not a physical "
                    "acceptance)"
                )

    def parsed_json(rel: str) -> Any:
        path = resolve(rel)
        if not path.exists() or path.stat().st_size == 0:
            return None
        try:
            return json.loads(path.read_text(encoding="utf-8", errors="replace"))
        except (OSError, json.JSONDecodeError):
            return None

    def require_raw(rel: str, index: Any) -> None:
        path = resolve(rel)
        if not path.exists() or path.stat().st_size == 0:
            failures.append(
                f"physical provenance (run {index}): missing/empty raw devicectl evidence {rel}"
            )

    runs_by_index = {r.get("index"): r for r in manifest.get("runs", [])}
    for run in manifest.get("runs", []):
        idx = run.get("index")
        run_ev: dict[str, Any] = {}
        # (3) Structured launch receipt: a successful devicectl launch outcome, bound to
        # THIS acceptance device, carrying a positive integer PID.
        launch = parsed_json(f"run-{idx}/device-launch.json")
        launch_pid = None
        if not isinstance(launch, dict):
            failures.append(
                f"physical provenance (run {idx}): missing/unparseable structured "
                "device-launch.json"
            )
        else:
            if _devicectl_outcome(launch) != "success":
                failures.append(
                    f"physical provenance (run {idx}): device-launch.json outcome="
                    f"{_devicectl_outcome(launch)!r} is not a successful devicectl launch"
                )
            launch_device = _devicectl_device(launch)
            if launch_device is not None and str(launch_device) != device_id:
                failures.append(
                    f"physical provenance (run {idx}): device-launch.json ran against device "
                    f"{launch_device!r} != acceptance device {device_id!r}"
                )
            launch_pid = ((launch.get("result") or {}).get("process") or {}).get("processIdentifier")
            if not _is_int(launch_pid) or launch_pid <= 0:
                failures.append(
                    f"physical provenance (run {idx}): device-launch.json has no positive "
                    f"integer processIdentifier (got {launch_pid!r})"
                )
                launch_pid = None
        run_ev["launch_pid"] = launch_pid

        # (4) Terminate receipt bound to the SAME run. The host-authored
        # device-terminate-result.json (folded as host_terminate) is a shell-exit summary; it
        # is NOT proof of a real devicectl termination. rev19 parses the RAW
        # `device-terminate.json` and requires a successful devicectl outcome against THIS
        # device whose terminated processIdentifier matches the launched PID.
        host_terminate = run.get("host_terminate")
        if isinstance(host_terminate, dict):
            term_pid = host_terminate.get("pid")
            run_ev["terminate_pid"] = term_pid
            if host_terminate.get("bundle_id") != bundle_id:
                failures.append(
                    f"physical provenance (run {idx}): terminate bundle "
                    f"{host_terminate.get('bundle_id')!r} != acceptance bundle {bundle_id!r}"
                )
            if launch_pid is not None and _is_int(term_pid) and term_pid != launch_pid:
                failures.append(
                    f"physical provenance (run {idx}): terminate PID {term_pid} does not match "
                    f"the launched PID {launch_pid} (launch/terminate are not the same process)"
                )
        term_raw = parsed_json(f"run-{idx}/device-terminate.json")
        if not isinstance(term_raw, dict):
            failures.append(
                f"physical provenance (run {idx}): missing/unparseable RAW device-terminate.json "
                "(a host-authored device-terminate-result.json is not a devicectl receipt)"
            )
        else:
            if _devicectl_outcome(term_raw) != "success":
                failures.append(
                    f"physical provenance (run {idx}): device-terminate.json outcome="
                    f"{_devicectl_outcome(term_raw)!r} is not a successful devicectl terminate"
                )
            term_device = _devicectl_device(term_raw)
            if term_device is not None and str(term_device) != device_id:
                failures.append(
                    f"physical provenance (run {idx}): device-terminate.json ran against device "
                    f"{term_device!r} != acceptance device {device_id!r}"
                )
            raw_term_pid = ((term_raw.get("result") or {}).get("process") or {}).get("processIdentifier")
            run_ev["terminate_raw_pid"] = raw_term_pid
            if launch_pid is not None and (not _is_int(raw_term_pid) or raw_term_pid != launch_pid):
                failures.append(
                    f"physical provenance (run {idx}): device-terminate.json terminated PID "
                    f"{raw_term_pid!r} does not match the launched PID {launch_pid} "
                    "(launch/terminate are not the same process on this device)"
                )

        # (5) The build launch carries STRUCTURED build + install outcomes plus the parsed
        # installed-app readback. rev19: a non-empty log is not an outcome — the machine-
        # readable xcodebuild receipt must report exit 0 with a BUILD SUCCEEDED marker and no
        # BUILD FAILED text, and the devicectl install must be a parsed successful outcome on
        # THIS device installing THIS bundle.
        if idx == 1:
            # --- Build receipt: xcodebuild exit/status + BUILD SUCCEEDED marker -----------
            require_raw(f"run-{idx}/device-build.log", idx)
            build_receipt = parsed_json(f"run-{idx}/device-build.log.json")
            if not isinstance(build_receipt, dict):
                failures.append(
                    f"physical provenance (run {idx}): missing/unparseable machine-readable "
                    "build receipt device-build.log.json"
                )
            elif build_receipt.get("exit_status") != 0:
                failures.append(
                    f"physical provenance (run {idx}): build receipt exit_status="
                    f"{build_receipt.get('exit_status')!r} is not 0 (the build did not succeed)"
                )
            build_log_path = resolve(f"run-{idx}/device-build.log")
            if build_log_path.exists():
                build_text = build_log_path.read_text(encoding="utf-8", errors="replace")
                if "BUILD FAILED" in build_text or "\nerror:" in build_text or build_text.startswith("error:"):
                    failures.append(
                        f"physical provenance (run {idx}): device-build.log reports a BUILD "
                        "FAILED / error outcome"
                    )
                if "BUILD SUCCEEDED" not in build_text:
                    failures.append(
                        f"physical provenance (run {idx}): device-build.log has no BUILD "
                        "SUCCEEDED marker (a non-empty log is not a successful build)"
                    )
            # --- Install receipt: parsed successful devicectl install outcome -------------
            install = parsed_json(f"run-{idx}/device-install.json")
            if not isinstance(install, dict):
                failures.append(
                    f"physical provenance (run {idx}): missing/unparseable structured "
                    "device-install.json (a non-empty device-install.log is not an install receipt)"
                )
            else:
                if _devicectl_outcome(install) != "success":
                    failures.append(
                        f"physical provenance (run {idx}): device-install.json outcome="
                        f"{_devicectl_outcome(install)!r} is not a successful devicectl install"
                    )
                install_device = _devicectl_device(install)
                if install_device is not None and str(install_device) != device_id:
                    failures.append(
                        f"physical provenance (run {idx}): device-install.json installed on device "
                        f"{install_device!r} != acceptance device {device_id!r}"
                    )
                installed_apps = ((install.get("result") or {}).get("installedApplications"))
                installed_match = None
                if isinstance(installed_apps, list):
                    installed_match = next(
                        (a for a in installed_apps if isinstance(a, dict)
                         and a.get("bundleID") == bundle_id),
                        None,
                    )
                if installed_match is None:
                    failures.append(
                        f"physical provenance (run {idx}): device-install.json does not confirm a "
                        f"successful install of bundle {bundle_id!r}"
                    )
                else:
                    url = installed_match.get("installationURL")
                    run_ev["install_url"] = url
                    if not isinstance(url, str) or not url.strip():
                        failures.append(
                            f"physical provenance (run {idx}): device-install.json carries no "
                            "installationURL path for the installed bundle"
                        )
            # --- Installed-app readback: parsed identity on THIS device -------------------
            installed = parsed_json(f"run-{idx}/device-installed-app.json")
            if isinstance(installed, dict):
                if _devicectl_outcome(installed) != "success":
                    failures.append(
                        f"physical provenance (run {idx}): device-installed-app.json outcome="
                        f"{_devicectl_outcome(installed)!r} is not a successful devicectl readback"
                    )
                readback_device = _devicectl_device(installed)
                if readback_device is not None and str(readback_device) != device_id:
                    failures.append(
                        f"physical provenance (run {idx}): device-installed-app.json read back device "
                        f"{readback_device!r} != acceptance device {device_id!r}"
                    )
            apps = ((installed or {}).get("result") or {}).get("apps") if isinstance(installed, dict) else None
            match = None
            if isinstance(apps, list):
                match = next(
                    (a for a in apps if isinstance(a, dict) and a.get("bundleIdentifier") == bundle_id),
                    None,
                )
            if match is None:
                failures.append(
                    f"physical provenance (run {idx}): device-installed-app.json does not confirm "
                    f"bundle {bundle_id!r} on the connected device"
                )
            else:
                exp_version = manifest.get("expected_app_version")
                exp_build = manifest.get("expected_app_build")
                run_ev["installed_version"] = match.get("version")
                run_ev["installed_build"] = match.get("bundleVersion")
                if exp_version is not None and str(match.get("version")) != str(exp_version):
                    failures.append(
                        f"physical provenance (run {idx}): installed version "
                        f"{match.get('version')!r} != expected {str(exp_version)!r}"
                    )
                if exp_build is not None and str(match.get("bundleVersion")) != str(exp_build):
                    failures.append(
                        f"physical provenance (run {idx}): installed bundleVersion "
                        f"{match.get('bundleVersion')!r} != expected {str(exp_build)!r}"
                    )
        evidence["runs"][idx] = run_ev

    # Every planned run must carry the per-run launch receipt; a missing run index is
    # already flagged as a missing run log, but bind it here too for completeness.
    if not runs_by_index:
        failures.append("physical provenance: manifest carries no runs to prove")
    return evidence


def analyze(manifest: dict[str, Any], base_dir: Path) -> dict[str, Any]:
    failures: list[str] = []
    harness_mode = manifest.get("harness_mode", "production")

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

    # ---- Installed-app readback gate (rev13 gate 3) ------------------------
    # Require the PARSED devicectl identity — bundle id present AND exact version /
    # bundleVersion — not a present-only substring. A stale build of any version can
    # satisfy a grep; it cannot satisfy an exact version/build match.
    readback = manifest.get("installed_app_readback")
    if harness_mode == "production" and not isinstance(readback, dict):
        failures.append(
            "installed-app readback: production acceptance requires an installed_app_readback "
            "record in the manifest (missing/None is not a default production pass)"
        )
    if isinstance(readback, dict):
        if not readback.get("present"):
            failures.append(
                "installed-app readback: the built bundle was not confirmed present on the "
                f"device after install (readback={readback.get('path')})"
            )
        parsed = readback.get("parsed")
        if not isinstance(parsed, dict):
            failures.append(
                "installed-app readback: no parsed devicectl identity "
                f"(parsed_path={readback.get('parsed_path')})"
            )
        else:
            if parsed.get("matched") is not True:
                failures.append(
                    f"installed-app readback: parsed identity did not match ({parsed.get('failures')})"
                )
            expected_version = manifest.get("expected_app_version")
            expected_build = manifest.get("expected_app_build")
            if expected_version is not None and str(parsed.get("version")) != str(expected_version):
                failures.append(
                    f"installed-app readback: installed version={parsed.get('version')!r} "
                    f"!= expected {str(expected_version)!r}"
                )
            if expected_build is not None and str(parsed.get("bundle_version")) != str(expected_build):
                failures.append(
                    f"installed-app readback: installed bundleVersion={parsed.get('bundle_version')!r} "
                    f"!= expected {str(expected_build)!r}"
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
        check_unique_identities(analyzed, failures)
        check_cache_identity_pairing(analyzed, failures)
        check_topology(analyzed, failures)

    # ---- Physical-USB provenance gate (rev17/rev18) ------------------------
    physical_provenance = check_physical_provenance(manifest, resolve, failures)

    # ---- A/B acceptance (ON improvement + no UI/RSS regression) ------------
    ab_acceptance = check_ab_acceptance(analyzed, failures)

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

    # rev18 SINGLE SUCCESS DEFINITION: the ONLY headline pass — and the ONLY exit-0 — is a
    # current-session physical-device acceptance. `production_acceptance` is that definition;
    # `pass` is made identical to it, so a synthetic/test-harness run (harness_mode="test"),
    # or any production run with failures, has pass=false and a nonzero exit. `shape_ok`
    # separately reports whether the pipeline-shape gates held, so the synthetic test driver
    # can still assert the pipeline is well-formed without ever manufacturing a production
    # PASS.
    production_acceptance = harness_mode == "production" and not failures
    return {
        "pass": production_acceptance,
        "shape_ok": not failures,
        "harness_mode": harness_mode,
        "production_acceptance": production_acceptance,
        "failures": failures,
        "physical_provenance": physical_provenance,
        "fixture": fixture,
        "expected_duration_seconds": manifest.get("expected_duration_seconds"),
        "expected_video_timeline_duration_seconds": manifest.get(
            "expected_video_timeline_duration_seconds"
        ),
        "expected_container_duration_seconds": manifest.get(
            "expected_container_duration_seconds"
        ),
        "aborted_after_index": manifest.get("aborted_after_index"),
        "abort_reason": manifest.get("abort_reason"),
        "expected_source_fps": manifest.get("expected_source_fps"),
        "installed_app_readback": manifest.get("installed_app_readback"),
        "ab_acceptance": ab_acceptance,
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
