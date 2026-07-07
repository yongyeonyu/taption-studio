#!/usr/bin/env python3

from __future__ import annotations

import json
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest


REPO_ROOT = Path(__file__).resolve().parents[2]
SCRIPT = REPO_ROOT / "ios/Scripts/write_live_action_item_runbook.py"


def run_writer(input_path: Path, output_path: Path, *extra: str) -> subprocess.CompletedProcess[str]:
    return subprocess.run(
        [
            sys.executable,
            str(SCRIPT),
            "--repo-root",
            str(REPO_ROOT),
            "--input",
            str(input_path),
            "--output",
            str(output_path),
            *extra,
        ],
        check=False,
        text=True,
        stdout=subprocess.PIPE,
        stderr=subprocess.PIPE,
    )


class LiveActionItemRunbookWriterTests(unittest.TestCase):
    def test_current_live_gate_writes_runbook(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            output = Path(temp) / "runbook.md"
            completed = run_writer(
                REPO_ROOT / "docs/validation_evidence/live_action_item_gates_20260706.json",
                output,
                "--require-accounted",
            )

            self.assertEqual(completed.returncode, 0, completed.stderr + completed.stdout)
            runbook = output.read_text(encoding="utf-8")

        self.assertIn("# Taption Live Action Item Runbook", runbook)
        self.assertIn("`blocked_external_gates`", runbook)
        self.assertIn("Accepted count: `0` / `15`", runbook)
        self.assertIn("Safely blocked count: `15` / `15`", runbook)
        self.assertIn("Ready-for-device-proof count: `0`", runbook)
        self.assertIn("`nle-render-engine-restructure-retained-surfaces`", runbook)
        self.assertIn("screenshot_diff_harness.py", runbook)
        self.assertIn("`touch-latency-procreate-class-input-pipeline`", runbook)
        self.assertIn("Status: `blocked`", runbook)
        self.assertIn("host_automation_mode_on_demand_timeout", runbook)
        self.assertIn("automationmodetool status", runbook)
        self.assertIn("ios/Scripts/run_multitouch_xcui_device_test.sh", runbook)
        self.assertIn("ios/Scripts/run_two_finger_slice_xcui_device_test.sh", runbook)
        self.assertIn("`project-open-time-to-interactive-and-browser-tap-feedback`", runbook)
        self.assertIn("analyze_project_open_timing.py", runbook)
        self.assertIn("project_open_timing_<date>.json", runbook)
        self.assertIn("INSTALL_AND_LAUNCH_FIRST=1", runbook)
        self.assertIn("PREPARE_TOUCH_FIXTURE_FIRST=1", runbook)
        self.assertIn("FIXTURE_READY_TIMEOUT_SECONDS=30", runbook)
        self.assertIn("MANUAL_PROOF_WAIT_SECONDS=90", runbook)
        self.assertIn("POST_MANUAL_GESTURE_SETTLE_SECONDS=2", runbook)
        self.assertIn("DRY_RUN=1 ios/Scripts/run_physical_two_finger_slice_manual_gate.sh", runbook)
        self.assertIn("run_physical_two_finger_slice_manual_gate.sh", runbook)
        self.assertIn("touch_event_source=ui_touch", runbook)
        self.assertIn("touch_surface_event_path=physical_uikit_callback", runbook)
        self.assertIn("`ipad-keyboard-spurious-popup-stuck-dismissal`", runbook)
        self.assertIn("extract_keyboard_focus_incident.py", runbook)
        self.assertIn("`restore-external-keyboard-input-regression`", runbook)
        self.assertIn("external_keyboard_route_restore_not_implemented", runbook)
        self.assertIn("GlobalKeyboardShortcutView", runbook)
        self.assertIn("`hardware-keyboard-inline-subtitle-edit-mode`", runbook)
        self.assertIn("hardware_keyboard_soft_keyboard_suppression_not_implemented", runbook)
        self.assertIn("GCKeyboard", runbook)
        self.assertNotIn("`video-player-top-right-clip-delete-and-subtitle-cleanup`", runbook)
        self.assertNotIn("actual_burned_export_file_proof_missing", runbook)
        self.assertNotIn("`video-player-canvas-resolution-aspect-fit-controls`", runbook)
        self.assertNotIn("`playhead-subtitle-preview-fluorescent-yellow-text`", runbook)
        self.assertNotIn("`timeline-zoom-window-duration-setting`", runbook)
        self.assertNotIn("`nle-selected-clip-gap-snap-and-subtitle-time-ripple`", runbook)
        self.assertIn("`manual-vad-menu-and-explicit-speech-region-detection`", runbook)
        self.assertIn("connected_ipad_vad_overlay_edit_sync_proof_missing", runbook)
        self.assertIn("waveform_only_preserving_speech_region", runbook)
        self.assertIn("collect_device_automation_log.sh", runbook)
        self.assertIn("`manual-vad-cut-boundary-detection-ruler-snap-and-stt-alignment`", runbook)
        self.assertIn("manual_vad_precise_cut_detection_not_implemented", runbook)
        self.assertIn("VideoCutBoundary", runbook)
        self.assertIn("`photos-album-project-reopen-video-restore-regression`", runbook)
        self.assertIn("connected_ipad_album_project_reopen_proof_missing", runbook)
        self.assertIn("project_photo_video", runbook)
        self.assertNotIn("`ui-polish-file-info-exit-auto-caption-progress`", runbook)
        self.assertIn("`nle-project-compatibility-and-multiclip-editing`", runbook)
        self.assertIn("connected_device_multiclip_touch_proof_missing", runbook)
        self.assertIn("write_nle_project_compatibility_report.py", runbook)
        self.assertIn("`app-store-closeout`", runbook)
        self.assertIn("write_app_store_text_submission_packet.py", runbook)

    def test_require_accounted_rejects_unaccounted_gate(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            input_path = Path(temp) / "gate.json"
            output = Path(temp) / "runbook.md"
            input_path.write_text(
                json.dumps({
                    "schema": "taption.live_action_item_gates.v1",
                    "status": "fail",
                    "all_local_gates_accounted": False,
                    "items": [
                        {
                            "id": "fixture",
                            "status": "fail",
                            "accepted": False,
                            "safely_blocked": False,
                            "blocked_reasons": ["fixture"],
                            "next_unblock_actions": ["fix fixture"],
                        }
                    ],
                }),
                encoding="utf-8",
            )

            completed = run_writer(input_path, output, "--require-accounted")

        self.assertEqual(completed.returncode, 5)
        self.assertIn("not fully accounted", completed.stderr)
        self.assertFalse(output.exists())

    def test_keyboard_item_lists_incident_extractor_command(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            input_path = Path(temp) / "gate.json"
            output = Path(temp) / "runbook.md"
            input_path.write_text(
                json.dumps({
                    "schema": "taption.live_action_item_gates.v1",
                    "status": "blocked_external_gates",
                    "all_local_gates_accounted": True,
                    "accepted_count": 0,
                    "item_count": 1,
                    "safely_blocked_count": 1,
                    "ready_for_device_proof_count": 0,
                    "items": [
                        {
                            "id": "ipad-keyboard-spurious-popup-stuck-dismissal",
                            "status": "blocked",
                            "accepted": False,
                            "safely_blocked": True,
                            "blocked_reasons": ["owner_session_log_missing"],
                            "next_unblock_actions": ["collect affected iPad log"],
                        }
                    ],
                }),
                encoding="utf-8",
            )

            completed = run_writer(input_path, output)
            runbook = output.read_text(encoding="utf-8")

        self.assertEqual(completed.returncode, 0, completed.stderr + completed.stdout)
        self.assertIn("`ipad-keyboard-spurious-popup-stuck-dismissal`", runbook)
        self.assertIn("extract_keyboard_focus_incident.py", runbook)
        self.assertIn("TaptionLogs-*.txt", runbook)

    def test_nle_render_engine_item_lists_runbook_and_audit_commands(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            input_path = Path(temp) / "gate.json"
            output = Path(temp) / "runbook.md"
            input_path.write_text(
                json.dumps({
                    "schema": "taption.live_action_item_gates.v1",
                    "status": "blocked_external_gates",
                    "all_local_gates_accounted": True,
                    "accepted_count": 0,
                    "item_count": 1,
                    "safely_blocked_count": 1,
                    "ready_for_device_proof_count": 0,
                    "items": [
                        {
                            "id": "nle-render-engine-restructure-retained-surfaces",
                            "status": "blocked",
                            "accepted": False,
                            "safely_blocked": True,
                            "blocked_reasons": [
                                "slice0_pre_engine_prerequisites_not_landed",
                                "retained_surface_migration_not_implemented",
                            ],
                            "next_unblock_actions": [
                                "Keep the retained-surface migration blocked until the pre-engine proof lands."
                            ],
                        }
                    ],
                }),
                encoding="utf-8",
            )

            completed = run_writer(input_path, output, "--require-accounted")
            runbook = output.read_text(encoding="utf-8")

        self.assertEqual(completed.returncode, 0, completed.stderr + completed.stdout)
        self.assertIn("`nle-render-engine-restructure-retained-surfaces`", runbook)
        self.assertIn("slice0_pre_engine_prerequisites_not_landed", runbook)
        self.assertIn("write_live_action_item_runbook.py", runbook)
        self.assertIn("test_write_live_action_item_runbook.py", runbook)
        self.assertIn("screenshot_diff_harness.py", runbook)
        self.assertIn("TimelineViewportCanvas", runbook)
        self.assertNotIn("No local command suggestion is registered", runbook)


if __name__ == "__main__":
    unittest.main(verbosity=2)
