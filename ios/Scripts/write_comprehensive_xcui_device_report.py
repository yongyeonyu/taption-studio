#!/usr/bin/env python3
"""Write a concise report for comprehensive simulator and physical-iPad XCUITest proof."""

from __future__ import annotations

import argparse
import json
import subprocess
from pathlib import Path
from typing import Any


def load_json_with_trailing_text(path: Path) -> dict[str, Any] | None:
    if not path.exists():
        return None
    text = path.read_text(encoding="utf-8", errors="replace")
    decoder = json.JSONDecoder()
    try:
        payload, _ = decoder.raw_decode(text.lstrip())
    except json.JSONDecodeError:
        return None
    return payload if isinstance(payload, dict) else None


def xcresult_summary(path: Path) -> dict[str, Any] | None:
    if not path.exists():
        return None
    result = subprocess.run(
        [
            "xcrun",
            "xcresulttool",
            "get",
            "test-results",
            "summary",
            "--path",
            str(path),
        ],
        check=False,
        stdout=subprocess.PIPE,
        stderr=subprocess.DEVNULL,
        text=True,
    )
    if result.returncode != 0:
        return None
    try:
        return json.loads(result.stdout)
    except json.JSONDecodeError:
        return None


def count_files(path: Path, suffixes: tuple[str, ...]) -> int:
    if not path.exists():
        return 0
    return sum(1 for item in path.rglob("*") if item.is_file() and item.suffix.lower() in suffixes)


def first_existing(paths: list[Path]) -> Path | None:
    for path in paths:
        if path.exists():
            return path
    return None


def subrun_payload(report_root: Path, name: str, analysis_names: list[str]) -> dict[str, Any]:
    root = report_root / name
    analysis_path = first_existing([root / analysis_name for analysis_name in analysis_names])
    analysis = load_json_with_trailing_text(analysis_path) if analysis_path else None
    preflight_path = root / "host-automation-mode-preflight-analysis.json"
    preflight = load_json_with_trailing_text(preflight_path) if preflight_path.exists() else None
    xcresult = root / "xcui-device-test.xcresult"
    summary = xcresult_summary(xcresult)
    attachments = root / "xcresult-attachments"
    failures = analysis.get("failures", []) if analysis else []
    preflight_failures = preflight.get("failures", []) if preflight else []
    blocked_before_test_body = bool(
        preflight
        and preflight.get("preflight_status") == "blocked"
        and not analysis
        and not xcresult.exists()
    )
    return {
        "name": name,
        "root": str(root),
        "analysis_path": str(analysis_path) if analysis_path else "",
        "analysis_present": analysis is not None,
        "analysis_failures": failures,
        "analysis": analysis or {},
        "preflight_path": str(preflight_path) if preflight_path.exists() else "",
        "preflight_status": str(preflight.get("preflight_status", "")) if preflight else "",
        "preflight_reason": str(preflight.get("preflight_reason", "")) if preflight else "",
        "preflight_failures": preflight_failures,
        "blocked_before_test_body": blocked_before_test_body,
        "xcresult_path": str(xcresult) if xcresult.exists() else "",
        "xcresult_result": summary.get("result") if summary else None,
        "xcresult_passed_tests": summary.get("passedTests") if summary else None,
        "xcresult_failed_tests": summary.get("failedTests") if summary else None,
        "attachment_dir": str(attachments) if attachments.exists() else "",
        "screenshot_count": count_files(attachments, (".png", ".jpg", ".jpeg")),
        "attachment_text_count": count_files(attachments, (".txt",)),
    }


def status_from_checks(checks: list[bool]) -> str:
    return "passed" if all(checks) else "failed"


def suite_status(rows: list[dict[str, Any]]) -> str:
    statuses = {str(row.get("status") or "") for row in rows}
    if statuses == {"passed"}:
        return "passed"
    if statuses <= {"passed", "manual_required"}:
        return "passed_with_manual_physical_slice_gap"
    return "failed"


def suite_status_label(status: str) -> str:
    if status == "passed":
        return "PASS"
    if status == "passed_with_manual_physical_slice_gap":
        return "PASS_WITH_MANUAL_PHYSICAL_SLICE_GAP"
    return "FAIL"


def compact_metrics(analysis: dict[str, Any], names: list[str]) -> dict[str, Any]:
    return {
        name: analysis.get(name)
        for name in names
        if analysis.get(name) is not None
    }


def markdown_metrics(metrics: dict[str, Any] | None) -> str:
    if not metrics:
        return "-"
    return ", ".join(f"`{key}`={value}" for key, value in metrics.items())


