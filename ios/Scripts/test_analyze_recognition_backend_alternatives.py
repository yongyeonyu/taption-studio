#!/usr/bin/env python3

from __future__ import annotations

import json
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest


SCRIPT = Path(__file__).with_name("analyze_recognition_backend_alternatives.py")
CURRENT_MATRIX = (
    Path(__file__).resolve().parents[2]
    / ".agents/skills/taption-speech-ai/references/recognition-backend-alternatives.json"
)
CANONICAL_PROOF_KEYS = [
    "korean_english_quality",
    "speed_latency",
    "memory",
    "battery",
    "thermal",
    "storage",
    "privacy_app_review",
    "timestamp_alignment",
    "cancellation",
    "playback_edit_responsiveness",
    "taption_subtitle_packaging",
    "connected_ipad_proof",
    "simulator_noise_separated",
]


def run_analyzer(matrix: dict | None = None) -> subprocess.CompletedProcess[str]:
    if matrix is None:
        return subprocess.run(
            [sys.executable, str(SCRIPT), "--matrix", str(CURRENT_MATRIX)],
            check=False,
            text=True,
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
        )
    with tempfile.TemporaryDirectory() as temp:
        matrix_path = Path(temp) / "matrix.json"
        matrix_path.write_text(json.dumps(matrix, sort_keys=True), encoding="utf-8")
        return subprocess.run(
            [sys.executable, str(SCRIPT), "--matrix", str(matrix_path)],
            check=False,
            text=True,
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
        )


class AnalyzeRecognitionBackendAlternativesTests(unittest.TestCase):
    def base_matrix(self) -> dict:
        return {
            "schema": "test",
            "primary_backend": {
                "id": "whisperkit",
                "status": "active_primary",
            },
            "required_release_candidate_proof_keys": CANONICAL_PROOF_KEYS,
            "candidates": [
                {
                    "id": "candidate_a",
                    "name": "Candidate A",
                    "status": "research_only",
                    "release_candidate": False,
                    "sends_source_media_by_default": False,
                    "release_blocker": "No proof.",
                    "proof": {},
                }
            ],
        }

    def test_current_matrix_passes_without_overclaiming_release_candidate(self) -> None:
        completed = run_analyzer()

        self.assertEqual(completed.returncode, 0, completed.stderr + completed.stdout)
        payload = json.loads(completed.stdout)
        self.assertEqual(payload["status"], "pass")
        self.assertEqual(payload["release_candidate_count"], 0)
        self.assertGreaterEqual(payload["candidate_count"], 1)

    def test_release_candidate_missing_required_proof_fails(self) -> None:
        matrix = self.base_matrix()
        matrix["candidates"][0].update(
            {
                "status": "benchmarked_release_candidate",
                "release_candidate": True,
                "proof": {"korean_english_quality": True},
            }
        )

        completed = run_analyzer(matrix)

        self.assertEqual(completed.returncode, 5)
        payload = json.loads(completed.stdout)
        failures = "\n".join(payload["failures"])
        self.assertIn("candidate_candidate_a_missing_release_proof_", failures)
        self.assertIn("connected_ipad_proof", failures)
        self.assertIn("playback_edit_responsiveness", failures)

    def test_source_media_default_upload_fails(self) -> None:
        matrix = self.base_matrix()
        matrix["candidates"][0]["sends_source_media_by_default"] = True

        completed = run_analyzer(matrix)

        self.assertEqual(completed.returncode, 5)
        payload = json.loads(completed.stdout)
        self.assertIn(
            "candidate_candidate_a_sends_source_media_by_default",
            payload["failures"],
        )

    def test_non_release_candidate_requires_blocker(self) -> None:
        matrix = self.base_matrix()
        matrix["candidates"][0]["release_blocker"] = ""

        completed = run_analyzer(matrix)

        self.assertEqual(completed.returncode, 5)
        payload = json.loads(completed.stdout)
        self.assertIn(
            "candidate_candidate_a_missing_release_blocker",
            payload["failures"],
        )

    def test_fully_proven_release_candidate_can_pass_matrix(self) -> None:
        matrix = self.base_matrix()
        matrix["candidates"][0].update(
            {
                "status": "benchmarked_release_candidate",
                "release_candidate": True,
                "proof": {key: True for key in CANONICAL_PROOF_KEYS},
            }
        )

        completed = run_analyzer(matrix)

        self.assertEqual(completed.returncode, 0, completed.stderr + completed.stdout)
        payload = json.loads(completed.stdout)
        self.assertEqual(payload["release_candidate_ids"], ["candidate_a"])

    def test_required_proof_key_schema_is_exact(self) -> None:
        matrix = self.base_matrix()
        matrix["required_release_candidate_proof_keys"] = [
            key for key in CANONICAL_PROOF_KEYS if key != "connected_ipad_proof"
        ] + ["unexpected_key", "memory"]

        completed = run_analyzer(matrix)

        self.assertEqual(completed.returncode, 5)
        payload = json.loads(completed.stdout)
        failures = "\n".join(payload["failures"])
        self.assertIn(
            "missing_required_release_candidate_proof_key_connected_ipad_proof",
            failures,
        )
        self.assertIn(
            "unknown_required_release_candidate_proof_key_unexpected_key",
            failures,
        )
        self.assertIn(
            "duplicate_required_release_candidate_proof_key_memory",
            failures,
        )


if __name__ == "__main__":
    unittest.main(verbosity=2)
