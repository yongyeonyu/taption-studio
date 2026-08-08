#!/usr/bin/env python3
from __future__ import annotations

import os
from pathlib import Path
import subprocess
import unittest


REPO_ROOT = Path(__file__).resolve().parents[2]
SCRIPT = REPO_ROOT / "ios" / "ci_scripts" / "ci_pre_xcodebuild.sh"


class CIPreXcodebuildTests(unittest.TestCase):
    def test_hook_has_no_external_help_import(self) -> None:
        source = SCRIPT.read_text(encoding="utf-8")

        for forbidden in (
            "NOTION_API_KEY",
            "NOTION_DATABASE_ID",
            "sync_notion_help.py",
            "--import",
            "--export",
        ):
            self.assertNotIn(forbidden, source)

        self.assertIn("build_localization.py", source)
        self.assertIn("validate_documentation.py", source)
        self.assertIn('python3 "${LOCALIZATION_CHECK}" check', source)

    def test_hook_runs_without_external_secrets_and_is_read_only(self) -> None:
        environment = os.environ.copy()
        environment.pop("NOTION_API_KEY", None)
        environment.pop("NOTION_DATABASE_ID", None)
        environment["CI_WORKSPACE"] = str(REPO_ROOT)
        environment["PYTHONDONTWRITEBYTECODE"] = "1"

        before = subprocess.run(
            ["git", "-C", str(REPO_ROOT), "status", "--short"],
            check=True,
            capture_output=True,
            text=True,
        ).stdout
        result = subprocess.run(
            ["/bin/zsh", str(SCRIPT)],
            check=False,
            capture_output=True,
            text=True,
            env=environment,
        )
        after = subprocess.run(
            ["git", "-C", str(REPO_ROOT), "status", "--short"],
            check=True,
            capture_output=True,
            text=True,
        ).stdout

        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertIn("deterministic pre-build validation complete", result.stdout)
        self.assertEqual(after, before)


if __name__ == "__main__":
    unittest.main()
