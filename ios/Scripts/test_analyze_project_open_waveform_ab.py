#!/usr/bin/env python3
"""Locks the project-open waveform A/B analyzer's fail-closed gates (PR19 rev12).

Covers the happy 12-run pass plus every contradiction the analyzer must catch
before any reuse-default promotion. rev12 replaces the rev11 happy-path identity
hashes "x"/"y" with canonical-bound values and adds the adversarial cases Dex's
static probe exposed: an in-app identity bound to the WRONG device media, a
completion row with status=failed, a reproduced all-launches-nonzero-exit second
run, a launch that exited nonzero, a reuse-flag disagreement, a broken cold/warm
cache-identity pair, an incomplete decode, a marker-only lifecycle whose
postcondition never held, a missing correlated second terminal, an A/B with no ON
improvement, and a missing installed-app readback. Null is not proof.
"""
from __future__ import annotations

import hashlib
import json
from pathlib import Path
import subprocess
import tempfile
import unittest


REPO_ROOT = Path(__file__).resolve().parents[2]
ANALYZER = REPO_ROOT / "ios/Scripts/analyze_project_open_waveform_ab.py"

# Video-timeline duration (AVURLAsset.duration) — the acceptance gate value.
CANONICAL_VIDEO_TIMELINE_DURATION = 1800.003
# Container/audio duration — separate evidence only.
CANONICAL_CONTAINER_DURATION = 1800.021333
# Backward-compatible alias: the acceptance gate is the video-timeline duration.
CANONICAL_DURATION = CANONICAL_VIDEO_TIMELINE_DURATION
CANONICAL_FPS = "60000/1001"
RUN_STAMP = "teststamp"
APP_VERSION = "01.03.91"
APP_BUILD = "423"
COMMIT_SHA = "c2e75c1"
BUNDLE_ID = "com.taption.app"
# OFF is deliberately slower than ON so the A/B improvement gate is satisfied by a
# well-formed run and fails when ON does not actually help.
OFF_E2E_MS = 1400
ON_E2E_MS = 900


