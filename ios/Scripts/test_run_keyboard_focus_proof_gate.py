#!/usr/bin/env python3
from __future__ import annotations

import json
import os
from pathlib import Path
import subprocess
import tempfile
import textwrap
import unittest


SCRIPT = Path(__file__).with_name("run_keyboard_focus_proof_gate.sh")


def write_fake_collector(path: Path, body: str) -> None:
    path.write_text(
        "#!/usr/bin/env bash\nset -euo pipefail\n" + textwrap.dedent(body).lstrip(),
        encoding="utf-8",
    )
    path.chmod(0o755)


def run_gate(
    temp_path: Path,
    collector: Path | None = None,
    **env_overrides: str,
) -> subprocess.CompletedProcess[str]:
    env = os.environ.copy()
    env.update({
        "OUTPUT_DIR": str(temp_path),
    })
    if collector is not None:
        env["COLLECT_SCRIPT"] = str(collector)
    env.update(env_overrides)
    return subprocess.run(
        ["bash", str(SCRIPT)],
        check=False,
        text=True,
        capture_output=True,
        env=env,
    )


def summary_payload(temp_path: Path) -> dict:
    summaries = sorted(temp_path.glob("*keyboard-focus-summary.json"))
    assert summaries, f"No keyboard focus summary found in {temp_path}"
    return json.loads(summaries[-1].read_text(encoding="utf-8"))


