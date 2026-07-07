#!/usr/bin/env python3
from __future__ import annotations

from pathlib import Path
import subprocess
import unittest


SCRIPT = Path(__file__).with_name("run_physical_two_finger_slice_manual_gate.sh")


class PhysicalTwoFingerSliceManualGateScriptTests(unittest.TestCase):
    def test_shell_script_has_valid_bash_syntax(self) -> None:
        result = subprocess.run(
            ["bash", "-n", str(SCRIPT)],
            check=False,
            text=True,
            capture_output=True,
        )

        self.assertEqual(result.returncode, 0, result.stderr)

    def test_manual_gate_waits_for_fixture_readiness_before_user_window(self) -> None:
        source = SCRIPT.read_text(encoding="utf-8")

        self.assertIn("wait_for_touch_fixture_ready", source)
        self.assertIn("FIXTURE_READY_TIMEOUT_SECONDS", source)
        self.assertIn("beta_device_test_touch_keyboard_fixture_ready", source)
        self.assertIn("beta_device_test_completed", source)
        self.assertIn('record.get("workflow") != "touch_keyboard_fixture"', source)
        self.assertIn('record.get("status") != "ok"', source)
        self.assertIn('record.get("player_ready") is not True', source)
        self.assertIn('positive_number(record.get("total_frames"))', source)
        self.assertIn('positive_number(record.get("subtitle_count"))', source)
        self.assertIn("timestamp >= launch_epoch - 2", source)
        self.assertLess(
            source.index('if ! wait_for_touch_fixture_ready "$launch_epoch"; then'),
            source.index("Manual physical two-finger slice proof gate"),
        )

    def test_manual_gate_preserves_physical_proof_boundary(self) -> None:
        source = SCRIPT.read_text(encoding="utf-8")

        self.assertIn("--require-xcui-trackpad-two-finger-slice-proof", source)
        self.assertIn("Do not tap the internal replay trigger", source)
        self.assertIn("touch_event_source=ui_touch", source)
        self.assertIn("touch_surface_event_path=physical_uikit_callback", source)

    def test_dry_run_exits_before_device_or_fixture_work(self) -> None:
        result = subprocess.run(
            [
                "env",
                "DRY_RUN=1",
                "MEDIA_PATH=/tmp/taption-missing-video.mp4",
                "SUBTITLE_PATH=/tmp/taption-missing-subtitle.srt",
                str(SCRIPT),
            ],
            check=False,
            text=True,
            capture_output=True,
        )

        self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
        self.assertIn("DRY_RUN physical two-finger slice manual gate", result.stdout)
        self.assertIn("No device copy, app launch, manual wait, or log collection will run", result.stdout)
        self.assertIn("DEVICE_ID=<DEVICE_ID>", result.stdout)
        self.assertIn("touch_event_source=ui_touch", result.stdout)
        self.assertIn("touch_surface_event_path=physical_uikit_callback", result.stdout)

    def test_device_id_is_required_unless_dry_run(self) -> None:
        result = subprocess.run(
            [str(SCRIPT)],
            check=False,
            text=True,
            capture_output=True,
        )

        self.assertEqual(result.returncode, 2)
        self.assertIn("DEVICE_ID is required unless DRY_RUN=1", result.stderr)

    def test_manual_gate_supports_interactive_collection_and_flush_settle(self) -> None:
        source = SCRIPT.read_text(encoding="utf-8")

        self.assertIn("INTERACTIVE_MANUAL_PROOF", source)
        self.assertIn("read -r -t", source)
        self.assertIn("Press Enter after the physical gesture", source)
        self.assertIn("manual_window_started_at=", source)
        self.assertIn("manual_window_deadline_at=", source)
        self.assertIn("manual_collect_requested_at=", source)
        self.assertIn('collect_reason="operator_enter"', source)
        self.assertIn('collect_reason="timeout"', source)
        self.assertIn("collect_reason=${collect_reason}", source)
        self.assertIn("POST_MANUAL_GESTURE_SETTLE_SECONDS", source)
        self.assertIn("STABLE_LOG_COPY", source)
        self.assertLess(
            source.index("POST_MANUAL_GESTURE_SETTLE_SECONDS"),
            source.rindex("collect_device_automation_log.sh"),
        )


if __name__ == "__main__":
    unittest.main()
