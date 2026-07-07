#!/usr/bin/env python3

from __future__ import annotations

import json
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest


REPO_ROOT = Path(__file__).resolve().parents[2]
SCRIPT = REPO_ROOT / "ios/Scripts/audit_live_action_item_gates.py"


def run_audit(
    status_text: str,
    *extra: str,
    lock_state_text: str | None = None,
    developer_tools_status_text: str | None = None,
    xcui_log_text: str | None = None,
    touch_analysis: dict | None = None,
    slice_analysis: dict | None = None,
    comprehensive_report: dict | None = None,
) -> subprocess.CompletedProcess[str]:
    with tempfile.TemporaryDirectory() as temp:
        report_dir = Path(temp)
        status_log = Path(temp) / "host-automation-mode.log"
        status_log.write_text(status_text, encoding="utf-8")
        if xcui_log_text is not None:
            xcui_log = Path(temp) / "xcui-device-test.log"
            xcui_log.write_text(xcui_log_text, encoding="utf-8")
        report_args: list[str] = []
        if touch_analysis is not None:
            analysis_path = report_dir / "touch-keyboard-xcui-analysis.json"
            analysis_path.write_text(
                json.dumps(touch_analysis, sort_keys=True) + "\ntrailing summary line\n",
                encoding="utf-8",
            )
        if slice_analysis is not None:
            analysis_path = report_dir / "two-finger-slice-xcui-analysis.json"
            analysis_path.write_text(
                json.dumps(slice_analysis, sort_keys=True) + "\ntrailing summary line\n",
                encoding="utf-8",
            )
        if touch_analysis is not None or slice_analysis is not None:
            report_args = ["--report-dir", str(report_dir)]
        if comprehensive_report is not None:
            comprehensive_path = report_dir / "comprehensive-xcui-device-validation-report.json"
            comprehensive_path.write_text(
                json.dumps(comprehensive_report, sort_keys=True) + "\n",
                encoding="utf-8",
            )
            report_args = ["--report-dir", str(report_dir)]
        developer_tools_args: list[str] = []
        if developer_tools_status_text is not None:
            developer_tools_log = Path(temp) / "host-developer-tools-security.log"
            developer_tools_log.write_text(developer_tools_status_text, encoding="utf-8")
            developer_tools_args = ["--developer-tools-status-log", str(developer_tools_log)]
        lock_state_args: list[str] = []
        if lock_state_text is not None:
            lock_state_log = Path(temp) / "device-lock-state.log"
            lock_state_log.write_text(lock_state_text, encoding="utf-8")
            lock_state_args = ["--device-lock-state-log", str(lock_state_log)]
        return subprocess.run(
            [
                sys.executable,
                str(SCRIPT),
                "--repo-root",
                str(REPO_ROOT),
                "--host-automation-status-log",
                str(status_log),
                *report_args,
                *developer_tools_args,
                *lock_state_args,
                *extra,
            ],
            check=False,
            text=True,
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
        )


