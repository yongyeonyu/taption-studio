#!/usr/bin/env python3
from __future__ import annotations

import json
import subprocess
import tempfile
import unittest
from pathlib import Path


SCRIPT = Path(__file__).with_name("run_nle_real_device_proof_gate.py")


class NLERealDeviceProofGateRunnerTests(unittest.TestCase):
    def write_fixture_repo(self, root: Path, analyzer_exit: int = 0) -> None:
        scripts = root / "ios/Scripts"
        project = root / "ios/taption.xcodeproj"
        scripts.mkdir(parents=True, exist_ok=True)
        project.mkdir(parents=True, exist_ok=True)
        (project / "project.pbxproj").write_text(
            "MARKETING_VERSION = 01.00.15;\nCURRENT_PROJECT_VERSION = 50;\n",
            encoding="utf-8",
        )
        (scripts / "list_test_devices.sh").write_text(
            "#!/usr/bin/env bash\n"
            "echo '== Connected physical devices =='\n"
            "echo 'fixture-iPad unavailable'\n",
            encoding="utf-8",
        )
        (scripts / "list_test_devices.sh").chmod(0o755)
        (scripts / "analyze_device_timeline_log.py").write_text(
            "#!/usr/bin/env python3\n"
            "import sys\n"
            "print('{\"status\":\"pass\"}')\n"
            f"sys.exit({analyzer_exit})\n",
            encoding="utf-8",
        )
        (scripts / "analyze_device_timeline_log.py").chmod(0o755)
        subprocess.run(
            ["git", "init"],
            cwd=root,
            check=True,
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
        )
        subprocess.run(
            ["git", "config", "user.email", "test@example.com"],
            cwd=root,
            check=True,
        )
        subprocess.run(
            ["git", "config", "user.name", "Test"],
            cwd=root,
            check=True,
        )
        (root / "README.md").write_text("fixture\n", encoding="utf-8")
        subprocess.run(["git", "add", "README.md"], cwd=root, check=True)
        subprocess.run(
            ["git", "commit", "-m", "fixture"],
            cwd=root,
            check=True,
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
        )

    def run_gate(self, repo_root: Path, *args: str) -> subprocess.CompletedProcess[str]:
        return subprocess.run(
            [str(SCRIPT), "--repo-root", str(repo_root), *args],
            check=False,
            text=True,
            capture_output=True,
        )

    def test_no_log_writes_unavailable_manifest(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            self.write_fixture_repo(root)
            manifest = root / "manifest.json"

            result = self.run_gate(root, "--manifest", str(manifest))
            payload = json.loads(manifest.read_text(encoding="utf-8"))

        self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
        self.assertEqual(payload["status"], "unavailable")
        self.assertFalse(payload["is_real_device_proof"])

    def test_require_proof_fails_without_log(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            self.write_fixture_repo(root)

            result = self.run_gate(root, "--require-proof")

        self.assertEqual(result.returncode, 5)
        payload = json.loads(result.stdout)
        self.assertEqual(payload["status"], "unavailable")

    def test_final_gate_without_log_records_current_project_expected_version(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            self.write_fixture_repo(root)
            manifest = root / "manifest.json"

            result = self.run_gate(root, "--manifest", str(manifest), "--final-gate")
            payload = json.loads(manifest.read_text(encoding="utf-8"))

        self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
        self.assertEqual(payload["status"], "unavailable")
        self.assertEqual(payload["expected_version"], "01.00.15")
        self.assertEqual(payload["expected_build"], "50")
        self.assertEqual(payload["expected_version_source"], "current_project")
        self.assertEqual(payload["expected_value_sources"]["version"], "current_project")
        self.assertEqual(payload["expected_value_sources"]["build"], "current_project")
        self.assertTrue(payload["final_gate"])

    def test_analyzer_success_marks_proved(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            self.write_fixture_repo(root)
            latest_log = root / "latest.jsonl"
            latest_log.write_text("{}\n", encoding="utf-8")

            result = self.run_gate(root, "--latest-log", str(latest_log), "--final-gate")

        self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
        payload = json.loads(result.stdout)
        self.assertEqual(payload["status"], "proved")
        self.assertTrue(payload["is_real_device_proof"])
        self.assertIn("--expected-version", payload["analyzer_args"])
        self.assertIn("01.00.15", payload["analyzer_args"])
        self.assertIn("--expected-build", payload["analyzer_args"])
        self.assertIn("50", payload["analyzer_args"])
        for required_arg in [
            "--require-static-dynamic-render-evidence",
            "--min-playback-samples",
            "5",
            "--min-render-packet-samples",
            "5",
            "--max-cpu-p95",
            "65",
            "--require-frame-drop-evidence",
            "--max-frame-drop-count",
            "0",
            "--require-cache-rebuild-counter-evidence",
            "--max-cache-rebuild-events",
            "1",
            "--max-playback-cache-rebuild-events",
            "0",
            "--require-swiftui-publish-counter-evidence",
            "--max-swiftui-publish-events",
            "0",
        ]:
            self.assertIn(required_arg, payload["analyzer_args"])

    def test_explicit_expected_version_overrides_current_project_default(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            self.write_fixture_repo(root)
            latest_log = root / "latest.jsonl"
            latest_log.write_text("{}\n", encoding="utf-8")

            result = self.run_gate(
                root,
                "--latest-log",
                str(latest_log),
                "--final-gate",
                "--expected-version",
                "01.99.00",
                "--expected-build",
                "999",
            )

        self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
        payload = json.loads(result.stdout)
        self.assertEqual(payload["expected_version"], "01.99.00")
        self.assertEqual(payload["expected_build"], "999")
        self.assertEqual(payload["expected_version_source"], "explicit")
        self.assertEqual(payload["expected_value_sources"]["version"], "explicit")
        self.assertEqual(payload["expected_value_sources"]["build"], "explicit")
        self.assertIn("01.99.00", payload["analyzer_args"])
        self.assertIn("999", payload["analyzer_args"])

    def test_mixed_explicit_and_current_project_expectation_sources_are_recorded(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            self.write_fixture_repo(root)
            latest_log = root / "latest.jsonl"
            latest_log.write_text("{}\n", encoding="utf-8")

            result = self.run_gate(
                root,
                "--latest-log",
                str(latest_log),
                "--final-gate",
                "--expected-version",
                "01.99.00",
            )

        self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
        payload = json.loads(result.stdout)
        self.assertEqual(payload["expected_version"], "01.99.00")
        self.assertEqual(payload["expected_build"], "50")
        self.assertEqual(payload["expected_version_source"], "mixed")
        self.assertEqual(payload["expected_value_sources"]["version"], "explicit")
        self.assertEqual(payload["expected_value_sources"]["build"], "current_project")
        self.assertIn("01.99.00", payload["analyzer_args"])
        self.assertIn("50", payload["analyzer_args"])

    def test_analyzer_failure_is_not_proof(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            self.write_fixture_repo(root, analyzer_exit=7)
            latest_log = root / "latest.jsonl"
            latest_log.write_text("{}\n", encoding="utf-8")

            result = self.run_gate(root, "--latest-log", str(latest_log))

        self.assertEqual(result.returncode, 4)
        payload = json.loads(result.stdout)
        self.assertEqual(payload["status"], "analysis_failed")
        self.assertFalse(payload["is_real_device_proof"])


if __name__ == "__main__":
    unittest.main()
