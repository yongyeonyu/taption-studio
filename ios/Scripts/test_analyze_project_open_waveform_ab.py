#!/usr/bin/env python3
"""Locks the project-open waveform A/B analyzer's fail-closed gates (PR19 rev11).

Covers the happy 12-run pass plus every contradiction the analyzer must catch
before any reuse-default promotion: wrong fixture hash, wrong cue count, a
zero-execution run, a decode-count contradiction of the A/B claim, an actual
duration / nominal-FPS mismatch, a missing covariate (heartbeat / RSS / thermal),
a missing milestone (player-ready / waveform-visible), and a missing or duplicated
lifecycle event on the designated ON run. Null is not proof.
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

CANONICAL_DURATION = 1800.021333
CANONICAL_FPS = "60000/1001"


def sha256_bytes(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


def make_srt(cue_count: int) -> bytes:
    blocks = []
    for i in range(1, cue_count + 1):
        blocks.append(f"{i}\n00:00:0{i%10},000 --> 00:00:0{(i+1)%10},000\ncue {i}\n")
    return ("\n".join(blocks) + "\n").encode("utf-8")


def decode_count_event(reuse_flag: str, cold: bool, *,
                       composition_override: int | None = None) -> dict:
    on = reuse_flag == "1"
    comp = 0 if on else (1 if cold else 0)
    if composition_override is not None:
        comp = composition_override
    src = 1 if (on or cold) else 0
    return {
        "event": "nle_waveform_decode_counts",
        "reason": "waveform_visible",
        "reuse_enabled": on,
        "reuse_flag_raw": reuse_flag,
        "reuse_flag_source": "environment",
        "reuse_source_applicable": True,
        "reuse_outcome": "reused" if on else "disabled",
        "reuse_cache_source": "nle_source_reuse" if on else "extracted",
        "source_cache_key_present": True,
        "source_cache_key_length": 42,
        "source_cache_identity_hash": "deadbeef",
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
        "end_to_end_ms": 1234,
        "status": "emitted",
    }


def full_run_events(reuse_flag: str, cold: bool, index: int, *,
                    lifecycle: bool = False,
                    fps_numerator: int = 60000, fps_denominator: int = 1001,
                    duration: float = CANONICAL_DURATION,
                    cue_count: int = 1000,
                    composition_override: int | None = None,
                    drop: set[str] | None = None,
                    lifecycle_events: list[str] | None = None) -> list[dict]:
    drop = drop or set()
    events: list[dict] = []

    def add(name: str, event: dict) -> None:
        if name not in drop:
            events.append(event)

    add("decode", decode_count_event(reuse_flag, cold,
                                      composition_override=composition_override))
    add("identity", {
        "event": "project_open_waveform_ab_identity",
        "run_id": f"run-{index}", "session_id": f"S-{index}",
        "media_sha256": "x", "subtitle_sha256": "y",
        "subtitle_cue_count": cue_count,
        "measured_duration_seconds": duration,
        "measured_nominal_fps": f"{fps_numerator}/{fps_denominator}",
        "measured_nominal_fps_numerator": fps_numerator,
        "measured_nominal_fps_denominator": fps_denominator,
        "clip_count": 3,
    })
    add("player_ready", {"event": "project_open_player_ready", "wall_ms": 420.0})
    add("waveform_visible", {"event": "project_open_waveform_visible", "wall_ms": 1400.0})
    add("terminal", {"event": "waveform_loaded", "peak_count": 172800})
    add("heartbeat", {"event": "ui_heartbeat_summary", "sample_count": 12,
                      "p50_ms": 8.0, "p95_ms": 16.0, "max_ms": 20.0})
    add("rss", {"event": "process_rss_sample", "rss_kb": 512000})
    add("covariate", {"event": "resource_covariate",
                      "thermal_state": "nominal", "memory_pressure": "normal"})
    if lifecycle:
        for name in (lifecycle_events if lifecycle_events is not None
                     else ["project_closed", "project_switched", "app_will_terminate"]):
            events.append({"event": name})
    return events


def write_events(path: Path, events: list[dict]) -> None:
    with path.open("w", encoding="utf-8") as handle:
        for event in events:
            handle.write(json.dumps(event) + "\n")


def build_manifest(tmp: Path, *, media_bytes: bytes, srt_bytes: bytes,
                   expected_media_sha: str, expected_srt_sha: str,
                   expected_cue_count: int, run_mutator=None, mutate=None) -> Path:
    media = tmp / "canonical.mp4"
    srt = tmp / "canonical.srt"
    media.write_bytes(media_bytes)
    srt.write_bytes(srt_bytes)

    runs = []
    index = 0
    for reuse_flag in ("0", "1"):
        for rep in (1, 2, 3):
            for cold in (True, False):
                index += 1
                group = ("off" if reuse_flag == "0" else "on") + ("_cold" if cold else "_warm")
                designated = index == 12
                log = tmp / f"run-{index}.jsonl"
                kwargs: dict = {}
                if run_mutator:
                    kwargs = run_mutator(index, reuse_flag, cold) or {}
                # A mutator may force lifecycle emission onto a non-designated run
                # to prove the contamination gate; the manifest still designates
                # only index 12.
                run_lifecycle = kwargs.pop("lifecycle", designated)
                events = full_run_events(reuse_flag, cold, index,
                                         lifecycle=run_lifecycle, **kwargs)
                write_events(log, events)
                runs.append({
                    "index": index, "group": group, "reuse_flag": reuse_flag,
                    "rep": rep, "cold": cold, "lifecycle_assert": designated,
                    "log": log.name,
                })

    manifest = {
        "media_path": media.name,
        "subtitle_path": srt.name,
        "expected_media_sha256": expected_media_sha,
        "expected_subtitle_sha256": expected_srt_sha,
        "expected_subtitle_count": expected_cue_count,
        "expected_duration_seconds": CANONICAL_DURATION,
        "expected_source_fps": CANONICAL_FPS,
        "runs": runs,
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

    def test_happy_path_passes(self) -> None:
        with tempfile.TemporaryDirectory() as d:
            manifest = self._base(Path(d))
            result = run_analyzer(manifest)
            self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
            report = json.loads(result.stdout)
            self.assertTrue(report["pass"])
            self.assertEqual(len(report["runs"]), 12)
            self.assertEqual(report["groups"]["on_cold"]["composition_decode_completed_total"], 0)
            self.assertEqual(report["groups"]["on_warm"]["composition_decode_completed_total"], 0)
            self.assertGreaterEqual(
                report["groups"]["off_cold"]["composition_decode_completed_total"], 3
            )

    def test_wrong_media_hash_fails_closed(self) -> None:
        with tempfile.TemporaryDirectory() as d:
            manifest = self._base(Path(d), expected_media_sha="0" * 64)
            result = run_analyzer(manifest)
            self.assertEqual(result.returncode, 1)
            self.assertIn("media sha256 mismatch", result.stderr)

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

    def test_duration_mismatch_fails_closed(self) -> None:
        with tempfile.TemporaryDirectory() as d:
            def mutator(index, reuse_flag, cold):
                return {"duration": 1799.0} if index == 4 else {}
            manifest = self._base(Path(d), run_mutator=mutator)
            result = run_analyzer(manifest)
            self.assertEqual(result.returncode, 1)
            self.assertIn("duration mismatch", result.stderr)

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

    def test_lifecycle_missing_fails_closed(self) -> None:
        with tempfile.TemporaryDirectory() as d:
            def mutator(index, reuse_flag, cold):
                return {"lifecycle_events": ["project_closed"]} if index == 12 else {}
            manifest = self._base(Path(d), run_mutator=mutator)
            result = run_analyzer(manifest)
            self.assertEqual(result.returncode, 1)
            self.assertIn("lifecycle contradiction", result.stderr)

    def test_lifecycle_duplicate_fails_closed(self) -> None:
        with tempfile.TemporaryDirectory() as d:
            def mutator(index, reuse_flag, cold):
                if index == 12:
                    return {"lifecycle_events": [
                        "project_closed", "project_closed",
                        "project_switched", "app_will_terminate",
                    ]}
                return {}
            manifest = self._base(Path(d), run_mutator=mutator)
            result = run_analyzer(manifest)
            self.assertEqual(result.returncode, 1)
            self.assertIn("lifecycle contradiction", result.stderr)

    def test_lifecycle_on_non_designated_run_fails_closed(self) -> None:
        with tempfile.TemporaryDirectory() as d:
            # Force a lifecycle event onto a run the manifest does not designate.
            def mutator(index, reuse_flag, cold):
                if index == 8:
                    return {"lifecycle": True, "lifecycle_events": ["project_closed"]}
                return {}
            # full_run_events only emits lifecycle when lifecycle=True; the manifest
            # marks only index 12 as designated, so index 8 becomes contamination.
            media_bytes = b"canonical-mp4-bytes"
            srt_bytes = make_srt(1000)
            manifest = build_manifest(
                Path(d), media_bytes=media_bytes, srt_bytes=srt_bytes,
                expected_media_sha=sha256_bytes(media_bytes),
                expected_srt_sha=sha256_bytes(srt_bytes),
                expected_cue_count=1000, run_mutator=mutator,
            )
            result = run_analyzer(manifest)
            self.assertEqual(result.returncode, 1)
            self.assertIn("lifecycle contradiction", result.stderr)


if __name__ == "__main__":
    unittest.main()
