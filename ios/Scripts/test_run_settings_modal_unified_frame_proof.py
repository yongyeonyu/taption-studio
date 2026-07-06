#!/usr/bin/env python3
from __future__ import annotations

import json
import os
from pathlib import Path
import subprocess
import tempfile
import textwrap
import unittest


SCRIPT = Path(__file__).with_name("run_settings_modal_unified_frame_proof.sh")
EXPECTED_FILTER = "TaptionUITests/TaptionUITests/testSettingsPopupKeepsStableFrameAcrossCategories"


def write_fake_runner(path: Path) -> None:
    path.write_text(
        textwrap.dedent(
            r'''
            #!/usr/bin/env python3
            from __future__ import annotations

            import json
            import os
            from pathlib import Path
            import sys

            args = sys.argv[1:]
            Path(os.environ["FAKE_RUNNER_ARGS"]).write_text(
                json.dumps(args, indent=2) + "\n",
                encoding="utf-8",
            )

            manifest_path = Path(args[args.index("--manifest-path") + 1])
            manifest_path.parent.mkdir(parents=True, exist_ok=True)

            test_filters = [
                args[index + 1]
                for index, arg in enumerate(args)
                if arg == "--test-filter"
            ]
            if os.environ.get("FAKE_DROP_TEST_FILTER") == "1":
                test_filters = []
            payload = {
                "status": os.environ.get("FAKE_MANIFEST_STATUS", "passed"),
                "dry_run": "--dry-run" in args,
                "connected_ipad_present": os.environ.get("FAKE_CONNECTED_IPAD_PRESENT", "1") == "1",
                "simulator_substituted": os.environ.get("FAKE_SIMULATOR_SUBSTITUTED", "0") == "1",
                "command_available": os.environ.get("FAKE_COMMAND_AVAILABLE", "1") == "1",
                "xcodebuild_exit_code": int(os.environ.get("FAKE_XCODEBUILD_EXIT_CODE", "0")),
                "test_filters": test_filters,
                "automation_preflight_status": os.environ.get("FAKE_PREFLIGHT_STATUS", "ready"),
                "automation_mode_status": os.environ.get("FAKE_AUTOMATION_MODE_STATUS", "enabled"),
            }
            manifest_path.write_text(
                json.dumps(payload, indent=2, sort_keys=True) + "\n",
                encoding="utf-8",
            )

            raise SystemExit(int(os.environ.get("FAKE_RUNNER_EXIT", "0")))
            '''
        ).lstrip(),
        encoding="utf-8",
    )
    path.chmod(0o755)


def run_gate(temp_path: Path, **env_overrides: str) -> subprocess.CompletedProcess[str]:
    env = os.environ.copy()
    env.update(
        {
            "RUN_ID": "fixture-settings-modal-proof",
            "REPORT_DIR": str(temp_path / "report"),
            "MANIFEST_PATH": str(temp_path / "manifest.json"),
        }
    )
    env.update(env_overrides)
    return subprocess.run(
        ["bash", str(SCRIPT)],
        check=False,
        text=True,
        capture_output=True,
        env=env,
    )


