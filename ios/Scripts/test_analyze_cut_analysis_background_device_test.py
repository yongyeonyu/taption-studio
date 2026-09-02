#!/usr/bin/env python3
from __future__ import annotations

import hashlib
import importlib.util
import json
import tempfile
import unittest
from pathlib import Path


SCRIPT = Path(__file__).with_name("analyze_cut_analysis_background_device_test.py")
SPEC = importlib.util.spec_from_file_location(
    "analyze_cut_analysis_background_device_test",
    SCRIPT,
)
MODULE = importlib.util.module_from_spec(SPEC)
assert SPEC and SPEC.loader
SPEC.loader.exec_module(MODULE)

SESSION = "background-cut-fixture"
REVISION = "a" * 40


def proof_records(
    *,
    source_sha256: str,
    include_cpu_route: bool = True,
    foreground_before_completion: bool = False,
    include_other_precision_run: bool = False,
) -> list[dict[str, object]]:
    rows: list[dict[str, object]] = [
        {
            "event": "beta_device_test_requested",
            "automation_session_id": SESSION,
            "media_file_exists": True,
            "media_file_size_bytes": 13,
        },
        {
            "event": "clip_analysis_scan_started",
            "automation_session_id": SESSION,
            "run_id": "cut-run",
            "precision_step": 10,
            "source_name": "internal-source.mp4",
            "ground_truth_video_id": "controlled.mp4",
        },
        {
            "event": "beta_device_test_media_provenance",
            "automation_session_id": SESSION,
            "source_sha256": source_sha256,
            "status": "ok",
        },
        {
            "event": "continued_analysis_submitted",
            "automation_session_id": SESSION,
            "components": "video_cut_analysis",
            "route": "continued_processing",
            "status": "submitted",
        },
        {
            "event": "continued_analysis_scene_phase_changed",
            "automation_session_id": SESSION,
            "scene_phase": "background",
        },
    ]
    if include_cpu_route:
        rows.append({
            "event": "clip_analysis_compute_route_changed",
            "automation_session_id": SESSION,
            "background_safe_compute_preferred": True,
            "route": "vision_cpu_only",
            "status": "updated",
        })
    rows.extend([
        {
            "event": "adaptive_resource_budget_changed",
            "automation_session_id": SESSION,
            "app_active": False,
        },
        {
            "event": "clip_analysis_boundary_detected",
            "automation_session_id": SESSION,
            "precision_step": 10,
            "source_name": "internal-source.mp4",
            "source_fps": 60.0,
            "timeline_frame": 90,
            "status": "confirmed",
        },
        {
            "event": "clip_analysis_boundary_detected",
            "automation_session_id": SESSION,
            "precision_step": 10,
            "source_name": "internal-source.mp4",
            "source_fps": 60.0,
            "timeline_frame": 180,
            "status": "confirmed",
        },
    ])
    if foreground_before_completion:
        rows.append({
            "event": "continued_analysis_scene_phase_changed",
            "automation_session_id": SESSION,
            "scene_phase": "active",
        })
    rows.extend([
        {
            "event": "clip_analysis_scan_completed",
            "automation_session_id": SESSION,
            "status": "ok",
            "runtime_version": "1.3.2",
            "runtime_contract_tag": "cut-analysis-v1.3.2",
            "runtime_source_revision": REVISION,
            "elapsed_sec": 12.5,
        },
        {
            "event": "continued_analysis_completed",
            "automation_session_id": SESSION,
            "status": "ok",
        },
    ])
    if include_other_precision_run:
        rows.append({
            "event": "clip_analysis_scan_started",
            "automation_session_id": SESSION,
            "run_id": "other-cut-run",
            "precision_step": -10,
            "source_name": "internal-source.mp4",
        })
    rows.append({
        "event": "continued_analysis_scene_phase_changed",
        "automation_session_id": SESSION,
        "scene_phase": "active",
    })
    return rows


class BackgroundCutAnalyzerTests(unittest.TestCase):
    def analyze_fixture(
        self,
        *,
        ground_truth_sha256: str | None = None,
        **record_options: bool,
    ) -> dict[str, object]:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            video = root / "controlled.mp4"
            video.write_bytes(b"fixture-video")
            video_sha256 = hashlib.sha256(video.read_bytes()).hexdigest()
            latest = root / "latest.jsonl"
            latest.write_text(
                "\n".join(
                    json.dumps(row)
                    for row in proof_records(source_sha256=video_sha256, **record_options)
                ) + "\n",
                encoding="utf-8",
            )
            ground_truth = root / "ground-truth.json"
            ground_truth.write_text(
                json.dumps({
                    "schema": "taption_cut_boundary_ground_truth_v1",
                    "videos": {
                        "controlled.mp4": {
                            "source_fps": 60.0,
                            "source_sha256": ground_truth_sha256 or video_sha256,
                            "expected_cut_frames": [90, 180],
                        }
                    },
                }),
                encoding="utf-8",
            )
            return MODULE.analyze(
                latest,
                video,
                video_sha256,
                ground_truth,
                "1.3.2",
                "cut-analysis-v1.3.2",
                REVISION,
                expected_cut_count=2,
            )

    def test_accepts_exact_background_completion(self) -> None:
        payload = self.analyze_fixture()
        self.assertEqual(payload["status"], "passed")
        self.assertEqual(payload["boundary_ground_truth"]["fec"], 0)
        self.assertEqual(payload["run"]["completion_status"], "ok")

    def test_rejects_missing_background_cpu_route(self) -> None:
        payload = self.analyze_fixture(include_cpu_route=False)
        self.assertEqual(payload["status"], "failed")
        self.assertIn("missing_background_vision_cpu_route", payload["failures"])

    def test_rejects_foreground_completion(self) -> None:
        payload = self.analyze_fixture(foreground_before_completion=True)
        self.assertEqual(payload["status"], "failed")
        self.assertIn("foreground_returned_before_cut_completion", payload["failures"])

    def test_rejects_ground_truth_for_a_different_source_video(self) -> None:
        payload = self.analyze_fixture(ground_truth_sha256="f" * 64)
        self.assertEqual(payload["status"], "failed")
        self.assertIn("ground_truth_source_sha256_mismatch", payload["failures"])

    def test_rejects_another_cut_run_at_a_different_precision(self) -> None:
        payload = self.analyze_fixture(include_other_precision_run=True)
        self.assertEqual(payload["status"], "failed")
        self.assertIn("clip_analysis_total_run_count_2_expected_1", payload["failures"])


if __name__ == "__main__":
    unittest.main()
