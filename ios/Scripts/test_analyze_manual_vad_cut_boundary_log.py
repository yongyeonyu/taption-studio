import json
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path


SCRIPT = Path(__file__).with_name("analyze_manual_vad_cut_boundary_log.py")


def write_log(records: list[dict]) -> Path:
    handle = tempfile.NamedTemporaryFile("w", encoding="utf-8", suffix=".jsonl", delete=False)
    with handle:
        for record in records:
            handle.write(json.dumps(record) + "\n")
    return Path(handle.name)


def valid_records() -> list[dict]:
    return [
        {
            "event": "cut_boundary_manual_vad_scan_started",
            "source": "manual_vad_provisional_detection",
            "source_name": "clip.mov",
            "reason": "manual",
            "total_frames": 300,
            "fps": 30.0,
            "duration_sec": 10.0,
        },
        {
            "event": "cut_boundary_manual_vad_candidate_verified",
            "source": "manual_vad_precise_detection",
            "detector_stage": "follower",
            "source_name": "clip.mov",
            "status": "confirmed",
            "timeline_frame": 60,
            "provisional_frame": 59,
            "timeline_sec": 2.0,
            "source_fps": 30.0,
            "total_frames": 300,
        },
        {
            "event": "cut_boundary_manual_vad_candidate_verified",
            "source": "manual_vad_precise_detection",
            "detector_stage": "follower",
            "source_name": "clip.mov",
            "status": "refine_pending",
            "timeline_frame": 120,
            "provisional_frame": 120,
            "timeline_sec": 4.0,
            "source_fps": 30.0,
            "total_frames": 300,
        },
        {
            "event": "cut_boundary_manual_vad_candidate_verified",
            "source": "manual_vad_precise_detection",
            "detector_stage": "follower",
            "source_name": "clip.mov",
            "status": "rejected",
            "rejection_reason": "same_scene_veto",
            "timeline_frame": 180,
            "provisional_frame": 181,
            "timeline_sec": 6.0,
            "source_fps": 30.0,
            "total_frames": 300,
        },
        {
            "event": "cut_boundary_manual_vad_scan_completed",
            "source": "manual_vad_provisional_detection",
            "source_name": "clip.mov",
            "reason": "manual",
            "detected_frame_count": 3,
            "confirmed_frame_count": 1,
            "refine_pending_frame_count": 1,
            "rejected_frame_count": 1,
            "sample_count": 48,
            "verification_sample_count": 12,
            "elapsed_sec": 0.25,
            "status": "ok",
        },
        {
            "event": "cut_boundary_candidate_store_updated",
            "source": "manual_vad_provisional_detection",
            "status": "ok",
            "total_frames": 300,
            "candidate_count": 4,
            "cut_exact_candidate_count": 2,
            "cut_detected_candidate_count": 2,
            "confirmed_frame_count": 1,
            "refine_pending_frame_count": 1,
            "rejected_frame_count": 1,
            "sample_count": 48,
            "verification_sample_count": 12,
            "preserved_existing_exact_candidates": True,
            "preserved_existing_exact_candidate_frames": True,
            "immutable_candidate_array": True,
        },
    ]


def valid_ruler_edit_records() -> list[dict]:
    return valid_records() + [
        {
            "event": "cut_boundary_handle_drag_committed",
            "from_frame": 60,
            "to_frame": 72,
            "frame": 72,
            "kind": "cut_detected",
            "source_fps": 24.0,
            "total_frames": 240,
            "status": "ok",
            "refused": False,
            "reason": "ok",
        },
        {
            "event": "cut_boundary_manual_added",
            "from_frame": 96,
            "to_frame": 96,
            "frame": 96,
            "kind": "cut_exact",
            "source_fps": 24.0,
            "total_frames": 240,
            "status": "ok",
            "refused": False,
            "reason": "ok",
        },
        {
            "event": "cut_boundary_manual_deleted",
            "from_frame": 132,
            "to_frame": 132,
            "frame": 132,
            "kind": "cut_detected",
            "source_fps": 24.0,
            "total_frames": 240,
            "status": "ok",
            "refused": False,
            "reason": "ok",
        },
        {
            "event": "cut_boundary_edit_no_overwrite",
            "frame": 144,
            "blocked_by_exact_frame": 144,
            "source_fps": 24.0,
        },
    ]


