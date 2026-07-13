#!/usr/bin/env python3

from __future__ import annotations

from pathlib import Path
import sys
import tempfile
import unittest


SCRIPT_DIR = Path(__file__).resolve().parent
REPO_ROOT = SCRIPT_DIR.parents[1]
sys.path.insert(0, str(SCRIPT_DIR))

from audit_active_release_snapshot import audit, next_patch  # noqa: E402


class ActiveReleaseSnapshotAuditTests(unittest.TestCase):
    def write_fixture(
        self,
        root: Path,
        *,
        version: str = "01.01.65",
        build: str = "197",
        validated_version: str | None = None,
        validated_build: str | None = None,
        installed_version: str | None = None,
        installed_build: str | None = None,
    ) -> None:
        validated_version = validated_version or version
        validated_build = validated_build or build
        installed_version = installed_version or version
        installed_build = installed_build or build
        if int(installed_build) < int(build):
            next_version = version
            next_build = build
        else:
            next_version = next_patch(version)
            next_build = str(int(build) + 1)
        current = f"{version} ({build})"
        validated = f"{validated_version} ({validated_build})"
        installed = f"{installed_version} ({installed_build})"
        next_install = f"{next_version} ({next_build})"
        release_note = f"docs/release_notes/RELEASE_v{version}.md"
        proof = (
            "docs/validation_evidence/"
            f"current_candidate_proof_v{validated_version}.md"
        )

        files = {
            "ios/taption.xcodeproj/project.pbxproj": (
                f"MARKETING_VERSION = {version};\n"
                f"CURRENT_PROJECT_VERSION = {build};\n"
            ),
            "ios/Taption/Core/Common/AppVersion.swift": (
                f'static let current = "{version}"\n'
                f'static let initialBuildNumber = "{build}"\n'
            ),
            "AGENTS.md": (
                f"current source version: `{current}`\n"
                f"latest device-validated candidate: `{validated}`\n"
                f"installed app checkpoint: `{installed}`\n"
                f"next iPad/iPhone physical install: `{next_install}`\n"
                f"latest release note: `{release_note}`\n"
            ),
            "docs/planning_queue/ACTION_ITEMS.md": (
                f"current source candidate: `{current}`\n"
                f"latest device-validated candidate: `{validated}`\n"
                f"installed app checkpoint: `{installed}`\n"
                f"next iPad/iPhone physical install: `{next_install}`\n"
            ),
            "docs/quality_validation/test_result.md": (
                f"validated candidate: `{validated}`\n"
                f"installed app checkpoint: `{installed}`\n"
                f"next iPad/iPhone physical install: `{next_install}`\n"
                f"release note: `{release_note}`\n"
                f"completed baseline: `{proof}`\n"
            ),
            release_note: "release\n",
            proof: "proof\n",
        }
        for relative, content in files.items():
            path = root / relative
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_text(content, encoding="utf-8")

    def test_current_repo_passes(self) -> None:
        result = audit(REPO_ROOT)
        self.assertTrue(result["passed"], result)

    def test_complete_fixture_passes(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            self.write_fixture(root)
            result = audit(root)
        self.assertTrue(result["passed"], result)

    def test_installed_source_can_be_ahead_of_behavior_validated_candidate(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            self.write_fixture(
                root,
                version="01.01.66",
                build="198",
                validated_version="01.01.65",
                validated_build="197",
            )
            result = audit(root)
        self.assertTrue(result["passed"], result)
        self.assertEqual(result["version"], "01.01.66")
        self.assertEqual(result["validated_version"], "01.01.65")

    def test_testflight_source_can_be_ahead_of_installed_candidate(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            self.write_fixture(
                root,
                version="01.01.67",
                build="199",
                validated_version="01.01.65",
                validated_build="197",
                installed_version="01.01.66",
                installed_build="198",
            )
            result = audit(root)
        self.assertTrue(result["passed"], result)
        self.assertEqual(result["installed_version"], "01.01.66")

    def test_stale_test_result_fails(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            self.write_fixture(root)
            path = root / "docs/quality_validation/test_result.md"
            path.write_text(
                path.read_text(encoding="utf-8").replace("01.01.65 (197)", "01.01.57 (189)"),
                encoding="utf-8",
            )
            result = audit(root)
        self.assertFalse(result["passed"])
        failed = {row["check"] for row in result["checks"] if not row["passed"]}
        self.assertIn("validated_candidates_match", failed)
        self.assertIn("installed_candidates_match", failed)

    def test_wrong_next_install_fails(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            self.write_fixture(root)
            path = root / "docs/planning_queue/ACTION_ITEMS.md"
            path.write_text(
                path.read_text(encoding="utf-8").replace("01.01.66 (198)", "01.01.65 (197)"),
                encoding="utf-8",
            )
            result = audit(root)
        self.assertFalse(result["passed"])
        failed = {row["check"] for row in result["checks"] if not row["passed"]}
        self.assertIn("next_install_candidates_match", failed)

    def test_split_project_versions_fail(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            self.write_fixture(root)
            project = root / "ios/taption.xcodeproj/project.pbxproj"
            project.write_text(
                project.read_text(encoding="utf-8")
                + "MARKETING_VERSION = 01.01.64;\n",
                encoding="utf-8",
            )
            result = audit(root)
        self.assertFalse(result["passed"])
        failed = {row["check"] for row in result["checks"] if not row["passed"]}
        self.assertIn("project_version_unique", failed)


if __name__ == "__main__":
    unittest.main(verbosity=2)
