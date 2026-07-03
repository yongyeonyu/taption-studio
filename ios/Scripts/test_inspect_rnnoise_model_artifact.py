#!/usr/bin/env python3

from __future__ import annotations

import hashlib
import io
import json
from pathlib import Path
import subprocess
import sys
import tarfile
import tempfile
import unittest


REPO_ROOT = Path(__file__).resolve().parents[2]
SCRIPT = REPO_ROOT / "ios/Scripts/inspect_rnnoise_model_artifact.py"


def write_tarball(path: Path, files: dict[str, bytes]) -> None:
    with tarfile.open(path, "w:gz") as archive:
        for name, data in files.items():
            info = tarfile.TarInfo(name)
            info.size = len(data)
            archive.addfile(info, io.BytesIO(data))


def run_inspector(tarball: Path, output: Path) -> subprocess.CompletedProcess[str]:
    digest = hashlib.sha256(tarball.read_bytes()).hexdigest()
    return subprocess.run(
        [
            sys.executable,
            str(SCRIPT),
            "--artifact-path",
            str(tarball),
            "--artifact-name",
            tarball.name,
            "--expected-sha256",
            digest,
            "--expected-byte-count",
            str(tarball.stat().st_size),
            "--output",
            str(output),
        ],
        check=False,
        text=True,
        stdout=subprocess.PIPE,
        stderr=subprocess.PIPE,
    )


class RNNoiseModelArtifactInspectorTests(unittest.TestCase):
    def test_license_absent_tarball_is_checksum_verified_but_blocked(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            tarball = root / "rnnoise_data-fixture.tar.gz"
            output = root / "review.json"
            write_tarball(
                tarball,
                {
                    "src/rnnoise_data.c": b"model data",
                    "models/rnnoise10Ga_12.pth": b"weights",
                },
            )

            completed = run_inspector(tarball, output)
            payload = json.loads(output.read_text(encoding="utf-8"))

        self.assertEqual(completed.returncode, 0, completed.stderr + completed.stdout)
        self.assertEqual(payload["schema"], "taption.rnnoise_model_artifact_review.v1")
        self.assertEqual(payload["status"], "license_file_absent_blocked")
        self.assertTrue(payload["checksum_verified"])
        self.assertTrue(payload["byte_count_verified"])
        self.assertFalse(payload["artifact_tarball_license_file_present"])
        self.assertEqual(payload["license_file_candidate_count"], 0)
        self.assertEqual(
            payload["model_license_acceptance_status"],
            "blocked_missing_separate_license",
        )

    def test_license_candidate_is_recorded(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            tarball = root / "rnnoise_data-fixture.tar.gz"
            output = root / "review.json"
            write_tarball(
                tarball,
                {
                    "COPYING": b"BSD-3-Clause",
                    "src/rnnoise_data.c": b"model data",
                },
            )

            completed = run_inspector(tarball, output)
            payload = json.loads(output.read_text(encoding="utf-8"))

        self.assertEqual(completed.returncode, 0, completed.stderr + completed.stdout)
        self.assertTrue(payload["artifact_tarball_license_file_present"])
        self.assertEqual(payload["license_file_candidate_paths"], ["COPYING"])
        self.assertEqual(payload["model_license_acceptance_status"], "unaccepted_review_mismatch")


if __name__ == "__main__":
    unittest.main(verbosity=2)
