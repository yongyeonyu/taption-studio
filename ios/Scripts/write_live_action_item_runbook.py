#!/usr/bin/env python3
"""Write a concise runbook from live ACTION_ITEMS gate evidence."""

from __future__ import annotations

import argparse
import json
from pathlib import Path
import sys
from typing import Any


DEFAULT_INPUT = Path("docs/validation_evidence/live_action_item_gates_20260703.json")
DEFAULT_OUTPUT = Path("docs/validation_evidence/live_action_item_runbook_20260703.md")


COMMANDS_BY_ITEM = {
    "touch-latency-procreate-class-input-pipeline": [
        "/usr/bin/automationmodetool status",
        "xcrun devicectl device info lockState --device 4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E",
        "RUN_ID=\"$(date -u +%Y%m%dT%H%M%SZ)-touch-retained-render-xcui\"",
        "REPORT_DIR=\"$PWD/ios/Reports/BetaDeviceTest/$RUN_ID\"",
        "DEVICE_ID=4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E RUN_ID=\"$RUN_ID\" REPORT_DIR=\"$REPORT_DIR\" ios/Scripts/run_touch_keyboard_xcui_device_test.sh",
        "latest_log=\"$(find \"$REPORT_DIR/automation\" -maxdepth 1 -name '*-latest.jsonl' -type f -print | sort | tail -1)\"",
        "input_log=\"$(find \"$REPORT_DIR/automation\" -maxdepth 1 -name '*-input.jsonl' -type f -print | sort | tail -1)\"",
        "python3 ios/Scripts/analyze_device_timeline_log.py --latest \"$latest_log\" --input \"$input_log\" --require-fresh --require-touch-latency-evidence --require-touch-drag-summary-evidence --require-touch-drag-summary-detail-fields --require-timeline-visible-follow-evidence --require-xcui-touch-keyboard-edit-proof --require-touch-drag-retained-render-packet-evidence --max-timeline-visible-follow-dispatch-ms 33.4 > \"$REPORT_DIR/touch-retained-render-xcui-analysis.json\"",
    ],
    "recognition-model-lifecycle-hardening": [
        "python3 ios/Scripts/audit_medium_model_enablement_gate.py --repo-root . --require-blocked",
        "ios/Scripts/run_stt_medium_manifest_gate_beta_plan.sh",
        "ios/Scripts/run_stt_model_lifecycle_relaunch_beta_plan.sh",
    ],
    "video-player-l-handle-topmost-touch-target": [
        "/usr/bin/automationmodetool status",
        "xcrun devicectl device info lockState --device 4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E",
        "ios/Scripts/run_touch_keyboard_xcui_device_test.sh",
    ],
    "app-store-closeout": [
        "python3 ios/Scripts/write_app_store_text_submission_packet.py --repo-root . --require-ready",
        "python3 ios/Scripts/audit_app_store_connect_account_probe.py --repo-root . --require-blocked",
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
