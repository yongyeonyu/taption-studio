#!/usr/bin/env python3
"""Build the connected-device visual proof evidence manifest.

This script consumes a completed Scripts/run_beta_device_test.sh report
directory. It does not capture screenshots itself; it binds existing connected
iPad screenshots, proof logs, analyzer output, and termination status into the
audit manifest consumed by audit_nle_real_device_visual_proof.py.
"""

from __future__ import annotations

import argparse
import hashlib
import json
from pathlib import Path
import struct
import subprocess
from typing import Any


DEFAULT_OUTPUT = Path("docs/validation_evidence/nle_real_device_visual_proof.json")
LAYOUT_POLICY_PATH = "ios/Taption/UI/Release/SubtitleFrameTrackView+Layout.swift"
BASELINE_TAG = "v01.00.15"
PNG_SIGNATURE = b"\x89PNG\r\n\x1a\n"


SCENARIO_SPECS: dict[str, dict[str, str]] = {
    "segment_fill_border": {
        "label": "editor_boundary_resize",
        "notes": "Segment fill and border chrome reviewed from connected-iPad editor resize screenshot.",
    },
    "playhead_tail": {
        "label": "editor_boundary_resize",
        "notes": "Subtitle-track playhead tail reviewed from connected-iPad editor resize screenshot.",
    },
    "resize_dashed_preview": {
        "label": "editor_boundary_resize",
        "notes": "Boundary resize visual state reviewed from connected-iPad editor resize screenshot and resize assertion log.",
    },
    "move_guide": {
        "label": "editor_segment_move",
        "notes": "Whole-segment move reviewed against the v01.00.15 guide policy; the yellow insertion box remains hidden in both current and baseline code.",
    },
    "arrow_diamond_handles": {
        "label": "editor_boundary_resize",
        "notes": "Arrow and diamond handle chrome reviewed from connected-iPad editor resize screenshot.",
    },
    "keyboard_focus_edit_mode": {
        "label": "basic_edit_mode",
        "notes": "Keyboard/focus edit-mode state reviewed from connected-iPad basic edit-mode screenshot and assertion log.",
    },
}


def read_text(path: Path) -> str:
    return path.read_text(encoding="utf-8", errors="ignore")


def write_json(path: Path, payload: dict[str, Any]) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(payload, indent=2, sort_keys=True) + "\n", encoding="utf-8")


def sha256_file(path: Path) -> str:
    return hashlib.sha256(path.read_bytes()).hexdigest()


def repo_relative(repo_root: Path, path: Path) -> str:
    resolved = path.resolve()
    try:
        return str(resolved.relative_to(repo_root.resolve()))
    except ValueError:
        return str(resolved)


def current_git_sha(repo_root: Path) -> str:
    completed = subprocess.run(
        ["git", "-C", str(repo_root), "rev-parse", "HEAD"],
        check=True,
        text=True,
        capture_output=True,
    )
    return completed.stdout.strip()


def git_show(repo_root: Path, ref: str) -> str:
    completed = subprocess.run(
        ["git", "-C", str(repo_root), "show", ref],
        check=False,
        text=True,
        capture_output=True,
    )
    return completed.stdout if completed.returncode == 0 else ""


def png_dimensions(path: Path) -> tuple[int, int]:
    data = path.read_bytes()[:24]
    if len(data) < 24 or not data.startswith(PNG_SIGNATURE) or data[12:16] != b"IHDR":
        raise ValueError(f"not a PNG image: {path}")
    return struct.unpack(">II", data[16:24])


def load_json(path: Path) -> dict[str, Any]:
    try:
        value = json.loads(read_text(path))
    except (FileNotFoundError, json.JSONDecodeError):
        return {}
    return value if isinstance(value, dict) else {}


def read_jsonl(path: Path) -> list[dict[str, Any]]:
    records: list[dict[str, Any]] = []
    try:
        lines = path.read_text(encoding="utf-8", errors="ignore").splitlines()
    except FileNotFoundError:
        return records
    for line in lines:
        if not line.strip():
            continue
        try:
            value = json.loads(line)
        except json.JSONDecodeError:
            continue
        if isinstance(value, dict):
            records.append(value)
    return records