def feature_matrix(subruns: dict[str, dict[str, Any]], include_beta: bool) -> list[dict[str, Any]]:
    touch = subruns["touch_keyboard_lhandle"]
    touch_analysis = touch["analysis"]
    multi = subruns["multitouch_pinch"]
    multi_analysis = multi["analysis"]
    slice_replay = subruns.get("two_finger_slice_replay", {})
    slice_replay_analysis = slice_replay.get("analysis", {})
    beta = subruns.get("beta_basic_features", {})
    beta_analysis = beta.get("analysis", {})

    def any_analysis_count(field: str) -> int:
        return (
            int(touch_analysis.get(field, 0) or 0)
            + int(multi_analysis.get(field, 0) or 0)
            + int(slice_replay_analysis.get(field, 0) or 0)
        )

    def any_analysis_max(field: str) -> float | int | None:
        values = [
            analysis.get(field)
            for analysis in (touch_analysis, multi_analysis, slice_replay_analysis)
        ]
        numeric_values = [
            value
            for value in values
            if isinstance(value, (int, float)) and not isinstance(value, bool)
        ]
        return max(numeric_values) if numeric_values else None

    def any_analysis_map(field: str) -> dict[str, Any]:
        merged: dict[str, Any] = {}
        for analysis in (touch_analysis, multi_analysis, slice_replay_analysis):
            value = analysis.get(field, {})
            if isinstance(value, dict):
                merged.update(value)
        return merged

    def playback_state_metric_totals(field: str, prefix: str) -> dict[str, int]:
        totals = {"playing": 0, "stopped": 0}
        saw_metric = False
        for analysis in (touch_analysis, multi_analysis, slice_replay_analysis):
            value = analysis.get(field, {})
            if not isinstance(value, dict):
                continue
            for key, count in value.items():
                if not isinstance(key, str):
                    continue
                state = key.rsplit("|", maxsplit=1)[-1]
                if state not in totals:
                    continue
                if isinstance(count, bool) or not isinstance(count, (int, float)):
                    continue
                saw_metric = True
                totals[state] += int(count)
        if not saw_metric:
            return {}
        return {f"{prefix}_{state}": count for state, count in totals.items()}

    physical_slice_checks = [
        any_analysis_count("xcui_trackpad_two_finger_slice_mode_count") > 0,
        any_analysis_count("xcui_trackpad_two_finger_slice_visual_count") > 0,
        any_analysis_count("xcui_trackpad_two_finger_slice_requested_count") > 0,
        any_analysis_count("xcui_trackpad_two_finger_slice_drag_summary_count") > 0,
        any_analysis_count("xcui_trackpad_two_finger_slice_model_commit_count") > 0,
    ]
    replay_slice_checks = [
        any_analysis_count("xcui_trackpad_two_finger_slice_replay_mode_count") > 0,
        any_analysis_count("xcui_trackpad_two_finger_slice_replay_visual_count") > 0,
        any_analysis_count("xcui_trackpad_two_finger_slice_replay_requested_count") > 0,
        any_analysis_count("xcui_trackpad_two_finger_slice_replay_drag_summary_count") > 0,
        any_analysis_count("xcui_trackpad_two_finger_slice_replay_model_commit_count") > 0,
        any_analysis_count("xcui_trackpad_two_finger_slice_replay_source_count") > 0,
    ]
    physical_slice_status = status_from_checks(physical_slice_checks)
    if physical_slice_status == "failed" and all(replay_slice_checks):
        physical_slice_status = "manual_required"
    physical_slice_source_fields = (
        {
            "touch_event_source": "ui_touch",
            "touch_surface_event_path": "physical_uikit_callback",
        }
        if physical_slice_status == "passed"
        else {}
    )
    drag_metrics = compact_metrics(
        touch_analysis,
        [
            "touch_drag_summary_record_count",
            "touch_move_to_visual_p95_ms",
        ],
    )
    visual_callback_gap_max = any_analysis_max("touch_visual_callback_gap_max_ms")
    if visual_callback_gap_max is not None:
        drag_metrics["touch_visual_callback_gap_max_ms"] = visual_callback_gap_max
    touch_window_metrics = (
        playback_state_metric_totals(
            "touch_window_counts_by_kind_and_playback_state",
            "touch_window_count",
        )
        | playback_state_metric_totals(
            "touch_window_render_packet_sample_counts_by_kind_and_playback_state",
            "touch_render_packet_sample_count",
        )
        | playback_state_metric_totals(
            "touch_window_retained_render_cache_hit_counts_by_kind_and_playback_state",
            "touch_retained_render_cache_hit_count",
        )
        | playback_state_metric_totals(
            "touch_window_retained_leaf_no_publish_counts_by_kind_and_playback_state",
            "touch_retained_leaf_no_publish_count",
        )
    )

    def has_playback_state(field: str, state: str) -> bool:
        return any(key.endswith(f"|{state}") for key in any_analysis_map(field))

    def has_retained_visual_proof(state: str) -> bool:
        return (
            has_playback_state(
                "touch_window_retained_render_cache_hit_counts_by_kind_and_playback_state",
                state,
            )
            or has_playback_state(
                "touch_window_retained_leaf_no_publish_counts_by_kind_and_playback_state",
                state,
            )
        )

    def has_visual_callback_proof(state: str) -> bool:
        return (
            has_playback_state(
                "touch_window_render_packet_sample_counts_by_kind_and_playback_state",
                state,
            )
            or has_playback_state(
                "touch_window_retained_leaf_no_publish_counts_by_kind_and_playback_state",
                state,
            )
        )

    rows = [
        {
            "feature": "touch",
            "status": status_from_checks([
                touch["xcresult_result"] == "Passed",
                not touch["analysis_failures"],
                touch_analysis.get("touch_latency_record_count", 0) > 0,
            ]),
            "evidence": "touch latency and physical XCUITest screen attachments",
        },
        {
            "feature": "drag",
            "status": status_from_checks([
                touch_analysis.get("touch_drag_summary_record_count", 0) > 0,
                touch_analysis.get("xcui_edit_l_handle_drag_count", 0) > 0,
            ]),
            "evidence": "trackpad drag summary plus edit L-handle drag logs",
            "metrics": drag_metrics,
        },
        {
            "feature": "multi-touch",
            "status": status_from_checks([
                multi["xcresult_result"] == "Passed",
                not multi["analysis_failures"],
                multi_analysis.get("xcui_multitouch_two_or_more_touch_count", 0) > 0,
            ]),
            "evidence": "input_touch_trackpad records with touch_count >= 2",
        },
        {
            "feature": "multi-touch drag/pinch",
            "status": status_from_checks([
                multi_analysis.get("xcui_multitouch_pinch_mode_count", 0) > 0,
                multi_analysis.get("xcui_multitouch_pinch_drag_summary_count", 0) > 0,
                multi_analysis.get("xcui_multitouch_pinch_model_commit_count", 0) > 0,
            ]),
            "evidence": "pinch mode, pinch preview latency, pinch drag summary, model commit",
        },
        {
            "feature": "subtitle boundary handle",
            "status": status_from_checks([
                any_analysis_count("xcui_subtitle_boundary_handle_drag_count") > 0,
                any_analysis_count("xcui_subtitle_boundary_handle_drag_nonzero_translation_count") > 0,
                any_analysis_count("xcui_subtitle_boundary_handle_drag_target_changed_count") > 0,
            ]),
            "evidence": "subtitle boundary handle drag, translation, and target movement logs",
        },
        {
            "feature": "two-finger slice",
            "status": physical_slice_status,
            **physical_slice_source_fields,
            "evidence": (
                "physical trackpad two-finger slice mode, visual, request, drag summary, "
                "and model commit logs; manual_required means replay passed but physical UITouch remains separate"
            ),
        },
        {
            "feature": "two-finger slice replay",
            "status": status_from_checks(replay_slice_checks),
            "evidence": (
                "internal replay trackpad two-finger slice mode, visual, request, "
                "drag summary, model commit, and replay source logs"
            ),
        },
        {
            "feature": "touch windows playback split",
            "status": status_from_checks([
                has_playback_state("touch_window_counts_by_kind_and_playback_state", "playing"),
                has_playback_state("touch_window_counts_by_kind_and_playback_state", "stopped"),
                has_visual_callback_proof("playing"),
                has_visual_callback_proof("stopped"),
                has_retained_visual_proof("playing"),
                has_retained_visual_proof("stopped"),
            ]),
            "evidence": "playing/stopped touch windows with latency and retained-render or retained-leaf visual proof",
            "metrics": touch_window_metrics,
        },
        {
            "feature": "keyboard input",
            "status": status_from_checks([
                touch_analysis.get("xcui_touch_keyboard_text_changed_count", 0) > 0,
                touch_analysis.get("xcui_touch_keyboard_hide_dismiss_count", 0) > 0,
            ]),
            "evidence": "text_changed logs and explicit keyboard-hide dismissal",
        },
        {
            "feature": "UX scenario",
            "status": status_from_checks([
                touch_analysis.get("xcui_touch_keyboard_timeline_trackpad_visible_follow_count", 0) > 0,
                touch_analysis.get("xcui_touch_keyboard_trackpad_text_editing_drag_summary_count", 0) > 0,
                (not include_beta) or not beta.get("analysis_failures", ["missing"]),
            ]),
            "evidence": "timeline edit, next navigation, drag, keyboard retention, optional beta basic_features",
        },
        {
            "feature": "UI screen/frame validation",
            "status": status_from_checks([
                touch.get("screenshot_count", 0) > 0,
                touch.get("attachment_text_count", 0) > 0,
                touch_analysis.get("xcui_edit_l_handle_ready_size_ok_count", 0) > 0,
            ]),
            "evidence": "xcresult screenshots, frame-proof attachments, L-handle 96pt hit-surface",
        },
        {
            "feature": "source/log analyzer gates",
            "status": status_from_checks([
                touch["analysis_present"],
                multi["analysis_present"],
                not touch["analysis_failures"],
                not multi["analysis_failures"],
            ]),
            "evidence": "analyze_device_timeline_log gates for touch, keyboard, L-handle, multi-touch pinch",
        },
    ]
    extended_subruns = [
        (
            "all_simulator_ui_tests",
            "all simulator-compatible TaptionUITests",
            "full TaptionUITests class minus the six staged physical-device tests",
            False,
        ),
        (
            "video_analysis_menu_storage",
            "video analysis and storage XCUITest",
            "staged video-analysis menu, cut/VAD, rerun, and storage-log assertions",
            False,
        ),
        (
            "video_analysis_beta",
            "video analysis internal proof",
            "app-internal KPD-068/069 assertions, clip-analysis fields, and storage audit package",
            True,
        ),
        (
            "downloads_video_picker",
            "iPad Downloads picker XCUITest",
            "real Files picker selection by configured filename prefix",
            False,
        ),
        (
            "stt_small_prewarm",
            "installed Small STT prewarm XCUITest",
            "installed Small model prewarm overlapping a real trackpad drag",
            True,
        ),
    ]
    for subrun_name, feature_name, evidence, requires_analysis in extended_subruns:
        subrun = subruns.get(subrun_name)
        if subrun is None:
            continue
        analysis_checks = [
            (not requires_analysis) or bool(subrun.get("analysis_present")),
            (not requires_analysis) or not subrun.get("analysis_failures", ["missing"]),
        ]
        rows.insert(
            0,
            {
                "feature": feature_name,
                "status": status_from_checks([
                    subrun.get("xcresult_result") == "Passed",
                    int(subrun.get("xcresult_failed_tests") or 0) == 0,
                    *analysis_checks,
                ]),
                "evidence": evidence,
                "metrics": {
                    "passed_tests": int(subrun.get("xcresult_passed_tests") or 0),
                    "failed_tests": int(subrun.get("xcresult_failed_tests") or 0),
                },
            },
        )
    if include_beta:
        rows.append(
            {
                "feature": "app internal basic features",
                "status": status_from_checks([
                    not beta.get("analysis_failures", ["missing"]),
                    bool(beta_analysis),
                ]),
                "evidence": "beta-device basic_features analysis",
            }
        )
    return rows


