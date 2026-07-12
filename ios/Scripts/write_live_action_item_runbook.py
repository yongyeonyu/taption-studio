#!/usr/bin/env python3
"""Write a concise runbook from live ACTION_ITEMS gate evidence."""

from __future__ import annotations

import argparse
import json
from pathlib import Path
import sys
from typing import Any


DEFAULT_INPUT = Path("docs/validation_evidence/live_action_item_gates_20260706.json")
DEFAULT_OUTPUT = Path("docs/validation_evidence/live_action_item_runbook_20260706.md")


COMMANDS_BY_ITEM = {
    "nle-render-engine-restructure-retained-surfaces": [
        "python3 ios/Scripts/audit_live_action_item_gates.py --repo-root . --require-accounted",
        "python3 ios/Scripts/write_live_action_item_runbook.py --repo-root . --input docs/validation_evidence/live_action_item_gates_20260706.json --output docs/validation_evidence/live_action_item_runbook_20260706.md --require-accounted",
        "python3 ios/Scripts/screenshot_diff_harness.py --help",
        "DRY_RUN=1 DEVICE_ID=4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E ios/Scripts/run_nle_retained_engine_playhead_probe.sh",
        "python3 -m unittest ios/Scripts/test_audit_live_action_item_gates.py ios/Scripts/test_write_live_action_item_runbook.py ios/Scripts/test_screenshot_diff_harness.py",
        "rg -n \"retained|render engine|surface|TimelineViewportCanvas|WaveformPanelView\" ios/Taption ios/TaptionTests docs/planning_queue/ACTION_ITEMS.md",
    ],
    "touch-latency-procreate-class-input-pipeline": [
        "/usr/bin/automationmodetool status",
        "xcrun devicectl device info lockState --device 4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E",
        "ios/Scripts/run_comprehensive_xcui_device_validation.sh",
        "ios/Scripts/run_multitouch_xcui_device_test.sh",
        "ios/Scripts/run_two_finger_slice_xcui_device_test.sh",
        "DRY_RUN=1 ios/Scripts/run_physical_two_finger_slice_manual_gate.sh",
        "INSTALL_AND_LAUNCH_FIRST=1 PREPARE_TOUCH_FIXTURE_FIRST=1 FIXTURE_READY_TIMEOUT_SECONDS=30 MANUAL_PROOF_WAIT_SECONDS=90 POST_MANUAL_GESTURE_SETTLE_SECONDS=2 DEVICE_ID=4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E ios/Scripts/run_physical_two_finger_slice_manual_gate.sh",
    ],
    "project-open-time-to-interactive-and-browser-tap-feedback": [
        "rg -n \"openRecentProject|projectBrowserSheet|loadAISSProject|RecentProjectStore|ProjectBrowserView|HomeRecentProjectsView\" ios/Taption ios/TaptionTests",
        "DEVICE_ID=<connected-ipad-id> MAX_BROWSER_DISMISS_START_MS=150 MAX_TAP_TO_SHELL_MS=500 MAX_TAP_TO_FIRST_SUBTITLE_PAINT_MS=1000 MAX_MEDIA_ATTACH_DURATION_MS=2000 MAX_TAP_TO_PROJECT_OPEN_COMPLETE_MS=4000 ios/Scripts/run_project_open_timing_log_gate.sh",
        "python3 ios/Scripts/analyze_project_open_timing.py --log <project-open.jsonl> --latest-trace --max-browser-dismiss-start-ms 50 --max-tap-to-shell-ms 500 --max-tap-to-first-subtitle-paint-ms 1000 --summary docs/validation_evidence/project_open_timing_<date>.json",
        "python3 -m unittest ios/Scripts/test_analyze_project_open_timing.py",
        "python3 -m unittest ios/Scripts/test_run_project_open_timing_log_gate.py",
        "python3 ios/Scripts/audit_live_action_item_gates.py --repo-root . --require-accounted",
        "DEVICE_ID=4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E ios/Scripts/collect_device_automation_log.sh",
    ],
    "ipad-keyboard-spurious-popup-stuck-dismissal": [
        "find \"$HOME/Library/Mobile Documents\" -path '*TaptionLogs/TaptionLogs-*.txt' -type f -print0 2>/dev/null | xargs -0 ls -t | head -1",
        "DEVICE_ID=4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E ios/Scripts/collect_device_automation_log.sh",
        "python3 ios/Scripts/extract_keyboard_focus_incident.py --latest <latest.jsonl> --input <input.jsonl>",
    ],
    "restore-external-keyboard-input-regression": [
        "rg -n \"GlobalKeyboardShortcutView|KeyboardRetentionResponderView|EditorTextInputNavigationController|pressesBegan|input_keyboard\" ios/Taption ios/TaptionTests",
        "find \"$HOME/Library/Mobile Documents\" -path '*TaptionLogs/TaptionLogs-*.txt' -type f -print0 2>/dev/null | xargs -0 ls -t | head -1",
        "DEVICE_ID=4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E ios/Scripts/collect_device_automation_log.sh",
        "python3 ios/Scripts/audit_live_action_item_gates.py --repo-root . --require-accounted",
    ],
    "hardware-keyboard-inline-subtitle-edit-mode": [
        "rg -n \"GCKeyboard|keyboardHeight|simulatedKeyboardHeight|becomeFirstResponder|SubtitleEditModeCoordinator\" ios/Taption ios/TaptionTests",
        "find \"$HOME/Library/Mobile Documents\" -path '*TaptionLogs/TaptionLogs-*.txt' -type f -print0 2>/dev/null | xargs -0 ls -t | head -1",
        "DEVICE_ID=4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E ios/Scripts/collect_device_automation_log.sh",
        "python3 ios/Scripts/audit_live_action_item_gates.py --repo-root . --require-accounted",
    ],
    "video-player-canvas-resolution-aspect-fit-controls": [
        "rg -n \"VideoPresentationState|VideoPlayerPanelView|LightweightVideoPlayerView\" ios/Taption ios/TaptionTests",
        "cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests -quiet",
    ],
    "video-player-top-right-clip-delete-and-subtitle-cleanup": [
        "rg -n \"delete.*clip|NLEMulticlip|Subtitle.*ripple|VAD\" ios/Taption ios/TaptionTests",
        "cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/NLEMulticlipTimelinePlannerTests -quiet",
    ],
    "playhead-subtitle-preview-fluorescent-yellow-text": [
        "rg -n \"subtitle preview|TimelinePlayhead\" ios/Taption ios/TaptionTests",
        "cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/PlayheadVisualStateTests -quiet",
    ],
    "timeline-zoom-window-duration-setting": [
        "rg -n \"Zoom Window|zoom.*duration|TimelineViewport\" ios/Taption ios/TaptionTests",
        "cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests -quiet",
    ],
    "manual-vad-menu-and-explicit-speech-region-detection": [
        "rg -n \"VAD|speech region|Auto Caption|Whisper|vad_reused|waveform_only_preserving_speech_region\" ios/Taption ios/TaptionTests",
        "DEVICE_ID=4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E ios/Scripts/collect_device_automation_log.sh",
        "python3 ios/Scripts/audit_live_action_item_gates.py --repo-root . --require-accounted",
    ],
    "manual-vad-cut-boundary-detection-ruler-snap-and-stt-alignment": [
        "rg -n \"VideoCutBoundary|cut_boundary|cut_exact|cut_detected|SubtitleBoundarySnapping\" ios/Taption ios/TaptionTests",
        "python3 ios/Scripts/audit_live_action_item_gates.py --repo-root . --require-accounted",
        "cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests -quiet",
    ],
    "recognition-model-lifecycle-hardening": [
        "python3 ios/Scripts/audit_medium_model_enablement_gate.py --repo-root . --require-bootstrap",
        "python3 ios/Scripts/audit_whisper_vad_benchmark.py --repo-root . --require-no-vad-accuracy-regression",
        "ios/Scripts/run_stt_medium_manifest_gate_beta_plan.sh",
        "ios/Scripts/run_stt_model_lifecycle_relaunch_beta_plan.sh",
    ],
    "app-store-closeout": [
        "python3 ios/Scripts/write_app_store_text_submission_packet.py --repo-root . --require-ready",
        "python3 ios/Scripts/audit_app_store_connect_account_probe.py --repo-root . --require-blocked",
    ],
    "photos-album-project-reopen-video-restore-regression": [
        "rg -n \"project_photo_video|photoLibraryIdentifier|ph://|nle_photo_library_runtime|missing_runtime_asset\" ios/Taption ios/TaptionTests ios/Reports/Automation",
        "DEVICE_ID=4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E ios/Scripts/collect_device_automation_log.sh",
        "python3 ios/Scripts/audit_live_action_item_gates.py --repo-root . --require-accounted",
    ],
    "nle-project-compatibility-and-multiclip-editing": [
        "python3 ios/Scripts/write_nle_project_compatibility_report.py --repo-root . --output docs/validation_evidence/nle_project_compatibility_report_20260704.json",
        "python3 ios/Scripts/audit_live_action_item_gates.py --repo-root . --require-accounted",
        "cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/NLEProjectGraphSnapshotTests -quiet",
    ],
    "ipad-portrait-refinement-and-iphone-support": [
        "python3 ios/Scripts/audit_future_device_readiness.py --repo-root . --require-blocked",
        "python3 ios/Scripts/audit_device_surface_release_scope.py --repo-root . --require-pass",
    ],
    "high-tier-stt1-stt2-vad-ensemble": [
        "python3 ios/Scripts/audit_high_tier_ensemble_exposure_gate.py --repo-root . --require-blocked",
        "ios/Scripts/run_whisper_progressive_device_proof.sh",
    ],
    "rnnoise-audio-noise-reduction": [
        "python3 ios/Scripts/audit_rnnoise_release_surface.py --repo-root . --require-pass",
        "python3 ios/Scripts/audit_rnnoise_source_model_acceptance.py --repo-root . --require-blocked",
    ],
}


