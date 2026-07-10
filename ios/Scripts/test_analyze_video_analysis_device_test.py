#!/usr/bin/env python3
from __future__ import annotations

import gzip
import importlib.util
import json
import tempfile
import unittest
from pathlib import Path


SCRIPT = Path(__file__).with_name("analyze_video_analysis_device_test.py")
SPEC = importlib.util.spec_from_file_location("analyze_video_analysis_device_test", SCRIPT)
MODULE = importlib.util.module_from_spec(SPEC)
assert SPEC and SPEC.loader
SPEC.loader.exec_module(MODULE)


def proof_records(*, wiped: bool = False) -> list[dict[str, object]]:
    session = "video-analysis-fixture"
    records: list[dict[str, object]] = [
        {"event": "beta_device_test_requested", "automation_session_id": session},
        {"event": "nle_clip_vad_auto_split_completed", "automation_session_id": session},
    ]
    for precision, refined, reset in ((10, 40, False), (10, 38, True), (-10, 12, True)):
        records.extend([
            {
                "event": "clip_analysis_scan_started",
                "automation_session_id": session,
                "precision_step": precision,
                "did_reset_existing_splits": reset,
            },
            {
                "event": "clip_analysis_scan_completed",
                "automation_session_id": session,
                "refined_frame_count": refined,
                "applied_split_count": 3,
                "status": "ok",
            },
        ])
    for assertion in (
        "video_analysis_menu_and_vad_tab",
        "video_analysis_vad_controls",
        "video_analysis_vad_auto_cut_off",
        "video_analysis_vad_auto_cut_on",
        "video_analysis_precision_comparison",
        "video_analysis_progress_visible",
        "video_analysis_fresh_rerun",
        "video_analysis_detent_policy",
        "video_analysis_split_delete_no_wipe",
        "video_analysis_storage_audit_package",
    ):
        records.append({
            "event": "beta_device_test_assertion",
            "automation_session_id": session,
            "assertion": assertion,
            "status": "failed" if wiped and assertion == "video_analysis_split_delete_no_wipe" else "ok",
        })
    records.append({
        "event": "nle_subtitle_mutation",
        "automation_session_id": session,
        "wiped_all": wiped,
        "reason": "fixture_delete_path" if wiped else "fixture_split_path",
    })
    return records


def package_text() -> str:
    return "\n".join([
        "# Taption Diagnostics Log Package",
        "## storage_audit",
        "status=ok",
        "container_total_bytes=1234",
        "dir=Documents bytes=1234",
        "subtree=whisper_models bytes=100",
        "subtree=caches bytes=200",
        "subtree=tmp bytes=300",
        "file=~/Documents/fixture.mp4 bytes=900",
        "file=~/Documents/fixture.srt bytes=100",
        "",
    ])


class VideoAnalysisDeviceTestAnalyzerTests(unittest.TestCase):
    def analyze_fixture(self, *, wiped: bool = False) -> dict[str, object]:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            latest = root / "latest.jsonl"
            latest.write_text("\n".join(json.dumps(row) for row in proof_records(wiped=wiped)) + "\n", encoding="utf-8")
            input_log = root / "input.jsonl"
            input_log.write_text(json.dumps({"touch_replay_source": "xcui_internal_two_finger_slice_replay"}) + "\n", encoding="utf-8")
            package = root / "TaptionLogs-20260710.txt.gz"
            with gzip.open(package, "wt", encoding="utf-8") as handle:
                handle.write(package_text())
            return MODULE.analyze(latest, input_log, package)

    def test_accepts_gzip_package_and_all_internal_proof_assertions(self) -> None:
        payload = self.analyze_fixture()
        self.assertEqual(payload["status"], "passed")
        self.assertEqual(payload["storage_audit"]["container_total_bytes"], 1234)
        self.assertEqual(payload["clip_analysis_runs"][0]["precision_step"], 10)
        self.assertEqual(payload["wiped_all_count"], 0)

    def test_fails_closed_on_wiped_all_reason(self) -> None:
        payload = self.analyze_fixture(wiped=True)
        self.assertEqual(payload["status"], "failed")
        self.assertIn("subtitle_track_wiped_all", payload["failures"])
        self.assertEqual(payload["wiped_all_reasons"], ["fixture_delete_path"])


if __name__ == "__main__":
    unittest.main()