class ManualVADCutBoundaryLogAnalyzerTests(unittest.TestCase):
    def run_script(self, records: list[dict], *extra: str) -> subprocess.CompletedProcess[str]:
        path = write_log(records)
        return subprocess.run(
            [sys.executable, str(SCRIPT), str(path), *extra],
            text=True,
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            check=False,
        )

    def payload(self, result: subprocess.CompletedProcess[str]) -> dict:
        return json.loads(result.stdout)

    def test_accepts_confirmed_refine_rejected_and_no_overwrite_manual_vad_proof(self) -> None:
        result = self.run_script(
            valid_records(),
            "--require-confirmed",
            "--require-refine-pending",
            "--require-rejected",
            "--require-preserved-existing-exact",
            "--require-no-overwrite",
        )

        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        payload = self.payload(result)
        self.assertEqual(payload["status"], "pass")
        self.assertEqual(payload["candidate_status_counts"]["confirmed"], 1)
        self.assertEqual(payload["candidate_status_counts"]["refine_pending"], 1)
        self.assertEqual(payload["candidate_status_counts"]["rejected"], 1)
        self.assertTrue(payload["preserved_existing_exact_candidate_frames_all"])

    def test_fails_when_source_fps_timeline_semantics_are_wrong(self) -> None:
        records = valid_records()
        records[1]["timeline_sec"] = 2.2

        result = self.run_script(records, "--require-confirmed")

        self.assertEqual(result.returncode, 5)
        self.assertIn(
            "manual_vad_candidate_timeline_sec_source_fps_mismatch_count_1",
            self.payload(result)["failures"],
        )

    def test_fails_when_existing_exact_frames_are_not_preserved(self) -> None:
        records = valid_records()
        records[-1]["preserved_existing_exact_candidate_frames"] = False

        result = self.run_script(
            records,
            "--require-preserved-existing-exact",
            "--require-no-overwrite",
        )

        self.assertEqual(result.returncode, 5)
        failures = self.payload(result)["failures"]
        self.assertIn("manual_vad_existing_exact_candidate_frames_not_preserved", failures)
        self.assertIn("manual_vad_store_overwrote_existing_exact_candidate_frames", failures)

    def test_fails_when_rejected_candidate_lacks_reason(self) -> None:
        records = valid_records()
        del records[3]["rejection_reason"]

        result = self.run_script(records, "--require-rejected")

        self.assertEqual(result.returncode, 5)
        self.assertIn(
            "manual_vad_rejected_candidate_missing_reason_count_1",
            self.payload(result)["failures"],
        )

    def test_fails_closed_when_required_confirmed_candidate_is_missing(self) -> None:
        records = [record for record in valid_records() if record.get("status") != "confirmed"]

        result = self.run_script(records, "--require-confirmed")

        self.assertEqual(result.returncode, 5)
        self.assertIn("missing_confirmed_manual_vad_cut_candidate", self.payload(result)["failures"])

    def test_accepts_required_ruler_cut_boundary_editing_events(self) -> None:
        result = self.run_script(valid_ruler_edit_records(), "--require-ruler-editing")

        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        payload = self.payload(result)
        self.assertEqual(payload["event_counts"]["cut_boundary_handle_drag_committed"], 1)
        self.assertEqual(payload["event_counts"]["cut_boundary_manual_added"], 1)
        self.assertEqual(payload["event_counts"]["cut_boundary_manual_deleted"], 1)
        self.assertEqual(payload["event_counts"]["cut_boundary_edit_no_overwrite"], 1)
        self.assertTrue(payload["proof_boundary"]["connected_ipad_ruler_cut_boundary_editing_required"])

    def test_fails_closed_when_ruler_edit_source_fps_is_missing(self) -> None:
        records = valid_ruler_edit_records()
        del records[-4]["source_fps"]

        result = self.run_script(records, "--require-ruler-editing")

        self.assertEqual(result.returncode, 5)
        self.assertIn(
            "cut_boundary_handle_drag_committed_missing_source_fps",
            self.payload(result)["failures"],
        )


if __name__ == "__main__":
    unittest.main()
