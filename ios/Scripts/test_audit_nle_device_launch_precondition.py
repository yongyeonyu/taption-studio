#!/usr/bin/env python3
from __future__ import annotations

import json
import subprocess
import tempfile
import unittest
from pathlib import Path


SCRIPT = Path(__file__).with_name("audit_nle_device_launch_precondition.py")


class NLEDeviceLaunchPreconditionAuditTests(unittest.TestCase):
    def run_script(self, repo_root: Path, *args: str) -> subprocess.CompletedProcess[str]:
        return subprocess.run(
            [str(SCRIPT), "--repo-root", str(repo_root), *args],
            check=False,
            text=True,
            capture_output=True,
        )

    def initialize_repo(self, root: Path) -> str:
        subprocess.run(["git", "init"], cwd=root, check=True, stdout=subprocess.DEVNULL)
        subprocess.run(["git", "config", "user.email", "test@example.com"], cwd=root, check=True)
        subprocess.run(["git", "config", "user.name", "Test"], cwd=root, check=True)
        (root / "README.md").write_text("fixture\n", encoding="utf-8")
        subprocess.run(["git", "add", "."], cwd=root, check=True)
        subprocess.run(
            ["git", "commit", "-m", "fixture"],
            cwd=root,
            check=True,
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
        )
        return subprocess.check_output(["git", "rev-parse", "HEAD"], cwd=root, text=True).strip()

    def write_logs(self, root: Path, git_sha: str, launch_text: str) -> tuple[Path, Path, Path]:
        log_dir = root / "ios/Reports/Logs"
        log_dir.mkdir(parents=True, exist_ok=True)
        build_manifest = log_dir / "nle-c63-ipad-device-build.log.json"
        build_manifest.write_text(
            json.dumps(
                {
                    "exit_status": 0,
                    "git_sha": git_sha,
                    "destination": "platform=iOS,id=fixture-ipad",
                }
            ),
            encoding="utf-8",
        )
        install_log = log_dir / "device-install.log"
        install_log.write_text(
            "App installed:\n• bundleID: com.taption.studio\n",
            encoding="utf-8",
        )
        launch_log = log_dir / "device-launch.log"
        launch_log.write_text(launch_text, encoding="utf-8")
        return build_manifest, install_log, launch_log

    def test_launched_precondition_passes(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            git_sha = self.initialize_repo(root)
            self.write_logs(
                root,
                git_sha,
                "Launched application with com.taption.studio bundle identifier.\n",
            )

            result = self.run_script(root, "--require-launched")

        self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
        payload = json.loads(result.stdout)
        self.assertEqual(payload["status"], "proved")
        self.assertEqual(payload["launch_status"], "launched")
        self.assertTrue(payload["install_succeeded"])

    def test_locked_launch_is_partial_and_require_launched_fails(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            git_sha = self.initialize_repo(root)
            self.write_logs(
                root,
                git_sha,
                "Unable to launch com.taption.studio because the device was not, or could not be, unlocked.\n",
            )

            result = self.run_script(root, "--require-launched")

        self.assertEqual(result.returncode, 5)
        payload = json.loads(result.stdout)
        self.assertEqual(payload["status"], "partial")
        self.assertEqual(payload["launch_status"], "locked")
        self.assertTrue(payload["build_git_sha_matches_head"])
        self.assertTrue(any("launch_status=locked" in item for item in payload["missing"]))

    def test_stale_build_manifest_is_unproved_even_if_launch_succeeded(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            self.initialize_repo(root)
            self.write_logs(
                root,
                "stale-sha",
                "Launched application with com.taption.studio bundle identifier.\n",
            )

            result = self.run_script(root, "--require-launched")

        self.assertEqual(result.returncode, 5)
        payload = json.loads(result.stdout)
        self.assertEqual(payload["status"], "unproved")
        self.assertFalse(payload["build_git_sha_matches_head"])
        self.assertTrue(any("git_sha must match current HEAD" in item for item in payload["missing"]))

    def test_missing_logs_are_unproved(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            self.initialize_repo(root)

            result = self.run_script(root)

        self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
        payload = json.loads(result.stdout)
        self.assertEqual(payload["status"], "unproved")
        self.assertIn("device build manifest is missing", payload["missing"])
        self.assertIn("device install log is missing", payload["missing"])
        self.assertIn("device launch log is missing", payload["missing"])

    def test_default_log_discovery_prefers_device_launch_log_over_test_transcripts(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            git_sha = self.initialize_repo(root)
            self.write_logs(
                root,
                git_sha,
                "Unable to launch com.taption.studio because the device was not, or could not be, unlocked.\n",
            )
            noisy_log = root / "ios/Reports/Logs/nle-c63-device-launch-precondition-tests.log"
            noisy_log.write_text("test transcript that mentions device-launch but is not devicectl output\n", encoding="utf-8")

            result = self.run_script(root)

        self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
        payload = json.loads(result.stdout)
        self.assertEqual(payload["status"], "partial")
        self.assertEqual(payload["launch_status"], "locked")
        self.assertTrue(payload["launch_log_path"].endswith("device-launch.log"))


if __name__ == "__main__":
    unittest.main(verbosity=2)
