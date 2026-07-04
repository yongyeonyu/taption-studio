#!/usr/bin/env python3
from __future__ import annotations

import json
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest


SCRIPT = Path(__file__).with_name("analyze_nle_perceived_delay.py")


class AnalyzeNLEPerceivedDelayTests(unittest.TestCase):
    def write_log(self, directory: Path, name: str, records: list[dict]) -> Path:
        path = directory / name
        path.write_text(
            "".join(json.dumps(record, sort_keys=True) + "\n" for record in records),
            encoding="utf-8",
        )
        return path

    def run_analyzer(self, log: Path, *args: str) -> subprocess.CompletedProcess[str]:
        return subprocess.run(
            [sys.executable, str(SCRIPT), "--log", str(log), *args],
            check=False,
            text=True,
            capture_output=True,
        )

    def test_passes_required_nle_delay_events_with_thresholds(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            log = self.write_log(
                root,
                "latest.jsonl",
                [
                    {
                        "event": "nle_multiclip_timeline_updated",
                        "status": "ok",
                        "multiclip_import_elapsed_ms": 12,
                    },
                    {
                        "event": "nle_clip_focus_changed",
                        "status": "ok",
                        "clip_focus_elapsed_ms": 4,
                    },
                    {
                        "event": "nle_clip_deleted",
                        "status": "ok",
                        "clip_delete_elapsed_ms": 7,
                    },
                    {
                        "event": "nle_clip_joined",
                        "status": "ok",
                        "clip_join_elapsed_ms": 9,
                    },
                    {
                        "event": "nle_clip_merge_proposal_popup_presented",
                        "allows_merge": True,
                    },
                    {
                        "event": "nle_multisource_composition_rebuild_completed",
                        "status": "ok",
                        "composition_rebuild_elapsed_ms": 55,
                    },
                    {
                        "event": "waveform_loaded",
                        "status": "ok",
                        "elapsed_ms": 140,
                    },
                    {
                        "event": "waveform_partial_loaded",
                        "status": "partial",
                        "elapsed_ms": 40,
                    },
                    {
                        "event": "waveform_speech_region_loaded",
                        "status": "ok",
                        "elapsed_ms": 130,
                    },
                    {
                        "event": "nle_multisource_waveform_vad_combined_load_completed",
                        "status": "ok",
                        "load_mode": "combined_waveform_speech_region",
                        "used_combined_reader": True,
                        "cache_hit": False,
                        "waveform_elapsed_ms": 82,
                        "speech_region_elapsed_ms": 83,
                        "peak_count": 420,
                        "range_count": 3,
                    },
                    {
                        "event": "swiftui_playback_publish_budget",
                        "status": "ok",
                        "is_playing": True,
                        "is_c109_playback_position_coalescing_active": True,
                        "is_c110_localized_boundary_visual_transaction_active": True,
                        "is_c111_root_active_subtitle_publish_suppression_active": True,
                        "is_c117_boundary_position_publish_reducer_active": True,
                        "is_c127_active_subtitle_sync_diagnostic_coalescing_active": True,
                        "is_c129_playback_deferral_active": True,
                        "current_frame": 120,
                        "swiftui_publish_event_count": 0,
                        "active_subtitle_projection_reuse_count": 58,
                        "playback_position_publish_count": 21,
                        "playback_position_publish_skip_count": 1,
                        "c109_playback_position_publish_interval_ms": 66.6667,
                        "c109_playback_position_publish_coalesced_count": 37,
                        "c109_boundary_position_publish_coalesced_count": 1,
                        "c117_playback_position_publish_count": 21,
                        "c117_boundary_position_publish_attempt_count": 1,
                        "c117_boundary_position_publish_suppressed_count": 2,
                        "c117_boundary_position_publish_sent_count": 1,
                        "c111_budget_root_active_subtitle_publish_count": 0,
                        "c111_budget_root_active_subtitle_publish_suppressed_count": 1,
                        "c111_budget_visual_transaction_bus_publish_count": 1,
                        "c128_playback_boundary_snapshot_lookup_ms_max": 0.006,
                    },
                ],
            )
            result = self.run_analyzer(
                log,
                "--require-event",
                "multiclip_import",
                "--require-event",
                "clip_focus",
                "--require-event",
                "clip_delete",
                "--require-event",
                "clip_join",
                "--require-event",
                "clip_merge_popup",
                "--require-event",
                "composition_rebuild",
                "--require-event",
                "waveform_load",
                "--require-event",
                "waveform_first_visible",
                "--require-event",
                "vad_load",
                "--require-event",
                "combined_waveform_vad_load",
                "--require-event",
                "playback_publish",
                "--max-operation-elapsed-ms",
                "100",
                "--max-composition-rebuild-elapsed-ms",
                "120",
                "--max-waveform-elapsed-ms",
                "200",
                "--max-vad-elapsed-ms",
                "200",
            )

        self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
        payload = json.loads(result.stdout)
        self.assertEqual(payload["failures"], [])
        self.assertEqual(payload["summaries"]["clip_focus"]["elapsed_max_ms"], 4)
        self.assertEqual(payload["summaries"]["composition_rebuild"]["elapsed_p95_ms"], 55)
        self.assertEqual(payload["summaries"]["waveform_first_visible"]["elapsed_max_ms"], 40)
        self.assertEqual(payload["summaries"]["combined_waveform_vad_load"]["elapsed_max_ms"], 82)
        self.assertEqual(
            payload["summaries"]["combined_waveform_vad_load"]["numeric_fields"]["range_count"]["max"],
            3,
        )
        self.assertEqual(
            payload["summaries"]["playback_publish"]["numeric_fields"]["playback_position_publish_count"]["max"],
            21,
        )
        self.assertEqual(
            payload["summaries"]["playback_publish"]["numeric_fields"]["swiftui_publish_event_count"]["max"],
            0,
        )

    def test_rejects_missing_required_event_and_elapsed_field(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            log = self.write_log(
                root,
                "latest.jsonl",
                [
                    {
                        "event": "nle_clip_focus_changed",
                        "status": "ok",
                    }
                ],
            )
            result = self.run_analyzer(
                log,
                "--require-event",
                "multiclip_import",
                "--require-event",
                "clip_focus",
            )

        self.assertEqual(result.returncode, 5)
        payload = json.loads(result.stdout)
        self.assertIn("missing_required_event_multiclip_import", payload["failures"])
        self.assertIn("missing_elapsed_field_clip_focus_clip_focus_elapsed_ms", payload["failures"])

    def test_rejects_elapsed_threshold_violation(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            log = self.write_log(
                root,
                "latest.jsonl",
                [
                    {
                        "event": "nle_clip_deleted",
                        "status": "ok",
                        "clip_delete_elapsed_ms": 350,
                    }
                ],
            )
            result = self.run_analyzer(
                log,
                "--require-event",
                "clip_delete",
                "--max-operation-elapsed-ms",
                "120",
            )

        self.assertEqual(result.returncode, 5)
        payload = json.loads(result.stdout)
        self.assertIn(
            "clip_delete_clip_delete_elapsed_ms_too_high_value_350_max_120",
            payload["failures"],
        )

    def test_waveform_first_visible_threshold_uses_earliest_partial(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            log = self.write_log(
                root,
                "latest.jsonl",
                [
                    {
                        "event": "waveform_partial_loaded",
                        "status": "partial",
                        "elapsed_ms": 42,
                    },
                    {
                        "event": "waveform_partial_loaded",
                        "status": "partial",
                        "elapsed_ms": 2672,
                    },
                ],
            )
            result = self.run_analyzer(
                log,
                "--require-event",
                "waveform_first_visible",
                "--max-waveform-elapsed-ms",
                "1500",
            )

        self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
        payload = json.loads(result.stdout)
        self.assertEqual(payload["failures"], [])
        self.assertEqual(payload["summaries"]["waveform_first_visible"]["elapsed_min_ms"], 42)
        self.assertEqual(payload["summaries"]["waveform_first_visible"]["elapsed_max_ms"], 2672)

    def test_rejects_combined_waveform_vad_speech_elapsed_threshold(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            log = self.write_log(
                root,
                "latest.jsonl",
                [
                    {
                        "event": "nle_multisource_waveform_vad_combined_load_completed",
                        "status": "ok",
                        "load_mode": "combined_waveform_speech_region",
                        "used_combined_reader": True,
                        "cache_hit": False,
                        "waveform_elapsed_ms": 90,
                        "speech_region_elapsed_ms": 1800,
                        "peak_count": 120,
                        "range_count": 2,
                    }
                ],
            )
            result = self.run_analyzer(
                log,
                "--require-event",
                "combined_waveform_vad_load",
                "--max-vad-elapsed-ms",
                "1500",
            )

        self.assertEqual(result.returncode, 5)
        payload = json.loads(result.stdout)
        self.assertIn(
            "combined_waveform_vad_load_speech_region_elapsed_ms_too_high_value_1800_max_1500",
            payload["failures"],
        )

    def test_rejects_combined_waveform_vad_event_missing_required_fields(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            log = self.write_log(
                root,
                "latest.jsonl",
                [
                    {
                        "event": "nle_multisource_waveform_vad_combined_load_completed",
                        "status": "ok",
                        "load_mode": "waveform_only",
                        "used_combined_reader": False,
                        "waveform_elapsed_ms": 90,
                    }
                ],
            )
            result = self.run_analyzer(
                log,
                "--require-event",
                "combined_waveform_vad_load",
            )

        self.assertEqual(result.returncode, 5)
        payload = json.loads(result.stdout)
        self.assertIn(
            "missing_required_field_combined_waveform_vad_load_cache_hit",
            payload["failures"],
        )
        self.assertIn(
            "missing_required_value_combined_waveform_vad_load_load_mode_combined_waveform_speech_region",
            payload["failures"],
        )
        self.assertIn(
            "missing_required_value_combined_waveform_vad_load_used_combined_reader_true",
            payload["failures"],
        )
        self.assertIn(
            "missing_numeric_field_combined_waveform_vad_load_speech_region_elapsed_ms",
            payload["failures"],
        )

    def test_rejects_playback_publish_missing_budget_contract(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            log = self.write_log(
                root,
                "latest.jsonl",
                [
                    {
                        "event": "swiftui_playback_publish_budget",
                        "status": "ok",
                        "is_playing": False,
                        "is_c109_playback_position_coalescing_active": True,
                        "playback_position_publish_count": 1,
                    }
                ],
            )
            result = self.run_analyzer(
                log,
                "--require-event",
                "playback_publish",
            )

        self.assertEqual(result.returncode, 5)
        payload = json.loads(result.stdout)
        self.assertIn(
            "missing_required_value_playback_publish_is_playing_true",
            payload["failures"],
        )
        self.assertIn(
            "missing_required_value_playback_publish_is_c117_boundary_position_publish_reducer_active_true",
            payload["failures"],
        )
        self.assertIn(
            "missing_numeric_field_playback_publish_swiftui_publish_event_count",
            payload["failures"],
        )
        self.assertIn(
            "missing_numeric_field_playback_publish_c109_playback_position_publish_interval_ms",
            payload["failures"],
        )

    def test_rejects_playback_publish_budget_thresholds(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            log = self.write_log(
                root,
                "latest.jsonl",
                [
                    {
                        "event": "swiftui_playback_publish_budget",
                        "status": "ok",
                        "is_playing": True,
                        "is_c109_playback_position_coalescing_active": True,
                        "is_c110_localized_boundary_visual_transaction_active": True,
                        "is_c111_root_active_subtitle_publish_suppression_active": True,
                        "is_c117_boundary_position_publish_reducer_active": True,
                        "is_c127_active_subtitle_sync_diagnostic_coalescing_active": True,
                        "is_c129_playback_deferral_active": True,
                        "current_frame": 33,
                        "swiftui_publish_event_count": 1,
                        "active_subtitle_projection_reuse_count": 0,
                        "playback_position_publish_count": 33,
                        "playback_position_publish_skip_count": 0,
                        "c109_playback_position_publish_interval_ms": 80,
                        "c109_playback_position_publish_coalesced_count": 0,
                        "c109_boundary_position_publish_coalesced_count": 0,
                        "c117_playback_position_publish_count": 33,
                        "c117_boundary_position_publish_attempt_count": 0,
                        "c117_boundary_position_publish_suppressed_count": 0,
                        "c117_boundary_position_publish_sent_count": 2,
                        "c111_budget_root_active_subtitle_publish_count": 0,
                        "c111_budget_root_active_subtitle_publish_suppressed_count": 0,
                        "c111_budget_visual_transaction_bus_publish_count": 2,
                        "c128_playback_boundary_snapshot_lookup_ms_max": 9,
                    }
                ],
            )
            result = self.run_analyzer(
                log,
                "--require-event",
                "playback_publish",
            )

        self.assertEqual(result.returncode, 5)
        payload = json.loads(result.stdout)
        self.assertIn(
            "playback_publish_swiftui_publish_event_count_too_high_value_1_max_0",
            payload["failures"],
        )
        self.assertIn(
            "playback_publish_playback_position_publish_count_too_high_value_33_max_32",
            payload["failures"],
        )
        self.assertIn(
            "playback_publish_c128_playback_boundary_snapshot_lookup_ms_max_too_high_value_9_max_8",
            payload["failures"],
        )

    def test_rejects_invalid_json_records(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            log = root / "latest.jsonl"
            log.write_text("{not-json}\n", encoding="utf-8")
            result = self.run_analyzer(
                log,
                "--require-event",
                "clip_focus",
            )

        self.assertEqual(result.returncode, 5)
        payload = json.loads(result.stdout)
        self.assertEqual(payload["invalid_json_record_count"], 1)
        self.assertIn("invalid_json_record_present", payload["failures"])

    def test_rejects_missing_required_event_contract(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            log = self.write_log(
                root,
                "latest.jsonl",
                [
                    {
                        "event": "nle_clip_focus_changed",
                        "status": "ok",
                        "clip_focus_elapsed_ms": 3,
                    }
                ],
            )
            result = self.run_analyzer(log)

        self.assertEqual(result.returncode, 5)
        payload = json.loads(result.stdout)
        self.assertIn("missing_required_event_contract", payload["failures"])

    def test_rejects_empty_log(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            log = root / "latest.jsonl"
            log.write_text("", encoding="utf-8")
            result = self.run_analyzer(
                log,
                "--require-event",
                "clip_focus",
            )

        self.assertEqual(result.returncode, 5)
        payload = json.loads(result.stdout)
        self.assertEqual(payload["record_count"], 0)
        self.assertIn("no_log_records_present", payload["failures"])
        self.assertIn("missing_required_event_clip_focus", payload["failures"])


if __name__ == "__main__":
    unittest.main()
