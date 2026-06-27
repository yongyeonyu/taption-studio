#!/usr/bin/env python3
"""Audit NLE validation coverage.

This script checks whether the current NLE/test infrastructure covers the
implemented editor feature surface with automated unit, UI, beta-device,
performance, visual, and trace gates. It is a coverage audit, not a claim that
the latest real-device proof is current for every runtime scenario.
"""

from __future__ import annotations

import argparse
import json
from pathlib import Path
import re
import sys
from typing import Any


REQUIRED_NLE_OWNERS = [
    "MediaSessionOwner",
    "PlaybackClockOwner",
    "TimelineRenderSurfaceOwner",
    "TimelineInteractionOwner",
    "TimelineDocumentOwner",
    "EditorCommandOwner",
    "TextFocusOwner",
    "ExportRenderOwner",
    "DiagnosticsOwner",
    "MediaCodecRouteOwner",
]


def read_text(path: Path) -> str:
    try:
        return path.read_text(encoding="utf-8")
    except FileNotFoundError:
        return ""
    except UnicodeDecodeError:
        return path.read_text(encoding="utf-8", errors="ignore")


def load_json(path: Path) -> dict[str, Any]:
    try:
        payload = json.loads(read_text(path))
    except json.JSONDecodeError:
        return {}
    return payload if isinstance(payload, dict) else {}


def file_exists(repo_root: Path, relative_path: str) -> bool:
    return (repo_root / relative_path).exists()


def text_contains(repo_root: Path, relative_path: str, needle: str) -> bool:
    return needle in read_text(repo_root / relative_path)


def regex_values(text: str, pattern: str) -> list[str]:
    return re.findall(pattern, text)


def check_file(repo_root: Path, relative_path: str, missing: list[str]) -> None:
    if not file_exists(repo_root, relative_path):
        missing.append(f"missing file: {relative_path}")


def check_contains(
    repo_root: Path,
    relative_path: str,
    needle: str,
    missing: list[str],
    label: str | None = None,
) -> None:
    if not text_contains(repo_root, relative_path, needle):
        missing.append(label or f"missing token in {relative_path}: {needle}")


def item(
    item_id: str,
    title: str,
    automation: list[str],
    evidence: list[str],
    missing: list[str],
) -> dict[str, Any]:
    return {
        "id": item_id,
        "title": title,
        "automation": automation,
        "evidence": evidence,
        "missing": missing,
        "status": "covered" if not missing else "missing",
    }


def owner_seam_item(repo_root: Path) -> dict[str, Any]:
    path = repo_root / "docs/validation_evidence/nle_owner_seams.json"
    payload = load_json(path)
    owners = payload.get("owners", [])
    mapped = []
    if isinstance(owners, list):
        mapped = [
            entry.get("owner")
            for entry in owners
            if isinstance(entry, dict) and isinstance(entry.get("owner"), str)
        ]
    missing = []
    check_file(repo_root, "docs/validation_evidence/nle_owner_seams.json", missing)
    for owner in REQUIRED_NLE_OWNERS:
        if owner not in mapped:
            missing.append(f"missing NLE owner seam: {owner}")
    if payload.get("open_owner_gaps"):
        missing.append("open_owner_gaps is not empty")
    return item(
        "nle_owner_architecture",
        "NLE owner architecture seams are explicit.",
        ["evidence_manifest", "completion_audit"],
        ["docs/validation_evidence/nle_owner_seams.json", "ios/Scripts/audit_nle_goal_completion.py"],
        missing,
    )


def beta_plan_item(repo_root: Path) -> dict[str, Any]:
    runner = "ios/Taption/test/BetaDeviceTestRunner.swift"
    text = read_text(repo_root / runner)
    plans = sorted(set(regex_values(text, r'case\s+\w+\s*=\s*"([^"]+)"')))
    expected_plans = [
        "basic_features",
        "device_regression",
        "editor_workflow",
        "nle_playback",
        "speech_recognition",
        "stt_menu_actions",
        "av1_route",
        "av1_cancel_cleanup",
    ]
    required_assertions = [
        "video_load",
        "frame_display",
        "playhead_seek",
        "global_canvas_navigation",
        "playback_start",
        "playback_stop",
        "edit_mode_probe",
        "subtitle_segment_boundary_adjustment",
    ]
    required_snapshots = [
        "basic_video_loaded",
        "basic_playback_stopped",
        "basic_edit_mode",
    ]
    missing = []
    check_file(repo_root, runner, missing)
    for plan in expected_plans:
        if plan not in plans:
            missing.append(f"missing beta device test plan: {plan}")
    for assertion in required_assertions:
        if f'"{assertion}"' not in text:
            missing.append(f"missing basic feature assertion: {assertion}")
    for label in required_snapshots:
        if f'label: "{label}"' not in text:
            missing.append(f"missing basic visual snapshot: {label}")
    for token in [
        "beta_device_test_blocking_surfaces_resolved",
        "launch_interstitial_blocking",
        "import_repair_prompt_present",
        "speaker_save_prompt_present",
    ]:
        if token not in text:
            missing.append(f"missing blocking-surface trace token: {token}")
    return item(
        "basic_feature_beta_device_coverage",
        "Basic editor features are covered by beta-device assertions and snapshots.",
        ["beta_device", "visual_snapshot", "automation_log"],
        [runner, "ios/Scripts/run_beta_device_test.sh", "ios/Scripts/analyze_beta_device_test.py"],
        missing,
    )


