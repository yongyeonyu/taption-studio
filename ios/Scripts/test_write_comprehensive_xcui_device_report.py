#!/usr/bin/env python3
from __future__ import annotations

import json
import importlib.util
import subprocess
import tempfile
import unittest
from pathlib import Path


SCRIPT = Path(__file__).with_name("write_comprehensive_xcui_device_report.py")
SPEC = importlib.util.spec_from_file_location("write_comprehensive_xcui_device_report", SCRIPT)
REPORT_MODULE = importlib.util.module_from_spec(SPEC)
assert SPEC and SPEC.loader
SPEC.loader.exec_module(REPORT_MODULE)


class ComprehensiveXCUIDeviceReportTests(unittest.TestCase):
    def run_script(self, report_root: Path, *extra_args: str) -> subprocess.CompletedProcess[str]:
        return subprocess.run(
            [
                "python3",
                str(SCRIPT),
                "--report-root",
                str(report_root),
                "--run-id",
                "fixture-run",
                *extra_args,
            ],
            check=False,
            text=True,
            capture_output=True,
        )

    def write_preflight_blocker(self, report_root: Path, subrun: str) -> None:
        subrun_root = report_root / subrun
        subrun_root.mkdir(parents=True, exist_ok=True)
        (subrun_root / "host-automation-mode-preflight-analysis.json").write_text(
            json.dumps(
                {
                    "preflight_status": "blocked",
                    "preflight_reason": "host_automation_mode_disabled",
                    "failures": ["host_automation_mode_disabled"],
                    "automation_mode_disabled": True,
                    "automation_mode_enabled": False,
                    "authentication_bypass_enabled": True,
                }
            )
            + "\n",
            encoding="utf-8",
        )

    def test_preflight_blocker_does_not_pass_source_log_gate(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            report_root = Path(temp)
            self.write_preflight_blocker(report_root, "touch_keyboard_lhandle")
            self.write_preflight_blocker(report_root, "multitouch_pinch")
            self.write_preflight_blocker(report_root, "two_finger_slice_replay")

            result = self.run_script(report_root)

            self.assertEqual(result.returncode, 5, result.stderr + result.stdout)
            payload = json.loads(
                (report_root / "comprehensive-xcui-device-validation-report.json").read_text(
                    encoding="utf-8"
                )
            )
            self.assertEqual(payload["status"], "failed")
            rows = {row["feature"]: row for row in payload["features"]}
            self.assertEqual(rows["source/log analyzer gates"]["status"], "failed")
            touch = payload["subruns"]["touch_keyboard_lhandle"]
            self.assertFalse(touch["analysis_present"])
            self.assertTrue(touch["blocked_before_test_body"])
            self.assertEqual(touch["preflight_reason"], "host_automation_mode_disabled")
            report_text = (
                report_root / "COMPREHENSIVE_XCUI_DEVICE_VALIDATION_REPORT.md"
            ).read_text(encoding="utf-8")
            self.assertIn("blocked before test body: `True`", report_text)
            self.assertIn("host_automation_mode_disabled", report_text)

    def test_feature_matrix_surfaces_boundary_slice_and_playback_split_rows(self) -> None:
        rows = REPORT_MODULE.feature_matrix(
            {
                "touch_keyboard_lhandle": {
                    "xcresult_result": "Passed",
                    "analysis_failures": [],
                    "analysis_present": True,
                    "screenshot_count": 1,
                    "attachment_text_count": 1,
                    "analysis": {
                        "touch_latency_record_count": 1,
                        "touch_drag_summary_record_count": 1,
                        "touch_move_to_visual_p95_ms": 7.25,
                        "touch_visual_callback_gap_max_ms": 13.5,
                        "xcui_edit_l_handle_drag_count": 1,
                        "xcui_edit_l_handle_ready_size_ok_count": 1,
                        "xcui_touch_keyboard_text_changed_count": 1,
                        "xcui_touch_keyboard_hide_dismiss_count": 1,
                        "xcui_touch_keyboard_timeline_trackpad_visible_follow_count": 1,
                        "xcui_touch_keyboard_trackpad_text_editing_drag_summary_count": 1,
                        "xcui_subtitle_boundary_handle_drag_count": 1,
                        "xcui_subtitle_boundary_handle_drag_nonzero_translation_count": 1,
                        "xcui_subtitle_boundary_handle_drag_target_changed_count": 1,
                        "xcui_trackpad_two_finger_slice_mode_count": 1,
                        "xcui_trackpad_two_finger_slice_visual_count": 1,
                        "xcui_trackpad_two_finger_slice_requested_count": 1,
                        "xcui_trackpad_two_finger_slice_drag_summary_count": 1,
                        "xcui_trackpad_two_finger_slice_model_commit_count": 1,
                        "xcui_trackpad_two_finger_slice_replay_source_count": 4,
                        "xcui_trackpad_two_finger_slice_replay_mode_count": 1,
                        "xcui_trackpad_two_finger_slice_replay_visual_count": 1,
                        "xcui_trackpad_two_finger_slice_replay_requested_count": 1,
                        "xcui_trackpad_two_finger_slice_replay_drag_summary_count": 1,
                        "xcui_trackpad_two_finger_slice_replay_model_commit_count": 1,
                        "touch_window_counts_by_kind_and_playback_state": {
                            "trackpad_pan|stopped": 1,
                            "playhead_drag|playing": 1,
                        },
                        "touch_window_render_packet_sample_counts_by_kind_and_playback_state": {
                            "playhead_drag|playing": 1,
                        },
                        "touch_window_retained_render_cache_hit_counts_by_kind_and_playback_state": {
                            "playhead_drag|playing": 1,
                        },
                        "touch_window_retained_leaf_no_publish_counts_by_kind_and_playback_state": {
                            "trackpad_pan|stopped": 1,
                        },
                    },
                },
                "multitouch_pinch": {
                    "xcresult_result": "Passed",
                    "analysis_failures": [],
                    "analysis_present": True,
                    "analysis": {
                        "xcui_multitouch_two_or_more_touch_count": 1,
                        "xcui_multitouch_pinch_mode_count": 1,
                        "xcui_multitouch_pinch_drag_summary_count": 1,
                        "xcui_multitouch_pinch_model_commit_count": 1,
                        "touch_visual_callback_gap_max_ms": 21.0,
                    },
                },
            },
            include_beta=False,
        )

        rows_by_feature = {row["feature"]: row for row in rows}
        self.assertEqual(rows_by_feature["subtitle boundary handle"]["status"], "passed")
        self.assertEqual(rows_by_feature["two-finger slice"]["status"], "passed")
        self.assertEqual(rows_by_feature["two-finger slice"]["touch_event_source"], "ui_touch")
        self.assertEqual(
            rows_by_feature["two-finger slice"]["touch_surface_event_path"],
            "physical_uikit_callback",
        )
        self.assertEqual(rows_by_feature["two-finger slice replay"]["status"], "passed")
        self.assertIn("internal replay", rows_by_feature["two-finger slice replay"]["evidence"])
        self.assertEqual(rows_by_feature["touch windows playback split"]["status"], "passed")
        self.assertEqual(
            rows_by_feature["touch windows playback split"]["metrics"],
            {
                "touch_window_count_playing": 1,
                "touch_window_count_stopped": 1,
                "touch_render_packet_sample_count_playing": 1,
                "touch_render_packet_sample_count_stopped": 0,
                "touch_retained_render_cache_hit_count_playing": 1,
                "touch_retained_render_cache_hit_count_stopped": 0,
                "touch_retained_leaf_no_publish_count_playing": 0,
                "touch_retained_leaf_no_publish_count_stopped": 1,
            },
        )
        self.assertEqual(
            rows_by_feature["drag"]["metrics"],
            {
                "touch_drag_summary_record_count": 1,
                "touch_move_to_visual_p95_ms": 7.25,
                "touch_visual_callback_gap_max_ms": 21.0,
            },
        )

    def test_feature_matrix_includes_extended_xcui_subruns_in_suite_status(self) -> None:
        subruns = {
            "touch_keyboard_lhandle": {
                "xcresult_result": "Passed",
                "analysis_failures": [],
                "analysis_present": True,
                "screenshot_count": 1,
                "attachment_text_count": 1,
                "analysis": {},
            },
            "multitouch_pinch": {
                "xcresult_result": "Passed",
                "analysis_failures": [],
                "analysis_present": True,
                "analysis": {},
            },
            "two_finger_slice_replay": {
                "xcresult_result": "Passed",
                "analysis_failures": [],
                "analysis_present": True,
                "analysis": {},
            },
            "all_simulator_ui_tests": {
                "xcresult_result": "Failed",
                "xcresult_passed_tests": 81,
                "xcresult_failed_tests": 1,
                "analysis_present": False,
                "analysis_failures": [],
            },
        }

        rows = REPORT_MODULE.feature_matrix(subruns, include_beta=False)
        all_ui = {row["feature"]: row for row in rows}["all simulator-compatible TaptionUITests"]

        self.assertEqual(all_ui["status"], "failed")
        self.assertEqual(all_ui["metrics"], {"passed_tests": 81, "failed_tests": 1})
        self.assertEqual(REPORT_MODULE.suite_status(rows), "failed")

    def test_extended_subrun_requires_clean_analysis_when_declared(self) -> None:
        subruns = {
            "touch_keyboard_lhandle": {
                "xcresult_result": "Passed",
                "analysis_failures": [],
                "analysis_present": True,
                "screenshot_count": 1,
                "attachment_text_count": 1,
                "analysis": {},
            },
            "multitouch_pinch": {
                "xcresult_result": "Passed",
                "analysis_failures": [],
                "analysis_present": True,
                "analysis": {},
            },
            "two_finger_slice_replay": {
                "xcresult_result": "Passed",
                "analysis_failures": [],
                "analysis_present": True,
                "analysis": {},
            },
            "stt_small_prewarm": {
                "xcresult_result": "Passed",
                "xcresult_passed_tests": 1,
                "xcresult_failed_tests": 0,
                "analysis_present": True,
                "analysis_failures": ["missing STT prewarm completed window evidence"],
            },
        }

        rows = REPORT_MODULE.feature_matrix(subruns, include_beta=False)
        stt = {row["feature"]: row for row in rows}["installed Small STT prewarm XCUITest"]

        self.assertEqual(stt["status"], "failed")

    def test_video_analysis_beta_requires_internal_analysis(self) -> None:
        subruns = {
            "touch_keyboard_lhandle": {"xcresult_result": "Passed", "analysis": {}, "analysis_present": True, "analysis_failures": []},
            "multitouch_pinch": {"xcresult_result": "Passed", "analysis": {}, "analysis_present": True, "analysis_failures": []},
            "two_finger_slice_replay": {"xcresult_result": "Passed", "analysis": {}, "analysis_present": True, "analysis_failures": []},
            "video_analysis_menu_storage": {"xcresult_result": "Passed", "xcresult_failed_tests": 0, "analysis_present": False, "analysis_failures": []},
            "video_analysis_beta": {
                "xcresult_result": None,
                "xcresult_failed_tests": None,
                "analysis_present": True,
                "analysis_failures": ["subtitle_track_wiped_all"],
                "analysis": {},
            },
        }

        rows = REPORT_MODULE.feature_matrix(subruns, include_beta=False)
        beta = {row["feature"]: row for row in rows}["video analysis internal proof"]
        self.assertEqual(beta["status"], "failed")

    def test_markdown_report_surfaces_drag_metrics(self) -> None:
        report = REPORT_MODULE.markdown_report(
            "fixture-run",
            {},
            [
                {
                    "feature": "drag",
                    "status": "passed",
                    "evidence": "trackpad drag summary",
                    "metrics": {
                        "touch_move_to_visual_p95_ms": 7.25,
                        "touch_visual_callback_gap_max_ms": 13.5,
                    },
                }
            ],
        )

        self.assertIn("| Feature | Status | Evidence | Metrics |", report)
        self.assertIn("`touch_move_to_visual_p95_ms`=7.25", report)
        self.assertIn("`touch_visual_callback_gap_max_ms`=13.5", report)

    def test_feature_matrix_playback_split_metrics_keep_zero_state_counts(self) -> None:
        rows = REPORT_MODULE.feature_matrix(
            {
                "touch_keyboard_lhandle": {
                    "xcresult_result": "Passed",
                    "analysis_failures": [],
                    "analysis_present": True,
                    "analysis": {
                        "touch_window_counts_by_kind_and_playback_state": {
                            "trackpad_pan|playing": 2,
                        },
                        "touch_window_render_packet_sample_counts_by_kind_and_playback_state": {
                            "trackpad_pan|playing": 3,
                        },
                        "touch_window_retained_render_cache_hit_counts_by_kind_and_playback_state": {
                            "trackpad_pan|playing": 4,
                        },
                    },
                },
                "multitouch_pinch": {
                    "xcresult_result": "Passed",
                    "analysis_failures": [],
                    "analysis_present": True,
                    "analysis": {},
                },
            },
            include_beta=False,
        )

        row = {row["feature"]: row for row in rows}["touch windows playback split"]
        self.assertEqual(row["status"], "failed")
        self.assertEqual(
            row["metrics"],
            {
                "touch_window_count_playing": 2,
                "touch_window_count_stopped": 0,
                "touch_render_packet_sample_count_playing": 3,
                "touch_render_packet_sample_count_stopped": 0,
                "touch_retained_render_cache_hit_count_playing": 4,
                "touch_retained_render_cache_hit_count_stopped": 0,
            },
        )

    def test_feature_matrix_keeps_physical_slice_manual_when_replay_passes(self) -> None:
        rows = REPORT_MODULE.feature_matrix(
            {
                "touch_keyboard_lhandle": {
                    "xcresult_result": "Passed",
                    "analysis_failures": [],
                    "analysis_present": True,
                    "analysis": {},
                },
                "multitouch_pinch": {
                    "xcresult_result": "Passed",
                    "analysis_failures": [],
                    "analysis_present": True,
                    "analysis": {},
                },
                "two_finger_slice_replay": {
                    "xcresult_result": "Passed",
                    "analysis_failures": [],
                    "analysis_present": True,
                    "analysis": {
                        "xcui_trackpad_two_finger_slice_replay_source_count": 6,
                        "xcui_trackpad_two_finger_slice_replay_mode_count": 2,
                        "xcui_trackpad_two_finger_slice_replay_visual_count": 2,
                        "xcui_trackpad_two_finger_slice_replay_requested_count": 1,
                        "xcui_trackpad_two_finger_slice_replay_drag_summary_count": 1,
                        "xcui_trackpad_two_finger_slice_replay_model_commit_count": 1,
                    },
                },
            },
            include_beta=False,
        )

        rows_by_feature = {row["feature"]: row for row in rows}
        self.assertEqual(rows_by_feature["two-finger slice"]["status"], "manual_required")
        self.assertNotIn("touch_event_source", rows_by_feature["two-finger slice"])
        self.assertNotIn("touch_surface_event_path", rows_by_feature["two-finger slice"])
        self.assertEqual(rows_by_feature["two-finger slice replay"]["status"], "passed")
        self.assertEqual(
            REPORT_MODULE.suite_status([
                {"status": "passed"},
                {"status": "manual_required"},
            ]),
            "passed_with_manual_physical_slice_gap",
        )

    def test_feature_matrix_rejects_two_finger_slice_without_model_commit(self) -> None:
        rows = REPORT_MODULE.feature_matrix(
            {
                "touch_keyboard_lhandle": {
                    "xcresult_result": "Passed",
                    "analysis_failures": [],
                    "analysis_present": True,
                    "analysis": {
                        "xcui_trackpad_two_finger_slice_mode_count": 1,
                        "xcui_trackpad_two_finger_slice_visual_count": 1,
                        "xcui_trackpad_two_finger_slice_requested_count": 1,
                        "xcui_trackpad_two_finger_slice_drag_summary_count": 1,
                    },
                },
                "multitouch_pinch": {
                    "xcresult_result": "Passed",
                    "analysis_failures": [],
                    "analysis_present": True,
                    "analysis": {},
                },
            },
            include_beta=False,
        )

        rows_by_feature = {row["feature"]: row for row in rows}
        self.assertEqual(rows_by_feature["two-finger slice"]["status"], "failed")
        self.assertNotIn("touch_event_source", rows_by_feature["two-finger slice"])
        self.assertNotIn("touch_surface_event_path", rows_by_feature["two-finger slice"])
        self.assertEqual(rows_by_feature["two-finger slice replay"]["status"], "failed")


if __name__ == "__main__":
    unittest.main()
