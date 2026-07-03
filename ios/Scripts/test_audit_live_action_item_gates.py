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
        self.assertEqual(payload["item_count"], 7)
        items = {item["id"]: item for item in payload["items"]}
        self.assertEqual(
            items["touch-latency-procreate-class-input-pipeline"]["status"],
            "blocked",
        )
        self.assertNotIn(
            "host_automation_mode_disabled",
            items["touch-latency-procreate-class-input-pipeline"]["blocked_reasons"],
        )
        self.assertIn(
            "connected_device_lock_state_not_checked",
            items["touch-latency-procreate-class-input-pipeline"]["blocked_reasons"],
        )
        self.assertTrue(
            items["touch-latency-procreate-class-input-pipeline"]["facts"]["host_automation"][
                "automation_mode_on_demand_allowed"
            ]
        )
        self.assertTrue(items["touch-latency-procreate-class-input-pipeline"]["next_unblock_actions"])
        self.assertEqual(
            items["recognition-model-lifecycle-hardening"]["status"],
            "blocked",
        )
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
            ],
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
        self.assertEqual(
            items["video-player-l-handle-topmost-touch-target"]["status"],
            "ready_for_device_proof",
        )
        self.assertTrue(
            any(
                "Run the required device proof" in action
                for action in items["video-player-l-handle-topmost-touch-target"]["next_unblock_actions"]
            )
        )
        self.assertEqual(payload["ready_for_device_proof_count"], 2)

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
        self.assertEqual(
            items["video-player-l-handle-topmost-touch-target"]["status"],
            "ready_for_device_proof",
        )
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
        self.assertEqual(payload["ready_for_device_proof_count"], 2)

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
        self.assertTrue(
            any(
                "verify `/usr/bin/automationmodetool status` reports enabled" in action
                for action in touch_item["next_unblock_actions"]
            )
        )
        self.assertEqual(
            items["video-player-l-handle-topmost-touch-target"]["status"],
            "blocked",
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

    def test_l_handle_actual_analysis_accepts_only_l_handle_item(self) -> None:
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
        self.assertEqual(
            items["video-player-l-handle-topmost-touch-target"]["status"],
            "accepted",
        )
        self.assertEqual(
            items["touch-latency-procreate-class-input-pipeline"]["status"],
            "ready_for_device_proof",
        )
        self.assertEqual(payload["accepted_count"], 1)
        self.assertEqual(payload["ready_for_device_proof_count"], 1)


if __name__ == "__main__":
    unittest.main(verbosity=2)