def editor_workflow_item(repo_root: Path) -> dict[str, Any]:
    runner = "ios/Taption/test/BetaDeviceTestRunner.swift"
    text = read_text(repo_root / runner)
    missing = []
    for token in [
        "performEditorWorkflowBetaDeviceTest",
        "boundary_resize",
        "segment_move",
        'label: "editor_boundary_resize"',
        'label: "editor_segment_move"',
        "beta_device_test_editor_workflow_completed",
    ]:
        if token not in text:
            missing.append(f"missing editor workflow coverage token: {token}")
    return item(
        "subtitle_edit_workflow_coverage",
        "Subtitle boundary resize and segment move are covered by beta-device workflow proof.",
        ["beta_device", "visual_snapshot", "automation_log"],
        [runner, "docs/validation_evidence/nle_real_device_visual_proof.json"],
        missing,
    )


def visual_ui_item(repo_root: Path) -> dict[str, Any]:
    audit = "ios/Scripts/audit_nle_real_device_visual_proof.py"
    builder = "ios/Scripts/build_nle_real_device_visual_evidence.py"
    ui_tests = "ios/TaptionUITests/TaptionUITests.swift"
    snap_tests = "ios/TaptionUITests/PlayheadSnapInteractionUITests.swift"
    missing = []
    for path in [audit, builder, ui_tests, snap_tests]:
        check_file(repo_root, path, missing)
    for scenario in [
        "segment_fill_border",
        "playhead_tail",
        "resize_dashed_preview",
        "move_guide",
        "arrow_diamond_handles",
        "keyboard_focus_edit_mode",
    ]:
        check_contains(repo_root, audit, scenario, missing, f"missing visual proof scenario: {scenario}")
    for test_name in [
        "testLandscapeTimelineEditInteractionSmokeKeepsKeyboardForCursorDiamondAndRapidNext",
        "testTimelineInlineEditPlaybackKeepsLiveTextInputOwnerStableAcrossBoundaries",
        "testDragEndArrowToCenteredPlayheadKeepsSnapTouchingTail",
        "testDragEndDiamondToCenteredPlayheadKeepsSnapTouchingTail",
    ]:
        if not (
            text_contains(repo_root, ui_tests, test_name)
            or text_contains(repo_root, snap_tests, test_name)
        ):
            missing.append(f"missing simulator UI drift test: {test_name}")
    return item(
        "ui_visual_validation_coverage",
        "UI parity has simulator UI drift tests and connected-device visual proof audit.",
        ["ui_test", "connected_device_visual_audit", "screenshot_hash"],
        [audit, builder, ui_tests, snap_tests],
        missing,
    )


def performance_trace_item(repo_root: Path) -> dict[str, Any]:
    analyzer = "ios/Scripts/analyze_device_timeline_log.py"
    runner = "ios/Scripts/run_beta_device_test.sh"
    rehearsal = "ios/Scripts/run_nle_timeline_playback_rehearsal.sh"
    missing = []
    for path in [analyzer, runner, rehearsal]:
        check_file(repo_root, path, missing)
    for token in [
        "--min-display-fps",
        "--max-cpu-p95",
        "--require-frame-drop-evidence",
        "--max-frame-drop-count",
        "--require-cache-rebuild-counter-evidence",
        "--require-swiftui-publish-counter-evidence",
        "playback_sample_count",
        "render_packet_sample_count",
        "visible_segment_p95",
    ]:
        check_contains(repo_root, analyzer, token, missing, f"missing performance analyzer token: {token}")
    for token in [
        "ANALYZE_NLE_TIMELINE_LOG",
        "automation-latest.jsonl",
        "automation-input.jsonl",
        "device-terminate-status.txt",
        "TERMINATE_AFTER_TEST",
    ]:
        check_contains(repo_root, runner, token, missing, f"missing beta runner trace token: {token}")
    return item(
        "performance_benchmark_trace_coverage",
        "Playback performance, frame-drop, cache rebuild, and tracing gates are automated.",
        ["log_analyzer", "performance_benchmark", "beta_device", "post_test_terminate"],
        [analyzer, runner, rehearsal],
        missing,
    )


