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

            <!-- taption-external-ai-policy
            manual_srt_beta_only=false
            user_owned_provider_key_only=false
            app_owned_relay_default=true
            default_source_media_upload=false
            subtitle_text_requires_explicit_action=true
            provider_credentials_in_release=false
            provider_sdk_in_release=false
            -->

            The prose can be reworded without changing the machine policy.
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

    CLAUDE_TRANSPORT = "ios/Taption/Core/Release/ExternalAI/ExternalAIClaudeTransport.swift"

    def write_source(self, root: Path, relative: str, text: str) -> None:
        path = root / relative
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(text, encoding="utf-8")

    def test_claude_transport_owner_may_name_its_own_host(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            self.write_fixture_repo(root)
            self.write_source(
                root,
                self.CLAUDE_TRANSPORT,
                'static let baseURL = URL(string: "https://api.anthropic.com")!',
            )

            completed = run_audit_for_repo(root, "--require-pass")

        self.assertEqual(completed.returncode, 0, completed.stdout)

    def test_claude_host_outside_its_transport_owner_fails(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            self.write_fixture_repo(
                root,
                runtime_source='let url = "https://api.anthropic.com/v1/messages"',
            )

            completed = run_audit_for_repo(root, "--require-pass")

        self.assertEqual(completed.returncode, 5)
        result = json.loads(completed.stdout)
        self.assertIn("ios/Taption/Feature.swift", result["facts"]["runtime_hits"])

    def test_claude_transport_owner_may_not_name_another_provider(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            self.write_fixture_repo(root)
            self.write_source(
                root,
                self.CLAUDE_TRANSPORT,
                'let a = "https://api.anthropic.com"\nlet b = "https://api.openai.com"\n'
                'let k = "ANTHROPIC_API_KEY"',
            )

            completed = run_audit_for_repo(root, "--require-pass")

        self.assertEqual(completed.returncode, 5)
        hits = json.loads(completed.stdout)["facts"]["runtime_hits"][self.CLAUDE_TRANSPORT]
        self.assertEqual(hits["provider_api_url"], [r"api\.openai\.com"])
        self.assertIn("provider_api_key_literal", hits)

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

    def test_missing_machine_readable_policy_fails(self) -> None:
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

    def test_app_owned_credentials_policy_fails(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            self.write_fixture_repo(
                root,
                policy_text=self.default_policy_text().replace(
                    "provider_credentials_in_release=false",
                    "provider_credentials_in_release=true",
                ),
            )

            completed = run_audit_for_repo(root, "--require-pass")

        self.assertEqual(completed.returncode, 5)
        result = json.loads(completed.stdout)
        self.assertFalse(result["gates"]["manual_srt_policy_documented"])

    def test_superseded_manual_srt_only_policy_fails(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            self.write_fixture_repo(
                root,
                policy_text=self.default_policy_text().replace(
                    "manual_srt_beta_only=false", "manual_srt_beta_only=true"
                ),
            )

            completed = run_audit_for_repo(root, "--require-pass")

        self.assertEqual(completed.returncode, 5)
        result = json.loads(completed.stdout)
        self.assertFalse(result["gates"]["manual_srt_policy_documented"])


    def test_superseded_user_key_only_policy_fails(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            self.write_fixture_repo(
                root,
                policy_text=self.default_policy_text()
                .replace("user_owned_provider_key_only=false", "user_owned_provider_key_only=true")
                .replace("app_owned_relay_default=true\n", ""),
            )

            completed = run_audit_for_repo(root, "--require-pass")

        self.assertEqual(completed.returncode, 5)
        result = json.loads(completed.stdout)
        self.assertFalse(result["gates"]["manual_srt_policy_documented"])
        self.assertEqual(
            result["facts"]["invalid_or_missing_policy_flags"],
            ["app_owned_relay_default", "user_owned_provider_key_only"],
        )


if __name__ == "__main__":
    unittest.main(verbosity=2)