class KeyboardFocusProofGateScriptTests(unittest.TestCase):
    def test_shell_script_has_valid_bash_syntax(self) -> None:
        result = subprocess.run(
            ["bash", "-n", str(SCRIPT)],
            check=False,
            text=True,
            capture_output=True,
        )

        self.assertEqual(result.returncode, 0, result.stderr)

    def test_dry_run_prints_collect_and_analyze_commands_without_device_id(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            result = run_gate(
                Path(temp),
                DRY_RUN="1",
                KEYBOARD_FOCUS_LANE="explicit_keyboard_hide",
            )

        self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
        self.assertIn("Collect command:", result.stdout)
        self.assertIn("Analyze command:", result.stdout)
        self.assertIn("STABLE_LOG_COPY=1", result.stdout)
        self.assertIn("collect_device_automation_log.sh", result.stdout)
        self.assertIn("extract_keyboard_focus_incident.py", result.stdout)
        self.assertIn("--latest-session", result.stdout)
        self.assertIn("--require-keyboard-focus-matrix", result.stdout)
        self.assertIn("--require-matrix-lane", result.stdout)
        self.assertIn("explicit_keyboard_hide", result.stdout)
        self.assertIn("DEVICE_ID=\\<device-id\\>", result.stdout)

    def test_device_id_is_required_for_real_collection(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            result = run_gate(Path(temp))

        self.assertEqual(result.returncode, 2)
        self.assertIn("DEVICE_ID is required", result.stderr)

    def test_invalid_lane_is_rejected_before_collection(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            result = run_gate(
                Path(temp),
                DEVICE_ID="fixture-device",
                KEYBOARD_FOCUS_LANE="shortcut_responder_only",
            )

        self.assertEqual(result.returncode, 2)
        self.assertIn("Unsupported KEYBOARD_FOCUS_LANE", result.stderr)

    def test_collects_with_stable_copy_and_accepts_requested_lane(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            temp_path = Path(temp)
            collector = temp_path / "fake_collect.sh"
            write_fake_collector(
                collector,
                r'''
                [[ "${STABLE_LOG_COPY:-}" == "1" ]]
                mkdir -p "$OUTPUT_DIR"
                cat > "$OUTPUT_DIR/20260707-000000-${DEVICE_LABEL}-latest.jsonl" <<'JSONL'
                {"automation_session_id":"explicit-hide","event":"input_text_navigation_lifecycle","timestamp":"2026-07-05T00:00:01Z","keyboard_height":320,"keyboard_visible":true,"has_pending_explicit_keyboard_hide":true}
                {"automation_session_id":"explicit-hide","event":"input_editor_trace","action":"keyboard_hide","phase":"frame_hide","timestamp":"2026-07-05T00:00:02Z","keyboard_height":0,"keyboard_visible":false,"keyboard_has_pending_explicit_hide":true}
                JSONL
                : > "$OUTPUT_DIR/20260707-000000-${DEVICE_LABEL}-input.jsonl"
                ''',
            )

            result = run_gate(
                temp_path,
                collector,
                DEVICE_ID="fixture-device",
                KEYBOARD_FOCUS_LANE="explicit_keyboard_hide",
            )
            payload = summary_payload(temp_path)

        self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
        self.assertIn("Keyboard focus proof gate accepted", result.stdout)
        requirement = payload["keyboard_focus_matrix_requirement"]
        self.assertEqual(requirement["status"], "accepted")
        self.assertIn("explicit_keyboard_hide", requirement["passed_lanes"])

    def test_missing_external_routes_fail_and_preserve_summary(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            temp_path = Path(temp)
            collector = temp_path / "fake_collect.sh"
            write_fake_collector(
                collector,
                r'''
                mkdir -p "$OUTPUT_DIR"
                cat > "$OUTPUT_DIR/20260707-000000-${DEVICE_LABEL}-latest.jsonl" <<'JSONL'
                {"automation_session_id":"partial-route","event":"input_keyboard","timestamp":"2026-07-05T00:00:01Z","key":"space","modifiers":"none","phase":"pressed","input_kind":"keyboard","is_text_editing":false}
                {"automation_session_id":"partial-route","event":"input_keyboard_responder_lifecycle","timestamp":"2026-07-05T00:00:02Z","phase":"become_first_responder","input_kind":"keyboard","become_first_responder_result":true}
                {"automation_session_id":"partial-route","event":"input_first_responder_probe","timestamp":"2026-07-05T00:00:03Z","input_kind":"keyboard","shortcut_responder_is_first_responder":true,"resolved_owner":"shortcut_responder"}
                {"automation_session_id":"partial-route","event":"input_text_navigation_lifecycle","timestamp":"2026-07-05T00:00:04Z","phase":"keyboard_retention_first_responder_claimed","input_kind":"keyboard","active_text_view_is_first_responder":true}
                JSONL
                : > "$OUTPUT_DIR/20260707-000000-${DEVICE_LABEL}-input.jsonl"
                ''',
            )

            result = run_gate(
                temp_path,
                collector,
                DEVICE_ID="fixture-device",
                KEYBOARD_FOCUS_LANE="external_keyboard_route_restore",
            )
            payload = summary_payload(temp_path)

        self.assertEqual(result.returncode, 4)
        self.assertIn("Keyboard focus proof gate failed", result.stderr)
        lane = payload["keyboard_focus_matrix"]["external_keyboard_route_restore"]
        self.assertEqual(lane["status"], "failed_required_routes_missing")
        self.assertIn("f2_edit_selected", lane["pass_fail_fields"]["missing_routes"])

    def test_wrong_lane_fails_even_when_another_lane_passes(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            temp_path = Path(temp)
            collector = temp_path / "fake_collect.sh"
            write_fake_collector(
                collector,
                r'''
                mkdir -p "$OUTPUT_DIR"
                cat > "$OUTPUT_DIR/20260707-000000-${DEVICE_LABEL}-latest.jsonl" <<'JSONL'
                {"automation_session_id":"explicit-hide","event":"input_text_navigation_lifecycle","timestamp":"2026-07-05T00:00:01Z","keyboard_height":320,"keyboard_visible":true,"has_pending_explicit_keyboard_hide":true}
                {"automation_session_id":"explicit-hide","event":"input_editor_trace","action":"keyboard_hide","phase":"frame_hide","timestamp":"2026-07-05T00:00:02Z","keyboard_height":0,"keyboard_visible":false,"keyboard_has_pending_explicit_hide":true}
                JSONL
                : > "$OUTPUT_DIR/20260707-000000-${DEVICE_LABEL}-input.jsonl"
                ''',
            )

            result = run_gate(
                temp_path,
                collector,
                DEVICE_ID="fixture-device",
                KEYBOARD_FOCUS_LANE="external_keyboard_route_restore",
            )
            payload = summary_payload(temp_path)

        self.assertEqual(result.returncode, 4)
        requirement = payload["keyboard_focus_matrix_requirement"]
        self.assertIn("explicit_keyboard_hide", requirement["passed_lanes"])
        self.assertIn("external_keyboard_route_restore:not_observed", requirement["required_lane_failures"])

    def test_no_keyboard_activity_fails_and_preserves_summary(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            temp_path = Path(temp)
            collector = temp_path / "fake_collect.sh"
            write_fake_collector(
                collector,
                r'''
                mkdir -p "$OUTPUT_DIR"
                cat > "$OUTPUT_DIR/20260707-000000-${DEVICE_LABEL}-latest.jsonl" <<'JSONL'
                {"automation_session_id":"no-keyboard","event":"app_launched","timestamp":"2026-07-05T00:00:01Z"}
                JSONL
                : > "$OUTPUT_DIR/20260707-000000-${DEVICE_LABEL}-input.jsonl"
                ''',
            )

            result = run_gate(
                temp_path,
                collector,
                DEVICE_ID="fixture-device",
                KEYBOARD_FOCUS_LANE="hardware_keyboard_inline_no_software_lift",
            )
            payload = summary_payload(temp_path)

        self.assertEqual(result.returncode, 4)
        self.assertEqual(payload["keyboard_record_count"], 0)
        self.assertEqual(payload["keyboard_focus_matrix_requirement"]["status"], "blocked")
        self.assertIn(
            "hardware_keyboard_inline_no_software_lift:not_observed",
            payload["keyboard_focus_matrix_requirement"]["required_lane_failures"],
        )

    def test_missing_input_log_writes_failure_summary(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            temp_path = Path(temp)
            collector = temp_path / "fake_collect.sh"
            write_fake_collector(
                collector,
                r'''
                mkdir -p "$OUTPUT_DIR"
                echo '{"automation_session_id":"missing-input","event":"app_launched"}' \
                  > "$OUTPUT_DIR/20260707-000000-${DEVICE_LABEL}-latest.jsonl"
                ''',
            )

            result = run_gate(
                temp_path,
                collector,
                DEVICE_ID="fixture-device",
                KEYBOARD_FOCUS_LANE="explicit_keyboard_hide",
            )
            payload = summary_payload(temp_path)

        self.assertEqual(result.returncode, 4)
        self.assertEqual(payload["status"], "failed")
        self.assertEqual(payload["reason"], "input_automation_log_missing")


if __name__ == "__main__":
    unittest.main(verbosity=2)
