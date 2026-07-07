#!/usr/bin/env python3
from __future__ import annotations

import argparse
import json
from pathlib import Path
from typing import Any


ARM_TEST_FILTER = "TaptionUITests/TaptionUITests/testNLEClipTrimHandleTapArmsStagedStateForcedFixture"


def load_json(path: Path) -> dict[str, Any]:
    return json.loads(path.read_text(encoding="utf-8"))


def iter_jsonl(path: Path):
    if not path.exists():
        return
    with path.open(encoding="utf-8") as handle:
        for line_number, line in enumerate(handle, start=1):
            line = line.strip()
            if not line:
                continue
            try:
                row = json.loads(line)
            except json.JSONDecodeError:
                yield {"event": "invalid_jsonl_row", "path": str(path), "line_number": line_number}
                continue
            if isinstance(row, dict):
                yield row


def stringify_values(row: dict[str, Any]) -> str:
    return " ".join(str(value) for value in row.values() if value is not None).lower()


def find_automation_logs(report_dir: Path) -> list[Path]:
    candidates = list(report_dir.glob("automation/*.jsonl"))
    candidates += list(report_dir.glob("device-test-output/*.jsonl"))
    candidates += list(report_dir.glob("*.jsonl"))
    return sorted(set(candidates))


def analyze_report(report_dir: Path) -> dict[str, Any]:
    manifest_path = report_dir / "xcui-device-test.log.json"
    manifest: dict[str, Any] = {}
    if manifest_path.exists():
        manifest = load_json(manifest_path)

    command_args = [str(arg) for arg in manifest.get("command_args", [])]
    command_text = " ".join(command_args)
    exit_status = manifest.get("exit_status")
    result_bundle_path = manifest.get("result_bundle_path")
    result_bundle_exists = bool(result_bundle_path and Path(result_bundle_path).exists())

    log_paths = find_automation_logs(report_dir)
    rows: list[dict[str, Any]] = []
    for path in log_paths:
        rows.extend(iter_jsonl(path) or [])

    staged_rows: list[dict[str, Any]] = []
    editing_preview_rows: list[dict[str, Any]] = []
    yellow_preview_rows: list[dict[str, Any]] = []
    commit_rows: list[dict[str, Any]] = []
    touch_rows: list[dict[str, Any]] = []
    touch_to_photon_rows: list[dict[str, Any]] = []
    publish_rows: list[dict[str, Any]] = []

    for row in rows:
        values = stringify_values(row)
        event = str(row.get("event", "")).lower()
        phase = str(row.get("phase", "")).lower()
        action = str(row.get("action", "")).lower()

        is_staged_trim = "staged_trim" in values or "clip_trim" in values or "nle_clip_trim" in values
        if is_staged_trim:
            staged_rows.append(row)
        if is_staged_trim and ("editingpreview" in values or "editing_preview" in values or phase == "editing"):
            editing_preview_rows.append(row)
        if is_staged_trim and ("yellow" in values or "editing" in values):
            yellow_preview_rows.append(row)
        if is_staged_trim and ("commit" in event or "commit" in phase or "commit" in action):
            commit_rows.append(row)
        if row.get("touch_event_source") == "ui_touch" or row.get("input_kind") == "touch":
            touch_rows.append(row)
        if is_staged_trim and (
            "touch_to_photon" in values
            or "touch_down_to_first_preview" in values
            or "touch_move_to_visual" in values
        ):
            touch_to_photon_rows.append(row)
        if "publish" in event or "publish" in values or "fanout" in values or "fan-out" in values:
            publish_rows.append(row)

    tap_to_arm_passed = (
        exit_status == 0
        and ARM_TEST_FILTER in command_text
        and result_bundle_exists
    )
    drag_preview_passed = bool(editing_preview_rows and yellow_preview_rows)
    single_commit_passed = len(commit_rows) == 1
    touch_to_photon_passed = bool(touch_rows and touch_to_photon_rows and publish_rows)

    missing_gates: list[str] = []
    if not tap_to_arm_passed:
        missing_gates.append("tap_to_arm_physical_xcuitest")
    if not drag_preview_passed:
        missing_gates.append("drag_to_yellow_preview_log")
    if not single_commit_passed:
        missing_gates.append("drag_end_single_commit_log")
    if not touch_to_photon_passed:
        missing_gates.append("touch_to_photon_retained_publish_fanout_log")

    accepted_gates: list[str] = []
    if tap_to_arm_passed:
        accepted_gates.append("tap_to_arm_physical_xcuitest")
    if drag_preview_passed:
        accepted_gates.append("drag_to_yellow_preview_log")
    if single_commit_passed:
        accepted_gates.append("drag_end_single_commit_log")
    if touch_to_photon_passed:
        accepted_gates.append("touch_to_photon_retained_publish_fanout_log")

    return {
        "status": "passed" if not missing_gates else "blocked",
        "report_dir": str(report_dir),
        "manifest_path": str(manifest_path) if manifest_path.exists() else None,
        "xcodebuild_exit_status": exit_status,
        "result_bundle_exists": result_bundle_exists,
        "arm_test_filter_present": ARM_TEST_FILTER in command_text,
        "automation_log_paths": [str(path) for path in log_paths],
        "automation_row_count": len(rows),
        "staged_trim_record_count": len(staged_rows),
        "editing_preview_record_count": len(editing_preview_rows),
        "yellow_preview_record_count": len(yellow_preview_rows),
        "commit_record_count": len(commit_rows),
        "touch_record_count": len(touch_rows),
        "touch_to_photon_record_count": len(touch_to_photon_rows),
        "publish_or_fanout_record_count": len(publish_rows),
        "accepted_gates": accepted_gates,
        "missing_gates": missing_gates,
        "proof_boundary": (
            "Analyzer classifies existing evidence only; physical drag-to-preview, "
            "drag-end commit, and touch-to-photon closure require current connected-iPad logs."
        ),
    }


def main() -> int:
    parser = argparse.ArgumentParser(description="Analyze NLE staged trim proof reports fail-closed.")
    parser.add_argument("--report-dir", required=True, type=Path)
    parser.add_argument("--require-tap-to-arm", action="store_true")
    parser.add_argument("--require-drag-preview", action="store_true")
    parser.add_argument("--require-single-commit", action="store_true")
    parser.add_argument("--require-touch-to-photon", action="store_true")
    args = parser.parse_args()

    payload = analyze_report(args.report_dir)
    print(json.dumps(payload, indent=2, sort_keys=True))

    required = []
    if args.require_tap_to_arm:
        required.append("tap_to_arm_physical_xcuitest")
    if args.require_drag_preview:
        required.append("drag_to_yellow_preview_log")
    if args.require_single_commit:
        required.append("drag_end_single_commit_log")
    if args.require_touch_to_photon:
        required.append("touch_to_photon_retained_publish_fanout_log")

    missing = [gate for gate in required if gate in payload["missing_gates"]]
    return 1 if missing else 0


if __name__ == "__main__":
    raise SystemExit(main())