def load_json(path: Path) -> dict[str, Any]:
    try:
        payload = json.loads(path.read_text(encoding="utf-8"))
    except FileNotFoundError as error:
        raise ValueError(f"Missing live action gate input: {path}") from error
    except json.JSONDecodeError as error:
        raise ValueError(f"Invalid live action gate JSON: {path}: {error}") from error
    if not isinstance(payload, dict):
        raise ValueError(f"Live action gate JSON must be an object: {path}")
    return payload


def as_list(value: Any) -> list[str]:
    if not isinstance(value, list):
        return []
    return [str(item) for item in value if str(item).strip()]


def command_block(commands: list[str]) -> list[str]:
    if not commands:
        return ["No local command suggestion is registered for this item."]
    lines = ["```bash"]
    lines.extend(commands)
    lines.append("```")
    return lines


def proof_boundary_notes(item: dict[str, Any]) -> list[str]:
    notes = as_list(item.get("proof_boundary"))
    if item.get("id") != "touch-latency-procreate-class-input-pipeline":
        return notes

    facts = item.get("facts")
    if not isinstance(facts, dict):
        return notes
    replay = facts.get("trackpad_two_finger_slice_replay_analysis")
    if not isinstance(replay, dict) or replay.get("replay_proof_passed") is not True:
        return notes
    physical_counts = replay.get("physical_counts")
    if not isinstance(physical_counts, dict) or int(physical_counts.get("model_commit") or 0) != 0:
        return notes

    replay_counts = replay.get("replay_counts")
    required_counts = ["source", "mode", "visual", "requested", "drag_summary", "model_commit"]
    if not isinstance(replay_counts, dict) or any(
        int(replay_counts.get(key) or 0) <= 0 for key in required_counts
    ):
        return notes

    notes.append(
        "Two-finger slice runner is internal replay-only; physical two-finger slice remains manual-required and is not counted as physical UITouch evidence."
    )
    notes.append(
        "Physical two-finger proof must include `touch_event_source=ui_touch` and `touch_surface_event_path=physical_uikit_callback`; absence of a replay label alone is not accepted as physical proof."
    )
    return notes