def whisper_item(repo_root: Path) -> dict[str, Any]:
    missing = []
    for path in [
        "ios/Taption/Core/Release/Speech/Whisper/WhisperRecognitionSkeleton.swift",
        "ios/Taption/Core/Release/Speech/Whisper/WhisperKitRecognitionRuntime.swift",
        "ios/Taption/Core/Release/Speech/Whisper/WhisperDeviceProofRunner.swift",
        "ios/TaptionTests/Core/Speech/WhisperRecognitionSkeletonTests.swift",
        "ios/Scripts/run_whisper_progressive_device_proof.sh",
        "ios/Scripts/run_whisper_small_model_proof_gate.sh",
    ]:
        check_file(repo_root, path, missing)
    for token in [
        "ContentViewModel+WhisperProgressiveRecognition.swift",
        "ContentViewModel+WhisperProgressiveProof.swift",
        "ContentViewModel+WhisperDeviceProof.swift",
        "stt_menu_actions",
        "whisper_model_action",
        "whisper_disk_cleanup_verified",
        "stt_menu_generated_subtitle_cyan",
    ]:
        if token.endswith(".swift"):
            if not file_exists(repo_root, f"ios/Taption/UI/Release/{token}"):
                missing.append(f"missing Whisper UI integration file: {token}")
        elif not (
            text_contains(repo_root, "ios/Taption/test/BetaDeviceTestRunner.swift", token)
            or text_contains(repo_root, "docs/planning_queue/ACTION_ITEMS.md", token)
            or text_contains(repo_root, "docs/speech_stt/Whisper_STT.md", token)
        ):
            missing.append(f"missing Whisper UI integration file: {token}")
    return item(
        "whisper_stt_validation_coverage",
        "Whisper STT has skeleton/unit tests, progressive proof, and device proof hooks.",
        ["unit_test", "device_proof", "progressive_latency_trace"],
        [
            "ios/TaptionTests/Core/Speech/WhisperRecognitionSkeletonTests.swift",
            "ios/Scripts/run_whisper_progressive_device_proof.sh",
            "docs/speech_stt/Whisper_STT.md",
        ],
        missing,
    )


def av1_item(repo_root: Path) -> dict[str, Any]:
    gate = load_json(repo_root / "docs/validation_evidence/software_codec_release_gate.json")
    real_device = gate.get("real_device_proof", {})
    codec_route_text = read_text(repo_root / "ios/Taption/Core/Codecs/CodecRoutePlanner.swift")
    missing = []
    for path in [
        "ios/Taption/Core/Codecs/CodecRoutePlanner.swift",
        "ios/Taption/Core/Codecs/MediaCodecRouteOwner.swift",
        "ios/TaptionTests/Core/MediaCodecRouteOwnerTests.swift",
        "docs/validation_evidence/software_codec_av1_real_device_route_proof.json",
        "docs/validation_evidence/software_codec_av1_cancellation_cleanup_proof.json",
        "docs/validation_evidence/software_codec_av1_90s_soak_proof.json",
    ]:
        check_file(repo_root, path, missing)
    for token in [
        "av1_route",
        "av1_cancel_cleanup",
        "MediaCodecRoutePlanner.firstReleaseRouteDefinitions",
        "av1_to_hevc",
    ]:
        if token == "MediaCodecRoutePlanner.firstReleaseRouteDefinitions":
            token_present = (
                token in codec_route_text
                or ("MediaCodecRoutePlanner" in codec_route_text and "firstReleaseRouteDefinitions" in codec_route_text)
                or text_contains(repo_root, "docs/planning_queue/ACTION_ITEMS.md", token)
            )
        else:
            token_present = (
                text_contains(repo_root, "ios/Taption/test/BetaDeviceTestRunner.swift", token)
                or token in codec_route_text
                or text_contains(repo_root, "docs/planning_queue/ACTION_ITEMS.md", token)
            )
        if not token_present:
            missing.append(f"missing AV1 route coverage token: {token}")
    if not isinstance(real_device, dict) or real_device.get("status") != "pass":
        missing.append("software codec real_device_proof.status is not pass")
    return item(
        "av1_codec_route_validation_coverage",
        "AV1 -> HEVC route, cancel cleanup, 90s soak, and future route table are covered.",
        ["unit_test", "beta_device", "artifact_probe", "release_gate_audit"],
        [
            "ios/TaptionTests/Core/MediaCodecRouteOwnerTests.swift",
            "docs/validation_evidence/software_codec_release_gate.json",
        ],
        missing,
    )


