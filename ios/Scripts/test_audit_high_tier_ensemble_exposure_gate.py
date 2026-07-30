#!/usr/bin/env python3

from __future__ import annotations

import json
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest


SCRIPT = Path(__file__).with_name("audit_high_tier_ensemble_exposure_gate.py")
REQUIRED_STT2_REGIONAL_PROOF = [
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


def write(path: Path, text: str) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(text, encoding="utf-8")


def run_audit(root: Path, *extra: str) -> subprocess.CompletedProcess[str]:
    return subprocess.run(
        [sys.executable, str(SCRIPT), "--repo-root", str(root), *extra],
        check=False,
        text=True,
        stdout=subprocess.PIPE,
        stderr=subprocess.PIPE,
    )


def stt2_regional_catalog() -> dict:
    return {
        "schema": "taption.stt2_regional_model_catalog.v1",
        "description": "Fixture catalog.",
        "default_fallback_model_id": "large_multilingual",
        "owner_public_default_enablement": False,
        "required_acceptance_proof_keys": REQUIRED_STT2_REGIONAL_PROOF,
        "app_language_selection": [
            {
                "app_language_code": "ko",
                "preferred_slot_id": "ko_specialized",
                "fallback_model_id": "large_multilingual",
            },
            {
                "app_language_code": "de",
                "preferred_slot_id": "de_specialized",
                "fallback_model_id": "large_multilingual",
            },
            {
                "app_language_code": "*",
                "preferred_slot_id": "multilingual_fallback",
                "fallback_model_id": "large_multilingual",
            },
        ],
        "candidate_slots": [
            {
                "id": "ko_specialized",
                "language_code": "ko",
                "display_name": "Korean-specialized STT2 slot",
                "status": "blocked_pending_model_selection",
                "selected_model_id": "",
                "download_enabled": False,
                "public_default_exposure": False,
                "commercial_use_status": "not_selected",
                "release_candidate": False,
                "proof": {},
                "blocker": "No Korean-specialized model selected.",
            },
            {
                "id": "de_specialized",
                "language_code": "de",
                "display_name": "German-specialized STT2 slot",
                "status": "blocked_pending_model_selection",
                "selected_model_id": "",
                "download_enabled": False,
                "public_default_exposure": False,
                "commercial_use_status": "not_selected",
                "release_candidate": False,
                "proof": {},
                "blocker": "No German-specialized model selected.",
            },
            {
                "id": "multilingual_fallback",
                "language_code": "*",
                "display_name": "Verified multilingual fallback",
                "status": "verified_internal_fallback",
                "selected_model_id": "large_multilingual",
                "download_enabled": False,
                "public_default_exposure": False,
                "commercial_use_status": "existing_internal_model",
                "release_candidate": False,
                "proof": {
                    "runtime_compatibility": True,
                    "connected_device_performance": True,
                    "app_language_selection": True,
                },
                "blocker": "Fallback stays internal.",
            },
        ],
    }


class HighTierEnsembleExposureGateTests(unittest.TestCase):
    def make_repo(
        self,
        root: Path,
        *,
        public_toggle_guard: bool = True,
        source_mitigation_proof: bool = True,
        prepare_sec: float = 68.372,
        connected_mitigation_proof: bool = False,
        owner_enablement_present: bool = False,
    ) -> None:
        remaining_limitations = [
            "High-tier ensemble remains hidden/internal until an explicit owner enablement decision.",
        ]
        if not connected_mitigation_proof:
            remaining_limitations.append(
                "Cold Large STT2 prepare still took 68.372 seconds on the connected iPad proof, so public/default exposure needs prewarm, prepared-cache reuse, or explicit queued UI."
            )
        proof = {
            "final_assembly_selection_gate": {
                "status": "passed_hidden_internal",
                "remaining_limitations": remaining_limitations,
                "cold_large_prepare_mitigation_present": connected_mitigation_proof,
                "owner_enablement_decision_present": owner_enablement_present,
                "connected_device_passing_proof": {
                    "status": "passed",
                    "metrics": {
                        "stt2_prepare_elapsed_sec": prepare_sec,
                    },
                },
                "cold_large_prepare_mitigation_proof": (
                    {
                        "status": "passed",
                        "metrics": {
                            "stt2_prepare_elapsed_sec": 0.01,
                            "stt2_whisperkit_cache_hit": True,
                            "stt2_dedicated_prewarm_status": "ok",
                        },
                    }
                    if connected_mitigation_proof
                    else {}
                ),
                "cold_large_prepare_mitigation_source_policy": (
                    {
                        "status": "source_queued_ui_and_dedicated_stt2_prewarm_present",
                        "policy": "explicit_queued_ui_plus_deferred_dedicated_runtime_prewarm",
                        "public_default_exposure": False,
                        "connected_device_mitigation_proof_present": False,
                        "description": "Connected-device proof of reduced Large prepare latency is still required before public/default exposure.",
                    }
                    if source_mitigation_proof
                    else {
                        "status": "source_only",
                        "policy": "explicit_queued_ui_plus_deferred_dedicated_runtime_prewarm",
                        "public_default_exposure": False,
                        "description": "Source policy only.",
                    }
                ),
            },
        }
        write(
            root / "ios/Reports/ValidationEvidence/whisper_ensemble_mode_proof.json",
            json.dumps(proof),
        )
        write(
            root / ".agents/skills/taption-speech-ai/references/stt2-regional-model-catalog.json",
            json.dumps(stt2_regional_catalog()),
        )
        guard = (
            'guard appEnvironment.isInternalBuild else { "whisper_menu_stt2_candidate_toggle_ignored" "internal_only" }\n'
            'detailText: enabled ? "Use STT2 queued" : "Use STT2 disabled"\n'
            'stt2: enabled ? .queued : .off\n'
            'let stt2Status: WhisperRecognitionEnsembleLaneStatus = stt2CandidateEnabled ? .queued : .off\n'
            '"stt2_prepare_mitigation_policy" "explicit_queued_ui" "source_ui_queue_only_no_public_exposure"\n'
            'whisperSTT2CandidatePrewarmRuntime prewarmWhisperSTT2CandidateModelIfAvailable '
            '"whisper_menu_stt2_candidate_prewarm_started" "deferred_dedicated_runtime_prewarm" '
            '"source_internal_stt2_prewarm_no_public_exposure" '
            '"source_internal_stt2_prewarm_skipped"\n'
            if public_toggle_guard
            else '"whisper_menu_stt2_candidate_toggled"'
        )
        write(
            root / "ios/Taption/UI/Release/ContentViewModel+WhisperProgressiveRecognition.swift",
            guard,
        )
        write(
            root / "ios/Taption/UI/Release/ContentViewModel+WhisperProgressiveProof.swift",
            'startWhisperProgressiveProofSTT2CandidatePrewarm stt2DedicatedRuntime '
            'dedicatedPrewarmTask '
            '"whisper_progressive_proof_stt2_candidate_prewarm_started" '
            '"whisper_progressive_proof_stt2_candidate_prewarm_completed" '
            '"dedicated_runtime_prewarm_cache_reuse" '
            '"proof_dedicated_runtime_prewarm_reused"',
        )
        write(
            root / "ios/Taption/UI/Common/SharedEditorBottomMenuViews.swift",
            'var showsSTT2CandidateControls = false\n'
            'if showsSTT2CandidateControls {\n                    stt2Toggle\n}\n'
            'if showsSTT2CandidateControls {\n            values.insert(state.compactEnsembleStatusText, at: 2)\n}\n'
            'return values.joined(separator: " | ")\n',
        )
        write(
            root / "ios/Taption/UI/Release/EditorCanvasView+Popups.swift",
            "showsSTT2CandidateControls: internalBuildConfiguration != nil",
        )
        write(
            root / "ios/Taption/UI/Release/EditorCanvasView+Widgets.swift",
            "showsSTT2CandidateControls: internalBuildConfiguration != nil",
        )
        write(
            root / "ios/Taption/UI/Release/VideoTimelinePanels.swift",
            'var showsSTT2CandidateControls = false\n'
            'if showsSTT2CandidateControls {\n                    Toggle(\n}\n'
            'if showsSTT2CandidateControls {\n                    Text(state.compactEnsembleStatusText)\n}\n',
        )
        write(
            root / "ios/TaptionTests/UI/ContentViewModelTests.swift",
            'withInternalAdminMode "AISS_APP_CHANNEL": "internal" '
            'whisperMenuTogglesFixedSTT2CandidateWithoutStartingRuntime '
            'whisperMenuRejectsSTT2CandidateOutsideInternalBuild '
            '"AISS_APP_CHANNEL": "release" .string("internal_only") '
            '"STT1 off · STT2 queued · VAD on" '
            '"STT1 running · STT2 queued · VAD running" '
            '"stt2_prepare_mitigation_policy" "explicit_queued_ui" '
            '"deferred_dedicated_runtime_prewarm"',
        )

    def test_current_repo_without_generated_proof_fails_closed(self) -> None:
        completed = run_audit(Path(__file__).resolve().parents[2], "--require-blocked")

        self.assertEqual(completed.returncode, 5, completed.stderr + completed.stdout)
        payload = json.loads(completed.stdout)
        self.assertEqual(payload["status"], "fail")
        self.assertFalse(payload["safely_blocked"])
        self.assertFalse(payload["gates"]["generated_proof_present"])
        self.assertIn("owner enablement decision is not present", payload["blocked_reasons"])
        self.assertTrue(payload["gates"]["stt2_regional_model_catalog_fail_closed"])

    def test_missing_public_toggle_guard_fails(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            self.make_repo(root, public_toggle_guard=False)

            completed = run_audit(root, "--require-blocked")

        self.assertEqual(completed.returncode, 5)
        payload = json.loads(completed.stdout)
        self.assertEqual(payload["status"], "fail")
        self.assertIn(
            "view_model_rejects_public_stt2_toggle",
            {finding["gate"] for finding in payload["findings"]},
        )

    def test_connected_prepare_mitigation_leaves_only_owner_decision_blocker(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            self.make_repo(root, connected_mitigation_proof=True)

            completed = run_audit(root, "--require-blocked")

        self.assertEqual(completed.returncode, 0, completed.stderr + completed.stdout)
        payload = json.loads(completed.stdout)
        self.assertEqual(payload["status"], "blocked")
        self.assertTrue(payload["safely_blocked"])
        self.assertEqual(
            payload["blocked_reasons"],
            ["owner enablement decision is not present"],
        )
        self.assertEqual(payload["stt2_prepare_elapsed_sec"], 0.01)

    def test_source_mitigation_must_not_claim_connected_device_proof(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            self.make_repo(root, source_mitigation_proof=False)

            completed = run_audit(root, "--require-blocked")

        self.assertEqual(completed.returncode, 5)
        payload = json.loads(completed.stdout)
        gates = {finding["gate"] for finding in payload["findings"]}
        self.assertIn("source_mitigation_declares_no_public_exposure", gates)
        self.assertIn("source_mitigation_requires_connected_device_proof", gates)

    def test_stt2_regional_catalog_must_stay_fail_closed(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            self.make_repo(root)
            catalog_path = (
                root
                / ".agents/skills/taption-speech-ai/references/stt2-regional-model-catalog.json"
            )
            catalog = json.loads(catalog_path.read_text(encoding="utf-8"))
            catalog["candidate_slots"][0]["download_enabled"] = True
            catalog_path.write_text(json.dumps(catalog), encoding="utf-8")

            completed = run_audit(root, "--require-blocked")

        self.assertEqual(completed.returncode, 5)
        payload = json.loads(completed.stdout)
        self.assertEqual(payload["status"], "fail")
        self.assertIn(
            "stt2_regional_model_catalog_fail_closed",
            {finding["gate"] for finding in payload["findings"]},
        )
        self.assertEqual(payload["stt2_regional_catalog"]["status"], "fail")

    def test_accepted_requires_public_exposure_gates_too(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            self.make_repo(
                root,
                public_toggle_guard=False,
                connected_mitigation_proof=True,
                owner_enablement_present=True,
            )

            completed = run_audit(root, "--require-accepted")

        self.assertEqual(completed.returncode, 5)
        payload = json.loads(completed.stdout)
        self.assertEqual(payload["status"], "fail")
        self.assertFalse(payload["accepted"])
        self.assertIn(
            "view_model_rejects_public_stt2_toggle",
            {finding["gate"] for finding in payload["findings"]},
        )


if __name__ == "__main__":
    unittest.main(verbosity=2)
