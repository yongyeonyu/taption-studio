#!/usr/bin/env python3

from __future__ import annotations

import json
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import unittest


REPO_ROOT = Path(__file__).resolve().parents[2]
SCRIPT = REPO_ROOT / "ios/Scripts/write_software_codec_release_observations.py"


class SoftwareCodecReleaseObservationsTests(unittest.TestCase):
    def test_writes_current_observations_without_granting_release_approval(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            output = Path(temp) / "software_codec_release_observations.json"
            artifact_root = Path(temp) / "Taption.app"
            shutil.copytree(
                REPO_ROOT / "ios/Taption/Resources/ThirdPartyNotices",
                artifact_root,
            )
            completed = subprocess.run(
                [
                    sys.executable,
                    str(SCRIPT),
                    "--repo-root",
                    str(REPO_ROOT),
                    "--artifact-root",
                    str(artifact_root),
                    "--output",
                    str(output),
                ],
                check=False,
                text=True,
                stdout=subprocess.PIPE,
                stderr=subprocess.PIPE,
            )

            self.assertEqual(completed.returncode, 0, completed.stderr)
            payload = json.loads(output.read_text(encoding="utf-8"))

        self.assertEqual(payload["schema_version"], 2)
        self.assertEqual(payload["release_approval"], "not_granted")
        self.assertIn("not legal approval", payload["proof_boundary"])
        self.assertTrue(payload["runtime_dependency_present"])
        self.assertIn("dav1d-1.5.2", payload["codec_runtime_id"])
        self.assertEqual(payload["forbidden_graph_tokens"], [])
        self.assertTrue(payload["notice_manifest_covers_source_directory"])
        self.assertTrue(payload["notice_index_complete"])
        self.assertTrue(payload["artifact_notice_files_present"])
        self.assertEqual(len(payload["artifact_notice_files"]), 17)
        self.assertGreater(payload["artifact_size_bytes"], 0)
        self.assertTrue(all(item["matches"] for item in payload["source_archives"].values()))
        self.assertTrue(all(item["matches"] for item in payload["framework_binaries"].values()))


if __name__ == "__main__":
    unittest.main(verbosity=2)
