#!/usr/bin/env python3

from __future__ import annotations

import json
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest


SCRIPT = Path(__file__).with_name("audit_stt2_regional_model_catalog.py")
CATALOG = (
    Path(__file__).resolve().parents[2]
    / ".agents/skills/taption-speech-ai/references/stt2-regional-model-catalog.json"
)
REQUIRED_PROOF = [
    "commercial_use_license",
    "model_artifact_checksum",
    "model_artifact_byte_size",
    "model_version",
    "runtime_compatibility",
    "privacy_app_review_wording",
    "connected_device_performance",
    "quality_beats_multilingual_default",
    "app_language_selection",
]


def run_audit(catalog: Path, *extra: str) -> subprocess.CompletedProcess[str]:
    return subprocess.run(
        [sys.executable, str(SCRIPT), "--catalog", str(catalog), *extra],
        check=False,
        text=True,
        stdout=subprocess.PIPE,
        stderr=subprocess.PIPE,
    )


def write_catalog(root: Path, payload: dict) -> Path:
    path = root / "catalog.json"
    path.write_text(json.dumps(payload), encoding="utf-8")
    return path


class STT2RegionalModelCatalogAuditTests(unittest.TestCase):
    def load_current(self) -> dict:
        return json.loads(CATALOG.read_text(encoding="utf-8"))

    def test_current_catalog_passes_fail_closed(self) -> None:
        completed = run_audit(CATALOG, "--require-pass")

        self.assertEqual(completed.returncode, 0, completed.stderr + completed.stdout)
        payload = json.loads(completed.stdout)
        self.assertEqual(payload["status"], "pass")
        self.assertTrue(payload["stt2_regional_catalog_fail_closed_ready"])
        self.assertEqual(payload["download_enabled_count"], 0)
        self.assertEqual(payload["public_default_exposure_count"], 0)
        self.assertEqual(payload["release_candidate_count"], 0)

    def test_missing_required_language_selection_fails(self) -> None:
        catalog = self.load_current()
        catalog["app_language_selection"] = [
            row for row in catalog["app_language_selection"] if row["app_language_code"] != "de"
        ]
        with tempfile.TemporaryDirectory() as temp:
            path = write_catalog(Path(temp), catalog)

            completed = run_audit(path, "--require-pass")

        self.assertEqual(completed.returncode, 5)
        payload = json.loads(completed.stdout)
        self.assertEqual(payload["status"], "fail")
        self.assertIn(
            "app_language_selection.de",
            {failure["gate"] for failure in payload["failures"]},
        )

    def test_blocked_slot_cannot_enable_downloads(self) -> None:
        catalog = self.load_current()
        catalog["candidate_slots"][0]["download_enabled"] = True
        with tempfile.TemporaryDirectory() as temp:
            path = write_catalog(Path(temp), catalog)

            completed = run_audit(path, "--require-pass")

        self.assertEqual(completed.returncode, 5)
        payload = json.loads(completed.stdout)
        failures = {failure["gate"] for failure in payload["failures"]}
        self.assertIn("ko_specialized.commercial_use_status", failures)
        self.assertIn("ko_specialized.proof", failures)

    def test_selected_regional_model_requires_all_acceptance_proof(self) -> None:
        catalog = self.load_current()
        catalog["candidate_slots"][0]["selected_model_id"] = "ko_candidate"
        catalog["candidate_slots"][0]["commercial_use_status"] = "accepted"
        with tempfile.TemporaryDirectory() as temp:
            path = write_catalog(Path(temp), catalog)

            completed = run_audit(path)

        self.assertEqual(completed.returncode, 5)
        payload = json.loads(completed.stdout)
        failures = {failure["gate"] for failure in payload["failures"]}
        self.assertIn("ko_specialized.proof", failures)
        self.assertIn("ko_specialized.download_enabled", failures)
        self.assertIn("ko_specialized.release_candidate", failures)

    def test_fully_proven_regional_candidate_can_pass_without_public_default(self) -> None:
        catalog = self.load_current()
        catalog["candidate_slots"][0]["selected_model_id"] = "ko_candidate"
        catalog["candidate_slots"][0]["status"] = "accepted_internal_candidate"
        catalog["candidate_slots"][0]["commercial_use_status"] = "accepted"
        catalog["candidate_slots"][0]["download_enabled"] = True
        catalog["candidate_slots"][0]["release_candidate"] = True
        catalog["candidate_slots"][0]["proof"] = {key: True for key in REQUIRED_PROOF}
        with tempfile.TemporaryDirectory() as temp:
            path = write_catalog(Path(temp), catalog)

            completed = run_audit(path)

        self.assertEqual(completed.returncode, 0, completed.stderr + completed.stdout)
        payload = json.loads(completed.stdout)
        self.assertEqual(payload["status"], "pass")
        self.assertFalse(payload["stt2_regional_catalog_fail_closed_ready"])
        self.assertEqual(payload["selected_regional_count"], 1)
        self.assertEqual(payload["download_enabled_count"], 1)
        self.assertEqual(payload["release_candidate_count"], 1)
        self.assertEqual(payload["public_default_exposure_count"], 0)

    def test_blocked_regional_slot_with_selected_model_id_blocks(self) -> None:
        catalog = self.load_current()
        # ko_specialized keeps its blocked_pending_model_selection status but is
        # handed a non-empty selection with incomplete proof keys.
        catalog["candidate_slots"][0]["selected_model_id"] = "ko_candidate"
        catalog["candidate_slots"][0]["proof"] = {"model_version": True}
        with tempfile.TemporaryDirectory() as temp:
            path = write_catalog(Path(temp), catalog)

            completed = run_audit(path, "--require-pass")

        self.assertEqual(completed.returncode, 5)
        payload = json.loads(completed.stdout)
        failures = {failure["gate"] for failure in payload["failures"]}
        self.assertIn("ko_specialized.blocked_selected_model_id_empty", failures)
        self.assertIn("ko_specialized.blocked_proof_keys_absent", failures)

    def test_blocked_regional_slot_with_proof_key_blocks(self) -> None:
        catalog = self.load_current()
        # de_specialized stays blocked but leaks a truthy acceptance proof key.
        catalog["candidate_slots"][1]["proof"] = {"commercial_use_license": True}
        with tempfile.TemporaryDirectory() as temp:
            path = write_catalog(Path(temp), catalog)

            completed = run_audit(path, "--require-pass")

        self.assertEqual(completed.returncode, 5)
        payload = json.loads(completed.stdout)
        failures = {failure["gate"] for failure in payload["failures"]}
        self.assertIn("de_specialized.blocked_proof_keys_absent", failures)

    def test_language_fallback_must_resolve_to_large_multilingual(self) -> None:
        catalog = self.load_current()
        # No regional slot is accepted, yet the ko selection would resolve to a
        # non-default fallback model.
        for row in catalog["app_language_selection"]:
            if row["app_language_code"] == "ko":
                row["fallback_model_id"] = "ko_regional_unreviewed"
        with tempfile.TemporaryDirectory() as temp:
            path = write_catalog(Path(temp), catalog)

            completed = run_audit(path, "--require-pass")

        self.assertEqual(completed.returncode, 5)
        payload = json.loads(completed.stdout)
        failures = {failure["gate"] for failure in payload["failures"]}
        self.assertIn(
            "app_language_selection.ko.resolved_model_until_regional_accepted",
            failures,
        )

    def test_public_default_exposure_is_never_implicit(self) -> None:
        catalog = self.load_current()
        catalog["candidate_slots"][0]["public_default_exposure"] = True
        with tempfile.TemporaryDirectory() as temp:
            path = write_catalog(Path(temp), catalog)

            completed = run_audit(path)

        self.assertEqual(completed.returncode, 5)
        payload = json.loads(completed.stdout)
        self.assertIn(
            "ko_specialized.public_default_exposure",
            {failure["gate"] for failure in payload["failures"]},
        )


if __name__ == "__main__":
    unittest.main(verbosity=2)
