#!/usr/bin/env python3

from __future__ import annotations

from pathlib import Path
import sys
import tempfile
import unittest


SCRIPT_DIR = Path(__file__).resolve().parent
REPO_ROOT = SCRIPT_DIR.parents[1]
sys.path.insert(0, str(SCRIPT_DIR))

from audit_active_release_snapshot import audit  # noqa: E402


class ActiveReleaseSnapshotAuditTests(unittest.TestCase):
    def write_fixture(
        self,
        root: Path,
        *,
        version: str = "01.01.65",
        build: str = "197",
    ) -> None:
        next_version = "01.01.66"
        next_build = "198"
        current = f"{version} ({build})"
        next_install = f"{next_version} ({next_build})"
        release_note = f"docs/release_notes/RELEASE_v{version}.md"
        proof = f"docs/validation_evidence/current_candidate_proof_v{version}.md"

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
                f"latest validated installed checkpoint: `{current}`\n"
                f"next iPad app install: `{next_install}`\n"
                f"latest release note: `{release_note}`\n"
            ),
            "docs/planning_queue/ACTION_ITEMS.md": (
                f"current source candidate: `{current}`\n"
                f"latest device-validated candidate: `{current}`\n"
                f"iPad installed app: `{current}`\n"
                f"next iPad app install: `{next_install}`\n"
            ),
            "docs/quality_validation/test_result.md": (
                f"validated candidate: `{current}`\n"
                f"installed app: `{current}`\n"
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
        self.assertIn("test_result_validated", failed)
        self.assertIn("test_result_installed", failed)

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
        self.assertIn("action_next_install", failed)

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