def sha256_bytes(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


def make_srt(cue_count: int) -> bytes:
    blocks = []
    for i in range(1, cue_count + 1):
        blocks.append(f"{i}\n00:00:0{i%10},000 --> 00:00:0{(i+1)%10},000\ncue {i}\n")
    return ("\n".join(blocks) + "\n").encode("utf-8")


def decode_count_event(reuse_flag: str, cold: bool, *,
                       composition_override: int | None = None,
                       cache_identity: str = "deadbeef",
                       e2e_ms: int | None = None,
                       generation: int = 1,
                       request_id: str = "req-1") -> dict:
    on = reuse_flag == "1"
    comp = 0 if on else (1 if cold else 0)
    if composition_override is not None:
        comp = composition_override
    src = 1 if (on or cold) else 0
    return {
        "event": "nle_waveform_decode_counts",
        "reason": "waveform_visible",
        # Exact production-request identity the analyzer correlates to the terminal.
        "load_generation": generation,
        "waveform_request_id": request_id,
        "reuse_enabled": on,
        "reuse_flag_raw": reuse_flag,
        "reuse_flag_source": "environment",
        "reuse_source_applicable": True,
        "reuse_outcome": "reused" if on else "disabled",
        "reuse_cache_source": "nle_source_reuse" if on else "extracted",
        "source_cache_key_present": True,
        "source_cache_key_length": 42,
        "source_cache_identity_hash": cache_identity,
        "source_decode_started": src,
        "source_decode_completed": src,
        "composition_decode_started": comp,
        "composition_decode_completed": comp,
        "other_decode_started": 0,
        "other_decode_completed": 0,
        "clip_count": 3,
        "subtitle_count": 1000,
        "waveform_point_count": 172800,
        "waveform_points_per_second": 96.0,
        "source_wait_ms": 12,
        "synthesis_ms": 8,
        "end_to_end_ms": (ON_E2E_MS if on else OFF_E2E_MS) if e2e_ms is None else e2e_ms,
        "status": "emitted",
    }


def full_run_events(reuse_flag: str, cold: bool, index: int, *,
                    run_id: str, session_id: str,
                    media_sha: str, subtitle_sha: str,
                    app_version: str = APP_VERSION, app_build: str = APP_BUILD,
                    commit_sha: str = COMMIT_SHA,
                    reuse_flag_requested: str | None = None,
                    lifecycle: bool = False,
                    fps_numerator: int = 60000, fps_denominator: int = 1001,
                    duration: float = CANONICAL_DURATION,
                    audio_track_duration: float = CANONICAL_CONTAINER_DURATION,
                    cue_count: int = 1000,
                    composition_override: int | None = None,
                    cache_identity: str = "deadbeef",
                    e2e_ms: int | None = None,
                    heartbeat_p95: float = 16.0,
                    rss_peak_kb: int | None = 512000,
                    completion_status: str | None = None,
                    completion_failure_count: int = 0,
                    close_clip_count: int = 0,
                    switch_visible: bool = True,
                    switch_clip_count: int = 3,
                    terminate_player_present: bool = False,
                    second_terminal: bool = True,
                    terminal_status: str = "ok",
                    terminal_peak_count: int = 172800,
                    terminal_state: str = "loaded 172800 peaks 5 cache levels",
                    terminal_cache_source: str = "extracted",
                    initial_request_id: str | None = None,
                    switch_terminal_generation: int = 2,
                    switch_terminal_request_id: str | None = None,
                    switch_decode_generation: int = 2,
                    switch_decode_request_id: str | None = None,
                    switch_production_terminal_reached: bool = True,
                    identity_overrides: dict | None = None,
                    identity_drop: set[str] | None = None,
                    drop: set[str] | None = None,
                    lifecycle_events: list[str] | None = None,
                    extra_events: list[dict] | None = None) -> list[dict]:
    drop = drop or set()
    events: list[dict] = []
    # Exact production-request identities: the initial open (generation 1) and the
    # lifecycle switch (generation 2) each carry a distinct request id shared by their
    # terminal AND their decode-counts row.
    rid1 = initial_request_id if initial_request_id is not None else f"req-{run_id}-1"
    rid2 = switch_terminal_request_id if switch_terminal_request_id is not None else f"req-{run_id}-2"
    switch_dec_rid = switch_decode_request_id if switch_decode_request_id is not None else rid2

    def add(name: str, event: dict) -> None:
        if name not in drop:
            events.append(event)

    add("decode", decode_count_event(reuse_flag, cold,
                                      composition_override=composition_override,
                                      cache_identity=cache_identity, e2e_ms=e2e_ms,
                                      generation=1, request_id=rid1))
    identity_event = {
        "event": "project_open_waveform_ab_identity",
        "run_id": run_id, "session_id": session_id,
        "host_run_index": str(index),
        "app_version": app_version, "app_build": app_build, "commit_sha": commit_sha,
        "reuse_flag_requested": reuse_flag if reuse_flag_requested is None else reuse_flag_requested,
        "media_sha256": media_sha, "subtitle_sha256": subtitle_sha,
        "subtitle_cue_count": cue_count,
        "measured_duration_seconds": duration,
        "measured_video_timeline_duration_seconds": duration,
        "expected_video_timeline_duration_seconds": CANONICAL_VIDEO_TIMELINE_DURATION,
        "measured_video_track_duration_seconds": 1800.0023,
        "measured_audio_track_duration_seconds": audio_track_duration,
        "expected_container_duration_seconds": CANONICAL_CONTAINER_DURATION,
        "measured_nominal_fps": f"{fps_numerator}/{fps_denominator}",
        "measured_nominal_fps_numerator": fps_numerator,
        "measured_nominal_fps_denominator": fps_denominator,
        "clip_count": 3,
    }
    if identity_overrides:
        identity_event.update(identity_overrides)
    for key in (identity_drop or set()):
        identity_event.pop(key, None)
    add("identity", identity_event)
    add("player_ready", {"event": "project_open_player_ready", "wall_ms": 420.0, "run_id": run_id})
    add("waveform_visible", {"event": "project_open_waveform_visible", "wall_ms": 1400.0, "run_id": run_id})
    add("terminal", {"event": "waveform_loaded", "peak_count": terminal_peak_count,
                     "load_generation": 1, "load_request_id": rid1,
                     "run_id": run_id, "status": terminal_status,
                     "waveform_state": terminal_state, "cache_source": terminal_cache_source})
    stall = {"event": "ui_heartbeat_stall_summary", "phase": "during_load",
             "sample_count": 12, "p50_ms": 8.0, "p95_ms": heartbeat_p95, "max_ms": 20.0,
             "run_id": run_id}
    if "rss" not in drop and rss_peak_kb is not None:
        stall["rss_peak_kb"] = rss_peak_kb
    add("heartbeat", stall)
    add("covariate", {"event": "resource_covariate",
                      "thermal_state": "nominal", "memory_pressure": "normal", "run_id": run_id})
    if lifecycle:
        for name in (lifecycle_events if lifecycle_events is not None
                     else ["project_closed", "project_switched", "second_terminal",
                           "switch_decode", "app_will_terminate"]):
            if name == "project_closed":
                events.append({"event": "project_closed", "run_id": run_id,
                               "clip_count_after_close": close_clip_count,
                               "player_present_after_close": False,
                               "status": "ok" if close_clip_count == 0 else "failed"})
            elif name == "project_switched":
                switch_ok = (switch_visible and switch_clip_count > 0
                             and switch_production_terminal_reached
                             and switch_terminal_generation == switch_decode_generation
                             and rid2 == switch_dec_rid)
                events.append({"event": "project_switched", "run_id": run_id,
                               "clip_count_after_switch": switch_clip_count,
                               "switch_waveform_visible": switch_visible,
                               "switch_generation_advanced": True,
                               "switch_production_terminal_reached": switch_production_terminal_reached,
                               "switch_terminal_generation": switch_terminal_generation,
                               "switch_terminal_request_id": rid2,
                               "switch_decode_generation": switch_decode_generation,
                               "switch_decode_request_id": switch_dec_rid,
                               "status": "ok" if switch_ok else "failed"})
            elif name == "second_terminal":
                if second_terminal:
                    events.append({"event": "waveform_loaded", "peak_count": terminal_peak_count,
                                   "load_generation": switch_terminal_generation,
                                   "load_request_id": rid2,
                                   "run_id": run_id, "status": terminal_status,
                                   "waveform_state": terminal_state, "cache_source": terminal_cache_source})
            elif name == "switch_decode":
                events.append(decode_count_event(reuse_flag, cold,
                                                 composition_override=composition_override,
                                                 cache_identity=cache_identity, e2e_ms=e2e_ms,
                                                 generation=switch_decode_generation,
                                                 request_id=switch_dec_rid))
            elif name == "app_will_terminate":
                events.append({"event": "app_will_terminate", "run_id": run_id,
                               "player_present_after_terminate": terminate_player_present,
                               "clip_count_after_terminate": 0,
                               "status": "ok" if not terminate_player_present else "failed"})
            else:
                events.append({"event": name, "run_id": run_id})
    if extra_events:
        events.extend(extra_events)
    if "completion" not in drop:
        events.append({"event": "beta_device_test_completed",
                       "status": completion_status or "ok",
                       "failure_count": completion_failure_count,
                       "run_id": run_id, "session_id": session_id})
    return events


def write_events(path: Path, events: list[dict]) -> None:
    with path.open("w", encoding="utf-8") as handle:
        for event in events:
            handle.write(json.dumps(event) + "\n")


DEVICE_ID = "00008112-000A1B2C3D4E5F"
TRANSPORT_TYPE = "wired"
TUNNEL_STATE = "connected"
REALITY = "physical"


def _devicectl_receipt(command_type: str, device_id: str, outcome: str, result: dict) -> dict:
    """A devicectl `--json-output` receipt (jsonVersion 3): the structured success marker is
    info.outcome and the exact device is result.deviceIdentifier."""
    return {
        "info": {"outcome": outcome, "commandType": command_type, "jsonVersion": 3},
        "result": {"deviceIdentifier": device_id, **result},
    }


def write_production_receipts(tmp: Path, runs: list[dict], *, device_id: str = DEVICE_ID,
                              bundle_id: str = BUNDLE_ID,
                              version: str = APP_VERSION, build: str = APP_BUILD,
                              transport_type: str | None = TRANSPORT_TYPE,
                              tunnel_state: str | None = TUNNEL_STATE,
                              reality: str | None = REALITY,
                              omit_launch_for: set[int] | None = None,
                              launch_pid_override: dict[int, int] | None = None,
                              omit_build_log: bool = False,
                              build_marker: str = "** BUILD SUCCEEDED **",
                              build_exit_status: int = 0,
                              omit_build_receipt: bool = False,
                              launch_outcome: str = "success",
                              terminate_outcome: str = "success",
                              install_outcome: str = "success",
                              readback_outcome: str = "success",
                              omit_terminate_json_for: set[int] | None = None,
                              omit_install_json: bool = False,
                              receipt_device_id: str | None = None,
                              install_bundle_id: str | None = None,
                              install_url: str | None = "file:///private/var/containers/Bundle/Application/AAAA/Taption.app/",
                              installed_bundle_id: str | None = None,
                              installed_version: str | None = None,
                              device_in_listing: bool = True,
                              device_in_listing_json: bool = True) -> tuple[str, str]:
    """Write the STRUCTURED devicectl JSON receipts the rev19 production provenance gate
    parses. The device listing JSON must prove a WIRED / CONNECTED / PHYSICAL device; every
    launch/terminate/install/readback receipt must carry a successful devicectl outcome bound
    to THIS device; the build launch carries a machine-readable build receipt (exit 0 + BUILD
    SUCCEEDED marker) and a structured install receipt. `receipt_device_id` lets a negative
    test emit a receipt whose device does not match the acceptance device. Returns
    (listing_log, listing_json)."""
    omit_launch_for = omit_launch_for or set()
    omit_terminate_json_for = omit_terminate_json_for or set()
    launch_pid_override = launch_pid_override or {}
    rdev = receipt_device_id or device_id
    listing_log = "device-listing.log"
    listing_json = "device-listing.json"
    (tmp / listing_log).write_text(
        (f"Devices:\n{device_id}  Taption iPad  connected\n" if device_in_listing
         else "Devices:\n(none)\n"),
        encoding="utf-8",
    )
    conn: dict = {}
    if transport_type is not None:
        conn["transportType"] = transport_type
    if tunnel_state is not None:
        conn["tunnelState"] = tunnel_state
    hardware: dict = {"udid": device_id}
    if reality is not None:
        hardware["reality"] = reality
    devices = []
    if device_in_listing_json:
        devices.append({
            "identifier": device_id,
            "connectionProperties": conn,
            "deviceProperties": {"name": "Taption iPad"},
            "hardwareProperties": hardware,
        })
    (tmp / listing_json).write_text(json.dumps({"result": {"devices": devices}}), encoding="utf-8")
    for run in runs:
        idx = run["index"]
        rundir = tmp / f"run-{idx}"
        rundir.mkdir(parents=True, exist_ok=True)
        pid = launch_pid_override.get(idx, run.get("host_terminate", {}).get("pid", 1000 + idx))
        if idx not in omit_launch_for:
            (rundir / "device-launch.json").write_text(
                json.dumps(_devicectl_receipt(
                    "devicectl.device.process.launch", rdev, launch_outcome,
                    {"process": {"processIdentifier": pid}})),
                encoding="utf-8",
            )
        if idx not in omit_terminate_json_for:
            (rundir / "device-terminate.json").write_text(
                json.dumps(_devicectl_receipt(
                    "devicectl.device.process.terminate", rdev, terminate_outcome,
                    {"process": {"processIdentifier": pid},
                     "signal": {"name": "SIGTERM", "value": 15}})),
                encoding="utf-8",
            )
        if idx == 1:
            if not omit_build_log:
                (rundir / "device-build.log").write_text(f"{build_marker}\n", encoding="utf-8")
            if not omit_build_receipt:
                (rundir / "device-build.log.json").write_text(
                    json.dumps({"tool": "xcodebuild", "exit_status": build_exit_status}),
                    encoding="utf-8",
                )
            (rundir / "device-install.log").write_text("Installed com.taption.app\n", encoding="utf-8")
            if not omit_install_json:
                (rundir / "device-install.json").write_text(
                    json.dumps(_devicectl_receipt(
                        "devicectl.device.install.app", rdev, install_outcome,
                        {"installedApplications": [{
                            "bundleID": install_bundle_id or bundle_id,
                            "installationURL": install_url,
                        }]})),
                    encoding="utf-8",
                )
            (rundir / "device-installed-app.json").write_text(
                json.dumps(_devicectl_receipt(
                    "devicectl.device.info.apps", rdev, readback_outcome,
                    {"apps": [{
                        "bundleIdentifier": installed_bundle_id or bundle_id,
                        "version": installed_version or version,
                        "bundleVersion": build,
                    }]})),
                encoding="utf-8",
            )
    return listing_log, listing_json


def build_manifest(tmp: Path, *, media_bytes: bytes, srt_bytes: bytes,
                   expected_media_sha: str, expected_srt_sha: str,
                   expected_cue_count: int, run_mutator=None, mutate=None,
                   readback_present: bool = True,
                   readback_matched: bool = True,
                   readback_version: str = APP_VERSION,
                   readback_build: str = APP_BUILD,
                   production: bool = False,
                   receipts=None) -> Path:
    media = tmp / "canonical.mp4"
    srt = tmp / "canonical.srt"
    media.write_bytes(media_bytes)
    srt.write_bytes(srt_bytes)
    media_sha = sha256_bytes(media_bytes)
    srt_sha = sha256_bytes(srt_bytes)

    runs = []
    index = 0
    for reuse_flag in ("0", "1"):
        for rep in (1, 2, 3):
            for cold in (True, False):
                index += 1
                group = ("off" if reuse_flag == "0" else "on") + ("_cold" if cold else "_warm")
                designated = index == 12
                log = tmp / f"run-{index}.jsonl"
                run_id = f"reuse-{RUN_STAMP}-{index}"
                session_id = f"S-{RUN_STAMP}-{index}"
                kwargs: dict = {}
                if run_mutator:
                    kwargs = run_mutator(index, reuse_flag, cold) or {}
                launch_exit_status = kwargs.pop("launch_exit_status", 0)
                manifest_run_id = kwargs.pop("manifest_run_id", run_id)
                run_lifecycle = kwargs.pop("lifecycle", designated)
                remote_test_dir = f"remote/reuse-{RUN_STAMP}-ns-reuse{reuse_flag}-rep{rep}"
                # Actual host-side outcomes (rev13 gates 5/7): well-formed defaults,
                # overridable per run for the adversarial cases.
                host_terminate = kwargs.pop("host_terminate", {
                    "status": "terminated", "pid": 1000 + index,
                    "acknowledged": True, "required": True, "bundle_id": BUNDLE_ID,
                })
                actual_execution = kwargs.pop("actual_execution", {
                    "built": index == 1, "installed": index == 1,
                    "staged_media": cold, "skip_build": index != 1,
                    "skip_media_copy": not cold, "remote_test_dir": remote_test_dir,
                })
                events = full_run_events(reuse_flag, cold, index,
                                         run_id=kwargs.pop("run_id", run_id),
                                         session_id=kwargs.pop("session_id", session_id),
                                         media_sha=kwargs.pop("media_sha", media_sha),
                                         subtitle_sha=kwargs.pop("subtitle_sha", srt_sha),
                                         lifecycle=run_lifecycle, **kwargs)
                write_events(log, events)
                runs.append({
                    "index": index, "group": group, "reuse_flag": reuse_flag,
                    "rep": rep, "cold": cold, "lifecycle_assert": designated,
                    "log": log.name,
                    "expected_run_id": manifest_run_id,
                    "launch_exit_status": launch_exit_status,
                    "remote_test_dir": remote_test_dir,
                    "media_namespace": f"ns-reuse{reuse_flag}-rep{rep}",
                    "skip_build": index != 1,
                    "skip_media_copy": not cold,
                    "remote_namespace_precheck": "absent" if cold else "reuse_paired_cold",
                    "host_terminate": host_terminate,
                    "actual_execution": actual_execution,
                })

    manifest = {
        "media_path": media.name,
        "subtitle_path": srt.name,
        "expected_media_sha256": expected_media_sha,
        "expected_subtitle_sha256": expected_srt_sha,
        "expected_subtitle_count": expected_cue_count,
        "expected_duration_seconds": CANONICAL_VIDEO_TIMELINE_DURATION,
        "expected_video_timeline_duration_seconds": CANONICAL_VIDEO_TIMELINE_DURATION,
        "expected_container_duration_seconds": CANONICAL_CONTAINER_DURATION,
        "expected_source_fps": CANONICAL_FPS,
        "expected_app_version": APP_VERSION,
        "expected_app_build": APP_BUILD,
        "expected_commit_sha": COMMIT_SHA,
        "host_run_stamp": RUN_STAMP,
        # These analyzer tests drive synthetic proof logs, not a connected device, so the
        # manifest is a test-harness run: the rev17 physical-USB provenance gate is skipped
        # and the run is (correctly) non-production. Production-mode provenance is covered
        # by the dedicated test below.
        "harness_mode": "test",
        "bundle_id": BUNDLE_ID,
        "installed_app_readback": {
            "path": str(tmp / "device-installed-app.json"),
            "parsed_path": str(tmp / "device-installed-app-parsed.json"),
            "present": readback_present,
            "parsed": {
                "bundle_id": BUNDLE_ID,
                "version": readback_version,
                "bundle_version": readback_build,
                "matched": readback_matched,
            },
            "version": readback_version,
            "bundle_version": readback_build,
            "matched": readback_matched,
        },
        "runs": runs,
    }
    if production:
        listing_log, listing_json = write_production_receipts(
            tmp, runs, **(receipts or {}))
        manifest["harness_mode"] = "production"
        manifest["device_identity"] = {
            "device_id": (receipts or {}).get("device_id", DEVICE_ID),
            "listing_log": listing_log,
            "listing_present": (receipts or {}).get("device_in_listing", True),
            "listing_json": listing_json,
            "listing_json_present": True,
        }
    if mutate:
        mutate(manifest, tmp)
    path = tmp / "manifest.json"
    path.write_text(json.dumps(manifest), encoding="utf-8")
    return path


def run_analyzer(manifest: Path) -> subprocess.CompletedProcess:
    return subprocess.run(
        ["python3", str(ANALYZER), "--manifest", str(manifest)],
        check=False, text=True, capture_output=True,
    )


class ProjectOpenWaveformABAnalyzerTests(unittest.TestCase):
    def _base(self, tmp: Path, **overrides) -> Path:
        media_bytes = b"canonical-mp4-bytes"
        srt_bytes = make_srt(1000)
        kwargs = dict(
            media_bytes=media_bytes, srt_bytes=srt_bytes,
            expected_media_sha=sha256_bytes(media_bytes),
            expected_srt_sha=sha256_bytes(srt_bytes),
            expected_cue_count=1000,
        )
        kwargs.update(overrides)
        return build_manifest(tmp, **kwargs)

    def test_happy_path_shape_ok_but_not_production_acceptance(self) -> None:
        # rev18: a well-formed SYNTHETIC (harness_mode="test") run has shape_ok=true but is
        # NEVER a production acceptance — pass=false and a nonzero exit. The single success
        # (physical acceptance) is covered by the production-mode tests below.
        with tempfile.TemporaryDirectory() as d:
            manifest = self._base(Path(d))
            result = run_analyzer(manifest)
            self.assertEqual(result.returncode, 1, result.stderr + result.stdout)
            report = json.loads(result.stdout)
            self.assertTrue(report["shape_ok"], report["failures"])
            self.assertFalse(report["pass"])
            self.assertFalse(report["production_acceptance"])
            self.assertEqual(report["harness_mode"], "test")
            self.assertEqual(len(report["runs"]), 12)
            self.assertEqual(report["groups"]["on_cold"]["composition_decode_completed_total"], 0)
            self.assertEqual(report["groups"]["on_warm"]["composition_decode_completed_total"], 0)
            self.assertGreaterEqual(
                report["groups"]["off_cold"]["composition_decode_completed_total"], 3
            )
            self.assertTrue(report["ab_acceptance"]["cold_improved"])

    def _production(self, tmp: Path, *, receipts=None, **overrides) -> Path:
        return self._base(tmp, production=True, receipts=receipts, **overrides)

    def test_production_happy_path_is_acceptance(self) -> None:
        # rev18 single success: a production run carrying full STRUCTURED devicectl evidence
        # (device listing JSON with USB transport, per-run launch PID matching terminate PID,
        # build/install logs + parsed installed-app readback) is the ONLY thing that passes.
        with tempfile.TemporaryDirectory() as d:
            manifest = self._production(Path(d))
            result = run_analyzer(manifest)
            self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
            report = json.loads(result.stdout)
            self.assertTrue(report["pass"], report["failures"])
            self.assertTrue(report["production_acceptance"])
            self.assertEqual(report["harness_mode"], "production")
            self.assertEqual(report["physical_provenance"]["transport_type"], TRANSPORT_TYPE)
            self.assertEqual(report["physical_provenance"]["runs"]["1"]["installed_build"], APP_BUILD)

    def test_production_missing_launch_pid_fails_closed(self) -> None:
        with tempfile.TemporaryDirectory() as d:
            manifest = self._production(Path(d), receipts={"omit_launch_for": {5}})
            result = run_analyzer(manifest)
            self.assertEqual(result.returncode, 1, result.stdout)
            report = json.loads(result.stdout)
            self.assertFalse(report["production_acceptance"])
            self.assertTrue(any("device-launch.json" in f for f in report["failures"]), report["failures"])

    def test_production_missing_transport_evidence_fails_closed(self) -> None:
        # No connectionProperties.transportType → not provably wired → fails closed.
        with tempfile.TemporaryDirectory() as d:
            manifest = self._production(Path(d), receipts={"transport_type": None})
            result = run_analyzer(manifest)
            self.assertEqual(result.returncode, 1, result.stdout)
            report = json.loads(result.stdout)
            self.assertFalse(report["production_acceptance"])
            self.assertTrue(any("transportType" in f and "wired" in f for f in report["failures"]),
                            report["failures"])

    def test_production_network_transport_fails_closed(self) -> None:
        # rev19: a network/localNetwork link is not host USB — pass must be false.
        with tempfile.TemporaryDirectory() as d:
            manifest = self._production(Path(d), receipts={"transport_type": "localNetwork"})
            result = run_analyzer(manifest)
            self.assertEqual(result.returncode, 1, result.stdout)
            report = json.loads(result.stdout)
            self.assertFalse(report["pass"])
            self.assertFalse(report["production_acceptance"])
            self.assertTrue(any("transportType" in f and "wired" in f for f in report["failures"]),
                            report["failures"])

    def test_production_disconnected_tunnel_fails_closed(self) -> None:
        # rev19: a disconnected tunnel is not a connected device — pass must be false.
        with tempfile.TemporaryDirectory() as d:
            manifest = self._production(Path(d), receipts={"tunnel_state": "disconnected"})
            result = run_analyzer(manifest)
            self.assertEqual(result.returncode, 1, result.stdout)
            report = json.loads(result.stdout)
            self.assertFalse(report["pass"])
            self.assertFalse(report["production_acceptance"])
            self.assertTrue(any("tunnelState" in f and "connected" in f for f in report["failures"]),
                            report["failures"])

    def test_production_simulated_reality_fails_closed(self) -> None:
        # rev19: a simulated device is never a physical acceptance — pass must be false.
        with tempfile.TemporaryDirectory() as d:
            manifest = self._production(Path(d), receipts={"reality": "simulator"})
            result = run_analyzer(manifest)
            self.assertEqual(result.returncode, 1, result.stdout)
            report = json.loads(result.stdout)
            self.assertFalse(report["pass"])
            self.assertFalse(report["production_acceptance"])
            self.assertTrue(any("reality" in f and "physical" in f for f in report["failures"]),
                            report["failures"])

    def test_production_preserves_matched_device_record(self) -> None:
        # rev19: the exact matched structured device record is retained in the report.
        with tempfile.TemporaryDirectory() as d:
            manifest = self._production(Path(d))
            result = run_analyzer(manifest)
            self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
            report = json.loads(result.stdout)
            record = report["physical_provenance"]["device_record"]
            self.assertEqual(record["identifier"], DEVICE_ID)
            self.assertEqual(record["connectionProperties"]["transportType"], TRANSPORT_TYPE)
            self.assertEqual(record["connectionProperties"]["tunnelState"], TUNNEL_STATE)
            self.assertEqual(record["hardwareProperties"]["reality"], REALITY)

    def test_production_build_receipt_nonzero_exit_fails_closed(self) -> None:
        # rev19 assertion 2: a machine-readable build receipt with a nonzero exit is not a
        # successful build, even if the text log looks fine.
        with tempfile.TemporaryDirectory() as d:
            manifest = self._production(Path(d), receipts={"build_exit_status": 65})
            result = run_analyzer(manifest)
            self.assertEqual(result.returncode, 1, result.stdout)
            report = json.loads(result.stdout)
            self.assertFalse(report["production_acceptance"])
            self.assertTrue(any("exit_status" in f for f in report["failures"]), report["failures"])

    def test_production_build_failed_text_fails_closed(self) -> None:
        # rev19 assertion 2: a BUILD FAILED text log must not pass just because it is non-empty.
        with tempfile.TemporaryDirectory() as d:
            manifest = self._production(
                Path(d), receipts={"build_marker": "** BUILD FAILED **\nerror: compile failed"})
            result = run_analyzer(manifest)
            self.assertEqual(result.returncode, 1, result.stdout)
            report = json.loads(result.stdout)
            self.assertFalse(report["production_acceptance"])
            self.assertTrue(any("BUILD" in f for f in report["failures"]), report["failures"])

    def test_production_missing_build_receipt_fails_closed(self) -> None:
        with tempfile.TemporaryDirectory() as d:
            manifest = self._production(Path(d), receipts={"omit_build_receipt": True})
            result = run_analyzer(manifest)
            self.assertEqual(result.returncode, 1, result.stdout)
            report = json.loads(result.stdout)
            self.assertTrue(any("build receipt device-build.log.json" in f for f in report["failures"]),
                            report["failures"])

    def test_production_missing_install_json_fails_closed(self) -> None:
        # rev19 assertion 2: a non-empty device-install.log is not an install receipt.
        with tempfile.TemporaryDirectory() as d:
            manifest = self._production(Path(d), receipts={"omit_install_json": True})
            result = run_analyzer(manifest)
            self.assertEqual(result.returncode, 1, result.stdout)
            report = json.loads(result.stdout)
            self.assertTrue(any("structured device-install.json" in f for f in report["failures"]),
                            report["failures"])

    def test_production_install_outcome_failure_fails_closed(self) -> None:
        with tempfile.TemporaryDirectory() as d:
            manifest = self._production(Path(d), receipts={"install_outcome": "failure"})
            result = run_analyzer(manifest)
            self.assertEqual(result.returncode, 1, result.stdout)
            report = json.loads(result.stdout)
            self.assertTrue(any("device-install.json outcome" in f for f in report["failures"]),
                            report["failures"])

    def test_production_install_wrong_bundle_fails_closed(self) -> None:
        with tempfile.TemporaryDirectory() as d:
            manifest = self._production(Path(d), receipts={"install_bundle_id": "com.evil.app"})
            result = run_analyzer(manifest)
            self.assertEqual(result.returncode, 1, result.stdout)
            report = json.loads(result.stdout)
            self.assertTrue(any("does not confirm a successful install" in f
                                for f in report["failures"]), report["failures"])

    def test_production_install_missing_url_fails_closed(self) -> None:
        with tempfile.TemporaryDirectory() as d:
            manifest = self._production(Path(d), receipts={"install_url": None})
            result = run_analyzer(manifest)
            self.assertEqual(result.returncode, 1, result.stdout)
            report = json.loads(result.stdout)
            self.assertTrue(any("no installationURL" in f for f in report["failures"]),
                            report["failures"])

    def test_production_launch_outcome_failure_fails_closed(self) -> None:
        with tempfile.TemporaryDirectory() as d:
            manifest = self._production(Path(d), receipts={"launch_outcome": "failure"})
            result = run_analyzer(manifest)
            self.assertEqual(result.returncode, 1, result.stdout)
            report = json.loads(result.stdout)
            self.assertTrue(any("device-launch.json outcome" in f for f in report["failures"]),
                            report["failures"])

    def test_production_terminate_json_missing_fails_closed(self) -> None:
        # rev19 assertion 2: a host-authored device-terminate-result.json is not a devicectl
        # receipt; the RAW device-terminate.json must be present and successful.
        with tempfile.TemporaryDirectory() as d:
            manifest = self._production(Path(d), receipts={"omit_terminate_json_for": {4}})
            result = run_analyzer(manifest)
            self.assertEqual(result.returncode, 1, result.stdout)
            report = json.loads(result.stdout)
            self.assertTrue(any("RAW device-terminate.json" in f for f in report["failures"]),
                            report["failures"])

    def test_production_terminate_outcome_failure_fails_closed(self) -> None:
        with tempfile.TemporaryDirectory() as d:
            manifest = self._production(Path(d), receipts={"terminate_outcome": "failure"})
            result = run_analyzer(manifest)
            self.assertEqual(result.returncode, 1, result.stdout)
            report = json.loads(result.stdout)
            self.assertTrue(any("device-terminate.json outcome" in f for f in report["failures"]),
                            report["failures"])

    def test_production_receipt_device_mismatch_fails_closed(self) -> None:
        # rev19: a receipt whose result.deviceIdentifier is not the acceptance device fails
        # closed across launch/terminate/install/readback (not the same device this run).
        with tempfile.TemporaryDirectory() as d:
            manifest = self._production(Path(d), receipts={"receipt_device_id": "OTHER-DEVICE-UDID"})
            result = run_analyzer(manifest)
            self.assertEqual(result.returncode, 1, result.stdout)
            report = json.loads(result.stdout)
            self.assertFalse(report["production_acceptance"])
            self.assertTrue(any("acceptance device" in f for f in report["failures"]),
                            report["failures"])

    def test_production_device_absent_from_structured_listing_fails_closed(self) -> None:
        with tempfile.TemporaryDirectory() as d:
            manifest = self._production(Path(d), receipts={"device_in_listing_json": False})
            result = run_analyzer(manifest)
            self.assertEqual(result.returncode, 1, result.stdout)
            report = json.loads(result.stdout)
            self.assertTrue(any("structured device listing" in f for f in report["failures"]),
                            report["failures"])

    def test_production_terminate_pid_not_launch_pid_fails_closed(self) -> None:
        # A terminate PID that is not the launched PID is not the same process.
        with tempfile.TemporaryDirectory() as d:
            manifest = self._production(Path(d), receipts={"launch_pid_override": {3: 424242}})
            result = run_analyzer(manifest)
            self.assertEqual(result.returncode, 1, result.stdout)
            report = json.loads(result.stdout)
            self.assertTrue(any("does not match the launched PID" in f for f in report["failures"]),
                            report["failures"])

    def test_production_wrong_installed_bundle_fails_closed(self) -> None:
        with tempfile.TemporaryDirectory() as d:
            manifest = self._production(Path(d), receipts={"installed_bundle_id": "com.evil.app"})
            result = run_analyzer(manifest)
            self.assertEqual(result.returncode, 1, result.stdout)
            report = json.loads(result.stdout)
            self.assertTrue(any("does not confirm bundle" in f for f in report["failures"]),
                            report["failures"])

    def test_production_missing_build_log_fails_closed(self) -> None:
        with tempfile.TemporaryDirectory() as d:
            manifest = self._production(Path(d), receipts={"omit_build_log": True})
            result = run_analyzer(manifest)
            self.assertEqual(result.returncode, 1, result.stdout)
            report = json.loads(result.stdout)
            self.assertTrue(any("device-build.log" in f for f in report["failures"]), report["failures"])

    def test_production_missing_readback_record_fails_closed(self) -> None:
        # rev18 R6: required manifest fields are not optional/default in production.
        def mutate(manifest, tmp):
            manifest.pop("installed_app_readback", None)
        with tempfile.TemporaryDirectory() as d:
            manifest = self._production(Path(d), mutate=mutate)
            result = run_analyzer(manifest)
            self.assertEqual(result.returncode, 1, result.stdout)
            report = json.loads(result.stdout)
            self.assertTrue(any("requires an installed_app_readback" in f for f in report["failures"]),
                            report["failures"])

    def test_production_mode_without_raw_device_evidence_fails_closed(self) -> None:
        # rev17: a run relabeled harness_mode="production" but carrying only synthetic JSON
        # (no raw devicectl listing / launch / build / install / readback logs) fails the
        # physical-USB provenance gate and is never a production acceptance.
        def mutate(manifest, tmp):
            manifest["harness_mode"] = "production"
            manifest["device_identity"] = {
                "device_id": "00008112-000AAA",
                "listing_log": "device-listing.log",
                "listing_present": False,
            }
        with tempfile.TemporaryDirectory() as d:
            manifest = self._base(Path(d), mutate=mutate)
            result = run_analyzer(manifest)
            self.assertEqual(result.returncode, 1, result.stderr + result.stdout)
            report = json.loads(result.stdout)
            self.assertFalse(report["pass"])
            self.assertFalse(report["production_acceptance"])
            self.assertTrue(any("physical provenance" in f for f in report["failures"]),
                            report["failures"])

    def test_wrong_media_hash_fails_closed(self) -> None:
        with tempfile.TemporaryDirectory() as d:
            manifest = self._base(Path(d), expected_media_sha="0" * 64)
            result = run_analyzer(manifest)
            self.assertEqual(result.returncode, 1)
            self.assertIn("media sha256 mismatch", result.stderr)

    def test_wrong_device_identity_media_hash_fails_closed(self) -> None:
        # Dex adversarial probe: an in-app identity bound to WRONG-DEVICE-MEDIA must
        # fail even though the on-disk fixture is the real canonical media.
        with tempfile.TemporaryDirectory() as d:
            def mutator(index, reuse_flag, cold):
                if index == 1:
                    return {"media_sha": "WRONG-DEVICE-MEDIA", "subtitle_sha": "WRONG-DEVICE-SRT"}
                return {}
            manifest = self._base(Path(d), run_mutator=mutator)
            result = run_analyzer(manifest)
            self.assertEqual(result.returncode, 1)
            self.assertIn("identity mismatch", result.stderr)

    def test_wrong_cue_count_fails_closed(self) -> None:
        with tempfile.TemporaryDirectory() as d:
            srt_bytes = make_srt(999)
            manifest = self._base(
                Path(d), srt_bytes=srt_bytes,
                expected_srt_sha=sha256_bytes(srt_bytes),
                expected_cue_count=1000,
            )
            result = run_analyzer(manifest)
            self.assertEqual(result.returncode, 1)
            self.assertIn("subtitle cue count mismatch", result.stderr)

    def test_zero_execution_fails_closed(self) -> None:
        with tempfile.TemporaryDirectory() as d:
            tmp = Path(d)
            manifest_path = self._base(tmp)
            manifest = json.loads(manifest_path.read_text())
            victim = tmp / manifest["runs"][5]["log"]
            write_events(victim, [{"event": "app_launched"}])
            result = run_analyzer(manifest_path)
            self.assertEqual(result.returncode, 1)
            self.assertIn("zero-execution", result.stderr)

    def test_reuse_on_but_composition_decoded_fails_closed(self) -> None:
        with tempfile.TemporaryDirectory() as d:
            def mutator(index, reuse_flag, cold):
                return {"composition_override": 1} if reuse_flag == "1" else {}
            manifest = self._base(Path(d), run_mutator=mutator)
            result = run_analyzer(manifest)
            self.assertEqual(result.returncode, 1)
            self.assertIn("decode contradiction", result.stderr)

    def test_off_cold_never_decoded_composition_fails_closed(self) -> None:
        with tempfile.TemporaryDirectory() as d:
            def mutator(index, reuse_flag, cold):
                return {"composition_override": 0} if (reuse_flag == "0" and cold) else {}
            manifest = self._base(Path(d), run_mutator=mutator)
            result = run_analyzer(manifest)
            self.assertEqual(result.returncode, 1)
            self.assertIn("decode contradiction", result.stderr)

    def test_decode_incomplete_fails_closed(self) -> None:
        with tempfile.TemporaryDirectory() as d:
            def mutator(index, reuse_flag, cold):
                # A composition decode that started but never completed on an OFF cold.
                if index == 1:
                    return {"extra_events": [{
                        "event": "nle_waveform_decode_counts", "reason": "waveform_visible",
                        "reuse_enabled": False, "reuse_flag_raw": "0", "reuse_flag_source": "environment",
                        "reuse_source_applicable": True, "reuse_outcome": "disabled",
                        "reuse_cache_source": "extracted", "source_cache_key_present": True,
                        "source_cache_key_length": 42, "source_cache_identity_hash": "deadbeef",
                        "source_decode_started": 1, "source_decode_completed": 1,
                        "composition_decode_started": 2, "composition_decode_completed": 1,
                        "other_decode_started": 0, "other_decode_completed": 0,
                        "clip_count": 3, "subtitle_count": 1000, "waveform_point_count": 172800,
                        "waveform_points_per_second": 96.0, "source_wait_ms": 12, "synthesis_ms": 8,
                        "end_to_end_ms": OFF_E2E_MS, "status": "emitted"}]}
                return {}
            manifest = self._base(Path(d), run_mutator=mutator)
            result = run_analyzer(manifest)
            self.assertEqual(result.returncode, 1)
            self.assertIn("decode incomplete", result.stderr)

    def test_duration_mismatch_fails_closed(self) -> None:
        with tempfile.TemporaryDirectory() as d:
            def mutator(index, reuse_flag, cold):
                return {"duration": 1799.0} if index == 4 else {}
            manifest = self._base(Path(d), run_mutator=mutator)
            result = run_analyzer(manifest)
            self.assertEqual(result.returncode, 1)
            self.assertIn("duration mismatch", result.stderr)

    def test_video_timeline_duration_accepted_though_distinct_from_container(self) -> None:
        # Regression for the rev14 conflation: the measured video-timeline duration
        # (1800.003) must PASS against the expected video-timeline (1800.003) even
        # though it differs from the container/audio duration (1800.021333) by MORE
        # than one frame. The old gate compared the video-timeline value against the
        # container value and failed one frame short.
        self.assertGreater(
            abs(CANONICAL_VIDEO_TIMELINE_DURATION - CANONICAL_CONTAINER_DURATION),
            1001.0 / 60000.0,
            "test fixture must have the two durations differ by > one frame",
        )
        with tempfile.TemporaryDirectory() as d:
            manifest = self._base(Path(d))
            result = run_analyzer(manifest)
            # Shape-level pass (no duration failure); this is a synthetic run so the headline
            # pass/exit stays non-production (covered elsewhere).
            report = json.loads(result.stdout)
            self.assertTrue(report["shape_ok"], report["failures"])
            self.assertNotIn("duration mismatch", result.stderr)

    def test_container_duration_evidence_wildly_off_fails_closed(self) -> None:
        # The container/audio duration is recorded as separate evidence and
        # cross-checked within a tolerant multi-frame bound; a value wildly off
        # (a wrong fixture) still fails closed.
        with tempfile.TemporaryDirectory() as d:
            def mutator(index, reuse_flag, cold):
                return {"audio_track_duration": 1700.0} if index == 5 else {}
            manifest = self._base(Path(d), run_mutator=mutator)
            result = run_analyzer(manifest)
            self.assertEqual(result.returncode, 1)
            self.assertIn("container duration evidence mismatch", result.stderr)

    def test_fps_mismatch_fails_closed(self) -> None:
        with tempfile.TemporaryDirectory() as d:
            def mutator(index, reuse_flag, cold):
                return {"fps_numerator": 30, "fps_denominator": 1} if index == 7 else {}
            manifest = self._base(Path(d), run_mutator=mutator)
            result = run_analyzer(manifest)
            self.assertEqual(result.returncode, 1)
            self.assertIn("fps mismatch", result.stderr)

    def test_missing_heartbeat_fails_closed(self) -> None:
        with tempfile.TemporaryDirectory() as d:
            def mutator(index, reuse_flag, cold):
                return {"drop": {"heartbeat"}} if index == 3 else {}
            manifest = self._base(Path(d), run_mutator=mutator)
            result = run_analyzer(manifest)
            self.assertEqual(result.returncode, 1)
            self.assertIn("heartbeat", result.stderr)

    def test_missing_rss_fails_closed(self) -> None:
        with tempfile.TemporaryDirectory() as d:
            def mutator(index, reuse_flag, cold):
                return {"drop": {"rss"}} if index == 2 else {}
            manifest = self._base(Path(d), run_mutator=mutator)
            result = run_analyzer(manifest)
            self.assertEqual(result.returncode, 1)
            self.assertIn("rss_peak_kb", result.stderr)

    def test_missing_thermal_fails_closed(self) -> None:
        with tempfile.TemporaryDirectory() as d:
            def mutator(index, reuse_flag, cold):
                return {"drop": {"covariate"}} if index == 5 else {}
            manifest = self._base(Path(d), run_mutator=mutator)
            result = run_analyzer(manifest)
            self.assertEqual(result.returncode, 1)
            self.assertTrue(
                "thermal_state" in result.stderr or "memory_pressure" in result.stderr
            )

    def test_missing_player_ready_milestone_fails_closed(self) -> None:
        with tempfile.TemporaryDirectory() as d:
            def mutator(index, reuse_flag, cold):
                return {"drop": {"player_ready"}} if index == 1 else {}
            manifest = self._base(Path(d), run_mutator=mutator)
            result = run_analyzer(manifest)
            self.assertEqual(result.returncode, 1)
            self.assertIn("player_ready_ms", result.stderr)

    def test_missing_waveform_visible_milestone_fails_closed(self) -> None:
        with tempfile.TemporaryDirectory() as d:
            def mutator(index, reuse_flag, cold):
                return {"drop": {"waveform_visible"}} if index == 6 else {}
            manifest = self._base(Path(d), run_mutator=mutator)
            result = run_analyzer(manifest)
            self.assertEqual(result.returncode, 1)
            self.assertIn("waveform_visible_ms", result.stderr)

    def test_completion_status_failed_fails_closed(self) -> None:
        # Dex adversarial probe: a completion row with status=failed must fail.
        with tempfile.TemporaryDirectory() as d:
            def mutator(index, reuse_flag, cold):
                return {"completion_status": "failed", "completion_failure_count": 2} if index == 1 else {}
            manifest = self._base(Path(d), run_mutator=mutator)
            result = run_analyzer(manifest)
            self.assertEqual(result.returncode, 1)
            self.assertIn("completion contradiction", result.stderr)

    def test_completion_missing_fails_closed(self) -> None:
        with tempfile.TemporaryDirectory() as d:
            def mutator(index, reuse_flag, cold):
                return {"drop": {"completion"}} if index == 4 else {}
            manifest = self._base(Path(d), run_mutator=mutator)
            result = run_analyzer(manifest)
            self.assertEqual(result.returncode, 1)
            self.assertIn("completion contradiction", result.stderr)

    def test_beta_device_test_failed_row_fails_closed(self) -> None:
        with tempfile.TemporaryDirectory() as d:
            def mutator(index, reuse_flag, cold):
                return {"extra_events": [{"event": "beta_device_test_failed", "stage": "x"}]} if index == 9 else {}
            manifest = self._base(Path(d), run_mutator=mutator)
            result = run_analyzer(manifest)
            self.assertEqual(result.returncode, 1)
            self.assertIn("beta_device_test_failed", result.stderr)

    def test_all_launches_nonzero_exit_fails_closed(self) -> None:
        # A reproduced all-12-exit-9 second run over the same output must NOT pass.
        with tempfile.TemporaryDirectory() as d:
            def mutator(index, reuse_flag, cold):
                return {"launch_exit_status": 9}
            manifest = self._base(Path(d), run_mutator=mutator)
            result = run_analyzer(manifest)
            self.assertEqual(result.returncode, 1)
            self.assertIn("launch failure", result.stderr)

    def test_single_launch_nonzero_exit_fails_closed(self) -> None:
        with tempfile.TemporaryDirectory() as d:
            def mutator(index, reuse_flag, cold):
                return {"launch_exit_status": 1} if index == 5 else {}
            manifest = self._base(Path(d), run_mutator=mutator)
            result = run_analyzer(manifest)
            self.assertEqual(result.returncode, 1)
            self.assertIn("launch failure", result.stderr)

    def test_reuse_flag_disagreement_fails_closed(self) -> None:
        with tempfile.TemporaryDirectory() as d:
            def mutator(index, reuse_flag, cold):
                return {"reuse_flag_requested": "1"} if (reuse_flag == "0" and index == 1) else {}
            manifest = self._base(Path(d), run_mutator=mutator)
            result = run_analyzer(manifest)
            self.assertEqual(result.returncode, 1)
            self.assertIn("flag mismatch", result.stderr)

    def test_commit_sha_mismatch_fails_closed(self) -> None:
        with tempfile.TemporaryDirectory() as d:
            def mutator(index, reuse_flag, cold):
                return {"commit_sha": "deadbee"} if index == 2 else {}
            manifest = self._base(Path(d), run_mutator=mutator)
            result = run_analyzer(manifest)
            self.assertEqual(result.returncode, 1)
            self.assertIn("identity mismatch", result.stderr)

    def test_duplicate_run_id_fails_closed(self) -> None:
        with tempfile.TemporaryDirectory() as d:
            # Two launches carry the same in-app run id (stale-proof masquerade).
            def mutator(index, reuse_flag, cold):
                if index == 2:
                    return {"run_id": f"reuse-{RUN_STAMP}-1", "manifest_run_id": f"reuse-{RUN_STAMP}-1"}
                return {}
            manifest = self._base(Path(d), run_mutator=mutator)
            result = run_analyzer(manifest)
            self.assertEqual(result.returncode, 1)
            self.assertIn("identity contradiction", result.stderr)

    def test_cache_pairing_mismatch_fails_closed(self) -> None:
        with tempfile.TemporaryDirectory() as d:
            # The warm launch of pair (off, rep1) reports a different cache identity
            # than its cold, so it did not reuse the cold's staged media.
            def mutator(index, reuse_flag, cold):
                return {"cache_identity": "feedface"} if index == 2 else {}
            manifest = self._base(Path(d), run_mutator=mutator)
            result = run_analyzer(manifest)
            self.assertEqual(result.returncode, 1)
            self.assertIn("cache identity pairing", result.stderr)

    def test_lifecycle_close_postcondition_fails_closed(self) -> None:
        with tempfile.TemporaryDirectory() as d:
            # The close marker fires but the timeline was never torn down.
            def mutator(index, reuse_flag, cold):
                return {"close_clip_count": 3} if index == 12 else {}
            manifest = self._base(Path(d), run_mutator=mutator)
            result = run_analyzer(manifest)
            self.assertEqual(result.returncode, 1)
            self.assertIn("close postcondition", result.stderr)

    def test_lifecycle_switch_not_visible_fails_closed(self) -> None:
        with tempfile.TemporaryDirectory() as d:
            def mutator(index, reuse_flag, cold):
                return {"switch_visible": False} if index == 12 else {}
            manifest = self._base(Path(d), run_mutator=mutator)
            result = run_analyzer(manifest)
            self.assertEqual(result.returncode, 1)
            self.assertIn("never became visible", result.stderr)

    def test_second_terminal_missing_fails_closed(self) -> None:
        with tempfile.TemporaryDirectory() as d:
            def mutator(index, reuse_flag, cold):
                return {"second_terminal": False} if index == 12 else {}
            manifest = self._base(Path(d), run_mutator=mutator)
            result = run_analyzer(manifest)
            self.assertEqual(result.returncode, 1)
            self.assertIn("terminal contradiction", result.stderr)

    def test_lifecycle_missing_fails_closed(self) -> None:
        with tempfile.TemporaryDirectory() as d:
            def mutator(index, reuse_flag, cold):
                return {"lifecycle_events": ["project_closed"]} if index == 12 else {}
            manifest = self._base(Path(d), run_mutator=mutator)
            result = run_analyzer(manifest)
            self.assertEqual(result.returncode, 1)
            self.assertIn("lifecycle contradiction", result.stderr)

    def test_lifecycle_on_non_designated_run_fails_closed(self) -> None:
        with tempfile.TemporaryDirectory() as d:
            def mutator(index, reuse_flag, cold):
                if index == 8:
                    return {"lifecycle": True, "lifecycle_events": ["project_closed"]}
                return {}
            manifest = self._base(Path(d), run_mutator=mutator)
            result = run_analyzer(manifest)
            self.assertEqual(result.returncode, 1)
            self.assertIn("lifecycle contradiction", result.stderr)

    def test_ab_no_improvement_fails_closed(self) -> None:
        with tempfile.TemporaryDirectory() as d:
            # ON cold is not faster than OFF cold — the A/B claim is unproven.
            def mutator(index, reuse_flag, cold):
                return {"e2e_ms": OFF_E2E_MS} if reuse_flag == "1" else {}
            manifest = self._base(Path(d), run_mutator=mutator)
            result = run_analyzer(manifest)
            self.assertEqual(result.returncode, 1)
            self.assertIn("a/b acceptance", result.stderr)

    def test_ab_rss_regression_fails_closed(self) -> None:
        with tempfile.TemporaryDirectory() as d:
            def mutator(index, reuse_flag, cold):
                return {"rss_peak_kb": 5_000_000} if reuse_flag == "1" else {}
            manifest = self._base(Path(d), run_mutator=mutator)
            result = run_analyzer(manifest)
            self.assertEqual(result.returncode, 1)
            self.assertIn("a/b acceptance", result.stderr)

    def test_installed_app_readback_absent_fails_closed(self) -> None:
        with tempfile.TemporaryDirectory() as d:
            manifest = self._base(Path(d), readback_present=False)
            result = run_analyzer(manifest)
            self.assertEqual(result.returncode, 1)
            self.assertIn("installed-app readback", result.stderr)

    # --- rev13 gate 3: installed-app exact version/build --------------------
    def test_installed_version_mismatch_fails_closed(self) -> None:
        with tempfile.TemporaryDirectory() as d:
            manifest = self._base(Path(d), readback_version="09.99.99")
            result = run_analyzer(manifest)
            self.assertEqual(result.returncode, 1)
            self.assertIn("installed-app readback", result.stderr)
            self.assertIn("version", result.stderr)

    def test_installed_build_mismatch_fails_closed(self) -> None:
        with tempfile.TemporaryDirectory() as d:
            manifest = self._base(Path(d), readback_build="999")
            result = run_analyzer(manifest)
            self.assertEqual(result.returncode, 1)
            self.assertIn("bundleVersion", result.stderr)

    def test_installed_readback_not_matched_fails_closed(self) -> None:
        with tempfile.TemporaryDirectory() as d:
            manifest = self._base(Path(d), readback_matched=False)
            result = run_analyzer(manifest)
            self.assertEqual(result.returncode, 1)
            self.assertIn("did not match", result.stderr)

    # --- rev13 gate 5: host process termination bound to acceptance ---------
    def test_host_terminate_failed_fails_closed(self) -> None:
        with tempfile.TemporaryDirectory() as d:
            def mutator(index, reuse_flag, cold):
                if index == 3:
                    return {"host_terminate": {"status": "terminate_failed", "pid": 5,
                                               "acknowledged": False, "required": True}}
                return {}
            manifest = self._base(Path(d), run_mutator=mutator)
            result = run_analyzer(manifest)
            self.assertEqual(result.returncode, 1)
            self.assertIn("terminate contradiction", result.stderr)

    def test_host_terminate_missing_fails_closed(self) -> None:
        with tempfile.TemporaryDirectory() as d:
            def mutator(index, reuse_flag, cold):
                return {"host_terminate": None} if index == 7 else {}
            manifest = self._base(Path(d), run_mutator=mutator)
            result = run_analyzer(manifest)
            self.assertEqual(result.returncode, 1)
            self.assertIn("terminate contradiction", result.stderr)

    def test_host_terminate_pid_missing_fails_closed(self) -> None:
        # A terminate that claims "terminated" but never acknowledged a real PID.
        with tempfile.TemporaryDirectory() as d:
            def mutator(index, reuse_flag, cold):
                if index == 2:
                    return {"host_terminate": {"status": "terminated", "pid": None,
                                               "acknowledged": True, "required": True}}
                return {}
            manifest = self._base(Path(d), run_mutator=mutator)
            result = run_analyzer(manifest)
            self.assertEqual(result.returncode, 1)
            self.assertIn("terminate contradiction", result.stderr)

    def test_in_app_marker_is_not_host_termination(self) -> None:
        # The in-app app_will_terminate marker (present in the designated lifecycle
        # run) does not substitute for a real host terminate acknowledgement.
        with tempfile.TemporaryDirectory() as d:
            def mutator(index, reuse_flag, cold):
                return {"host_terminate": {"status": "not_attempted", "pid": None,
                                           "acknowledged": False}} if index == 12 else {}
            manifest = self._base(Path(d), run_mutator=mutator)
            result = run_analyzer(manifest)
            self.assertEqual(result.returncode, 1)
            self.assertIn("terminate contradiction", result.stderr)

    # --- rev13 gate 6: fail-closed terminal semantics -----------------------
    def test_all_terminals_status_empty_peak_zero_fails_closed(self) -> None:
        # Dex adversarial reproduction: mutating all 13 terminals to
        # status=empty / peak_count=0 passed the rev12 analyzer. It must fail now.
        with tempfile.TemporaryDirectory() as d:
            def mutator(index, reuse_flag, cold):
                return {"terminal_status": "empty", "terminal_peak_count": 0,
                        "terminal_state": "fallback no waveform"}
            manifest = self._base(Path(d), run_mutator=mutator)
            result = run_analyzer(manifest)
            self.assertEqual(result.returncode, 1)
            self.assertIn("terminal contradiction", result.stderr)

    def test_terminal_not_loaded_state_fails_closed(self) -> None:
        with tempfile.TemporaryDirectory() as d:
            def mutator(index, reuse_flag, cold):
                return {"terminal_state": "cancelled"} if index == 4 else {}
            manifest = self._base(Path(d), run_mutator=mutator)
            result = run_analyzer(manifest)
            self.assertEqual(result.returncode, 1)
            self.assertIn("terminal contradiction", result.stderr)

    def test_terminal_missing_cache_source_fails_closed(self) -> None:
        with tempfile.TemporaryDirectory() as d:
            def mutator(index, reuse_flag, cold):
                return {"terminal_cache_source": ""} if index == 5 else {}
            manifest = self._base(Path(d), run_mutator=mutator)
            result = run_analyzer(manifest)
            self.assertEqual(result.returncode, 1)
            self.assertIn("cache_source", result.stderr)

    # --- rev13 gate 7: actual 12-run topology enforcement -------------------
    def test_topology_two_build_runs_fails_closed(self) -> None:
        with tempfile.TemporaryDirectory() as d:
            def mutate(manifest, tmp):
                manifest["runs"][1]["actual_execution"]["built"] = True
                manifest["runs"][1]["actual_execution"]["installed"] = True
            manifest = self._base(Path(d), mutate=mutate)
            result = run_analyzer(manifest)
            self.assertEqual(result.returncode, 1)
            self.assertIn("topology", result.stderr)

    def test_topology_build_run_did_not_build_fails_closed(self) -> None:
        with tempfile.TemporaryDirectory() as d:
            def mutate(manifest, tmp):
                manifest["runs"][0]["actual_execution"]["built"] = False
                manifest["runs"][0]["actual_execution"]["installed"] = False
            manifest = self._base(Path(d), mutate=mutate)
            result = run_analyzer(manifest)
            self.assertEqual(result.returncode, 1)
            self.assertIn("topology", result.stderr)

    def test_topology_cold_did_not_stage_fails_closed(self) -> None:
        with tempfile.TemporaryDirectory() as d:
            def mutate(manifest, tmp):
                # run 3 (off_cold rep2) actually staged no media.
                manifest["runs"][2]["actual_execution"]["staged_media"] = False
            manifest = self._base(Path(d), mutate=mutate)
            result = run_analyzer(manifest)
            self.assertEqual(result.returncode, 1)
            self.assertIn("topology", result.stderr)

    def test_topology_warm_staged_media_fails_closed(self) -> None:
        with tempfile.TemporaryDirectory() as d:
            def mutate(manifest, tmp):
                # run 2 (off_warm rep1) unexpectedly staged its own media.
                manifest["runs"][1]["actual_execution"]["staged_media"] = True
            manifest = self._base(Path(d), mutate=mutate)
            result = run_analyzer(manifest)
            self.assertEqual(result.returncode, 1)
            self.assertIn("topology", result.stderr)

    def test_topology_cross_pair_remote_reuse_fails_closed(self) -> None:
        with tempfile.TemporaryDirectory() as d:
            def mutate(manifest, tmp):
                # run 4 reuses run 1's remote namespace (a different cold/warm pair).
                manifest["runs"][3]["remote_test_dir"] = manifest["runs"][0]["remote_test_dir"]
                manifest["runs"][3]["actual_execution"]["remote_test_dir"] = \
                    manifest["runs"][0]["remote_test_dir"]
            manifest = self._base(Path(d), mutate=mutate)
            result = run_analyzer(manifest)
            self.assertEqual(result.returncode, 1)
            self.assertIn("topology", result.stderr)

    def test_topology_missing_actual_execution_fails_closed(self) -> None:
        with tempfile.TemporaryDirectory() as d:
            def mutate(manifest, tmp):
                manifest["runs"][6]["actual_execution"] = None
            manifest = self._base(Path(d), mutate=mutate)
            result = run_analyzer(manifest)
            self.assertEqual(result.returncode, 1)
            self.assertIn("topology", result.stderr)

    # --- rev16 gate 2/3: exact (generation, requestID) terminal↔decode --------
    def test_initial_terminal_without_request_id_fails_closed(self) -> None:
        # A terminal missing its load_request_id cannot be exactly correlated.
        with tempfile.TemporaryDirectory() as d:
            tmp = Path(d)
            manifest_path = self._base(tmp)
            manifest = json.loads(manifest_path.read_text())
            log = tmp / manifest["runs"][2]["log"]
            events = [json.loads(line) for line in log.read_text().splitlines() if line.strip()]
            for e in events:
                if e.get("event") == "waveform_loaded":
                    e.pop("load_request_id", None)
            write_events(log, events)
            result = run_analyzer(manifest_path)
            self.assertEqual(result.returncode, 1)
            self.assertIn("terminal contradiction", result.stderr)

    def test_terminal_decode_request_id_mismatch_fails_closed(self) -> None:
        # Within a generation, an earlier terminal (request A) and later decode counts
        # (request B) must not be cross-assembled: the decode row carries a DIFFERENT
        # request id than the terminal, so the exact-pair correlation fails.
        with tempfile.TemporaryDirectory() as d:
            tmp = Path(d)
            manifest_path = self._base(tmp)
            manifest = json.loads(manifest_path.read_text())
            log = tmp / manifest["runs"][3]["log"]
            events = [json.loads(line) for line in log.read_text().splitlines() if line.strip()]
            for e in events:
                if e.get("event") == "nle_waveform_decode_counts":
                    e["waveform_request_id"] = "req-some-other-request"
            write_events(log, events)
            result = run_analyzer(manifest_path)
            self.assertEqual(result.returncode, 1)
            self.assertIn("terminal contradiction", result.stderr)

    def test_switch_terminal_only_no_switch_decode_fails_closed(self) -> None:
        # rev16: the switch terminal exists but its correlated decode-counts row is
        # missing — the second terminal cannot be exactly correlated.
        with tempfile.TemporaryDirectory() as d:
            def mutator(index, reuse_flag, cold):
                return {"lifecycle_events":
                        ["project_closed", "project_switched", "second_terminal", "app_will_terminate"]} \
                    if index == 12 else {}
            manifest = self._base(Path(d), run_mutator=mutator)
            result = run_analyzer(manifest)
            self.assertEqual(result.returncode, 1)
            self.assertIn("terminal contradiction", result.stderr)

    def test_switch_decode_stale_generation_fails_closed(self) -> None:
        # The switch decode counts are stamped to the initial generation (1), not the
        # switch generation (2): the second terminal has no correlated decode row and
        # the explicit switch identity is inconsistent.
        with tempfile.TemporaryDirectory() as d:
            def mutator(index, reuse_flag, cold):
                return {"switch_decode_generation": 1} if index == 12 else {}
            manifest = self._base(Path(d), run_mutator=mutator)
            result = run_analyzer(manifest)
            self.assertEqual(result.returncode, 1)
            self.assertTrue(
                "terminal contradiction" in result.stderr
                or "lifecycle contradiction" in result.stderr
            )

    def test_switch_decode_other_request_fails_closed(self) -> None:
        with tempfile.TemporaryDirectory() as d:
            def mutator(index, reuse_flag, cold):
                return {"switch_decode_request_id": "req-unrelated"} if index == 12 else {}
            manifest = self._base(Path(d), run_mutator=mutator)
            result = run_analyzer(manifest)
            self.assertEqual(result.returncode, 1)
            self.assertTrue(
                "terminal contradiction" in result.stderr
                or "lifecycle contradiction" in result.stderr
            )

    def test_switch_production_terminal_not_reached_fails_closed(self) -> None:
        # The switch wait timed out: switch_production_terminal_reached is False.
        with tempfile.TemporaryDirectory() as d:
            def mutator(index, reuse_flag, cold):
                return {"switch_production_terminal_reached": False} if index == 12 else {}
            manifest = self._base(Path(d), run_mutator=mutator)
            result = run_analyzer(manifest)
            self.assertEqual(result.returncode, 1)
            self.assertIn("did not reach its production terminal", result.stderr)

    def test_switch_terminal_wrong_generation_fails_closed(self) -> None:
        with tempfile.TemporaryDirectory() as d:
            def mutator(index, reuse_flag, cold):
                return {"switch_terminal_generation": 3} if index == 12 else {}
            manifest = self._base(Path(d), run_mutator=mutator)
            result = run_analyzer(manifest)
            self.assertEqual(result.returncode, 1)
            self.assertTrue(
                "terminal contradiction" in result.stderr
                or "lifecycle contradiction" in result.stderr
            )

    # --- rev16 gate 6: explicit duration evidence required & cross-checked ----
    def test_missing_explicit_video_timeline_duration_fails_closed(self) -> None:
        with tempfile.TemporaryDirectory() as d:
            def mutator(index, reuse_flag, cold):
                return {"identity_drop": {"measured_video_timeline_duration_seconds"}} if index == 4 else {}
            manifest = self._base(Path(d), run_mutator=mutator)
            result = run_analyzer(manifest)
            self.assertEqual(result.returncode, 1)
            self.assertIn("measured_video_timeline_duration_seconds", result.stderr)

    def test_missing_video_track_duration_fails_closed(self) -> None:
        with tempfile.TemporaryDirectory() as d:
            def mutator(index, reuse_flag, cold):
                return {"identity_drop": {"measured_video_track_duration_seconds"}} if index == 6 else {}
            manifest = self._base(Path(d), run_mutator=mutator)
            result = run_analyzer(manifest)
            self.assertEqual(result.returncode, 1)
            self.assertIn("measured_video_track_duration_seconds", result.stderr)

    def test_zero_audio_track_duration_fails_closed(self) -> None:
        with tempfile.TemporaryDirectory() as d:
            def mutator(index, reuse_flag, cold):
                return {"identity_overrides": {"measured_audio_track_duration_seconds": 0}} if index == 7 else {}
            manifest = self._base(Path(d), run_mutator=mutator)
            result = run_analyzer(manifest)
            self.assertEqual(result.returncode, 1)
            self.assertIn("measured_audio_track_duration_seconds", result.stderr)

    def test_nonfinite_video_track_duration_fails_closed(self) -> None:
        with tempfile.TemporaryDirectory() as d:
            def mutator(index, reuse_flag, cold):
                return {"identity_overrides": {"measured_video_track_duration_seconds": float("inf")}} \
                    if index == 8 else {}
            manifest = self._base(Path(d), run_mutator=mutator)
            result = run_analyzer(manifest)
            self.assertEqual(result.returncode, 1)
            self.assertIn("measured_video_track_duration_seconds", result.stderr)

    def test_duration_alias_disagreement_fails_closed(self) -> None:
        # measured_duration_seconds (legacy alias) and the explicit video-timeline field
        # are the same AVURLAsset.duration meaning; a divergence is a contradiction.
        with tempfile.TemporaryDirectory() as d:
            def mutator(index, reuse_flag, cold):
                return {"identity_overrides": {"measured_duration_seconds": 1800.010}} if index == 5 else {}
            manifest = self._base(Path(d), run_mutator=mutator)
            result = run_analyzer(manifest)
            self.assertEqual(result.returncode, 1)
            self.assertIn("duration contradiction", result.stderr)

    def test_event_expected_container_disagrees_with_manifest_fails_closed(self) -> None:
        with tempfile.TemporaryDirectory() as d:
            def mutator(index, reuse_flag, cold):
                return {"identity_overrides": {"expected_container_duration_seconds": 1800.5}} if index == 9 else {}
            manifest = self._base(Path(d), run_mutator=mutator)
            result = run_analyzer(manifest)
            self.assertEqual(result.returncode, 1)
            self.assertIn("duration contradiction", result.stderr)

    def test_container_not_greater_than_video_timeline_fails_closed(self) -> None:
        # Contradictory measurement: the container/audio duration collapsed to below the
        # video-timeline duration (it must run ~0.018s longer).
        with tempfile.TemporaryDirectory() as d:
            def mutator(index, reuse_flag, cold):
                return {"identity_overrides": {"measured_audio_track_duration_seconds": 1800.0}} if index == 10 else {}
            manifest = self._base(Path(d), run_mutator=mutator)
            result = run_analyzer(manifest)
            self.assertEqual(result.returncode, 1)
            self.assertIn("duration contradiction", result.stderr)

    def test_wrong_video_track_duration_fails_closed(self) -> None:
        # A video-track duration off the canonical 1800.002300 by more than a frame.
        with tempfile.TemporaryDirectory() as d:
            def mutator(index, reuse_flag, cold):
                return {"identity_overrides": {"measured_video_track_duration_seconds": 1799.5}} if index == 3 else {}
            manifest = self._base(Path(d), run_mutator=mutator)
            result = run_analyzer(manifest)
            self.assertEqual(result.returncode, 1)
            self.assertIn("video-track duration mismatch", result.stderr)


if __name__ == "__main__":
    unittest.main()