def render_runbook(payload: dict[str, Any], input_path: Path) -> str:
    items = payload.get("items")
    if not isinstance(items, list) or not items:
        raise ValueError("Live action gate JSON has no items")

    lines = [
        "# Taption Live Action Item Runbook",
        "",
        f"- Source evidence: `{input_path}`",
        f"- Gate status: `{payload.get('status')}`",
        f"- All local gates accounted: `{str(payload.get('all_local_gates_accounted')).lower()}`",
        f"- Accepted count: `{payload.get('accepted_count')}` / `{payload.get('item_count')}`",
        f"- Safely blocked count: `{payload.get('safely_blocked_count')}` / `{payload.get('item_count')}`",
        f"- Ready-for-device-proof count: `{payload.get('ready_for_device_proof_count')}`",
        "",
        "This runbook does not prove completion. It only lists the next evidence needed to move each remaining item.",
        "",
    ]

    for index, item in enumerate(items, start=1):
        if not isinstance(item, dict):
            raise ValueError(f"Live action gate item {index} is not an object")
        item_id = str(item.get("id") or f"item-{index}")
        status = str(item.get("status") or "unknown")
        blocked_reasons = as_list(item.get("blocked_reasons"))
        next_actions = as_list(item.get("next_unblock_actions"))
        proof_boundaries = proof_boundary_notes(item)
        commands = COMMANDS_BY_ITEM.get(item_id, [])

        lines.extend([
            f"## {index}. `{item_id}`",
            "",
            f"- Status: `{status}`",
            f"- Accepted: `{str(item.get('accepted') is True).lower()}`",
            f"- Safely blocked: `{str(item.get('safely_blocked') is True).lower()}`",
            "- Blocked reasons:",
        ])
        if blocked_reasons:
            lines.extend(f"  - {reason}" for reason in blocked_reasons)
        else:
            lines.append("  - none")
        lines.append("- Next unblock actions:")
        if next_actions:
            lines.extend(f"  - {action}" for action in next_actions)
        else:
            lines.append("  - none")
        lines.append("- Proof boundary:")
        if proof_boundaries:
            lines.extend(f"  - {note}" for note in proof_boundaries)
        else:
            lines.append("  - none")
        lines.extend(["- Local command aids:", *command_block(commands), ""])

    return "\n".join(lines).rstrip() + "\n"


def parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--repo-root", default=".", help="Taption repository root")
    parser.add_argument("--input", default=str(DEFAULT_INPUT), help="Live action gate JSON")
    parser.add_argument("--output", default=str(DEFAULT_OUTPUT), help="Runbook Markdown output")
    parser.add_argument("--require-accounted", action="store_true", help="Fail unless all local gates are accounted")
    return parser.parse_args()


def resolve(repo_root: Path, value: str) -> Path:
    path = Path(value)
    return path if path.is_absolute() else repo_root / path


def main() -> int:
    args = parse_args()
    repo_root = Path(args.repo_root).resolve()
    input_path = resolve(repo_root, args.input)
    output_path = resolve(repo_root, args.output)
    payload = load_json(input_path)
    if args.require_accounted and payload.get("all_local_gates_accounted") is not True:
        print("live action gate evidence is not fully accounted", file=sys.stderr)
        return 5
    output_path.parent.mkdir(parents=True, exist_ok=True)
    output_path.write_text(render_runbook(payload, input_path), encoding="utf-8")
    print(f"wrote={output_path}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
