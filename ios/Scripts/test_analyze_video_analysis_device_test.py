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
        {"event": "beta_device_test_video_analysis_started", "automation_session_id": session},
        {"event": "beta_device_test_vad_start_requested", "automation_session_id": session},
        {"event": "waveform_speech_region_load_started", "automation_session_id": session},
        {"event": "waveform_speech_region_loaded", "automation_session_id": session, "status": "ok"},
        {"event": "beta_device_test_vad_start_requested", "automation_session_id": session},
        {"event": "waveform_speech_region_load_started", "automation_session_id": session},
        {"event": "waveform_speech_region_loaded", "automation_session_id": session, "status": "ok"},
    ]
    for precision, refined, reset in ((10, 1, False), (10, 1, True), (-10, 1, True)):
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
                "decoded_frame_count": 19576,
                "candidate_frame_count": 9,
                "confirmed_frame_count": 1,
                "rejected_frame_count": 8,
                "runtime_version": "1.2.0",
                "runtime_contract_tag": "cut-analysis-v1.2.0",
                "runtime_source_revision": "dabadc0b646f43ce22330ae1e43be84125176260",
                "status": "ok",
            },
        ])
    for assertion in (
        "video_analysis_menu_and_vad_tab",
        "video_analysis_vad_controls",
        "manual_vad_empty_no_detected_cuts",
        "manual_vad_auto_cut_setting_keeps_visual_cuts_separate",
        "video_analysis_precision_comparison",
        "video_analysis_progress_visible",
        "video_analysis_fresh_rerun",
        "video_analysis_detent_policy",
        "video_analysis_split_delete_no_wipe",
        "video_analysis_storage_audit_package",
    ):
        assertion_record: dict[str, object] = {
            "event": "beta_device_test_assertion",
            "automation_session_id": session,
            "assertion": assertion,
            "status": "failed" if wiped and assertion == "video_analysis_split_delete_no_wipe" else "ok",
        }
        if assertion == "video_analysis_vad_controls":
            assertion_record["apply_start_are_distinct"] = True
        elif assertion == "manual_vad_empty_no_detected_cuts":
            assertion_record.update({"clip_count_before": 1, "clip_count_after": 1})
        elif assertion == "manual_vad_auto_cut_setting_keeps_visual_cuts_separate":
            assertion_record.update({"clip_count_before": 1, "clip_count_after": 1})
        elif assertion == "video_analysis_precision_comparison":
            assertion_record["higher_level_preserved_lower_frames"] = True
        records.append(assertion_record)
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

    def test_fails_when_vad_auto_starts_before_explicit_start(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            rows = proof_records()
            manual_index = next(
                index
                for index, row in enumerate(rows)
                if row.get("event") == "beta_device_test_vad_start_requested"
            )
            rows.insert(manual_index, {
                "event": "waveform_speech_region_auto_start_requested",
                "automation_session_id": "video-analysis-fixture",
            })
            latest = root / "latest.jsonl"
            latest.write_text("\n".join(json.dumps(row) for row in rows) + "\n", encoding="utf-8")
            package = root / "TaptionLogs-20260710.txt.gz"
            with gzip.open(package, "wt", encoding="utf-8") as handle:
                handle.write(package_text())

            payload = MODULE.analyze(latest, None, package)

        self.assertEqual(payload["vad_explicit_contract"]["status"], "failed")
        self.assertIn("vad_started_before_explicit_start", payload["failures"])

    def test_fails_when_second_explicit_vad_start_does_not_complete(self) -> None:
        rows = proof_records()
        second_start_index = [
            index
            for index, row in enumerate(rows)
            if row.get("event") == "beta_device_test_vad_start_requested"
        ][1]
        rows.pop(second_start_index + 2)

        section, failures = MODULE.evaluate_vad_explicit_contract(rows)

        self.assertEqual(section["explicit_start_count"], 2)
        self.assertEqual(section["completed_explicit_start_count"], 1)
        self.assertIn("vad_explicit_start_did_not_complete", failures)


def boundary_records(frames: list[int], *, fps: float = 30.0, statuses: list[str] | None = None) -> list[dict[str, object]]:
    session = "video-analysis-fixture"
    rows: list[dict[str, object]] = []
    for index, frame in enumerate(frames):
        rows.append({
            "event": "cut_boundary_manual_vad_candidate_verified",
            "automation_session_id": session,
            "source": "manual_vad_precise_detection",
            "source_name": "taption_kpd069_video_analysis_60.mp4",
            "status": statuses[index] if statuses else "confirmed",
            "timeline_frame": frame,
            "provisional_frame": frame,
            "timeline_sec": frame / fps,
            "source_fps": fps,
            "total_frames": 5400,
        })
    return rows


def clip_analysis_boundary_records(
    frames: list[int],
    *,
    source_name: str = "taption_kpd069_video_analysis_60.mp4",
    fps: float = 30.0,
    emits_boundary_events: bool = True,
) -> list[dict[str, object]]:
    session = "video-analysis-fixture"
    rows: list[dict[str, object]] = [{
        "event": "clip_analysis_scan_started",
        "automation_session_id": session,
        "precision_step": 10,
        "source_name": source_name,
        "fps": fps,
    }]
    if emits_boundary_events:
        rows.extend({
            "event": "clip_analysis_boundary_detected",
            "automation_session_id": session,
            "source_name": source_name,
            "source_fps": fps,
            "precision_step": 10,
            "timeline_frame": frame,
            "status": "confirmed",
        } for frame in frames)
    rows.extend({
        "event": "nle_clip_split",
        "automation_session_id": session,
        "split_frame": frame,
        "status": "ok",
    } for frame in frames)
    rows.append({
        "event": "clip_analysis_scan_completed",
        "automation_session_id": session,
        "status": "ok",
        "applied_split_count": len(frames),
    })
    return rows


GROUND_TRUTH = {
    "schema": "taption_cut_boundary_ground_truth_v1",
    "videos": {
        "taption_kpd069_video_analysis_60.mp4": {
            "source_fps": 30.0,
            "expected_cut_frames": [900, 2700, 4500],
        }
    },
}


class BoundaryGroundTruthGateTests(unittest.TestCase):
    def analyze_with_ground_truth(
        self,
        detected_frames: list[int],
        *,
        ground_truth: dict[str, object] | None = GROUND_TRUTH,
        statuses: list[str] | None = None,
        tolerance_ms: float = 40.0,
        over_threshold: int = 0,
    ) -> dict[str, object]:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            rows = proof_records() + boundary_records(detected_frames, statuses=statuses)
            latest = root / "latest.jsonl"
            latest.write_text("\n".join(json.dumps(row) for row in rows) + "\n", encoding="utf-8")
            input_log = root / "input.jsonl"
            input_log.write_text(json.dumps({"touch_replay_source": "xcui_internal_two_finger_slice_replay"}) + "\n", encoding="utf-8")
            package = root / "TaptionLogs-20260710.txt.gz"
            with gzip.open(package, "wt", encoding="utf-8") as handle:
                handle.write(package_text())
            ground_truth_path = root / "cut_boundary_ground_truth.json"
            if ground_truth is not None:
                ground_truth_path.write_text(json.dumps(ground_truth), encoding="utf-8")
            return MODULE.analyze(
                latest,
                input_log,
                package,
                boundary_ground_truth=ground_truth_path,
                boundary_tolerance_ms=tolerance_ms,
                boundary_over_detection_threshold=over_threshold,
            )

    def test_perfect_match_passes(self) -> None:
        payload = self.analyze_with_ground_truth([900, 2700, 4500])
        section = payload["boundary_ground_truth"]
        self.assertEqual(section["status"], "passed")
        self.assertEqual(payload["status"], "passed")
        self.assertEqual(section["msc"], 0)
        self.assertEqual(section["over"], 0)
        self.assertEqual(section["fec"], 0)

    def test_exact_frame_gate_rejects_a_tolerated_one_frame_drift(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            latest = root / "latest.jsonl"
            latest.write_text(
                "\n".join(json.dumps(row) for row in proof_records() + boundary_records([901, 2700, 4500])) + "\n",
                encoding="utf-8",
            )
            package = root / "TaptionLogs.txt.gz"
            with gzip.open(package, "wt", encoding="utf-8") as handle:
                handle.write(package_text())
            ground_truth_path = root / "cut_boundary_ground_truth.json"
            ground_truth_path.write_text(json.dumps(GROUND_TRUTH), encoding="utf-8")

            payload = MODULE.analyze(
                latest,
                None,
                package,
                boundary_ground_truth=ground_truth_path,
                boundary_require_exact_frames=True,
            )

        self.assertEqual(payload["boundary_ground_truth"]["fec"], 1)
        self.assertIn("boundary_ground_truth_frame_errors_1", payload["failures"])

    def test_exact_frame_gate_fails_when_video_is_not_in_ground_truth(self) -> None:
        ground_truth = {
            "schema": "taption_cut_boundary_ground_truth_v1",
            "videos": {"other_video.mp4": {"source_fps": 30.0, "expected_cut_frames": [1]}},
        }
        with tempfile.TemporaryDirectory() as temp:
            path = Path(temp) / "cut_boundary_ground_truth.json"
            path.write_text(json.dumps(ground_truth), encoding="utf-8")
            section, failures = MODULE.evaluate_boundary_ground_truth(
                boundary_records([900]),
                path,
                tolerance_ms=40.0,
                over_detection_threshold=0,
                require_exact_frames=True,
            )

        self.assertEqual(section["status"], "skipped")
        self.assertIn("boundary_ground_truth_video_id_missing_for_exact_gate", failures)

    def test_ground_truth_rejects_mismatched_media_provenance(self) -> None:
        ground_truth = {
            "schema": "taption_cut_boundary_ground_truth_v1",
            "videos": {
                "taption_kpd069_video_analysis_60.mp4": {
                    "source_fps": 30.0,
                    "source_duration_seconds": 180.0,
                    "source_frame_count": 5400,
                    "source_sha256": "a" * 64,
                    "expected_cut_frames": [900],
                }
            },
        }
        records = clip_analysis_boundary_records([900]) + [{
            "event": "beta_device_test_media_provenance",
            "source_sha256": "b" * 64,
            "source_duration_seconds": 180.0,
            "source_frame_count": 5400,
            "status": "ok",
        }]
        with tempfile.TemporaryDirectory() as temp:
            path = Path(temp) / "cut_boundary_ground_truth.json"
            path.write_text(json.dumps(ground_truth), encoding="utf-8")
            section, failures = MODULE.evaluate_boundary_ground_truth(
                records,
                path,
                tolerance_ms=40,
                over_detection_threshold=0,
            )
        self.assertEqual(section["source_provenance"]["status"], "failed")
        self.assertIn("boundary_ground_truth_source_sha256_mismatch", failures)

    def test_exact_frame_gate_fails_when_expected_frames_are_empty(self) -> None:
        ground_truth = {
            "schema": "taption_cut_boundary_ground_truth_v1",
            "videos": {
                "taption_kpd069_video_analysis_60.mp4": {
                    "source_fps": 30.0,
                    "expected_cut_frames": [],
                }
            },
        }
        with tempfile.TemporaryDirectory() as temp:
            path = Path(temp) / "cut_boundary_ground_truth.json"
            path.write_text(json.dumps(ground_truth), encoding="utf-8")
            section, failures = MODULE.evaluate_boundary_ground_truth(
                clip_analysis_boundary_records([]),
                path,
                tolerance_ms=40.0,
                over_detection_threshold=0,
                require_exact_frames=True,
            )

        self.assertEqual(section["status"], "failed")
        self.assertIn("boundary_ground_truth_expected_frames_empty_for_exact_gate", failures)

    def test_latest_plus_ten_clip_analysis_run_drives_ground_truth_gate(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            rows = (
                proof_records()
                + boundary_records([901, 2701, 4501])
                + clip_analysis_boundary_records([900, 2700, 4500])
            )
            latest = root / "latest.jsonl"
            latest.write_text("\n".join(json.dumps(row) for row in rows) + "\n", encoding="utf-8")
            package = root / "TaptionLogs-20260710.txt.gz"
            with gzip.open(package, "wt", encoding="utf-8") as handle:
                handle.write(package_text())
            ground_truth_path = root / "cut_boundary_ground_truth.json"
            ground_truth_path.write_text(json.dumps(GROUND_TRUTH), encoding="utf-8")

            payload = MODULE.analyze(
                latest,
                None,
                package,
                boundary_ground_truth=ground_truth_path,
            )

            section = payload["boundary_ground_truth"]
            self.assertEqual(section["status"], "passed")
            self.assertEqual(
                [row["detected_frame"] for row in section["per_boundary"]],
                [900, 2700, 4500],
            )
        self.assertEqual(section["mean_abs_error_ms"], 0.0)
        # 30 fps: one frame is 33.33 ms, so the 40 ms floor is the gate.
        self.assertAlmostEqual(section["effective_tolerance_ms"], 40.0)
        self.assertIsNone(section["nds"])

    def test_staged_media_filename_matches_when_analysis_uses_nle_source_id(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            rows = proof_records() + clip_analysis_boundary_records([90, 180])
            rows[1]["media_filename"] = "taption_test_sample_자막입힘.MP4"
            for row in rows:
                if row.get("event") == "clip_analysis_scan_started":
                    row["source_name"] = "nle_multisource_composition"
            latest = root / "latest.jsonl"
            latest.write_text(
                "\n".join(json.dumps(row) for row in rows) + "\n",
                encoding="utf-8",
            )
            ground_truth_path = root / "cut_boundary_ground_truth.json"
            ground_truth_path.write_text(
                json.dumps({
                    "schema": "taption_cut_boundary_ground_truth_v1",
                    "videos": {
                        "taption_test_sample_자막입힘.MP4": {
                            "source_fps": 30.0,
                            "expected_cut_frames": [90, 180],
                        }
                    },
                }),
                encoding="utf-8",
            )

            section, failures = MODULE.evaluate_boundary_ground_truth(
                rows,
                ground_truth_path,
                tolerance_ms=40.0,
                over_detection_threshold=0,
            )

        self.assertEqual(failures, [])
        self.assertEqual(section["status"], "passed")
        self.assertEqual(section["video_id"], "taption_test_sample_자막입힘.MP4")
        self.assertEqual(
            [row["detected_frame"] for row in section["per_boundary"]],
            [90, 180],
        )

    def test_split_events_remain_a_legacy_fallback(self) -> None:
        rows = clip_analysis_boundary_records(
            [900, 2700, 4500],
            emits_boundary_events=False,
        )
        self.assertEqual(
            [row["timeline_frame"] for row in MODULE.detected_boundaries(rows)],
            [900, 2700, 4500],
        )

    def test_one_missed_cut_fails(self) -> None:
        payload = self.analyze_with_ground_truth([900, 4500])
        section = payload["boundary_ground_truth"]
        self.assertEqual(payload["status"], "failed")
        self.assertEqual(section["msc"], 1)
        self.assertIn("boundary_ground_truth_missed_cuts_1", payload["failures"])
        missed = [row for row in section["per_boundary"] if row["status"] == "missed"]
        self.assertEqual([row["expected_frame"] for row in missed], [2700])

    def test_zero_clip_analysis_detections_fails_all_expected_boundaries(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            rows = proof_records() + clip_analysis_boundary_records([])
            latest = root / "latest.jsonl"
            latest.write_text("\n".join(json.dumps(row) for row in rows) + "\n", encoding="utf-8")
            package = root / "TaptionLogs-20260710.txt.gz"
            with gzip.open(package, "wt", encoding="utf-8") as handle:
                handle.write(package_text())
            ground_truth_path = root / "cut_boundary_ground_truth.json"
            ground_truth_path.write_text(json.dumps(GROUND_TRUTH), encoding="utf-8")

            payload = MODULE.analyze(
                latest,
                None,
                package,
                boundary_ground_truth=ground_truth_path,
            )

        section = payload["boundary_ground_truth"]
        self.assertEqual(section["status"], "failed")
        self.assertEqual(section["detected_cut_count"], 0)
        self.assertEqual(section["msc"], 3)
        self.assertIn("boundary_ground_truth_missed_cuts_3", payload["failures"])

    def test_one_over_detection_fails(self) -> None:
        payload = self.analyze_with_ground_truth([900, 2700, 3300, 4500])
        section = payload["boundary_ground_truth"]
        self.assertEqual(payload["status"], "failed")
        self.assertEqual(section["over"], 1)
        self.assertEqual(section["over_detected_frames"], [3300])
        self.assertIn("boundary_ground_truth_over_detections_1_exceeds_0", payload["failures"])

    def test_offset_beyond_tolerance_fails_as_missed_plus_over(self) -> None:
        # 2 frames at 30 fps = 66.7 ms > 40 ms effective tolerance.
        payload = self.analyze_with_ground_truth([900, 2702, 4500])
        section = payload["boundary_ground_truth"]
        self.assertEqual(payload["status"], "failed")
        self.assertEqual(section["msc"], 1)
        self.assertEqual(section["over"], 1)

    def test_offset_within_tolerance_passes(self) -> None:
        # 1 frame at 30 fps = 33.3 ms < 40 ms effective tolerance.
        payload = self.analyze_with_ground_truth([900, 2701, 4500])
        section = payload["boundary_ground_truth"]
        self.assertEqual(payload["status"], "passed")
        self.assertEqual(section["msc"], 0)
        self.assertEqual(section["over"], 0)
        self.assertEqual(section["fec"], 1)
        self.assertAlmostEqual(section["max_abs_error_ms"], 1000.0 / 30.0, places=2)

    def test_rejected_detections_are_ignored(self) -> None:
        payload = self.analyze_with_ground_truth(
            [900, 2700, 4500, 5000],
            statuses=["confirmed", "audio_confirmed", "refine_pending", "rejected"],
        )
        section = payload["boundary_ground_truth"]
        self.assertEqual(section["status"], "passed")
        self.assertEqual(section["detected_cut_count"], 3)

    def test_absent_ground_truth_file_skips_gate(self) -> None:
        payload = self.analyze_with_ground_truth([900], ground_truth=None)
        section = payload["boundary_ground_truth"]
        self.assertEqual(section["status"], "skipped")
        self.assertEqual(section["reason"], "ground_truth_file_missing")
        self.assertEqual(payload["status"], "passed")

    def test_unlisted_video_id_skips_gate(self) -> None:
        ground_truth = {"schema": "taption_cut_boundary_ground_truth_v1", "videos": {"other_video.mp4": {"source_fps": 30.0, "expected_cut_frames": [1]}}}
        payload = self.analyze_with_ground_truth([900], ground_truth=ground_truth)
        section = payload["boundary_ground_truth"]
        self.assertEqual(section["status"], "skipped")
        self.assertEqual(section["reason"], "video_id_not_in_ground_truth")
        self.assertEqual(payload["status"], "passed")

    def test_repo_template_fixture_skips_gate(self) -> None:
        template = json.loads((SCRIPT.parent / "fixtures" / "cut_boundary_ground_truth.json").read_text(encoding="utf-8"))
        self.assertEqual(template["schema"], "taption_cut_boundary_ground_truth_v1")
        payload = self.analyze_with_ground_truth([900], ground_truth=template)
        self.assertEqual(payload["boundary_ground_truth"]["status"], "skipped")

    def test_no_ground_truth_argument_keeps_legacy_summary_shape(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            latest = root / "latest.jsonl"
            latest.write_text("\n".join(json.dumps(row) for row in proof_records()) + "\n", encoding="utf-8")
            package = root / "TaptionLogs-20260710.txt.gz"
            with gzip.open(package, "wt", encoding="utf-8") as handle:
                handle.write(package_text())
            payload = MODULE.analyze(latest, None, package)
        self.assertIsNone(payload["boundary_ground_truth"])
        self.assertEqual(payload["status"], "passed")

    def test_device_runner_derives_runtime_identity_from_active_lock(self) -> None:
        runner = (SCRIPT.parent / "run_video_analysis_device_test.sh").read_text(
            encoding="utf-8"
        )
        self.assertIn('export SCHEME="${SCHEME:-Taption Tests}"', runner)
        self.assertIn(
            'export BUNDLE_ID="${BUNDLE_ID:-com.taption.studio.tests}"', runner
        )
        self.assertIn("TaptionCutAnalysisKit.lock.plist", runner)
        self.assertIn("plutil -extract ContractVersion", runner)
        self.assertIn("plutil -extract ContractTag", runner)
        self.assertIn("plutil -extract SourceRevision", runner)
        self.assertNotIn("EXPECTED_CUT_RUNTIME_VERSION:-1.2.0", runner)


if __name__ == "__main__":
    unittest.main()
