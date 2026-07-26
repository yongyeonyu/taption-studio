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
    def test_generated_page_passes_release_candidate_audit(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            output = Path(temp) / "support.html"
            written = subprocess.run(
                [sys.executable, str(WRITER), "--output", str(output)],
                check=False,
                capture_output=True,
                text=True,
            )
            audited = subprocess.run(
                [
                    sys.executable,
                    str(AUDITOR),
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


if __name__ == "__main__":
    unittest.main()
