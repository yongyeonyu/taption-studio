#!/usr/bin/env python3

from __future__ import annotations

import json
from pathlib import Path
import subprocess
import sys
import tempfile
import textwrap
import unittest


REPO_ROOT = Path(__file__).resolve().parents[2]
SCRIPT = REPO_ROOT / "ios/Scripts/audit_rnnoise_release_surface.py"


def run_audit_for_repo(repo_root: Path, *extra_args: str) -> subprocess.CompletedProcess[str]:
    return subprocess.run(
        [sys.executable, str(SCRIPT), "--repo-root", str(repo_root), *extra_args],
        check=False,
        text=True,
        stdout=subprocess.PIPE,
        stderr=subprocess.PIPE,
    )


class RNNoiseReleaseSurfaceAuditTests(unittest.TestCase):
    def write_fixture_repo(
        self,
        root: Path,
        *,
        policy_text: str | None = None,
        project_text: str = "",
        package_resolved_text: str = '{"pins":[],"version":3}',
        app_source: str = "",
        public_copy: str = "Paid upfront on-device Auto Caption.",
    ) -> None:
        policy_path = root / "docs/product_behavior/RNNOISE_AUDIO_NOISE_REDUCTION_REVIEW.md"
        policy_path.parent.mkdir(parents=True, exist_ok=True)
        policy_path.write_text(policy_text or self.default_policy_text(), encoding="utf-8")

        project_path = root / "ios/taption.xcodeproj/project.pbxproj"
        project_path.parent.mkdir(parents=True, exist_ok=True)
        project_path.write_text(project_text, encoding="utf-8")

        package_path = (
            root
            / "ios/taption.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved"
        )
        package_path.parent.mkdir(parents=True, exist_ok=True)
        package_path.write_text(package_resolved_text, encoding="utf-8")

        source_path = root / "ios/Taption/Core/Release/Speech/Feature.swift"
        source_path.parent.mkdir(parents=True, exist_ok=True)
        source_path.write_text(app_source, encoding="utf-8")

        for relative_path in [
            "ios/Taption/Core/Common/AppStore/AppStoreProductPageCopy.swift",
            "ios/Taption/Core/Common/Help/HelpContent.swift",
            "ios/Taption/Core/Common/Help/HelpLanguage.swift",
        ]:
            copy_path = root / relative_path
            copy_path.parent.mkdir(parents=True, exist_ok=True)
            copy_path.write_text(public_copy, encoding="utf-8")

    @staticmethod
    def default_policy_text() -> str:
        return textwrap.dedent(
            """\
            # RNNoise Audio Noise Reduction Review

            RNNoise is not release-ready and must stay hidden/internal.
            The future local wrapper spike must not run on the playback/editor hot path.
            The app must not fetch model files at app runtime.
            """
        )

    def test_current_repo_passes_rnnoise_release_surface_audit(self) -> None:
        completed = run_audit_for_repo(REPO_ROOT, "--require-pass")

        self.assertEqual(completed.returncode, 0, completed.stderr + completed.stdout)
        result = json.loads(completed.stdout)
        self.assertEqual(result["status"], "pass")
        self.assertTrue(result["rnnoise_release_surface_ready"])
        self.assertEqual(result["findings"], [])

    def test_package_or_project_link_fails(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            self.write_fixture_repo(root, project_text="xiph/rnnoise in Frameworks")

            completed = run_audit_for_repo(root, "--require-pass")

        self.assertEqual(completed.returncode, 5)
        result = json.loads(completed.stdout)
        self.assertFalse(result["gates"]["no_rnnoise_package_or_project_link"])

    def test_app_target_runtime_symbol_fails(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            self.write_fixture_repo(root, app_source="let processor = RNNoiseProcessor()")

            completed = run_audit_for_repo(root, "--require-pass")

        self.assertEqual(completed.returncode, 5)
        result = json.loads(completed.stdout)
        self.assertFalse(result["gates"]["no_rnnoise_app_target_runtime_surface"])

    def test_runtime_model_fetch_fails(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            self.write_fixture_repo(
                root,
                app_source='let modelURL = "https://models.xiph.org/rnnoise/model.rnnn"',
            )

            completed = run_audit_for_repo(root, "--require-pass")

        self.assertEqual(completed.returncode, 5)
        result = json.loads(completed.stdout)
        self.assertFalse(result["gates"]["no_rnnoise_app_target_runtime_surface"])

    def test_public_copy_surface_fails(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            self.write_fixture_repo(root, public_copy="RNNoise noise reduction is included.")

            completed = run_audit_for_repo(root, "--require-pass")

        self.assertEqual(completed.returncode, 5)
        result = json.loads(completed.stdout)
        self.assertFalse(result["gates"]["no_rnnoise_public_copy_surface"])

    def test_missing_hidden_internal_policy_fails(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            self.write_fixture_repo(root, policy_text="RNNoise may be released soon.")

            completed = run_audit_for_repo(root, "--require-pass")

        self.assertEqual(completed.returncode, 5)
        result = json.loads(completed.stdout)
        self.assertFalse(result["gates"]["rnnoise_hidden_internal_policy_documented"])


if __name__ == "__main__":
    unittest.main(verbosity=2)
