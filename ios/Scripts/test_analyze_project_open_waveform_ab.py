#!/usr/bin/env python3
"""Locks the project-open waveform A/B analyzer's fail-closed gates.

Covers the happy 12-run pass plus the four contradictions the analyzer must catch
before any reuse-default promotion: wrong fixture hash, wrong cue count, a
zero-execution run, and a decode-count contradiction of the A/B claim.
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


def sha256_bytes(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


def make_srt(cue_count: int) -> bytes:
    blocks = []
    for i in range(1, cue_count + 1):
        blocks.append(f"{i}\n00:00:0{i%10},000 --> 00:00:0{(i+1)%10},000\ncue {i}\n")
    return ("\n".join(blocks) + "\n").encode("utf-8")


def decode_count_event(reuse_flag: str, cold: bool) -> dict:
    on = reuse_flag == "1"
    comp = 0 if on else (1 if cold else 0)
    src = 1 if (on or cold) else 0
    return {
        "event": "nle_waveform_decode_counts",
        "reason": "waveform_visible",
        "reuse_enabled": on,
        "source_cache_key_present": True,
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
        "status": "emitted",
    }


def write_run_log(path: Path, reuse_flag: str, cold: bool, *, executed: bool = True,
                  composition_override: int | None = None) -> None:
    events = []
    if executed:
        event = decode_count_event(reuse_flag, cold)
        if composition_override is not None:
            event["composition_decode_completed"] = composition_override
            event["composition_decode_started"] = composition_override
        events.append(event)
        events.append({"event": "waveform_loaded", "peak_count": 172800})
        events.append({"event": "ui_heartbeat", "interval_ms": 8.0})
        events.append({"event": "ui_heartbeat", "interval_ms": 16.0})
    else:
        # A launch that never opened the project — only a boot marker.
        events.append({"event": "app_launched"})
    with path.open("w", encoding="utf-8") as handle:
        for event in events:
            handle.write(json.dumps(event) + "\n")


CANONICAL_DURATION = 1800.021333
CANONICAL_FPS = "60000/1001"


def build_manifest(tmp: Path, *, media_bytes: bytes, srt_bytes: bytes,
                   expected_media_sha: str, expected_srt_sha: str,
                   expected_cue_count: int, mutate=None) -> Path:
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
                log = tmp / f"run-{index}.jsonl"
                write_run_log(log, reuse_flag, cold)
                runs.append({
                    "index": index, "group": group, "reuse_flag": reuse_flag,
                    "rep": rep, "cold": cold, "log": log.name,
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
            # OFF cold decoded the composition; ON never did.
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
            # Wipe one run's log of any decode evidence.
            victim = tmp / manifest["runs"][5]["log"]
            write_run_log(victim, manifest["runs"][5]["reuse_flag"],
                          manifest["runs"][5]["cold"], executed=False)
            result = run_analyzer(manifest_path)
            self.assertEqual(result.returncode, 1)
            self.assertIn("zero-execution", result.stderr)

    def test_reuse_on_but_composition_decoded_fails_closed(self) -> None:
        with tempfile.TemporaryDirectory() as d:
            tmp = Path(d)
            manifest_path = self._base(tmp)
            manifest = json.loads(manifest_path.read_text())
            on_run = next(r for r in manifest["runs"] if r["reuse_flag"] == "1")
            write_run_log(tmp / on_run["log"], "1", on_run["cold"],
                          composition_override=1)
            result = run_analyzer(manifest_path)
            self.assertEqual(result.returncode, 1)
            self.assertIn("decode contradiction", result.stderr)

    def test_off_cold_never_decoded_composition_fails_closed(self) -> None:
        with tempfile.TemporaryDirectory() as d:
            tmp = Path(d)
            manifest_path = self._base(tmp)
            manifest = json.loads(manifest_path.read_text())
            off_cold = next(
                r for r in manifest["runs"] if r["reuse_flag"] == "0" and r["cold"]
            )
            write_run_log(tmp / off_cold["log"], "0", True, composition_override=0)
            result = run_analyzer(manifest_path)
            self.assertEqual(result.returncode, 1)
            self.assertIn("decode contradiction", result.stderr)


if __name__ == "__main__":
    unittest.main()