class SettingsModalUnifiedFrameProofScriptTests(unittest.TestCase):
    def test_shell_script_has_valid_bash_syntax(self) -> None:
        result = subprocess.run(
            ["bash", "-n", str(SCRIPT)],
            check=False,
            text=True,
            capture_output=True,
        )

        self.assertEqual(result.returncode, 0, result.stderr)

    def test_dry_run_prints_exact_runner_command_without_device_id(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            result = run_gate(Path(temp), DRY_RUN="1")

        self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
        self.assertIn("Runner command:", result.stdout)
        self.assertIn("run_connected_ipad_taption_ui_tests.py", result.stdout)
        self.assertIn("--dry-run", result.stdout)
        self.assertIn("--test-filter", result.stdout)
        self.assertIn(EXPECTED_FILTER, result.stdout)
        self.assertNotIn("--device-id", result.stdout)

    def test_dry_run_includes_device_id_when_supplied(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            result = run_gate(Path(temp), DRY_RUN="1", DEVICE_ID="fixture-ipad")

        self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
        self.assertIn("--device-id", result.stdout)
        self.assertIn("fixture-ipad", result.stdout)

    def test_device_id_is_required_for_real_run(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            result = run_gate(Path(temp))

        self.assertEqual(result.returncode, 2)
        self.assertIn("DEVICE_ID is required", result.stderr)

    def test_passed_manifest_is_accepted_and_preserves_preflight_fields(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            temp_path = Path(temp)
            runner = temp_path / "fake_runner.py"
            args_path = temp_path / "runner_args.json"
            write_fake_runner(runner)

            result = run_gate(
                temp_path,
                RUNNER_SCRIPT=str(runner),
                FAKE_RUNNER_ARGS=str(args_path),
                DEVICE_ID="fixture-ipad",
                FAKE_PREFLIGHT_STATUS="preflight_needed",
                FAKE_AUTOMATION_MODE_STATUS="disabled_auth_bypass_on_demand",
            )
            args = json.loads(args_path.read_text(encoding="utf-8"))
            manifest = json.loads((temp_path / "manifest.json").read_text(encoding="utf-8"))

        self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
        self.assertIn("Settings modal unified-frame proof gate accepted", result.stdout)
        self.assertIn("automation_preflight_status=preflight_needed", result.stdout)
        self.assertIn("automation_mode_status=disabled_auth_bypass_on_demand", result.stdout)
        self.assertIn("--device-id", args)
        self.assertIn("fixture-ipad", args)
        self.assertIn(EXPECTED_FILTER, manifest["test_filters"])

    def test_skipped_preflight_manifest_fails_closed_but_is_preserved(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            temp_path = Path(temp)
            runner = temp_path / "fake_runner.py"
            write_fake_runner(runner)

            result = run_gate(
                temp_path,
                RUNNER_SCRIPT=str(runner),
                FAKE_RUNNER_ARGS=str(temp_path / "runner_args.json"),
                DEVICE_ID="fixture-ipad",
                FAKE_MANIFEST_STATUS="skipped_host_automation_preflight",
                FAKE_PREFLIGHT_STATUS="blocked",
                FAKE_AUTOMATION_MODE_STATUS="disabled_authentication_required",
            )
            manifest_path = temp_path / "manifest.json"
            manifest = json.loads(manifest_path.read_text(encoding="utf-8"))
            manifest_exists = manifest_path.exists()

        self.assertEqual(result.returncode, 4)
        self.assertTrue(manifest_exists)
        self.assertEqual(manifest["status"], "skipped_host_automation_preflight")
        self.assertIn("Settings modal unified-frame proof gate failed", result.stderr)
        self.assertIn("automation_preflight_status=blocked", result.stderr)
        self.assertIn("manifest=", result.stderr)

    def test_failed_xcuitest_runner_exits_nonzero_and_preserves_manifest(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            temp_path = Path(temp)
            runner = temp_path / "fake_runner.py"
            write_fake_runner(runner)

            result = run_gate(
                temp_path,
                RUNNER_SCRIPT=str(runner),
                FAKE_RUNNER_ARGS=str(temp_path / "runner_args.json"),
                DEVICE_ID="fixture-ipad",
                FAKE_MANIFEST_STATUS="failed",
                FAKE_XCODEBUILD_EXIT_CODE="65",
                FAKE_RUNNER_EXIT="65",
            )
            manifest = json.loads((temp_path / "manifest.json").read_text(encoding="utf-8"))

        self.assertEqual(result.returncode, 65)
        self.assertEqual(manifest["status"], "failed")
        self.assertIn("xcodebuild_exit_code=65", result.stderr)

    def test_missing_required_filter_fails_closed(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            temp_path = Path(temp)
            runner = temp_path / "fake_runner.py"
            write_fake_runner(runner)

            result = run_gate(
                temp_path,
                RUNNER_SCRIPT=str(runner),
                FAKE_RUNNER_ARGS=str(temp_path / "runner_args.json"),
                DEVICE_ID="fixture-ipad",
                FAKE_DROP_TEST_FILTER="1",
            )

        self.assertEqual(result.returncode, 4)
        self.assertIn("settings_stable_frame_filter_missing", result.stderr)

    def test_missing_manifest_fails_closed(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            temp_path = Path(temp)
            runner = temp_path / "fake_runner.py"
            runner.write_text(
                "#!/usr/bin/env python3\nraise SystemExit(0)\n",
                encoding="utf-8",
            )
            runner.chmod(0o755)

            result = run_gate(
                temp_path,
                RUNNER_SCRIPT=str(runner),
                DEVICE_ID="fixture-ipad",
            )

        self.assertEqual(result.returncode, 4)
        self.assertIn("Settings modal proof manifest missing", result.stderr)


if __name__ == "__main__":
    raise SystemExit(unittest.main())