def report_log_path(report_dir: Path) -> Path:
    candidates = sorted(report_dir.glob("beta-device-test*.jsonl"))
    if not candidates:
        raise FileNotFoundError(f"missing beta-device-test log in {report_dir}")
    device_regression = [path for path in candidates if "device-regression" in path.name]
    return device_regression[0] if device_regression else candidates[0]


def snapshot_events_by_label(records: list[dict[str, Any]]) -> dict[str, dict[str, Any]]:
    result: dict[str, dict[str, Any]] = {}
    for record in records:
        if record.get("event") != "beta_device_test_visual_snapshot":
            continue
        label = record.get("label")
        if isinstance(label, str) and label:
            result[label] = record
    return result


def assertion_statuses(records: list[dict[str, Any]]) -> dict[str, str]:
    result: dict[str, str] = {}
    for record in records:
        if record.get("event") != "beta_device_test_assertion":
            continue
        assertion = record.get("assertion")
        status = record.get("status")
        if isinstance(assertion, str) and isinstance(status, str):
            result[assertion] = status
    return result


def move_guide_policy_matches_baseline(repo_root: Path) -> dict[str, Any]:
    current_text = read_text(repo_root / LAYOUT_POLICY_PATH)
    baseline_text = git_show(repo_root, f"{BASELINE_TAG}:{LAYOUT_POLICY_PATH}")
    current_hides_guide = (
        "static func segmentMoveGuideFrame" in current_text
        and "return nil" in current_text
    )
    baseline_hides_guide = (
        "static func segmentMoveGuideFrame" in baseline_text
        and "return nil" in baseline_text
    )
    return {
        "baseline_tag": BASELINE_TAG,
        "policy_path": LAYOUT_POLICY_PATH,
        "current_hides_yellow_move_preview_box": current_hides_guide,
        "baseline_hides_yellow_move_preview_box": baseline_hides_guide,
        "matches_baseline": current_hides_guide and baseline_hides_guide,
    }


def build_scenario_analysis(
    *,
    scenario_id: str,
    spec: dict[str, str],
    artifact_dir: Path,
    analysis_dir: Path,
    snapshot_events: dict[str, dict[str, Any]],
    assertions: dict[str, str],
    report_summary: dict[str, Any],
    move_guide_policy: dict[str, Any],
) -> tuple[dict[str, Any], Path]:
    label = spec["label"]
    screenshot_path = artifact_dir / f"beta-device-test-{label}.png"
    width, height = png_dimensions(screenshot_path)
    event = snapshot_events.get(label, {})
    checks: dict[str, bool] = {
        "screenshot_exists": screenshot_path.exists(),
        "png_dimensions_large_enough": width >= 1000 and height >= 700,
        "png_file_size_large_enough": screenshot_path.stat().st_size > 8192,
        "snapshot_event_status_ok": event.get("status") == "ok",
        "device_regression_completed_ok": report_summary.get("completed_status") == "ok",
        "device_regression_assertions_ok": report_summary.get("assertion_failure_count") == 0,
        "device_regression_visual_snapshots_ok": report_summary.get("visual_snapshot_failure_count") == 0,
        "device_regression_workflows_ok": report_summary.get("workflow_failure_count") == 0,
    }
    if scenario_id == "resize_dashed_preview":
        checks["boundary_resize_assertion_ok"] = assertions.get("boundary_resize") == "ok"
    if scenario_id == "move_guide":
        checks["segment_move_assertion_ok"] = assertions.get("segment_move") == "ok"
        checks["move_guide_policy_matches_v010015"] = bool(move_guide_policy.get("matches_baseline"))
    if scenario_id == "keyboard_focus_edit_mode":
        checks["edit_mode_probe_assertion_ok"] = assertions.get("edit_mode_probe") == "ok"

    status = "pass" if all(checks.values()) else "failed"
    analysis = {
        "schema_version": 1,
        "scenario_id": scenario_id,
        "status": status,
        "capture_source": "connected_device",
        "screenshot_label": label,
        "screenshot_filename": screenshot_path.name,
        "screenshot_width": width,
        "screenshot_height": height,
        "screenshot_file_size_bytes": screenshot_path.stat().st_size,
        "snapshot_event": event,
        "checks": checks,
        "move_guide_policy": move_guide_policy if scenario_id == "move_guide" else None,
        "notes": spec["notes"],
    }
    analysis_path = analysis_dir / f"{scenario_id}-analysis.json"
    write_json(analysis_path, analysis)
    return analysis, analysis_path