def full_runner_item(repo_root: Path) -> dict[str, Any]:
    missing = []
    for path in [
        "ios/Scripts/run_nle_goal_protocol_non_device_rehearsal.sh",
        "ios/Scripts/run_nle_goal_protocol_preflight.sh",
        "ios/Scripts/run_nle_timeline_playback_rehearsal.sh",
        "ios/Scripts/audit_nle_goal_completion.py",
    ]:
        check_file(repo_root, path, missing)
    for token in [
        "RUN_GENERIC_BUILD=1",
        "RUN_TIMELINE_REHEARSAL=1",
        "RUN_AV1_REHEARSAL=1",
        "RUN_UI_DRIFT",
        "full_non_device_goal_rehearsal",
    ]:
        if not (
            text_contains(repo_root, "ios/Scripts/run_nle_goal_protocol_non_device_rehearsal.sh", token)
            or text_contains(repo_root, "ios/Scripts/audit_nle_goal_completion.py", token)
        ):
            missing.append(f"missing full validation runner token: {token}")
    return item(
        "full_nle_validation_runner_coverage",
        "Non-device full rehearsal and completion audit can summarize NLE readiness.",
        ["non_device_rehearsal", "generic_build", "ui_drift_optional", "completion_audit"],
        [
            "ios/Scripts/run_nle_goal_protocol_non_device_rehearsal.sh",
            "ios/Scripts/audit_nle_goal_completion.py",
        ],
        missing,
    )


def build_matrix(repo_root: Path) -> dict[str, Any]:
    items = [
        owner_seam_item(repo_root),
        beta_plan_item(repo_root),
        editor_workflow_item(repo_root),
        visual_ui_item(repo_root),
        performance_trace_item(repo_root),
        whisper_item(repo_root),
        av1_item(repo_root),
        full_runner_item(repo_root),
    ]
    missing_items = [entry for entry in items if entry["status"] != "covered"]
    return {
        "schema_version": 1,
        "status": "covered" if not missing_items else "missing",
        "coverage_kind": "implemented_feature_validation_matrix",
        "proof_boundary": [
            "coverage audit only",
            "does not replace running the selected tests",
            "does not claim current connected-device proof for every scenario",
            "does not approve release/legal/App Store gates",
        ],
        "summary": {
            "item_count": len(items),
            "covered_count": len(items) - len(missing_items),
            "missing_count": len(missing_items),
            "missing_item_ids": [entry["id"] for entry in missing_items],
        },
        "items": items,
        "recommended_full_validation_commands": [
            "python3 ios/Scripts/audit_nle_validation_matrix.py --repo-root . --require-covered",
            "cd ios && DRY_RUN=1 Scripts/run_nle_validation_matrix.sh",
            "cd ios && RUN_NON_DEVICE_REHEARSAL=1 Scripts/run_nle_validation_matrix.sh",
            "cd ios && DEVICE_ID=<connected-ipad> RUN_DEVICE_VALIDATION=1 RUN_AV1_DEVICE_VALIDATION=1 MEDIA_PATH=<general-video> AV1_MEDIA_PATH=<av1-fixture> Scripts/run_nle_validation_matrix.sh",
            "cd ios && RUN_UI_DRIFT=1 Scripts/run_nle_goal_protocol_non_device_rehearsal.sh",
            "DEVICE_ID=<connected-ipad> TEST_PLAN=basic_features ios/Scripts/run_beta_device_test.sh",
            "DEVICE_ID=<connected-ipad> TEST_PLAN=device_regression ios/Scripts/run_beta_device_test.sh",
            "DEVICE_ID=<connected-ipad> TEST_PLAN=nle_playback ANALYZE_NLE_TIMELINE_LOG=1 ios/Scripts/run_beta_device_test.sh",
            "DEVICE_ID=<connected-ipad> TEST_PLAN=speech_recognition ios/Scripts/run_beta_device_test.sh",
            "DEVICE_ID=<connected-ipad> TEST_PLAN=stt_menu_actions ios/Scripts/run_beta_device_test.sh",
            "DEVICE_ID=<connected-ipad> TEST_PLAN=av1_route ios/Scripts/run_beta_device_test.sh",
            "DEVICE_ID=<connected-ipad> TEST_PLAN=av1_cancel_cleanup ios/Scripts/run_beta_device_test.sh",
        ],
    }


def parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--repo-root", default=".", help="Taption repository root")
    parser.add_argument(
        "--require-covered",
        action="store_true",
        help="Exit 5 unless every validation matrix item is covered.",
    )
    return parser.parse_args()


def main() -> int:
    args = parse_args()
    payload = build_matrix(Path(args.repo_root).resolve())
    print(json.dumps(payload, indent=2, sort_keys=True))
    if args.require_covered and payload["status"] != "covered":
        return 5
    return 0


if __name__ == "__main__":
    sys.exit(main())
