#!/usr/bin/env python3
"""Audit high-tier STT1/STT2/VAD public/default exposure gating."""

from __future__ import annotations

import argparse
import json
from pathlib import Path
import sys
from typing import Any

from audit_stt2_regional_model_catalog import analyze_catalog


DEFAULT_PROOF = Path("ios/Reports/ValidationEvidence/whisper_ensemble_mode_proof.json")
DEFAULT_STT2_REGIONAL_CATALOG = Path(
    ".agents/skills/taption-speech-ai/references/stt2-regional-model-catalog.json"
)


def load_json(path: Path) -> dict[str, Any]:
    try:
        with path.open("r", encoding="utf-8") as handle:
            payload = json.load(handle)
    except (FileNotFoundError, json.JSONDecodeError, UnicodeDecodeError):
        return {}
    return payload if isinstance(payload, dict) else {}


def read_text(path: Path) -> str:
    return path.read_text(encoding="utf-8")


def read_existing_texts(paths: list[Path]) -> str:
    chunks: list[str] = []
    for path in paths:
        try:
            chunks.append(read_text(path))
        except FileNotFoundError:
            continue
    return "\n".join(chunks)


def has_all(text: str, tokens: list[str]) -> bool:
    return all(token in text for token in tokens)


def analyze(
    repo_root: Path,
    proof_path: Path,
    stt2_regional_catalog_path: Path | None = None,
) -> dict[str, Any]:
    proof = load_json(proof_path)
    if stt2_regional_catalog_path is None:
        stt2_regional_catalog_path = repo_root / DEFAULT_STT2_REGIONAL_CATALOG
    elif not stt2_regional_catalog_path.is_absolute():
        stt2_regional_catalog_path = repo_root / stt2_regional_catalog_path
    stt2_regional_catalog = analyze_catalog(stt2_regional_catalog_path)
    final_gate = proof.get("final_assembly_selection_gate")
    if not isinstance(final_gate, dict):
        final_gate = {}
    passing_proof = final_gate.get("connected_device_passing_proof")
    if not isinstance(passing_proof, dict):
        passing_proof = {}
    metrics = passing_proof.get("metrics")
    if not isinstance(metrics, dict):
        metrics = {}
    mitigation_proof = final_gate.get("cold_large_prepare_mitigation_proof")
    if not isinstance(mitigation_proof, dict):
        mitigation_proof = {}
    mitigation_metrics = mitigation_proof.get("metrics")
    if not isinstance(mitigation_metrics, dict):
        mitigation_metrics = {}
    limitations = final_gate.get("remaining_limitations")
    if not isinstance(limitations, list):
        limitations = []
    limitations_text = "\n".join(item for item in limitations if isinstance(item, str))
    source_mitigation = final_gate.get("cold_large_prepare_mitigation_source_policy")
    if not isinstance(source_mitigation, dict):
        source_mitigation = {}

    content_view_model = read_existing_texts(
        [
            repo_root / "ios/Taption/UI/Release/ContentViewModel+WhisperProgressiveRecognition.swift",
            repo_root / "ios/Taption/UI/Release/ContentViewModel+WhisperMenuRecognition.swift",
            repo_root / "ios/Taption/UI/Release/ContentViewModel.swift",
        ]
    )
    progressive_proof = read_text(
        repo_root / "ios/Taption/UI/Release/ContentViewModel+WhisperProgressiveProof.swift"
    )
    shared_menu = read_text(repo_root / "ios/Taption/UI/Common/SharedEditorBottomMenuViews.swift")
    popups = read_text(repo_root / "ios/Taption/UI/Release/EditorCanvasView+Popups.swift")
    widgets = read_text(repo_root / "ios/Taption/UI/Release/EditorCanvasView+Widgets.swift")
    timeline = read_text(repo_root / "ios/Taption/UI/Release/VideoTimelinePanels.swift")
    tests = read_existing_texts(
        [
            repo_root / "ios/TaptionTests/UI/ContentViewModelTests.swift",
            repo_root / "ios/TaptionTests/UI/ContentViewModelTests+WhisperMenu.swift",
            repo_root / "ios/TaptionTests/UI/ContentViewModelTests+WhisperProgressive.swift",
        ]
    )

    mitigation_prepare_elapsed = mitigation_metrics.get("stt2_prepare_elapsed_sec")
    if not isinstance(mitigation_prepare_elapsed, (int, float)):
        mitigation_prepare_elapsed = None
    stt2_prepare_elapsed = mitigation_prepare_elapsed
    if stt2_prepare_elapsed is None:
        stt2_prepare_elapsed = metrics.get("stt2_prepare_elapsed_sec")
    if not isinstance(stt2_prepare_elapsed, (int, float)):
        stt2_prepare_elapsed = None
    mitigation_present = (
        final_gate.get("cold_large_prepare_mitigation_present") is True
        and mitigation_proof.get("status") == "passed"
        and isinstance(mitigation_prepare_elapsed, (int, float))
        and mitigation_prepare_elapsed < 30
        and mitigation_metrics.get("stt2_whisperkit_cache_hit") is True
        and mitigation_metrics.get("stt2_dedicated_prewarm_status") == "ok"
    )
    owner_enablement_present = final_gate.get("owner_enablement_decision_present") is True

    gates = {
        "generated_proof_present": bool(proof),
        "final_assembly_passed_hidden_internal": final_gate.get("status") == "passed_hidden_internal",
        "connected_device_final_assembly_passed": passing_proof.get("status") == "passed",
        "cold_large_prepare_latency_recorded": stt2_prepare_elapsed is not None,
        "cold_large_prepare_mitigation_state_valid": (
            mitigation_present
            or (isinstance(stt2_prepare_elapsed, (int, float)) and stt2_prepare_elapsed >= 30)
        ),
        "remaining_limitations_keep_owner_enablement": "owner enablement" in limitations_text,
        "remaining_limitations_keep_prepare_mitigation": (
            mitigation_present
            or (
                "prewarm" in limitations_text
                and ("prepared-cache" in limitations_text or "queued UI" in limitations_text)
            )
        ),
        "source_mitigation_declares_no_public_exposure": (
            source_mitigation.get("status") == "source_queued_ui_and_dedicated_stt2_prewarm_present"
            and source_mitigation.get("policy") == "explicit_queued_ui_plus_deferred_dedicated_runtime_prewarm"
            and source_mitigation.get("public_default_exposure") is False
            and source_mitigation.get("connected_device_mitigation_proof_present") is False
        ),
        "source_mitigation_requires_connected_device_proof": (
            "Connected-device proof of reduced Large prepare latency is still required"
            in str(source_mitigation.get("description") or "")
            or "Connected-device mitigation proof is tracked separately"
            in str(source_mitigation.get("description") or "")
        ),
        "view_model_rejects_public_stt2_toggle": has_all(
            content_view_model,
            [
                "guard appEnvironment.isInternalBuild else",
                '"whisper_menu_stt2_candidate_toggle_ignored"',
                '"internal_only"',
            ],
        ),
        "stt2_toggle_uses_explicit_queued_ui": has_all(
            content_view_model,
            [
                'detailText: enabled ? "Use STT2 queued" : "Use STT2 disabled"',
                "stt2: enabled ? .queued : .off",
            ],
        ),
        "stt2_runtime_start_keeps_candidate_queued": (
            "let stt2Status: WhisperRecognitionEnsembleLaneStatus = stt2CandidateEnabled ? .queued : .off"
            in content_view_model
        ),
        "stt2_prepare_mitigation_fields_present": has_all(
            content_view_model,
            [
                '"stt2_prepare_mitigation_policy"',
                '"explicit_queued_ui"',
                '"source_ui_queue_only_no_public_exposure"',
            ],
        ),
        "stt2_dedicated_prewarm_lane_present": has_all(
            content_view_model,
            [
                "whisperSTT2CandidatePrewarmRuntime",
                "prewarmWhisperSTT2CandidateModelIfAvailable",
                '"whisper_menu_stt2_candidate_prewarm_started"',
                '"deferred_dedicated_runtime_prewarm"',
                '"source_internal_stt2_prewarm_no_public_exposure"',
                '"source_internal_stt2_prewarm_skipped"',
            ],
        ),
        "proof_stt2_benchmark_uses_dedicated_prewarm_runtime": has_all(
            progressive_proof,
            [
                "startWhisperProgressiveProofSTT2CandidatePrewarm",
                "stt2DedicatedRuntime",
                "dedicatedPrewarmTask",
                '"whisper_progressive_proof_stt2_candidate_prewarm_started"',
                '"whisper_progressive_proof_stt2_candidate_prewarm_completed"',
                '"dedicated_runtime_prewarm_cache_reuse"',
                '"proof_dedicated_runtime_prewarm_reused"',
            ],
        ),
        "popup_hides_stt2_controls_without_internal_gate": has_all(
            shared_menu,
            [
                "var showsSTT2CandidateControls = false",
                "if showsSTT2CandidateControls {\n                    stt2Toggle",
                ],
        ),
        "bottom_menu_omits_stt2_accessibility_without_internal_gate": has_all(
            shared_menu,
            [
                "if showsSTT2CandidateControls {\n            values.insert(state.compactEnsembleStatusText",
                "return values.joined(separator: \" | \")",
            ],
        ),
        "editor_popup_uses_internal_build_gate": (
            "showsSTT2CandidateControls: internalBuildConfiguration != nil" in popups
        ),
        "bottom_menu_uses_internal_build_gate": (
            "showsSTT2CandidateControls: internalBuildConfiguration != nil" in widgets
        ),
        "timeline_menu_hides_stt2_controls_by_default": has_all(
            timeline,
            [
                "var showsSTT2CandidateControls = false",
                "if showsSTT2CandidateControls {\n                    Toggle(",
                "if showsSTT2CandidateControls {\n                    Text(state.compactEnsembleStatusText)",
            ],
        ),
        "release_rejection_test_present": has_all(
            tests,
            [
                "whisperMenuRejectsSTT2CandidateOutsideInternalBuild",
                '"AISS_APP_CHANNEL": "release"',
                '.string("internal_only")',
            ],
        ),
        "internal_allowed_test_present": has_all(
            tests,
            [
                "withInternalAdminMode",
                '"AISS_APP_CHANNEL": "internal"',
                "whisperMenuTogglesFixedSTT2CandidateWithoutStartingRuntime",
            ],
        ),
        "stt2_queued_ui_tests_present": has_all(
            tests,
            [
                '"STT1 off · STT2 queued · VAD on"',
                '"STT1 running · STT2 queued · VAD running"',
                '"stt2_prepare_mitigation_policy"',
                '"explicit_queued_ui"',
                '"deferred_dedicated_runtime_prewarm"',
            ],
        ),
        "stt2_regional_model_catalog_fail_closed": (
            stt2_regional_catalog.get("status") == "pass"
            and stt2_regional_catalog.get("stt2_regional_catalog_fail_closed_ready") is True
        ),
    }

    exposure_gates_passed = all(gates.values())
    accepted = exposure_gates_passed and owner_enablement_present and mitigation_present
    safely_blocked = all(gates.values()) and not accepted
    status = "accepted" if accepted else "blocked" if safely_blocked else "fail"
    findings = [
        {"gate": gate, "expected": True, "actual": value}
        for gate, value in gates.items()
        if value is not True
    ]
    if status == "fail" and accepted:
        findings.append(
            {
                "gate": "accepted_state_requires_all_exposure_gates",
                "expected": "all gates true",
                "actual": "one or more gates false",
            }
        )

    return {
        "status": status,
        "accepted": accepted,
        "safely_blocked": safely_blocked,
        "proof_path": str(proof_path),
        "stt2_regional_catalog": stt2_regional_catalog,
        "stt2_prepare_elapsed_sec": stt2_prepare_elapsed,
        "gates": gates,
        "findings": findings,
        "blocked_reasons": [] if accepted else [
            reason for reason, present in [
                ("owner enablement decision is not present", owner_enablement_present),
                (
                    "connected-device cold Large STT2 prepare mitigation proof is not present",
                    mitigation_present,
                ),
            ]
            if not present
        ],
        "source_mitigation_policy": source_mitigation,
        "connected_device_mitigation_proof": mitigation_proof,
        "notes": [
            (
                "Blocked is expected until owner approval exists."
                if mitigation_present
                else "Blocked is expected until owner approval and connected-device Large prepare mitigation proof exist."
            ),
            "The public/default release path must stay single-model while this audit is blocked.",
        ],
    }


def parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--repo-root", default=".", help="Taption repository root")
    parser.add_argument("--proof", default=str(DEFAULT_PROOF), help="Ensemble proof JSON")
    parser.add_argument(
        "--stt2-regional-catalog",
        default=str(DEFAULT_STT2_REGIONAL_CATALOG),
        help="STT2 regional catalog JSON",
    )
    parser.add_argument("--require-blocked", action="store_true")
    parser.add_argument("--require-accepted", action="store_true")
    return parser.parse_args()


def main() -> int:
    args = parse_args()
    repo_root = Path(args.repo_root).resolve()
    proof_path = Path(args.proof)
    if not proof_path.is_absolute():
        proof_path = repo_root / proof_path
    stt2_regional_catalog_path = Path(args.stt2_regional_catalog)
    result = analyze(repo_root, proof_path, stt2_regional_catalog_path)
    print(json.dumps(result, indent=2, sort_keys=True))
    if args.require_blocked:
        return 0 if result["status"] == "blocked" and result["safely_blocked"] else 5
    if args.require_accepted:
        return 0 if result["status"] == "accepted" and result["accepted"] else 5
    return 0 if result["status"] in {"accepted", "blocked"} else 5


if __name__ == "__main__":
    sys.exit(main())