class LiveActionItemGateAuditTests(unittest.TestCase):
    def test_current_repo_live_items_are_accounted_with_disabled_automation(self) -> None:
        completed = run_audit(
            "Automation Mode is disabled.\n"
            "This device DOES NOT REQUIRE user authentication to enable Automation Mode.\n",
            "--require-accounted",
        )

        self.assertEqual(completed.returncode, 0, completed.stderr + completed.stdout)
        payload = json.loads(completed.stdout)
        self.assertEqual(payload["schema"], "taption.live_action_item_gates.v1")
        self.assertEqual(payload["status"], "blocked_external_gates")
        self.assertTrue(payload["all_local_gates_accounted"])
        self.assertEqual(payload["item_count"], 16)
        self.assertEqual(len(payload["action_items_order"]), 16)
        self.assertEqual(payload["missing_audit_items"], [])
        self.assertEqual(payload["audit_items_not_in_action_items"], [])
        items = {item["id"]: item for item in payload["items"]}
        self.assertEqual(
            items["nle-render-engine-restructure-retained-surfaces"]["status"],
            "blocked",
        )
        self.assertTrue(
            items["nle-render-engine-restructure-retained-surfaces"]["safely_blocked"]
        )
        self.assertIn(
            "slice1_connected_ipad_go_no_go_proof_missing",
            items["nle-render-engine-restructure-retained-surfaces"]["blocked_reasons"],
        )
        self.assertNotIn(
            "slice0_remaining_local_gates_missing",
            items["nle-render-engine-restructure-retained-surfaces"]["blocked_reasons"],
        )
        nle_facts = items["nle-render-engine-restructure-retained-surfaces"]["facts"]
        self.assertTrue(nle_facts["simulator_screenshot_capture"]["accepted"])
        self.assertEqual(
            nle_facts["simulator_screenshot_capture"]["compare_diff_pixel_count"],
            0,
        )
        self.assertTrue(nle_facts["timeline_drag_preview_payload_guard"]["accepted"])
        self.assertEqual(
            nle_facts["timeline_drag_preview_payload_guard"]["event_schema_changed"],
            False,
        )
        self.assertTrue(nle_facts["launch_resolved_flag_freeze"]["accepted"])
        self.assertEqual(
            nle_facts["launch_resolved_flag_freeze"]["setenv_false_confidence_removed"],
            True,
        )
        self.assertTrue(nle_facts["nle_cache_lane_freeze"]["accepted"])
        self.assertEqual(nle_facts["nle_cache_lane_freeze"]["finding_count"], 0)
        self.assertNotIn(
            "vDSP waveform extraction",
            " ".join(items["nle-render-engine-restructure-retained-surfaces"]["next_unblock_actions"]),
        )
        self.assertNotIn(
            "actual screenshot captures",
            " ".join(items["nle-render-engine-restructure-retained-surfaces"]["next_unblock_actions"]),
        )
        self.assertNotIn(
            "timeline_drag_preview_updated payload/sink guard",
            " ".join(items["nle-render-engine-restructure-retained-surfaces"]["next_unblock_actions"]),
        )
        self.assertNotIn(
            "launch-resolved flag freeze",
            " ".join(items["nle-render-engine-restructure-retained-surfaces"]["next_unblock_actions"]),
        )
        self.assertNotIn(
            "C1xx cache-lane freeze",
            " ".join(items["nle-render-engine-restructure-retained-surfaces"]["next_unblock_actions"]),
        )
        self.assertEqual(
            items["touch-latency-procreate-class-input-pipeline"]["status"],
            "ready_for_device_proof",
        )
        self.assertNotIn(
            "host_automation_mode_disabled",
            items["touch-latency-procreate-class-input-pipeline"]["blocked_reasons"],
        )
        self.assertNotIn(
            "connected_device_lock_state_not_checked",
            items["touch-latency-procreate-class-input-pipeline"]["blocked_reasons"],
        )
        self.assertEqual(
            items["touch-latency-procreate-class-input-pipeline"]["facts"]["device_lock"][
                "source"
            ],
            "log",
        )
        self.assertIn(
            "connected_ipad_device_lock_state_20260707.log",
            items["touch-latency-procreate-class-input-pipeline"]["facts"]["device_lock"][
                "lock_state_log"
            ],
        )
        self.assertTrue(
            items["touch-latency-procreate-class-input-pipeline"]["facts"]["host_automation"][
                "automation_mode_on_demand_allowed"
            ]
        )
        self.assertTrue(items["touch-latency-procreate-class-input-pipeline"]["next_unblock_actions"])
        self.assertEqual(
            items["project-open-time-to-interactive-and-browser-tap-feedback"]["status"],
            "blocked",
        )
        self.assertTrue(
            items["project-open-time-to-interactive-and-browser-tap-feedback"]["safely_blocked"]
        )
        self.assertNotIn(
            "project_open_timing_instrumentation_missing",
            items["project-open-time-to-interactive-and-browser-tap-feedback"]["blocked_reasons"],
        )
        self.assertNotIn(
            "project_open_progressive_loading_not_implemented",
            items["project-open-time-to-interactive-and-browser-tap-feedback"]["blocked_reasons"],
        )
        self.assertNotIn(
            "project_open_timing_gate_missing",
            items["project-open-time-to-interactive-and-browser-tap-feedback"]["blocked_reasons"],
        )
        self.assertNotIn(
            "project_browser_pressed_feedback_missing",
            items["project-open-time-to-interactive-and-browser-tap-feedback"]["blocked_reasons"],
        )
        self.assertTrue(
            items["project-open-time-to-interactive-and-browser-tap-feedback"]["facts"][
                "project_open_timing_gate_present"
            ]
        )
        self.assertTrue(
            items["project-open-time-to-interactive-and-browser-tap-feedback"]["facts"][
                "project_open_timing_instrumentation_present"
            ]
        )
        self.assertTrue(
            items["project-open-time-to-interactive-and-browser-tap-feedback"]["facts"][
                "project_open_progressive_loading_present"
            ]
        )
        self.assertTrue(
            items["project-open-time-to-interactive-and-browser-tap-feedback"]["facts"][
                "project_browser_pressed_feedback_present"
            ]
        )
        self.assertEqual(
            items["recognition-model-lifecycle-hardening"]["status"],
            "blocked",
        )
        self.assertEqual(
            items["ipad-keyboard-spurious-popup-stuck-dismissal"]["status"],
            "blocked",
        )
        self.assertIn(
            "connected_ipad_stuck_keyboard_regression_proof_missing",
            items["ipad-keyboard-spurious-popup-stuck-dismissal"]["blocked_reasons"],
        )
        self.assertEqual(
            items["restore-external-keyboard-input-regression"]["status"],
            "blocked",
        )
        self.assertTrue(
            items["restore-external-keyboard-input-regression"]["safely_blocked"]
        )
        self.assertNotIn(
            "external_keyboard_route_restore_not_implemented",
            items["restore-external-keyboard-input-regression"]["blocked_reasons"],
        )
        self.assertTrue(
            items["restore-external-keyboard-input-regression"]["facts"]["route_seam_present"]
        )
        self.assertTrue(
            items["restore-external-keyboard-input-regression"]["facts"][
                "route_dispatch_tests_present"
            ]
        )
        self.assertIn(
            "connected_ipad_external_keyboard_route_proof_missing",
            items["restore-external-keyboard-input-regression"]["blocked_reasons"],
        )
        self.assertEqual(
            items["hardware-keyboard-inline-subtitle-edit-mode"]["status"],
            "blocked",
        )
        self.assertTrue(
            items["hardware-keyboard-inline-subtitle-edit-mode"]["safely_blocked"]
        )
        self.assertNotIn(
            "hardware_keyboard_soft_keyboard_suppression_not_implemented",
            items["hardware-keyboard-inline-subtitle-edit-mode"]["blocked_reasons"],
        )
        self.assertNotIn(
            "hardware_keyboard_avoidance_lift_gate_missing",
            items["hardware-keyboard-inline-subtitle-edit-mode"]["blocked_reasons"],
        )
        self.assertTrue(
            items["hardware-keyboard-inline-subtitle-edit-mode"]["facts"][
                "hardware_policy_present"
            ]
        )
        self.assertTrue(
            items["hardware-keyboard-inline-subtitle-edit-mode"]["facts"][
                "hardware_focus_matrix_gate_present"
            ]
        )
        self.assertIn(
            "connected_ipad_external_keyboard_proof_missing",
            items["hardware-keyboard-inline-subtitle-edit-mode"]["blocked_reasons"],
        )
        self.assertIn(
            "connected_ipad_no_hardware_keyboard_control_proof_missing",
            items["hardware-keyboard-inline-subtitle-edit-mode"]["blocked_reasons"],
        )
        self.assertNotIn("timeline-zoom-window-duration-setting", items)
        self.assertNotIn("video-player-top-right-clip-delete-and-subtitle-cleanup", items)
        self.assertNotIn("nle-selected-clip-gap-snap-and-subtitle-time-ripple", items)
        self.assertEqual(
            items["manual-vad-menu-and-explicit-speech-region-detection"]["status"],
            "blocked",
        )
        self.assertTrue(
            items["manual-vad-menu-and-explicit-speech-region-detection"]["safely_blocked"]
        )
        self.assertTrue(
            items["manual-vad-menu-and-explicit-speech-region-detection"]["next_unblock_actions"]
        )
        self.assertEqual(
            items["manual-vad-menu-and-explicit-speech-region-detection"]["blocked_reasons"],
            [
                "connected_ipad_manual_vad_visual_proof_missing",
                "connected_ipad_vad_overlay_edit_sync_proof_missing",
            ],
        )
        self.assertIn(
            "Capture connected-iPad visual proof",
            " ".join(items["manual-vad-menu-and-explicit-speech-region-detection"]["next_unblock_actions"]),
        )
        self.assertNotIn(
            "runtime-only",
            " ".join(items["manual-vad-menu-and-explicit-speech-region-detection"]["next_unblock_actions"]),
        )
        self.assertTrue(
            items["manual-vad-menu-and-explicit-speech-region-detection"]["facts"][
                "runtime_only_source_test"
            ]["present"]
        )
        self.assertEqual(
            items["manual-vad-cut-boundary-detection-ruler-snap-and-stt-alignment"]["status"],
            "blocked",
        )
        self.assertTrue(
            items["manual-vad-cut-boundary-detection-ruler-snap-and-stt-alignment"]["safely_blocked"]
        )
        self.assertIn(
            "manual_vad_precise_cut_detection_not_implemented",
            items["manual-vad-cut-boundary-detection-ruler-snap-and-stt-alignment"]["blocked_reasons"],
        )
        self.assertNotIn("playhead-subtitle-preview-fluorescent-yellow-text", items)
        self.assertTrue(items["recognition-model-lifecycle-hardening"]["next_unblock_actions"])
        self.assertNotIn(
            "Attach a Taption-controlled Medium manifest entry",
            " ".join(items["recognition-model-lifecycle-hardening"]["next_unblock_actions"]),
        )
        self.assertEqual(
            items["recognition-model-lifecycle-hardening"]["blocked_reasons"],
            [
                "medium_manifest_accepted_download_proof_missing",
                "post_relaunch_small_medium_large_connected_ipad_proof_missing",
                "whisper_vad_accuracy_benchmark_not_accepted",
            ],
        )
        self.assertIn(
            "whisper_vad_benchmark",
            items["recognition-model-lifecycle-hardening"]["facts"],
        )
        self.assertEqual(
            items["photos-album-project-reopen-video-restore-regression"]["status"],
            "blocked",
        )
        self.assertTrue(
            items["photos-album-project-reopen-video-restore-regression"]["safely_blocked"]
        )
        self.assertIn(
            "connected_ipad_album_project_reopen_proof_missing",
            items["photos-album-project-reopen-video-restore-regression"]["blocked_reasons"],
        )
        self.assertTrue(
            items["photos-album-project-reopen-video-restore-regression"]["facts"][
                "requires_current_session_connected_ipad_logs"
            ]
        )
        self.assertEqual(
            items["high-tier-stt1-stt2-vad-ensemble"]["blocked_reasons"],
            ["owner enablement decision is not present"],
        )
        self.assertNotIn(
            "cold Large prepare mitigation proof",
            " ".join(items["high-tier-stt1-stt2-vad-ensemble"]["next_unblock_actions"]),
        )
        self.assertTrue(
            items["app-store-closeout"]["facts"]["text_packet"]["ready_for_account_entry"]
        )
        self.assertEqual(
            items["app-store-closeout"]["status"],
            "blocked",
        )
        self.assertTrue(items["app-store-closeout"]["next_unblock_actions"])
        self.assertEqual(
            items["nle-project-compatibility-and-multiclip-editing"]["status"],
            "blocked",
        )
        self.assertTrue(
            items["nle-project-compatibility-and-multiclip-editing"]["safely_blocked"]
        )
        self.assertIn(
            "connected_device_multiclip_touch_proof_missing",
            items["nle-project-compatibility-and-multiclip-editing"]["blocked_reasons"],
        )
        self.assertTrue(
            items["nle-project-compatibility-and-multiclip-editing"]["facts"][
                "taption_package_round_trip_report_present"
            ]
        )
        self.assertTrue(
            items["nle-project-compatibility-and-multiclip-editing"]["facts"][
                "fcpxml_compatibility_report_present"
            ]
        )
        self.assertTrue(
            items["nle-project-compatibility-and-multiclip-editing"]["facts"][
                "undocumented_project_format_blocks_present"
            ]
        )
        nle_format_gates = items["nle-project-compatibility-and-multiclip-editing"]["facts"][
            "undocumented_project_format_gates"
        ]
        self.assertEqual(
            nle_format_gates["lumafusion_lfpackage"]["status"],
            "blocked_undocumented_project_format",
        )
        self.assertEqual(
            nle_format_gates["vllo_project"]["status"],
            "blocked_undocumented_project_format",
        )
        self.assertEqual(
            items["commercial-nle-editing-ux-adoption"]["status"],
            "blocked",
        )
        self.assertTrue(
            items["commercial-nle-editing-ux-adoption"]["safely_blocked"]
        )
        self.assertNotIn(
            "commercial_nle_uiux_slices_not_implemented",
            items["commercial-nle-editing-ux-adoption"]["blocked_reasons"],
        )
        self.assertNotIn(
            "commercial_nle_uiux_slices_still_in_progress",
            items["commercial-nle-editing-ux-adoption"]["blocked_reasons"],
        )
        self.assertNotIn(
            "commercial_nle_uiux_slices_owner_deferred",
            items["commercial-nle-editing-ux-adoption"]["blocked_reasons"],
        )
        self.assertIn(
            "connected_ipad_ux_proof_missing",
            items["commercial-nle-editing-ux-adoption"]["blocked_reasons"],
        )
        self.assertTrue(
            items["commercial-nle-editing-ux-adoption"]["facts"][
                "candidate_marker_presence"
            ]["edge_auto_scroll_candidate"]
        )
        self.assertGreater(
            items["commercial-nle-editing-ux-adoption"]["facts"][
                "landed_candidate_count"
            ],
            0,
        )
        self.assertEqual(
            items["commercial-nle-editing-ux-adoption"]["facts"][
                "candidate_status"
            ]["edge_auto_scroll"],
            "landed",
        )
        self.assertEqual(
            items["commercial-nle-editing-ux-adoption"]["facts"][
                "candidate_status"
            ]["context_actions"],
            "landed",
        )
        self.assertEqual(
            items["commercial-nle-editing-ux-adoption"]["facts"][
                "deferred_candidates"
            ],
            [],
        )
        self.assertTrue(
            items["commercial-nle-editing-ux-adoption"]["facts"]["clean_room_only"]
        )

    def test_enabled_automation_marks_physical_items_ready_for_device_proof(self) -> None:
        completed = run_audit(
            "Automation Mode is enabled.\n",
            "--require-accounted",
            lock_state_text="passcodeRequired: false\nlocked: false\n",
        )

        self.assertEqual(completed.returncode, 0, completed.stderr + completed.stdout)
        payload = json.loads(completed.stdout)
        items = {item["id"]: item for item in payload["items"]}
        self.assertEqual(
            items["touch-latency-procreate-class-input-pipeline"]["status"],
            "ready_for_device_proof",
        )
        self.assertNotIn("ui-polish-file-info-exit-auto-caption-progress", items)
        self.assertNotIn("playhead-subtitle-preview-fluorescent-yellow-text", items)
        self.assertEqual(payload["ready_for_device_proof_count"], 1)

    def test_auth_bypass_disabled_automation_allows_on_demand_device_proof(self) -> None:
        completed = run_audit(
            "Automation Mode is disabled.\n"
            "This device DOES NOT REQUIRE user authentication to enable Automation Mode.\n",
            "--require-accounted",
            lock_state_text="passcodeRequired: false\nlocked: false\n",
            developer_tools_status_text="Developer mode is currently enabled.\n",
        )

        self.assertEqual(completed.returncode, 0, completed.stderr + completed.stdout)
        payload = json.loads(completed.stdout)
        items = {item["id"]: item for item in payload["items"]}
        self.assertEqual(
            items["touch-latency-procreate-class-input-pipeline"]["status"],
            "ready_for_device_proof",
        )
        self.assertNotIn("ui-polish-file-info-exit-auto-caption-progress", items)
        self.assertNotIn("playhead-subtitle-preview-fluorescent-yellow-text", items)
        self.assertNotIn(
            "host_automation_mode_disabled",
            items["touch-latency-procreate-class-input-pipeline"]["blocked_reasons"],
        )
        self.assertTrue(
            any(
                "enable host Automation Mode on demand" in action
                for action in items["touch-latency-procreate-class-input-pipeline"]["next_unblock_actions"]
            )
        )
        self.assertEqual(payload["ready_for_device_proof_count"], 1)

    def test_on_demand_timeout_blocks_physical_items_until_automation_is_enabled(self) -> None:
        completed = run_audit(
            "Automation Mode is disabled.\n"
            "This device DOES NOT REQUIRE user authentication to enable Automation Mode.\n",
            "--require-accounted",
            lock_state_text="passcodeRequired: false\nlocked: false\n",
            developer_tools_status_text="Developer mode is currently enabled.\n",
            xcui_log_text=(
                "Testing failed:\n"
                "\tTaptionUITests-Runner encountered an error "
                "(The test runner failed to initialize for UI testing. "
                "(Underlying Error: Timed out while enabling automation mode.))\n"
            ),
        )

        self.assertEqual(completed.returncode, 0, completed.stderr + completed.stdout)
        payload = json.loads(completed.stdout)
        items = {item["id"]: item for item in payload["items"]}
        touch_item = items["touch-latency-procreate-class-input-pipeline"]
        host_facts = touch_item["facts"]["host_automation"]
        self.assertTrue(host_facts["automation_mode_on_demand_allowed"])
        self.assertTrue(host_facts["automation_mode_on_demand_timeout"])
        self.assertEqual(touch_item["status"], "blocked")
        self.assertIn(
            "host_automation_mode_on_demand_timeout",
            touch_item["blocked_reasons"],
        )
        self.assertIn(
            "physical_two_finger_slice_manual_uitouch_proof_missing",
            touch_item["blocked_reasons"],
        )
        self.assertTrue(
            any(
                "verify `/usr/bin/automationmodetool status` reports enabled" in action
                for action in touch_item["next_unblock_actions"]
            )
        )
        self.assertEqual(payload["ready_for_device_proof_count"], 0)

    def test_disabled_developer_tools_blocks_on_demand_device_proof(self) -> None:
        completed = run_audit(
            "Automation Mode is disabled.\n"
            "This device DOES NOT REQUIRE user authentication to enable Automation Mode.\n",
            "--require-accounted",
            lock_state_text="passcodeRequired: false\nlocked: false\n",
            developer_tools_status_text="Developer mode is currently disabled.\n",
        )

        self.assertEqual(completed.returncode, 0, completed.stderr + completed.stdout)
        payload = json.loads(completed.stdout)
        items = {item["id"]: item for item in payload["items"]}
        host_facts = items["touch-latency-procreate-class-input-pipeline"]["facts"]["host_automation"]
        self.assertTrue(host_facts["developer_tools_security_disabled"])
        self.assertEqual(
            items["touch-latency-procreate-class-input-pipeline"]["status"],
            "blocked",
        )
        self.assertIn(
            "host_developer_tools_security_disabled",
            items["touch-latency-procreate-class-input-pipeline"]["blocked_reasons"],
        )

    def test_l_handle_actual_analysis_does_not_reopen_completed_l_handle_item(self) -> None:
        completed = run_audit(
            "Automation Mode is disabled.\n"
            "This device DOES NOT REQUIRE user authentication to enable Automation Mode.\n",
            "--require-accounted",
            lock_state_text="passcodeRequired: false\nlocked: false\n",
            developer_tools_status_text="Developer mode is currently enabled.\n",
            touch_analysis={
                "failures": [],
                "touch_latency_p95_ms": 2.97,
                "touch_move_to_visual_p95_ms": 9.14,
                "xcui_edit_l_handle_drag_count": 6,
                "xcui_edit_l_handle_drag_frontmost_count": 6,
                "xcui_edit_l_handle_drag_topmost_ok_count": 6,
                "xcui_edit_l_handle_drag_touch_target_size_ok_count": 6,
                "xcui_edit_l_handle_ready_size_ok_count": 1,
                "xcui_edit_l_handle_drag_nonzero_translation_count": 4,
            },
        )

        self.assertEqual(completed.returncode, 0, completed.stderr + completed.stdout)
        payload = json.loads(completed.stdout)
        items = {item["id"]: item for item in payload["items"]}
        self.assertNotIn("video-player-l-handle-topmost-touch-target", items)
        self.assertNotIn("ui-polish-file-info-exit-auto-caption-progress", items)
        self.assertNotIn("playhead-subtitle-preview-fluorescent-yellow-text", items)
        self.assertEqual(
            items["touch-latency-procreate-class-input-pipeline"]["status"],
            "ready_for_device_proof",
        )
        self.assertEqual(payload["accepted_count"], 0)
        self.assertEqual(payload["ready_for_device_proof_count"], 1)

    def test_retained_render_touch_analysis_updates_touch_proof_boundary(self) -> None:
        completed = run_audit(
            "Automation Mode is disabled.\n"
            "This device DOES NOT REQUIRE user authentication to enable Automation Mode.\n",
            "--require-accounted",
            lock_state_text="passcodeRequired: false\nlocked: false\n",
            developer_tools_status_text="Developer mode is currently enabled.\n",
            touch_analysis={
                "failures": [],
                "touch_latency_p95_ms": 2.20,
                "touch_move_to_visual_p95_ms": 7.37,
                "touch_drag_render_packet_sample_count": 29,
                "touch_drag_retained_render_cache_hit_count": 29,
            },
        )

        self.assertEqual(completed.returncode, 0, completed.stderr + completed.stdout)
        payload = json.loads(completed.stdout)
        items = {item["id"]: item for item in payload["items"]}
        touch_item = items["touch-latency-procreate-class-input-pipeline"]
        self.assertEqual(touch_item["status"], "ready_for_device_proof")
        self.assertTrue(
            touch_item["facts"]["touch_keyboard_lhandle_analysis"][
                "touch_retained_render_packet_proof_passed"
            ]
        )
        self.assertIn(
            "keyboard/high-zoom retained-render touch proof",
            " ".join(touch_item["proof_boundary"]),
        )
        self.assertIn(
            "playback-running/stopped",
            touch_item["proof_requirement"],
        )

    def test_two_finger_slice_replay_analysis_stays_separate_from_physical_proof(self) -> None:
        completed = run_audit(
            "Automation Mode is disabled.\n"
            "This device DOES NOT REQUIRE user authentication to enable Automation Mode.\n",
            "--require-accounted",
            lock_state_text="passcodeRequired: false\nlocked: false\n",
            developer_tools_status_text="Developer mode is currently enabled.\n",
            slice_analysis={
                "failures": [],
                "xcui_trackpad_two_finger_slice_model_commit_count": 0,
                "xcui_trackpad_two_finger_slice_replay_source_count": 4,
                "xcui_trackpad_two_finger_slice_replay_mode_count": 1,
                "xcui_trackpad_two_finger_slice_replay_visual_count": 1,
                "xcui_trackpad_two_finger_slice_replay_requested_count": 1,
                "xcui_trackpad_two_finger_slice_replay_drag_summary_count": 1,
                "xcui_trackpad_two_finger_slice_replay_model_commit_count": 1,
            },
        )

        self.assertEqual(completed.returncode, 0, completed.stderr + completed.stdout)
        payload = json.loads(completed.stdout)
        items = {item["id"]: item for item in payload["items"]}
        touch_item = items["touch-latency-procreate-class-input-pipeline"]
        replay = touch_item["facts"]["trackpad_two_finger_slice_replay_analysis"]
        self.assertEqual(touch_item["status"], "ready_for_device_proof")
        self.assertTrue(replay["replay_proof_passed"])
        self.assertEqual(replay["physical_counts"]["model_commit"], 0)
        self.assertIn("internal replay proof", " ".join(touch_item["proof_boundary"]))
        self.assertIn("not counted as physical UITouch evidence", " ".join(touch_item["proof_boundary"]))
        self.assertTrue(
            any(
                "Capture real physical two-finger slice UITouch evidence" in action
                for action in touch_item["next_unblock_actions"]
            )
        )

    def test_comprehensive_touch_report_manual_slice_gap_is_safely_blocked(self) -> None:
        completed = run_audit(
            "Automation Mode is disabled.\n"
            "This device DOES NOT REQUIRE user authentication to enable Automation Mode.\n",
            "--require-accounted",
            lock_state_text="passcodeRequired: false\nlocked: false\n",
            developer_tools_status_text="Developer mode is currently enabled.\n",
            comprehensive_report={
                "status": "passed_with_manual_physical_slice_gap",
                "features": [
                    {"feature": "touch", "status": "passed"},
                    {"feature": "drag", "status": "passed"},
                    {"feature": "multi-touch", "status": "passed"},
                    {"feature": "multi-touch drag/pinch", "status": "passed"},
                    {"feature": "subtitle boundary handle", "status": "passed"},
                    {"feature": "two-finger slice", "status": "manual_required"},
                    {"feature": "two-finger slice replay", "status": "passed"},
                    {"feature": "touch windows playback split", "status": "passed"},
                    {"feature": "keyboard input", "status": "passed"},
                    {"feature": "UX scenario", "status": "passed"},
                    {"feature": "UI screen/frame validation", "status": "passed"},
                    {"feature": "source/log analyzer gates", "status": "passed"},
                ],
            },
        )

        self.assertEqual(completed.returncode, 0, completed.stderr + completed.stdout)
        payload = json.loads(completed.stdout)
        items = {item["id"]: item for item in payload["items"]}
        touch_item = items["touch-latency-procreate-class-input-pipeline"]
        self.assertEqual(touch_item["status"], "blocked")
        self.assertFalse(touch_item["accepted"])
        self.assertTrue(touch_item["safely_blocked"])
        self.assertEqual(
            touch_item["blocked_reasons"],
            ["physical_two_finger_slice_manual_uitouch_proof_missing"],
        )
        self.assertEqual(payload["ready_for_device_proof_count"], 0)
        self.assertTrue(
            touch_item["facts"]["comprehensive_xcui_touch_report"]["manual_physical_slice_gap"]
        )
        self.assertIn("manual_required", " ".join(touch_item["proof_boundary"]))

    def test_comprehensive_touch_report_requires_physical_ui_touch_source(self) -> None:
        completed = run_audit(
            "Automation Mode is disabled.\n"
            "This device DOES NOT REQUIRE user authentication to enable Automation Mode.\n",
            "--require-accounted",
            lock_state_text="passcodeRequired: false\nlocked: false\n",
            developer_tools_status_text="Developer mode is currently enabled.\n",
            comprehensive_report={
                "status": "passed",
                "features": [
                    {"feature": "touch", "status": "passed"},
                    {"feature": "drag", "status": "passed"},
                    {"feature": "multi-touch", "status": "passed"},
                    {"feature": "multi-touch drag/pinch", "status": "passed"},
                    {"feature": "subtitle boundary handle", "status": "passed"},
                    {"feature": "two-finger slice", "status": "passed"},
                    {"feature": "two-finger slice replay", "status": "passed"},
                    {"feature": "touch windows playback split", "status": "passed"},
                    {"feature": "keyboard input", "status": "passed"},
                    {"feature": "UX scenario", "status": "passed"},
                    {"feature": "UI screen/frame validation", "status": "passed"},
                    {"feature": "source/log analyzer gates", "status": "passed"},
                ],
            },
        )

        self.assertEqual(completed.returncode, 0, completed.stderr + completed.stdout)
        payload = json.loads(completed.stdout)
        items = {item["id"]: item for item in payload["items"]}
        touch_report = items["touch-latency-procreate-class-input-pipeline"]["facts"][
            "comprehensive_xcui_touch_report"
        ]
        self.assertEqual(payload["accepted_count"], 0)
        self.assertFalse(touch_report["touch_proof_passed"])
        self.assertFalse(touch_report["physical_two_finger_slice_source_verified"])
        self.assertEqual(touch_report["physical_two_finger_slice_touch_event_source"], "")

    def test_comprehensive_touch_report_accepts_only_physical_ui_touch_slice(self) -> None:
        completed = run_audit(
            "Automation Mode is disabled.\n"
            "This device DOES NOT REQUIRE user authentication to enable Automation Mode.\n",
            "--require-accounted",
            lock_state_text="passcodeRequired: false\nlocked: false\n",
            developer_tools_status_text="Developer mode is currently enabled.\n",
            comprehensive_report={
                "status": "passed",
                "features": [
                    {"feature": "touch", "status": "passed"},
                    {"feature": "drag", "status": "passed"},
                    {"feature": "multi-touch", "status": "passed"},
                    {"feature": "multi-touch drag/pinch", "status": "passed"},
                    {"feature": "subtitle boundary handle", "status": "passed"},
                    {"feature": "two-finger slice", "status": "passed", "touch_event_source": "ui_touch"},
                    {"feature": "two-finger slice replay", "status": "passed"},
                    {"feature": "touch windows playback split", "status": "passed"},
                    {"feature": "keyboard input", "status": "passed"},
                    {"feature": "UX scenario", "status": "passed"},
                    {"feature": "UI screen/frame validation", "status": "passed"},
                    {"feature": "source/log analyzer gates", "status": "passed"},
                ],
            },
        )

        self.assertEqual(completed.returncode, 0, completed.stderr + completed.stdout)
        payload = json.loads(completed.stdout)
        items = {item["id"]: item for item in payload["items"]}
        touch_item = items["touch-latency-procreate-class-input-pipeline"]
        self.assertEqual(touch_item["status"], "accepted")
        self.assertTrue(touch_item["accepted"])
        self.assertEqual(payload["accepted_count"], 1)
        self.assertTrue(
            touch_item["facts"]["comprehensive_xcui_touch_report"][
                "physical_two_finger_slice_source_verified"
            ]
        )

    def test_default_command_discovers_latest_touch_keyboard_report(self) -> None:
        reports_root = REPO_ROOT / "ios/Reports/BetaDeviceTest"
        with tempfile.TemporaryDirectory(
            prefix="unit-live-gate-touch-discovery-",
            dir=reports_root,
        ) as temp:
            report_dir = Path(temp)
            (report_dir / "host-automation-mode-current-unit.log").write_text(
                "Automation Mode is disabled.\n"
                "This device DOES NOT REQUIRE user authentication to enable Automation Mode.\n",
                encoding="utf-8",
            )
            (report_dir / "host-developer-tools-security-unit.log").write_text(
                "Developer mode is currently enabled.\n",
                encoding="utf-8",
            )
            (report_dir / "device-lock-state-unit.log").write_text(
                "passcodeRequired: false\nlocked: false\n",
                encoding="utf-8",
            )
            (report_dir / "touch-keyboard-xcui-analysis.json").write_text(
                json.dumps({
                    "failures": [],
                    "touch_latency_p95_ms": 2.20,
                    "touch_move_to_visual_p95_ms": 7.37,
                    "touch_drag_render_packet_sample_count": 29,
                    "touch_drag_retained_render_cache_hit_count": 29,
                    "xcui_edit_l_handle_drag_count": 6,
                    "xcui_edit_l_handle_drag_frontmost_count": 6,
                    "xcui_edit_l_handle_drag_topmost_ok_count": 6,
                    "xcui_edit_l_handle_drag_touch_target_size_ok_count": 6,
                    "xcui_edit_l_handle_ready_size_ok_count": 1,
                    "xcui_edit_l_handle_drag_nonzero_translation_count": 4,
                }, sort_keys=True) + "\nsummary line\n",
                encoding="utf-8",
            )
            output = report_dir / "live-gates.json"

            completed = subprocess.run(
                [
                    sys.executable,
                    str(SCRIPT),
                    "--repo-root",
                    str(REPO_ROOT),
                    "--output",
                    str(output),
                    "--require-accounted",
                ],
                check=False,
                text=True,
                stdout=subprocess.PIPE,
                stderr=subprocess.PIPE,
            )

            self.assertEqual(completed.returncode, 0, completed.stderr + completed.stdout)
            payload = json.loads(output.read_text(encoding="utf-8"))
            items = {item["id"]: item for item in payload["items"]}
            self.assertEqual(payload["accepted_count"], 0)
            self.assertEqual(payload["ready_for_device_proof_count"], 1)
            self.assertEqual(
                items["touch-latency-procreate-class-input-pipeline"]["status"],
                "ready_for_device_proof",
            )
            self.assertTrue(
                items["touch-latency-procreate-class-input-pipeline"]["facts"][
                    "touch_keyboard_lhandle_analysis"
                ]["touch_retained_render_packet_proof_passed"]
            )
            self.assertNotIn("video-player-l-handle-topmost-touch-target", items)
            self.assertNotIn("ui-polish-file-info-exit-auto-caption-progress", items)
            self.assertNotIn("playhead-subtitle-preview-fluorescent-yellow-text", items)

    def test_default_command_discovers_latest_keyboard_focus_incident(self) -> None:
        reports_root = REPO_ROOT / "ios/Reports/Automation"
        with tempfile.TemporaryDirectory(
            prefix="unit-live-gate-keyboard-incident-",
            dir=reports_root,
        ) as temp:
            report_dir = Path(temp)
            incident_path = report_dir / "unit-keyboard-focus-incident.json"
            incident_path.write_text(
                json.dumps({
                    "record_count": 12,
                    "keyboard_record_count": 4,
                    "keyboard_visible_record_count": 4,
                    "keyboard_height_max": 344.0,
                    "keyboard_retention_active_record_count": 2,
                    "keyboard_hide_prevented_count": 1,
                    "text_focus_event_count": 2,
                    "final_keyboard_visible": True,
                    "stuck_candidate": True,
                }, sort_keys=True) + "\n",
                encoding="utf-8",
            )
            host_status = report_dir / "host-automation-mode.log"
            host_status.write_text(
                "Automation Mode is disabled.\n"
                "This device DOES NOT REQUIRE user authentication to enable Automation Mode.\n",
                encoding="utf-8",
            )
            device_lock = report_dir / "device-lock-state.log"
            device_lock.write_text(
                "passcodeRequired: false\nlocked: false\n",
                encoding="utf-8",
            )
            output = report_dir / "live-gates.json"

            completed = subprocess.run(
                [
                    sys.executable,
                    str(SCRIPT),
                    "--repo-root",
                    str(REPO_ROOT),
                    "--host-automation-status-log",
                    str(host_status),
                    "--device-lock-state-log",
                    str(device_lock),
                    "--output",
                    str(output),
                    "--require-accounted",
                ],
                check=False,
                text=True,
                stdout=subprocess.PIPE,
                stderr=subprocess.PIPE,
            )

            self.assertEqual(completed.returncode, 0, completed.stderr + completed.stdout)
            payload = json.loads(output.read_text(encoding="utf-8"))
            items = {item["id"]: item for item in payload["items"]}
            incident = items["ipad-keyboard-spurious-popup-stuck-dismissal"]["facts"][
                "latest_keyboard_focus_incident"
            ]
            self.assertTrue(incident["present"])
            self.assertTrue(incident["stuck_candidate"])
            self.assertEqual(incident["keyboard_visible_record_count"], 4)
            self.assertEqual(incident["keyboard_height_max"], 344.0)

    def test_default_command_discovers_nested_comprehensive_timeout_report(self) -> None:
        reports_root = REPO_ROOT / "ios/Reports/BetaDeviceTest"
        with tempfile.TemporaryDirectory(
            prefix="unit-live-gate-comprehensive-timeout-",
            dir=reports_root,
        ) as temp:
            report_root = Path(temp)
            touch_dir = report_root / "touch_keyboard_lhandle"
            touch_dir.mkdir()
            (touch_dir / "host-automation-mode.log").write_text(
                "Automation Mode is disabled.\n"
                "This device DOES NOT REQUIRE user authentication to enable Automation Mode.\n",
                encoding="utf-8",
            )
            (touch_dir / "host-developer-tools-security.log").write_text(
                "Developer mode is currently enabled.\n",
                encoding="utf-8",
            )
            (touch_dir / "device-lock-state.log").write_text(
                "passcodeRequired: false\nlocked: false\n",
                encoding="utf-8",
            )
            (touch_dir / "xcui-device-test.log").write_text(
                "Testing failed:\n"
                "\tTaptionUITests-Runner encountered an error "
                "(The test runner failed to initialize for UI testing. "
                "(Underlying Error: Timed out while enabling automation mode.))\n",
                encoding="utf-8",
            )
            (touch_dir / "touch-keyboard-xcui-analysis.json").write_text(
                json.dumps({"failures": ["missing touch latency evidence"]}) + "\n",
                encoding="utf-8",
            )
            (report_root / "comprehensive-xcui-device-validation-report.json").write_text(
                json.dumps({
                    "status": "failed",
                    "features": [
                        {"feature": "touch", "status": "failed"},
                    ],
                }, sort_keys=True) + "\n",
                encoding="utf-8",
            )
            output = report_root / "live-gates.json"

            completed = subprocess.run(
                [
                    sys.executable,
                    str(SCRIPT),
                    "--repo-root",
                    str(REPO_ROOT),
                    "--output",
                    str(output),
                    "--require-accounted",
                ],
                check=False,
                text=True,
                stdout=subprocess.PIPE,
                stderr=subprocess.PIPE,
            )

            self.assertEqual(completed.returncode, 0, completed.stderr + completed.stdout)
            payload = json.loads(output.read_text(encoding="utf-8"))
            items = {item["id"]: item for item in payload["items"]}
            touch_item = items["touch-latency-procreate-class-input-pipeline"]
            self.assertEqual(touch_item["status"], "blocked")
            self.assertIn(
                "host_automation_mode_on_demand_timeout",
                touch_item["blocked_reasons"],
            )
            self.assertIn(
                "physical_two_finger_slice_manual_uitouch_proof_missing",
                touch_item["blocked_reasons"],
            )
            self.assertEqual(payload["ready_for_device_proof_count"], 0)
            self.assertTrue(
                touch_item["facts"]["host_automation"]["automation_mode_on_demand_timeout"]
            )
            self.assertEqual(
                touch_item["facts"]["device_lock"]["source"],
                "log",
            )


if __name__ == "__main__":
    unittest.main(verbosity=2)
