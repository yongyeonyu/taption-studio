#!/usr/bin/env python3
import json
import subprocess
import tempfile
import unittest
from pathlib import Path


SCRIPT = Path(__file__).with_name("audit_nle_current_snapshot.py")


class NLECurrentSnapshotAuditTests(unittest.TestCase):
    def run_script(self, repo_root: Path, *args: str) -> subprocess.CompletedProcess[str]:
        return subprocess.run(
            [str(SCRIPT), "--repo-root", str(repo_root), *args],
            check=False,
            text=True,
            capture_output=True,
        )

    def write_repo(self, root: Path, snapshot_scope: str) -> None:
        docs = root / "docs"
        docs_nle = docs / "nle_engine"
        docs_quality = docs / "quality_validation"
        docs_nle.mkdir(parents=True, exist_ok=True)
        docs_quality.mkdir(parents=True, exist_ok=True)
        (docs_nle / "NLE_C40_EXAMPLE.md").write_text("# C40\n", encoding="utf-8")
        (docs_quality / "test_result.md").write_text(
            "\n".join(
                [
                    "# test_result.md",
                    "",
                    "## Current Verification Snapshot",
                    "",
                    f"- scope: {snapshot_scope}",
                    "",
                    "## Older Section",
                    "",
                ]
            ),
            encoding="utf-8",
        )

    def test_passes_when_snapshot_mentions_latest_checkpoint(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            self.write_repo(root, "NLE C40 timeline rehearsal suite manifest checkpoint")

            result = self.run_script(root)

        self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
        payload = json.loads(result.stdout)
        self.assertEqual(payload["latest_checkpoint"], 40)
        self.assertEqual(payload["status"], "pass")

    def test_rejects_stale_snapshot_scope(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            self.write_repo(root, "NLE C21 device proof unavailable checkpoint")

            result = self.run_script(root)

        self.assertEqual(result.returncode, 5)
        self.assertIn("current snapshot does not mention latest checkpoint", result.stdout)


if __name__ == "__main__":
    unittest.main()