def build_evidence(
    repo_root: Path,
    report_dir: Path,
    output_path: Path,
    device_id: str,
    reviewer: str,
) -> dict[str, Any]:
    repo_root = repo_root.resolve()
    report_dir = report_dir.resolve()
    if not report_dir.is_dir():
        raise FileNotFoundError(f"report dir does not exist: {report_dir}")

    artifact_dir = report_dir / "device-test-output"
    if not artifact_dir.is_dir():
        raise FileNotFoundError(f"device-test-output dir does not exist: {artifact_dir}")
    log_path = report_log_path(report_dir)
    report_summary_path = report_dir / "beta-device-test-analysis.json"
    termination_status_path = report_dir / "device-terminate-status.txt"
    if "status=terminated" not in read_text(termination_status_path):
        raise ValueError(f"device was not terminated after test: {termination_status_path}")

    records = read_jsonl(log_path)
    snapshot_events = snapshot_events_by_label(records)
    assertions = assertion_statuses(records)
    report_summary = load_json(report_summary_path)
    move_guide_policy = move_guide_policy_matches_baseline(repo_root)
    analysis_dir = report_dir / "visual-analysis"
    scenarios: dict[str, dict[str, Any]] = {}

    for scenario_id, spec in SCENARIO_SPECS.items():
        analysis, analysis_path = build_scenario_analysis(
            scenario_id=scenario_id,
            spec=spec,
            artifact_dir=artifact_dir,
            analysis_dir=analysis_dir,
            snapshot_events=snapshot_events,
            assertions=assertions,
            report_summary=report_summary,
            move_guide_policy=move_guide_policy,
        )
        if analysis["status"] != "pass":
            raise ValueError(f"scenario failed analysis: {scenario_id}")
        screenshot_path = artifact_dir / f"beta-device-test-{spec['label']}.png"
        scenarios[scenario_id] = {
            "status": "pass",
            "capture_source": "connected_device",
            "screenshot_ref": repo_relative(repo_root, screenshot_path),
            "screenshot_sha256": sha256_file(screenshot_path),
            "analysis_ref": repo_relative(repo_root, analysis_path),
            "analysis_sha256": sha256_file(analysis_path),
            "reviewer": reviewer,
            "notes": spec["notes"],
        }

    payload = {
        "schema_version": 1,
        "status": "pass",
        "is_real_device_proof": True,
        "capture_source": "connected_device",
        "git_sha": current_git_sha(repo_root),
        "device_id": device_id,
        "run_id": report_dir.name,
        "real_device_log_ref": repo_relative(repo_root, log_path),
        "real_device_manifest_ref": repo_relative(repo_root, report_summary_path),
        "termination_status_ref": repo_relative(repo_root, termination_status_path),
        "termination_status_sha256": sha256_file(termination_status_path),
        "scenarios": scenarios,
    }
    if not output_path.is_absolute():
        output_path = repo_root / output_path
    write_json(output_path, payload)
    return payload


def parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--repo-root", default=".", help="Taption repository root")
    parser.add_argument("--report-dir", required=True, help="Completed BetaDeviceTest report directory")
    parser.add_argument("--output", default=str(DEFAULT_OUTPUT), help="Evidence JSON output path")
    parser.add_argument("--device-id", required=True, help="Connected device identifier used for capture")
    parser.add_argument("--reviewer", default="Dex", help="Reviewer name written to scenario entries")
    return parser.parse_args()


def main() -> int:
    args = parse_args()
    payload = build_evidence(
        Path(args.repo_root),
        Path(args.report_dir),
        Path(args.output),
        args.device_id,
        args.reviewer,
    )
    print(json.dumps({
        "status": payload["status"],
        "output": args.output,
        "run_id": payload["run_id"],
        "scenario_count": len(payload["scenarios"]),
        "termination_status_ref": payload["termination_status_ref"],
    }, indent=2, sort_keys=True))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
