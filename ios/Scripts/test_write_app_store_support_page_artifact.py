#!/usr/bin/env python3

from __future__ import annotations

import json
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest


REPO_ROOT = Path(__file__).resolve().parents[2]
WRITER = REPO_ROOT / "ios/Scripts/write_app_store_support_page_artifact.py"
AUDITOR = REPO_ROOT / "ios/Scripts/audit_app_store_support_page_artifact.py"


class AppStoreSupportPageArtifactWriterTests(unittest.TestCase):
    @staticmethod
    def write_canonical_help(root: Path, *, unresolved: bool = False) -> None:
        help_path = root / "Language/screens/help.json"
        help_path.parent.mkdir(parents=True, exist_ok=True)
        first_slide = (
            "Effective date and controller\n"
            + (
                "Effective date: pending legal owner confirmation. Controller / seller: Taption."
                if unresolved
                else "Effective date: 2026-08-25. Controller / seller: Taption."
            )
        )
        payload = {
            "screen": "help",
            "entries": [
                {
                    "kind": "helpTopicSummary",
                    "topicID": "help-privacy-policy",
                    "eng": "How Taption handles local data and support.",
                },
                {
                    "kind": "helpSlide",
                    "topicID": "help-privacy-policy",
                    "slideID": "help-privacy-policy-slide-1",
                    "slideOrder": 1,
                    "eng": first_slide,
                },
                {
                    "kind": "helpSlide",
                    "topicID": "help-privacy-policy",
                    "slideID": "help-privacy-policy-slide-2",
                    "slideOrder": 2,
                    "eng": "Support diagnostics\nThe user explicitly exports or shares a support package to the destination they select.",
                },
            ],
        }
        help_path.write_text(json.dumps(payload), encoding="utf-8")

    def test_generated_page_passes_release_candidate_audit(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            repo_root = Path(temp) / "repo"
            self.write_canonical_help(repo_root)
            output = Path(temp) / "support.html"
            written = subprocess.run(
                [
                    sys.executable,
                    str(WRITER),
                    "--repo-root",
                    str(repo_root),
                    "--output",
                    str(output),
                ],
                check=False,
                capture_output=True,
                text=True,
            )
            audited = subprocess.run(
                [
                    sys.executable,
                    str(AUDITOR),
                    "--repo-root",
                    str(repo_root),
                    "--page",
                    str(output),
                    "--require-pass",
                ],
                check=False,
                capture_output=True,
                text=True,
            )

        self.assertEqual(written.returncode, 0, written.stderr)
        self.assertEqual(audited.returncode, 0, audited.stderr + audited.stdout)
        payload = json.loads(audited.stdout)
        self.assertTrue(payload["support_page_candidate_ready"])
        self.assertEqual([], payload["facts"]["missing_tokens"])
        self.assertEqual([], payload["facts"]["forbidden_hits"])

    def test_generation_fails_closed_for_unresolved_legal_placeholders(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            repo_root = Path(temp) / "repo"
            self.write_canonical_help(repo_root, unresolved=True)
            output = Path(temp) / "support.html"
            completed = subprocess.run(
                [
                    sys.executable,
                    str(WRITER),
                    "--repo-root",
                    str(repo_root),
                    "--output",
                    str(output),
                ],
                check=False,
                capture_output=True,
                text=True,
            )

        self.assertEqual(completed.returncode, 5, completed.stderr)
        self.assertIn("publication is blocked", completed.stderr)
        self.assertFalse(output.exists())


if __name__ == "__main__":
    unittest.main()
