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
SCRIPT = REPO_ROOT / "ios/Scripts/audit_external_ai_subtitle_review_policy.py"


def run_audit_for_repo(repo_root: Path, *extra_args: str) -> subprocess.CompletedProcess[str]:
    return subprocess.run(
        [sys.executable, str(SCRIPT), "--repo-root", str(repo_root), *extra_args],
        check=False,
        text=True,
        stdout=subprocess.PIPE,
        stderr=subprocess.PIPE,
    )


class ExternalAISubtitleReviewPolicyAuditTests(unittest.TestCase):
    def write_fixture_repo(
        self,
        root: Path,
        *,
        policy_text: str | None = None,
        project_text: str = "",
        package_resolved_text: str = '{"pins":[],"version":3}',
        runtime_source: str = "",
    ) -> None:
        policy_path = root / "docs/product_behavior/EXTERNAL_AI_SUBTITLE_REVIEW_POLICY.md"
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

        source_path = root / "ios/Taption/Feature.swift"
        source_path.parent.mkdir(parents=True, exist_ok=True)
        source_path.write_text(runtime_source, encoding="utf-8")

    @staticmethod
    def default_policy_text() -> str:
        return textwrap.dedent(
            """\
            # External AI Subtitle Review Policy

            The first experiment is a beta-only manual SRT round trip.
            Taption must not send source media to any external AI provider.
            Subtitle text may leave the device only after explicit user action.
            There is no provider key in the release app.
            Source media must not leave device in the default mode.
            """
        )

    def test_current_repo_passes_external_ai_policy_audit(self) -> None:
        completed = run_audit_for_repo(REPO_ROOT, "--require-pass")

        self.assertEqual(completed.returncode, 0, completed.stderr + completed.stdout)
        result = json.loads(completed.stdout)
        self.assertEqual(result["status"], "pass")
        self.assertTrue(result["external_ai_subtitle_review_policy_ready"])
        self.assertEqual(result["findings"], [])

    def test_provider_package_link_fails(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            self.write_fixture_repo(root, project_text="GoogleGenerativeAI in Frameworks")

            completed = run_audit_for_repo(root, "--require-pass")

        self.assertEqual(completed.returncode, 5)
        result = json.loads(completed.stdout)
        self.assertFalse(result["gates"]["no_external_ai_provider_sdk_packages"])

    def test_runtime_provider_url_fails(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            self.write_fixture_repo(
                root,
                runtime_source='let url = "https://api.openai.com/v1/chat/completions"',
            )

            completed = run_audit_for_repo(root, "--require-pass")

        self.assertEqual(completed.returncode, 5)
        result = json.loads(completed.stdout)
        self.assertFalse(result["gates"]["no_external_ai_runtime_api_surface"])

    def test_runtime_provider_key_literal_fails(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            self.write_fixture_repo(root, runtime_source='let keyName = "GEMINI_API_KEY"')

            completed = run_audit_for_repo(root, "--require-pass")

        self.assertEqual(completed.returncode, 5)
        result = json.loads(completed.stdout)
        self.assertFalse(result["gates"]["no_external_ai_runtime_api_surface"])

    def test_local_whisper_model_id_is_allowed(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            self.write_fixture_repo(
                root,
                runtime_source='let model = "openai/whisper-large-v3-turbo"',
            )

            completed = run_audit_for_repo(root, "--require-pass")

        self.assertEqual(completed.returncode, 0, completed.stderr + completed.stdout)
        result = json.loads(completed.stdout)
        self.assertTrue(result["external_ai_subtitle_review_policy_ready"])

    def test_missing_manual_srt_policy_fails(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            self.write_fixture_repo(
                root,
                policy_text="Subtitle review may use a future service.",
            )

            completed = run_audit_for_repo(root, "--require-pass")

        self.assertEqual(completed.returncode, 5)
        result = json.loads(completed.stdout)
        self.assertFalse(result["gates"]["manual_srt_policy_documented"])


if __name__ == "__main__":
    unittest.main(verbosity=2)