def markdown_report(run_id: str, subruns: dict[str, dict[str, Any]], rows: list[dict[str, Any]]) -> str:
    status = suite_status(rows)
    lines = [
        f"# Comprehensive XCUITest Validation - {run_id}",
        "",
        "## Result",
        "",
        f"Overall: {suite_status_label(status)}",
        "",
        "## Feature Matrix",
        "",
        "| Feature | Status | Evidence | Metrics |",
        "| --- | --- | --- | --- |",
    ]
    for row in rows:
        lines.append(
            f"| {row['feature']} | {row['status']} | {row['evidence']} | "
            f"{markdown_metrics(row.get('metrics'))} |"
        )
    lines.extend(["", "## Subruns", ""])
    for name, payload in subruns.items():
        lines.extend(
            [
                f"### {name}",
                "",
                f"- xcresult: `{payload['xcresult_path']}`",
                f"- xcresult result: `{payload['xcresult_result']}` passed={payload['xcresult_passed_tests']} failed={payload['xcresult_failed_tests']}",
                f"- analysis: `{payload['analysis_path']}`",
                f"- analysis present: `{payload['analysis_present']}`",
                f"- analysis failures: `{payload['analysis_failures']}`",
                f"- preflight: `{payload['preflight_path']}` status=`{payload['preflight_status']}` reason=`{payload['preflight_reason']}` failures=`{payload['preflight_failures']}`",
                f"- blocked before test body: `{payload['blocked_before_test_body']}`",
                f"- attachments: `{payload['attachment_dir']}` screenshots={payload['screenshot_count']} text={payload['attachment_text_count']}",
                "",
            ]
        )
    lines.extend(
        [
            "## Notes",
            "",
            "- This report combines the full local-fixture simulator class with staged real-iPad XCUITests.",
            "- A passed row means the named evidence was present and the corresponding analyzer gate did not report failures.",
            "- If host Automation Mode blocks before the XCUITest body starts, the report stays failed and points at the preflight JSON instead of treating missing analyzer logs as passing evidence.",
            "",
        ]
    )
    return "\n".join(lines)


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--report-root", type=Path, required=True)
    parser.add_argument("--run-id", required=True)
    parser.add_argument("--include-beta-basic-features", action="store_true")
    parser.add_argument("--include-all-simulator-ui-tests", action="store_true")
    parser.add_argument("--include-video-analysis-xcui", action="store_true")
    parser.add_argument("--include-video-analysis-beta", action="store_true")
    parser.add_argument("--include-downloads-picker-xcui", action="store_true")
    parser.add_argument("--include-stt-small-prewarm-xcui", action="store_true")
    args = parser.parse_args()

    report_root = args.report_root.resolve()
    subruns = {
        "touch_keyboard_lhandle": subrun_payload(
            report_root,
            "touch_keyboard_lhandle",
            ["touch-keyboard-xcui-analysis.json", "touch-keyboard-xcui-analysis-rerun.json"],
        ),
        "multitouch_pinch": subrun_payload(
            report_root,
            "multitouch_pinch",
            ["multitouch-xcui-analysis.json"],
        ),
        "two_finger_slice_replay": subrun_payload(
            report_root,
            "two_finger_slice_replay",
            ["two-finger-slice-xcui-analysis.json"],
        ),
    }
    if args.include_all_simulator_ui_tests:
        subruns["all_simulator_ui_tests"] = subrun_payload(
            report_root,
            "all_simulator_ui_tests",
            [],
        )
    if args.include_video_analysis_xcui:
        subruns["video_analysis_menu_storage"] = subrun_payload(
            report_root,
            "video_analysis_menu_storage",
            ["two-finger-slice-xcui-analysis.json"],
        )
    if args.include_video_analysis_beta:
        subruns["video_analysis_beta"] = subrun_payload(
            report_root,
            "video_analysis_beta",
            ["video-analysis-device-analysis.json"],
        )
    if args.include_downloads_picker_xcui:
        subruns["downloads_video_picker"] = subrun_payload(
            report_root,
            "downloads_video_picker",
            [],
        )
    if args.include_stt_small_prewarm_xcui:
        subruns["stt_small_prewarm"] = subrun_payload(
            report_root,
            "stt_small_prewarm",
            ["beta-device-test-analysis.json", "stt-prewarm-touch-overlap-analysis.json"],
        )
    if args.include_beta_basic_features:
        subruns["beta_basic_features"] = subrun_payload(
            report_root,
            "beta_basic_features",
            ["beta-device-test-analysis.json"],
        )
    rows = feature_matrix(subruns, include_beta=args.include_beta_basic_features)
    status = suite_status(rows)
    payload = {
        "schema_version": 1,
        "run_id": args.run_id,
        "status": status,
        "features": rows,
        "subruns": subruns,
    }
    report_root.mkdir(parents=True, exist_ok=True)
    (report_root / "comprehensive-xcui-device-validation-report.json").write_text(
        json.dumps(payload, indent=2, sort_keys=True) + "\n",
        encoding="utf-8",
    )
    (report_root / "COMPREHENSIVE_XCUI_DEVICE_VALIDATION_REPORT.md").write_text(
        markdown_report(args.run_id, subruns, rows),
        encoding="utf-8",
    )
    print(report_root / "COMPREHENSIVE_XCUI_DEVICE_VALIDATION_REPORT.md")
    return 0 if payload["status"] in {"passed", "passed_with_manual_physical_slice_gap"} else 5


if __name__ == "__main__":
    raise SystemExit(main())
