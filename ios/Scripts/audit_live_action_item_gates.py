#!/usr/bin/env python3
"""Summarize current live ACTION_ITEMS gates from existing local audits."""

from __future__ import annotations

import argparse
import json
from pathlib import Path
import re
import subprocess
import sys
from typing import Any

from audit_app_store_connect_account_probe import analyze as analyze_app_store_account
from audit_future_device_readiness import audit as audit_future_device
from audit_high_tier_ensemble_exposure_gate import analyze as analyze_high_tier
from audit_medium_model_enablement_gate import audit as audit_medium
from audit_whisper_vad_benchmark import audit as audit_whisper_vad
from audit_rnnoise_source_model_acceptance import audit as audit_rnnoise
from audit_whisper_model_storage_surface import analyze as analyze_whisper_storage
from audit_xcui_automation_mode_preflight import classify_status, load_json, read_text


def find_phrase_ignoring_whitespace(text: str, phrase: str) -> int:
    pattern = r"\s+".join(re.escape(part) for part in phrase.split())
    match = re.search(pattern, text)
    return match.start() if match else -1


DEFAULT_ACCOUNT_PROBE = Path("docs/validation_evidence/app_store_connect_account_probe_20260703.json")
DEFAULT_APP_STORE_PACKET = Path("docs/validation_evidence/app_store_text_submission_packet_20260703.json")
DEFAULT_FUTURE_DEVICE_EVIDENCE = Path("docs/validation_evidence/future_device_readiness_20260702.json")
DEFAULT_HIGH_TIER_PROOF = Path("docs/validation_evidence/whisper_ensemble_mode_proof.json")
DEFAULT_MEDIUM_EVIDENCE = Path("docs/speech_stt/model_lifecycle_manifest_checksum_storage_20260702.json")
DEFAULT_NLE_COMPATIBILITY_DESIGN = Path("docs/nle_engine/NLE_PROJECT_COMPATIBILITY_GATE_DESIGN_20260704.md")
DEFAULT_NLE_COMPATIBILITY_REPORT = Path("docs/validation_evidence/nle_project_compatibility_report_20260704.json")
DEFAULT_RNNOISE_EVIDENCE = Path("docs/validation_evidence/rnnoise_source_model_acceptance_20260702.json")
DEFAULT_WHISPER_VAD_BENCHMARK = Path("docs/speech_stt/whisper_vad_benchmark_20260703.json")


LIVE_ORDER = [
    "nle-render-engine-restructure-retained-surfaces",
    "touch-latency-procreate-class-input-pipeline",
    "photos-album-project-reopen-video-restore-regression",
    "project-open-time-to-interactive-and-browser-tap-feedback",
    "ipad-keyboard-spurious-popup-stuck-dismissal",
    "restore-external-keyboard-input-regression",
    "hardware-keyboard-inline-subtitle-edit-mode",
    "manual-vad-menu-and-explicit-speech-region-detection",
    "manual-vad-cut-boundary-detection-ruler-snap-and-stt-alignment",
    "recognition-model-lifecycle-hardening",
    "app-store-closeout",
    "nle-project-compatibility-and-multiclip-editing",
    "ipad-portrait-refinement-and-iphone-support",
    "high-tier-stt1-stt2-vad-ensemble",
    "rnnoise-audio-noise-reduction",
    "commercial-nle-editing-ux-adoption",
]


def action_items_live_order(repo_root: Path) -> list[str]:
    action_items = repo_root / "docs/planning_queue/ACTION_ITEMS.md"
    text = read_text(action_items)
    if not text.strip():
        return []
    order: list[str] = []
    in_order = False
    for line in text.splitlines():
        if line == "- order:":
            in_order = True
            continue
        if in_order and line.startswith("## "):
            break
        if in_order and line.startswith("  ") and "`" in line:
            parts = line.split("`")
            if len(parts) >= 3 and parts[1].strip():
                order.append(parts[1].strip())
    return order


def resolve(repo_root: Path, value: Path | str | None) -> Path | None:
    if value is None:
        return None
    path = Path(value)
    return path if path.is_absolute() else repo_root / path


def load_dict(path: Path | None) -> dict[str, Any]:
    return load_json(path)


def load_first_json_object(path: Path | None) -> dict[str, Any]:
    if path is None:
        return {}
    text = read_text(path)
    if not text.strip():
        return {}
    decoder = json.JSONDecoder()
    try:
        payload, _ = decoder.raw_decode(text.lstrip())
    except json.JSONDecodeError:
        return {}
    return payload if isinstance(payload, dict) else {}


def latest_file(root: Path, pattern: str) -> Path | None:
    candidates = [path for path in root.glob(pattern) if path.is_file()]
    if pattern.startswith("*/"):
        recursive_pattern = pattern[2:]
        candidates.extend(
            path for path in root.rglob(recursive_pattern)
            if path.is_file() and path not in candidates
        )
    if not candidates:
        return None
    return max(candidates, key=lambda path: path.stat().st_mtime)


def latest_touch_keyboard_report_dir(repo_root: Path) -> Path | None:
    analysis = latest_file(
        repo_root / "ios/Reports/BetaDeviceTest",
        "*/touch-keyboard-xcui-analysis.json",
    )
    return analysis.parent if analysis is not None else None


def latest_two_finger_slice_replay_report_dir(repo_root: Path) -> Path | None:
    analysis = latest_file(
        repo_root / "ios/Reports/BetaDeviceTest",
        "*/two-finger-slice-xcui-analysis.json",
    )
    return analysis.parent if analysis is not None else None


def latest_keyboard_focus_incident(repo_root: Path) -> Path | None:
    reports_root = repo_root / "ios/Reports/Automation"
    candidates = [
        path for pattern in ("*keyboard-focus-incident.json", "*/*keyboard-focus-incident.json")
        for path in reports_root.glob(pattern)
        if path.is_file()
    ]
    if not candidates:
        return None
    return max(candidates, key=lambda path: path.stat().st_mtime)


def latest_report_file(report_dir: Path | None, *patterns: str) -> Path | None:
    if report_dir is None:
        return None
    candidates: list[Path] = []
    for pattern in patterns:
        candidates.extend(path for path in report_dir.glob(pattern) if path.is_file())
    if not candidates:
        return None
    return max(candidates, key=lambda path: path.stat().st_mtime)


def two_finger_slice_replay_report_dir(repo_root: Path, report_dir: Path | None) -> Path | None:
    if report_dir is not None:
        direct = report_dir / "two-finger-slice-xcui-analysis.json"
        if direct.is_file():
            return report_dir
        nested = latest_file(report_dir, "*/two-finger-slice-xcui-analysis.json")
        if nested is not None:
            return nested.parent
    return latest_two_finger_slice_replay_report_dir(repo_root)


def comprehensive_report_file(report_dir: Path | None) -> Path | None:
    if report_dir is None:
        return None
    direct = report_dir / "comprehensive-xcui-device-validation-report.json"
    if direct.is_file():
        return direct
    parent = report_dir.parent / "comprehensive-xcui-device-validation-report.json"
    return parent if parent.is_file() else None


def xcui_automation_mode_timeout_status(report_dir: Path | None) -> dict[str, Any]:
    if report_dir is None:
        return {
            "present": False,
            "log_path": "",
            "status_excerpt": "",
        }
    log_path = report_dir / "xcui-device-test.log"
    text = read_text(log_path)
    timed_out = "Timed out while enabling automation mode" in text
    return {
        "present": timed_out,
        "log_path": str(log_path) if log_path.exists() else "",
        "status_excerpt": " ".join(text.split())[:240],
    }


def run_command(command: list[str], timeout_sec: float = 10.0) -> dict[str, Any]:
    try:
        completed = subprocess.run(
            command,
            check=False,
            text=True,
            stdout=subprocess.PIPE,
            stderr=subprocess.STDOUT,
            timeout=timeout_sec,
        )
    except (FileNotFoundError, subprocess.TimeoutExpired) as error:
        return {
            "available": False,
            "returncode": None,
            "output": str(error),
        }
    return {
        "available": True,
        "returncode": completed.returncode,
        "output": completed.stdout,
    }


def host_automation_status(
    repo_root: Path,
    status_log: Path | None,
    report_dir: Path | None,
    use_live_host_status: bool,
    developer_tools_status_log: Path | None = None,
) -> dict[str, Any]:
    candidate = status_log
    if candidate is None and report_dir is not None:
        candidate = report_dir / "host-automation-mode.log"
    if candidate is None:
        candidate = latest_file(repo_root / "ios/Reports/BetaDeviceTest", "*/host-automation-mode.log")
    timeout_report_dir = report_dir
    if timeout_report_dir is None and candidate is not None:
        timeout_report_dir = candidate.parent

    source = "missing"
    text = ""
    if candidate is not None:
        text = read_text(candidate)
        if text.strip():
            source = "log"

    live_result: dict[str, Any] = {}
    developer_tools_result: dict[str, Any] = {}
    developer_tools_text = ""
    if developer_tools_status_log is not None:
        developer_tools_text = read_text(developer_tools_status_log)
    if use_live_host_status:
        live_result = run_command(["/usr/bin/automationmodetool", "status"])
        live_text = str(live_result.get("output") or "")
        if live_text.strip():
            text = live_text
            source = "live"
        developer_tools_result = run_command(["/usr/sbin/DevToolsSecurity", "-status"])
        developer_tools_text = str(developer_tools_result.get("output") or "")

    flags = classify_status(text)
    developer_tools_lower = developer_tools_text.lower()
    developer_tools_enabled = "developer mode is currently enabled" in developer_tools_lower
    developer_tools_disabled = "developer mode is currently disabled" in developer_tools_lower
    on_demand_allowed = (
        flags["automation_mode_disabled"]
        and flags["authentication_bypass_enabled"]
        and not developer_tools_disabled
    )
    on_demand_timeout = xcui_automation_mode_timeout_status(timeout_report_dir)
    return {
        "source": source,
        "status_log": str(candidate) if candidate else "",
        "status_log_exists": bool(candidate and candidate.exists()),
        "automation_mode_enabled": flags["automation_mode_enabled"],
        "automation_mode_disabled": flags["automation_mode_disabled"],
        "authentication_bypass_enabled": flags["authentication_bypass_enabled"],
        "automation_mode_on_demand_allowed": on_demand_allowed,
        "automation_mode_on_demand_timeout": on_demand_timeout["present"],
        "automation_mode_on_demand_timeout_log": on_demand_timeout["log_path"],
        "automation_mode_on_demand_timeout_excerpt": on_demand_timeout["status_excerpt"],
        "developer_tools_security_enabled": developer_tools_enabled,
        "developer_tools_security_disabled": developer_tools_disabled,
        "developer_tools_status_excerpt": " ".join(developer_tools_text.split())[:240],
        "status_excerpt": " ".join(text.split())[:240],
        "live_command": live_result,
        "developer_tools_command": developer_tools_result,
    }


def parse_device_lock_output(output: str) -> tuple[bool | None, bool | None]:
    lower = output.lower()
    if not lower.strip():
        return None, None
    passcode_required = "passcoderequired: true" in lower or "passcode required: true" in lower
    passcode_not_required = "passcoderequired: false" in lower or "passcode required: false" in lower
    unlocked = "unlocked: true" in lower or "locked: false" in lower
    explicitly_locked = "locked: true" in lower
    locked = passcode_required or (explicitly_locked and not unlocked)
    if not locked and (unlocked or passcode_not_required):
        return False, False
    return locked, passcode_required


def device_lock_status(
    device_id: str | None,
    use_live_device_lock: bool,
    lock_state_log: Path | None,
) -> dict[str, Any]:
    if lock_state_log is not None:
        output = read_text(lock_state_log)
        locked, passcode_required = parse_device_lock_output(output)
        return {
            "source": "log",
            "device_id": device_id or "",
            "locked": locked,
            "passcode_required": passcode_required,
            "lock_state_log": str(lock_state_log),
            "output_excerpt": " ".join(output.split())[:300],
        }
    if not device_id or not use_live_device_lock:
        return {
            "source": "not_checked",
            "device_id": device_id or "",
            "locked": None,
            "passcode_required": None,
            "output_excerpt": "",
        }
    command = ["xcrun", "devicectl", "device", "info", "lockState", "--device", device_id]
    result = run_command(command, timeout_sec=15.0)
    output = str(result.get("output") or "")
    locked, passcode_required = parse_device_lock_output(output)
    return {
        "source": "live",
        "device_id": device_id,
        "locked": locked,
        "passcode_required": passcode_required,
        "command_available": result.get("available"),
        "returncode": result.get("returncode"),
        "output_excerpt": " ".join(output.split())[:300],
    }


def touch_keyboard_lhandle_analysis(report_dir: Path | None) -> dict[str, Any]:
    if report_dir is None:
        return {
            "present": False,
            "analysis_path": "",
            "l_handle_physical_proof_passed": False,
            "touch_retained_render_packet_proof_passed": False,
        }
    analysis_path = report_dir / "touch-keyboard-xcui-analysis.json"
    payload = load_first_json_object(analysis_path)
    if not payload:
        return {
            "present": False,
            "analysis_path": str(analysis_path),
            "l_handle_physical_proof_passed": False,
            "touch_retained_render_packet_proof_passed": False,
        }
    failures = payload.get("failures") if isinstance(payload.get("failures"), list) else []
    drag_count = int(payload.get("xcui_edit_l_handle_drag_count") or 0)
    frontmost_count = int(payload.get("xcui_edit_l_handle_drag_frontmost_count") or 0)
    topmost_count = int(payload.get("xcui_edit_l_handle_drag_topmost_ok_count") or 0)
    target_size_count = int(payload.get("xcui_edit_l_handle_drag_touch_target_size_ok_count") or 0)
    ready_size_count = int(payload.get("xcui_edit_l_handle_ready_size_ok_count") or 0)
    nonzero_translation_count = int(payload.get("xcui_edit_l_handle_drag_nonzero_translation_count") or 0)
    retained_packet_sample_count = int(payload.get("touch_drag_render_packet_sample_count") or 0)
    retained_cache_hit_count = int(payload.get("touch_drag_retained_render_cache_hit_count") or 0)
    return {
        "present": True,
        "analysis_path": str(analysis_path),
        "failures": failures,
        "touch_latency_p95_ms": payload.get("touch_latency_p95_ms"),
        "touch_move_to_visual_p95_ms": payload.get("touch_move_to_visual_p95_ms"),
        "l_handle_counts": {
            "drag": drag_count,
            "frontmost": frontmost_count,
            "topmost_ok": topmost_count,
            "touch_target_size_ok": target_size_count,
            "ready_size_ok": ready_size_count,
            "nonzero_translation": nonzero_translation_count,
        },
        "retained_render_counts": {
            "packet_sample": retained_packet_sample_count,
            "cache_hit": retained_cache_hit_count,
        },
        "l_handle_physical_proof_passed": (
            not failures
            and drag_count > 0
            and frontmost_count == drag_count
            and topmost_count == drag_count
            and target_size_count == drag_count
            and ready_size_count > 0
            and nonzero_translation_count > 0
        ),
        "touch_retained_render_packet_proof_passed": (
            not failures
            and retained_packet_sample_count > 0
            and retained_cache_hit_count > 0
        ),
    }


def comprehensive_touch_report_analysis(path: Path | None) -> dict[str, Any]:
    if path is None:
        return {
            "present": False,
            "report_path": "",
            "status": "",
            "touch_proof_passed": False,
            "manual_physical_slice_gap": False,
        }
    payload = load_dict(path)
    if not payload:
        return {
            "present": False,
            "report_path": str(path),
            "status": "",
            "touch_proof_passed": False,
            "manual_physical_slice_gap": False,
        }

    rows = payload.get("features")
    row_statuses: dict[str, str] = {}
    row_fields: dict[str, dict[str, Any]] = {}
    if isinstance(rows, list):
        for row in rows:
            if not isinstance(row, dict):
                continue
            feature = str(row.get("feature") or "")
            if feature:
                row_statuses[feature] = str(row.get("status") or "")
                row_fields[feature] = row

    required_passed_rows = [
        "touch",
        "drag",
        "multi-touch",
        "multi-touch drag/pinch",
        "subtitle boundary handle",
        "two-finger slice replay",
        "touch windows playback split",
        "keyboard input",
        "UX scenario",
        "UI screen/frame validation",
        "source/log analyzer gates",
    ]
    missing_or_failed_rows = [
        row for row in required_passed_rows
        if row_statuses.get(row) != "passed"
    ]
    physical_slice_status = row_statuses.get("two-finger slice", "")
    physical_slice_row = row_fields.get("two-finger slice", {})
    physical_slice_touch_event_source = str(
        physical_slice_row.get("touch_event_source")
        or physical_slice_row.get("event_source")
        or ""
    )
    physical_slice_source_verified = physical_slice_touch_event_source == "ui_touch"
    manual_gap = (
        payload.get("status") == "passed_with_manual_physical_slice_gap"
        and physical_slice_status == "manual_required"
        and not missing_or_failed_rows
    )
    touch_proof_passed = (
        payload.get("status") == "passed"
        and physical_slice_status == "passed"
        and physical_slice_source_verified
        and not missing_or_failed_rows
    )
    return {
        "present": True,
        "report_path": str(path),
        "status": str(payload.get("status") or ""),
        "row_statuses": row_statuses,
        "missing_or_failed_rows": missing_or_failed_rows,
        "physical_two_finger_slice_status": physical_slice_status,
        "physical_two_finger_slice_touch_event_source": physical_slice_touch_event_source,
        "physical_two_finger_slice_source_verified": physical_slice_source_verified,
        "touch_proof_passed": touch_proof_passed,
        "manual_physical_slice_gap": manual_gap,
    }


def trackpad_two_finger_slice_replay_analysis(report_dir: Path | None) -> dict[str, Any]:
    if report_dir is None:
        return {
            "present": False,
            "analysis_path": "",
            "replay_proof_passed": False,
        }
    analysis_path = report_dir / "two-finger-slice-xcui-analysis.json"
    payload = load_first_json_object(analysis_path)
    if not payload:
        return {
            "present": False,
            "analysis_path": str(analysis_path),
            "replay_proof_passed": False,
        }
    failures = payload.get("failures") if isinstance(payload.get("failures"), list) else []
    source_count = int(payload.get("xcui_trackpad_two_finger_slice_replay_source_count") or 0)
    mode_count = int(payload.get("xcui_trackpad_two_finger_slice_replay_mode_count") or 0)
    visual_count = int(payload.get("xcui_trackpad_two_finger_slice_replay_visual_count") or 0)
    requested_count = int(payload.get("xcui_trackpad_two_finger_slice_replay_requested_count") or 0)
    drag_summary_count = int(payload.get("xcui_trackpad_two_finger_slice_replay_drag_summary_count") or 0)
    model_commit_count = int(payload.get("xcui_trackpad_two_finger_slice_replay_model_commit_count") or 0)
    physical_model_commit_count = int(payload.get("xcui_trackpad_two_finger_slice_model_commit_count") or 0)
    return {
        "present": True,
        "analysis_path": str(analysis_path),
        "failures": failures,
        "replay_counts": {
            "source": source_count,
            "mode": mode_count,
            "visual": visual_count,
            "requested": requested_count,
            "drag_summary": drag_summary_count,
            "model_commit": model_commit_count,
        },
        "physical_counts": {
            "model_commit": physical_model_commit_count,
        },
        "replay_proof_passed": (
            not failures
            and source_count > 0
            and mode_count > 0
            and visual_count > 0
            and requested_count > 0
            and drag_summary_count > 0
            and model_commit_count > 0
            and physical_model_commit_count == 0
        ),
    }


def xcui_item(
    item_id: str,
    host_status: dict[str, Any],
    lock_status: dict[str, Any],
    *,
    proof_requirement: str,
    touch_analysis: dict[str, Any] | None = None,
    slice_replay_analysis: dict[str, Any] | None = None,
    comprehensive_touch_analysis: dict[str, Any] | None = None,
) -> dict[str, Any]:
    touch_analysis = touch_analysis or {}
    slice_replay_analysis = slice_replay_analysis or {}
    comprehensive_touch_analysis = comprehensive_touch_analysis or {}
    if (
        item_id == "touch-latency-procreate-class-input-pipeline"
        and comprehensive_touch_analysis.get("touch_proof_passed") is True
    ):
        return {
            "id": item_id,
            "status": "accepted",
            "accepted": True,
            "safely_blocked": False,
            "blocked_reasons": [],
            "next_unblock_actions": [],
            "proof_requirement": proof_requirement,
            "facts": {
                "host_automation": host_status,
                "device_lock": lock_status,
                "touch_keyboard_lhandle_analysis": touch_analysis,
                "trackpad_two_finger_slice_replay_analysis": slice_replay_analysis,
                "comprehensive_xcui_touch_report": comprehensive_touch_analysis,
            },
            "proof_boundary": [
                "This is connected-iPad comprehensive XCUITest evidence for touch, drag, multitouch, boundary handles, playback split, keyboard, and physical two-finger slice.",
                "Internal replay evidence is reported separately and is not needed to replace physical UITouch proof.",
            ],
        }
    if (
        item_id == "touch-latency-procreate-class-input-pipeline"
        and comprehensive_touch_analysis.get("manual_physical_slice_gap") is True
    ):
        return {
            "id": item_id,
            "status": "blocked",
            "accepted": False,
            "safely_blocked": True,
            "blocked_reasons": ["physical_two_finger_slice_manual_uitouch_proof_missing"],
            "next_unblock_actions": [
                "Capture real physical two-finger slice UITouch evidence with current-session mode, visual, request, drag-summary, and model-commit logs; keep internal replay evidence separate."
            ],
            "proof_requirement": proof_requirement,
            "facts": {
                "host_automation": host_status,
                "device_lock": lock_status,
                "touch_keyboard_lhandle_analysis": touch_analysis,
                "trackpad_two_finger_slice_replay_analysis": slice_replay_analysis,
                "comprehensive_xcui_touch_report": comprehensive_touch_analysis,
            },
            "proof_boundary": [
                "Connected-iPad comprehensive XCUITest executable rows passed for touch, drag, multitouch, boundary handle, playback split, keyboard, screenshots/frame proof, and source/log analyzer gates.",
                "The physical two-finger slice row remains manual_required and is not counted from internal replay evidence.",
            ],
        }
    if item_id == "video-player-l-handle-topmost-touch-target" and touch_analysis.get("l_handle_physical_proof_passed") is True:
        return {
            "id": item_id,
            "status": "accepted",
            "accepted": True,
            "safely_blocked": False,
            "blocked_reasons": [],
            "next_unblock_actions": [],
            "proof_requirement": proof_requirement,
            "facts": {
                "host_automation": host_status,
                "device_lock": lock_status,
                "touch_keyboard_lhandle_analysis": touch_analysis,
                "trackpad_two_finger_slice_replay_analysis": slice_replay_analysis,
                "comprehensive_xcui_touch_report": comprehensive_touch_analysis,
            },
            "proof_boundary": [
                "This is connected-iPad XCUITest body evidence for the L-handle item.",
                "It does not complete the broader multitouch, playback, or boundary-handle touch-latency gates.",
            ],
        }

    on_demand_timeout = host_status.get("automation_mode_on_demand_timeout") is True
    automation_ready = (
        host_status["automation_mode_enabled"] is True
        or (
            host_status.get("automation_mode_on_demand_allowed") is True
            and not on_demand_timeout
        )
    )
    developer_tools_blocked = host_status.get("developer_tools_security_disabled") is True
    automation_ready = automation_ready and not developer_tools_blocked
    device_ready = lock_status["locked"] is False
    preflight_checked = host_status["source"] != "missing" or lock_status["source"] != "not_checked"
    blocked = preflight_checked and (not automation_ready or not device_ready)
    ready = automation_ready and device_ready
    if ready:
        status = "ready_for_device_proof"
    elif blocked:
        status = "blocked"
    else:
        status = "needs_preflight"

    blocked_reasons: list[str] = []
    if developer_tools_blocked:
        blocked_reasons.append("host_developer_tools_security_disabled")
    elif on_demand_timeout:
        blocked_reasons.append("host_automation_mode_on_demand_timeout")
    elif host_status.get("automation_mode_on_demand_allowed") is True:
        pass
    elif host_status["automation_mode_disabled"]:
        blocked_reasons.append("host_automation_mode_disabled")
    elif not automation_ready:
        blocked_reasons.append("host_automation_mode_not_proved_enabled")
    if lock_status["locked"] is True:
        blocked_reasons.append("connected_device_locked")
    elif lock_status["locked"] is None:
        blocked_reasons.append("connected_device_lock_state_not_checked")
    touch_physical_slice_missing = (
        item_id == "touch-latency-procreate-class-input-pipeline"
        and comprehensive_touch_analysis.get("touch_proof_passed") is not True
    )
    if blocked and touch_physical_slice_missing:
        blocked_reasons.append("physical_two_finger_slice_manual_uitouch_proof_missing")
    next_unblock_actions: list[str] = []
    if developer_tools_blocked:
        next_unblock_actions.append(
            "Run `ios/Scripts/enable_xcui_host_automation.sh` in Terminal, authenticate, then rerun the XCUITest proof."
        )
    elif on_demand_timeout:
        next_unblock_actions.append(
            "Enable host Automation Mode explicitly with administrator authentication or restart macOS, then verify `/usr/bin/automationmodetool status` reports enabled before rerunning XCUITest."
        )
    elif host_status.get("automation_mode_on_demand_allowed") is True and not host_status["automation_mode_enabled"]:
        next_unblock_actions.append(
            "Run the XCUITest proof now; xcodebuild should enable host Automation Mode on demand because authentication bypass is configured."
        )
    elif not automation_ready:
        next_unblock_actions.append("Enable host Automation Mode and verify `/usr/bin/automationmodetool status` reports enabled.")
    if lock_status["locked"] is True:
        next_unblock_actions.append("Unlock the connected iPad and keep it awake before starting the XCUITest proof.")
    elif lock_status["locked"] is None:
        next_unblock_actions.append("Run `xcrun devicectl device info lockState --device <UDID>` and attach the output.")
    if touch_physical_slice_missing:
        next_unblock_actions.append(
            "Capture real physical two-finger slice UITouch evidence with current-session mode, visual, request, drag-summary, and model-commit logs; keep internal replay evidence separate."
        )
    if ready:
        next_unblock_actions.append(f"Run the required device proof: {proof_requirement}.")
    proof_boundary = [
        "This is preflight evidence only.",
        "It does not prove touch latency, L-handle behavior, playback, or edit-mode UI correctness.",
    ]
    if (
        item_id == "touch-latency-procreate-class-input-pipeline"
        and touch_analysis.get("touch_retained_render_packet_proof_passed") is True
    ):
        proof_boundary = [
            "This includes connected-iPad keyboard/high-zoom retained-render touch proof.",
            "It does not complete the remaining multitouch, boundary/slice handle, or playback-running/stopped touch gates.",
        ]
    if (
        item_id == "touch-latency-procreate-class-input-pipeline"
        and slice_replay_analysis.get("replay_proof_passed") is True
    ):
        proof_boundary.append(
            "This also includes an explicitly labeled internal replay proof for two-finger slice; it is not counted as physical UITouch evidence."
        )

    return {
        "id": item_id,
        "status": status,
        "accepted": False,
        "safely_blocked": blocked,
        "blocked_reasons": blocked_reasons,
        "next_unblock_actions": next_unblock_actions,
        "proof_requirement": proof_requirement,
        "facts": {
            "host_automation": host_status,
            "device_lock": lock_status,
            "touch_keyboard_lhandle_analysis": touch_analysis,
            "trackpad_two_finger_slice_replay_analysis": slice_replay_analysis,
            "comprehensive_xcui_touch_report": comprehensive_touch_analysis,
        },
        "proof_boundary": proof_boundary,
    }


def static_blocked_item(
    item_id: str,
    *,
    blocked_reasons: list[str],
    next_unblock_actions: list[str],
    proof_boundary: list[str] | None = None,
    facts: dict[str, Any] | None = None,
) -> dict[str, Any]:
    return {
        "id": item_id,
        "status": "blocked",
        "accepted": False,
        "safely_blocked": True,
        "blocked_reasons": blocked_reasons,
        "next_unblock_actions": next_unblock_actions,
        "facts": facts or {},
        "proof_boundary": proof_boundary or [],
    }


def nle_screenshot_capture_facts(repo_root: Path) -> dict[str, Any]:
    path = repo_root / "docs/validation_evidence/nle_screenshot_diff_capture_20260706.json"
    payload = load_dict(path)
    present = bool(path.is_file() and payload)
    compare_report = payload.get("compare_report") if present else None
    harness_report = payload.get("harness_report") if present else None
    capture = payload.get("capture") if present else None
    accepted = (
        present
        and payload.get("status") == "pass"
        and isinstance(compare_report, dict)
        and compare_report.get("status") == "pass"
        and compare_report.get("diff_pixel_count") == 0
        and isinstance(harness_report, dict)
        and harness_report.get("status") == "pass"
        and harness_report.get("different_pixel_count") == 0
    )
    return {
        "accepted": accepted,
        "present": present,
        "path": str(path),
        "scenario": capture.get("scenario") if isinstance(capture, dict) else None,
        "snapshot_delay_seconds": capture.get("snapshot_delay_seconds") if isinstance(capture, dict) else None,
        "compare_status": compare_report.get("status") if isinstance(compare_report, dict) else None,
        "compare_diff_pixel_count": compare_report.get("diff_pixel_count") if isinstance(compare_report, dict) else None,
        "compare_diff_ratio": compare_report.get("diff_ratio") if isinstance(compare_report, dict) else None,
        "harness_status": harness_report.get("status") if isinstance(harness_report, dict) else None,
        "harness_different_pixel_count": harness_report.get("different_pixel_count") if isinstance(harness_report, dict) else None,
    }


def timeline_drag_preview_payload_guard_facts(repo_root: Path) -> dict[str, Any]:
    path = repo_root / "docs/validation_evidence/timeline_drag_preview_payload_guard_20260706.json"
    payload = load_dict(path)
    present = bool(path.is_file() and payload)
    verification = payload.get("verification") if present else None
    focused_swift_test = verification.get("focused_swift_test") if isinstance(verification, dict) else None
    analyzer_tests = verification.get("analyzer_tests") if isinstance(verification, dict) else None
    accepted = (
        present
        and payload.get("status") == "pass"
        and isinstance(focused_swift_test, dict)
        and focused_swift_test.get("result") == "pass"
        and isinstance(analyzer_tests, dict)
        and analyzer_tests.get("result") == "pass"
    )
    return {
        "accepted": accepted,
        "present": present,
        "path": str(path),
        "focused_swift_test_result": focused_swift_test.get("result") if isinstance(focused_swift_test, dict) else None,
        "analyzer_tests_result": analyzer_tests.get("result") if isinstance(analyzer_tests, dict) else None,
        "event_schema_changed": payload.get("implementation", {}).get("event_schema_changed") if present else None,
        "lazy_payload_builder": payload.get("implementation", {}).get("lazy_payload_builder") if present else None,
    }


def launch_resolved_flag_freeze_facts(repo_root: Path) -> dict[str, Any]:
    path = repo_root / "docs/validation_evidence/launch_resolved_flag_freeze_20260706.json"
    payload = load_dict(path)
    present = bool(path.is_file() and payload)
    verification = payload.get("verification") if present else None
    focused_swift_tests = verification.get("focused_swift_tests") if isinstance(verification, dict) else None
    focused_tests_pass = (
        isinstance(focused_swift_tests, list)
        and bool(focused_swift_tests)
        and all(isinstance(test, dict) and test.get("result") == "pass" for test in focused_swift_tests)
    )
    analyzer_tests = verification.get("analyzer_tests") if isinstance(verification, dict) else None
    generic_ios_build = verification.get("generic_ios_build") if isinstance(verification, dict) else None
    implementation = payload.get("implementation") if present else None
    accepted = (
        present
        and payload.get("status") == "pass"
        and focused_tests_pass
        and isinstance(analyzer_tests, dict)
        and analyzer_tests.get("result") == "pass"
        and isinstance(generic_ios_build, dict)
        and generic_ios_build.get("result") == "pass"
        and isinstance(implementation, dict)
        and implementation.get("setenv_false_confidence_removed") is True
        and implementation.get("waveform_column_mode_injected_for_tests") is True
    )
    return {
        "accepted": accepted,
        "present": present,
        "path": str(path),
        "focused_swift_tests_pass": focused_tests_pass,
        "analyzer_tests_result": analyzer_tests.get("result") if isinstance(analyzer_tests, dict) else None,
        "generic_ios_build_result": generic_ios_build.get("result") if isinstance(generic_ios_build, dict) else None,
        "setenv_false_confidence_removed": (
            implementation.get("setenv_false_confidence_removed") if isinstance(implementation, dict) else None
        ),
    }


def nle_cache_lane_freeze_facts(repo_root: Path) -> dict[str, Any]:
    path = repo_root / "docs/validation_evidence/nle_cache_lane_freeze_20260706.json"
    payload = load_dict(path)
    present = bool(path.is_file() and payload)
    gates = payload.get("gates") if present else None
    facts = payload.get("facts") if present else None
    findings = payload.get("findings") if present else None
    accepted = (
        present
        and payload.get("status") == "pass"
        and isinstance(gates, dict)
        and gates.get("timeline_visual_source_cache_lane_frozen") is True
        and gates.get("timeline_visual_cache_tests_frozen") is True
        and gates.get("product_source_caches_scanned_but_excluded_from_freeze") is True
        and gates.get("deletion_only_changes_allowed") is True
        and isinstance(findings, list)
        and not findings
    )
    return {
        "accepted": accepted,
        "present": present,
        "path": str(path),
        "status": payload.get("status") if present else None,
        "finding_count": len(findings) if isinstance(findings, list) else None,
        "baseline_source_owner_key_count": (
            facts.get("baseline_source_owner_key_count") if isinstance(facts, dict) else None
        ),
        "current_timeline_visual_source_owner_key_count": (
            facts.get("current_timeline_visual_source_owner_key_count") if isinstance(facts, dict) else None
        ),
        "product_source_cache_owner_count": (
            facts.get("product_source_cache_owner_count") if isinstance(facts, dict) else None
        ),
    }


def nle_render_engine_restructure_item(repo_root: Path) -> dict[str, Any]:
    screenshot_capture = nle_screenshot_capture_facts(repo_root)
    drag_preview_guard = timeline_drag_preview_payload_guard_facts(repo_root)
    launch_flag_freeze = launch_resolved_flag_freeze_facts(repo_root)
    cache_lane_freeze = nle_cache_lane_freeze_facts(repo_root)
    remaining_slice0 = []
    if not launch_flag_freeze["accepted"]:
        remaining_slice0.append("launch-resolved flag freeze")
    if not cache_lane_freeze["accepted"]:
        remaining_slice0.append("C1xx cache-lane freeze")
    if not screenshot_capture["accepted"]:
        remaining_slice0.append("actual simulator screenshot capture")
    if not drag_preview_guard["accepted"]:
        remaining_slice0.append("timeline_drag_preview_updated payload/sink guard")
    blocked_reasons = [
        "slice1_connected_ipad_go_no_go_proof_missing",
        "retained_surface_migration_not_implemented",
    ]
    next_unblock_actions = [
        "Run the slice-1 connected-iPad go/no-go proof for single render clock plus retained playhead layer at zoom > 1.",
        "Keep legacy SwiftUI/cached surfaces until each retained-surface slice has two consecutive connected-device passes.",
    ]
    if remaining_slice0:
        blocked_reasons.insert(0, "slice0_remaining_local_gates_missing")
        next_unblock_actions.insert(
            0,
            f"Finish remaining slice-0 gates: {', '.join(remaining_slice0)}.",
        )
    return static_blocked_item(
        "nle-render-engine-restructure-retained-surfaces",
        blocked_reasons=blocked_reasons,
        next_unblock_actions=next_unblock_actions,
        proof_boundary=[
            "This item is an owner-approved render-architecture program, not a completed performance proof.",
            "Blocked is expected until the retained-surface migration and slice-1 device go/no-go proof exist.",
            "Simulator screenshot parity is visual fixture proof only and does not replace connected-iPad behavior proof.",
        ],
        facts={
            "target_architecture": "single_render_clock_snapshot_retained_surfaces",
            "initial_backend": "CoreAnimation retained CALayers",
            "metal_phase": "deferred_until_calayer_budget_miss",
            "requires_connected_ipad_go_no_go": True,
            "simulator_screenshot_capture": screenshot_capture,
            "timeline_drag_preview_payload_guard": drag_preview_guard,
            "launch_resolved_flag_freeze": launch_flag_freeze,
            "nle_cache_lane_freeze": cache_lane_freeze,
        },
    )


def keyboard_focus_incident_facts(path: Path | None) -> dict[str, Any]:
    payload = load_dict(path)
    present = bool(path and path.is_file() and payload)
    return {
        "present": present,
        "path": str(path) if path else "",
        "stuck_candidate": payload.get("stuck_candidate") if present else None,
        "record_count": payload.get("record_count") if present else None,
        "keyboard_record_count": payload.get("keyboard_record_count") if present else None,
        "keyboard_visible_record_count": payload.get("keyboard_visible_record_count") if present else None,
        "keyboard_height_max": payload.get("keyboard_height_max") if present else None,
        "keyboard_retention_active_record_count": payload.get("keyboard_retention_active_record_count") if present else None,
        "keyboard_hide_prevented_count": payload.get("keyboard_hide_prevented_count") if present else None,
        "text_focus_event_count": payload.get("text_focus_event_count") if present else None,
        "final_keyboard_visible": payload.get("final_keyboard_visible") if present else None,
    }


def keyboard_spurious_popup_item(keyboard_incident: dict[str, Any]) -> dict[str, Any]:
    return static_blocked_item(
        "ipad-keyboard-spurious-popup-stuck-dismissal",
        blocked_reasons=[
            "affected_owner_session_taption_log_missing",
            "connected_ipad_stuck_keyboard_regression_proof_missing",
        ],
        next_unblock_actions=[
            "Collect the affected iPad TaptionLogs payload or app-container automation log from the owner session.",
            "Extract the keyboard focus incident around keyboard_visible, keyboard_height, keyboard_retention_active, pending explicit hide, first responder, and text_focus phases.",
            "Run connected-iPad proof that outside tap, explicit keyboard hide, timeline/clip selection, popup presentation, and playback/navigation do not reopen or pin the software keyboard.",
        ],
        proof_boundary=[
            "Focused keyboard cleanup tests and install proof do not replace the missing owner-session stuck-keyboard log.",
        ],
        facts={
            "latest_keyboard_focus_incident": keyboard_incident,
        },
    )


def restore_external_keyboard_input_regression_item(repo_root: Path) -> dict[str, Any]:
    source_paths = {
        "global_shortcut": repo_root / "ios/Taption/UI/Release/GlobalKeyboardShortcutView.swift",
        "keyboard_retention": repo_root / "ios/Taption/UI/Release/KeyboardRetentionResponderView.swift",
        "text_navigation": repo_root / "ios/Taption/UX/Release/EditorTextInputNavigationController.swift",
        "text_input": repo_root / "ios/Taption/UI/Release/SubtitleMultilineTextInputView.swift",
        "editor_canvas": repo_root / "ios/Taption/UI/Release/EditorCanvasView.swift",
        "subtitle_edit_mode": repo_root / "ios/Taption/UI/Release/EditMode/EditorCanvasView+SubtitleSegmentEditMode.swift",
        "keyboard_canvas": repo_root / "ios/Taption/UI/Release/EditorCanvasView+Keyboard.swift",
    }
    source_presence = {name: path.is_file() for name, path in source_paths.items()}
    action_item_present = "restore-external-keyboard-input-regression" in action_items_live_order(repo_root)
    global_shortcut_source = read_text(source_paths["global_shortcut"])
    responder_tests_path = repo_root / "ios/TaptionTests/UI/GlobalKeyboardShortcutResponderTests.swift"
    responder_tests_source = read_text(responder_tests_path)
    route_seam_present = all(
        marker in global_shortcut_source
        for marker in [
            "GlobalKeyboardShortcutRouteInput",
            "GlobalKeyboardShortcutRoutePhase",
            "dispatchShortcutRouteForTesting",
        ]
    )
    route_dispatch_tests_present = (
        responder_tests_path.is_file()
        and "dispatchShortcutRouteForTesting" in responder_tests_source
        and "GlobalKeyboardShortcutRouteInput" in responder_tests_source
    )
    safely_blocked = action_item_present and all(source_presence.values())
    blocked_reasons = [
        "external_keyboard_current_session_repro_log_missing",
        "connected_ipad_external_keyboard_route_proof_missing",
    ]
    if not (route_seam_present and route_dispatch_tests_present):
        blocked_reasons.insert(1, "external_keyboard_route_restore_not_implemented")
    return {
        "id": "restore-external-keyboard-input-regression",
        "status": "blocked" if safely_blocked else "fail",
        "accepted": False,
        "safely_blocked": safely_blocked,
        "blocked_reasons": blocked_reasons,
        "next_unblock_actions": [
            "Reproduce the vanished external-keyboard routes on connected iPad with a real keyboard and collect current-session logs before patching.",
            (
                "Run route-by-route connected-iPad proof with the current responder route seam."
                if route_seam_present
                else "Restore segment/timeline shortcut routing and editor text-mode keyboard routing without breaking first-responder ownership."
            ),
            "Add host/integration-level regression coverage for overlay mounting and first-responder acquisition.",
            "Capture connected-iPad proof for every external-keyboard route in both segment/timeline and text-edit modes.",
        ],
        "proof_boundary": [
            "This is a regression-restoration item for previously shipped external keyboard input.",
            "It must land before the new hardware-keyboard no-layout-lift UX so first-responder behavior is not accidentally suppressed.",
        ],
        "facts": {
            "owner_report_present": action_item_present,
            "source_presence": source_presence,
            "route_seam_present": route_seam_present,
            "route_dispatch_tests_present": route_dispatch_tests_present,
            "requires_real_external_keyboard_device_proof": True,
        },
    }


def hardware_keyboard_inline_subtitle_edit_mode_item(repo_root: Path) -> dict[str, Any]:
    source_paths = {
        "keyboard_canvas": repo_root / "ios/Taption/UI/Release/EditorCanvasView+Keyboard.swift",
        "subtitle_edit_mode": repo_root / "ios/Taption/UI/Release/EditMode/EditorCanvasView+SubtitleSegmentEditMode.swift",
        "text_input": repo_root / "ios/Taption/UI/Release/SubtitleMultilineTextInputView.swift",
        "edit_mode_coordinator": repo_root / "ios/Taption/UX/Release/SubtitleEditModeCoordinator.swift",
        "keyboard_navigation_policy": repo_root / "ios/Taption/UX/Release/KeyboardNavigationOverlayPolicy.swift",
        "orientation_policy": repo_root / "ios/Taption/Core/Common/Utilities/TaptionOrientationPolicy.swift",
    }
    source_presence = {name: path.is_file() for name, path in source_paths.items()}
    action_item_present = "hardware-keyboard-inline-subtitle-edit-mode" in action_items_live_order(repo_root)
    keyboard_policy_source = read_text(source_paths["keyboard_navigation_policy"])
    editor_canvas_source = read_text(repo_root / "ios/Taption/UI/Release/EditorCanvasView.swift")
    keyboard_canvas_source = read_text(source_paths["keyboard_canvas"])
    keyboard_focus_script = repo_root / "ios/Scripts/extract_keyboard_focus_incident.py"
    keyboard_focus_gate = repo_root / "ios/Scripts/run_keyboard_focus_proof_gate.sh"
    keyboard_focus_source = read_text(keyboard_focus_script)
    hardware_policy_present = (
        "isHardwareKeyboardActive" in keyboard_policy_source
        and "isHardwareKeyboardActive" in editor_canvas_source
        and "GCKeyboard.coalesced" in editor_canvas_source
        and "GCKeyboard.coalesced" in keyboard_canvas_source
        and "hardware_keyboard_present" in editor_canvas_source
    )
    hardware_focus_matrix_gate_present = (
        keyboard_focus_script.is_file()
        and keyboard_focus_gate.is_file()
        and "hardware_keyboard_inline_no_software_lift" in keyboard_focus_source
        and "--require-keyboard-focus-matrix" in read_text(keyboard_focus_gate)
    )
    safely_blocked = action_item_present and all(source_presence.values())
    blocked_reasons = []
    if not hardware_policy_present:
        blocked_reasons.append("hardware_keyboard_soft_keyboard_suppression_not_implemented")
    if not hardware_focus_matrix_gate_present:
        blocked_reasons.append("hardware_keyboard_avoidance_lift_gate_missing")
    blocked_reasons.extend(
        [
            "connected_ipad_external_keyboard_proof_missing",
            "connected_ipad_no_hardware_keyboard_control_proof_missing",
        ]
    )
    return {
        "id": "hardware-keyboard-inline-subtitle-edit-mode",
        "status": "blocked" if safely_blocked else "fail",
        "accepted": False,
        "safely_blocked": safely_blocked,
        "blocked_reasons": blocked_reasons,
        "next_unblock_actions": [
            (
                "Run the hardware-keyboard matrix proof against current app-container logs."
                if hardware_policy_present
                else "Add a hardware-keyboard-aware subtitle edit path that keeps first responder/cursor input but suppresses software-keyboard layout lift."
            ),
            (
                "Capture a no-hardware-keyboard control run to prove existing software-keyboard behavior is preserved."
                if hardware_focus_matrix_gate_present
                else "Gate simulated keyboard-height preservation and keyboard avoidance so external-keyboard editing does not raise the timeline canvas."
            ),
            "Capture connected-iPad proof with a real external keyboard, plus a no-hardware-keyboard control run that preserves current software-keyboard behavior.",
        ],
        "proof_boundary": [
            "This is a hardware-keyboard editing UX item, not the stuck software-keyboard dismissal bug.",
            "Implementation must keep first responder active for cursor/text input while suppressing only software-keyboard presentation and layout lift.",
        ],
        "facts": {
            "owner_report_present": action_item_present,
            "source_presence": source_presence,
            "hardware_policy_present": hardware_policy_present,
            "hardware_focus_matrix_gate_present": hardware_focus_matrix_gate_present,
            "requires_real_external_keyboard_device_proof": True,
        },
    }


def project_open_time_to_interactive_item(repo_root: Path) -> dict[str, Any]:
    source_paths = {
        "project_imports": repo_root / "ios/Taption/UI/Release/ContentViewModel+ProjectImports.swift",
        "editable_track_loader": repo_root / "ios/Taption/Core/Common/Project/AISSProjectEditableTrackLoader.swift",
        "project_reader": repo_root / "ios/Taption/Core/Common/Project/AISSProjectReader.swift",
        "local_project_store": repo_root / "ios/Taption/Core/Common/Project/LocalAISSProjectStore.swift",
        "recent_project_store": repo_root / "ios/Taption/Core/Common/Project/RecentProjectStore.swift",
        "shared_home_views": repo_root / "ios/Taption/UI/Common/SharedEditorHomeViews.swift",
        "content_view": repo_root / "ios/Taption/ContentView.swift",
        "waveform": repo_root / "ios/Taption/UI/Release/ContentViewModel+Waveform.swift",
        "content_view_model_import_tests": (
            repo_root / "ios/TaptionTests/UI/ContentViewModelTests+Import.swift"
        ),
        "project_open_timing_analyzer": repo_root / "ios/Scripts/analyze_project_open_timing.py",
        "project_open_timing_analyzer_tests": (
            repo_root / "ios/Scripts/test_analyze_project_open_timing.py"
        ),
    }
    source_presence = {name: path.is_file() for name, path in source_paths.items()}
    action_item_present = (
        "project-open-time-to-interactive-and-browser-tap-feedback"
        in action_items_live_order(repo_root)
    )
    safely_blocked = action_item_present and all(source_presence.values())
    timing_gate_present = (
        source_presence["project_open_timing_analyzer"]
        and source_presence["project_open_timing_analyzer_tests"]
    )
    shared_home_source = read_text(source_paths["shared_home_views"])
    pressed_feedback_present = all(
        snippet in shared_home_source
        for snippet in (
            "ProjectCardPressedFeedbackButtonStyle",
            "configuration.isPressed",
            "button.project_browser.",
        )
    )
    project_imports_source = read_text(source_paths["project_imports"])
    content_view_source = read_text(source_paths["content_view"])
    waveform_source = read_text(source_paths["waveform"])
    import_tests_source = read_text(source_paths["content_view_model_import_tests"])
    required_timing_events = (
        "project_row_touch_down",
        "project_browser_dismiss_started",
        "project_shell_interactive",
        "project_subtitles_first_painted",
        "media_attach_started",
        "media_attach_ready",
        "waveform_deferred_started",
        "project_open_complete",
    )
    project_open_timing_instrumentation_present = (
        timing_gate_present
        and all(event in project_imports_source for event in required_timing_events)
        and "recordProjectRowTouchDown" in content_view_source
        and "recordProjectBrowserDismissStarted" in content_view_source
        and "projectOpenRowTouchDownHandler" in shared_home_source
        and "markProjectOpenWaveformDeferredStartedIfNeeded" in waveform_source
        and "openingRecentAISSProjectEmitsCompleteProjectOpenTimingTrace" in import_tests_source
    )
    project_open_progressive_loading_present = (
        project_open_timing_instrumentation_present
        and "project_open_background_load_started" in project_imports_source
        and "project_open_background_load_finished" in project_imports_source
        and "Task.detached(priority: .userInitiated)" in project_imports_source
        and "projectEditableTrackLoader" in project_imports_source
        and "openingRecentAISSProjectReturnsBeforeEditableTrackLoadCompletes" in import_tests_source
    )
    blocked_reasons = []
    if not project_open_timing_instrumentation_present:
        blocked_reasons.append(
            "project_open_timing_instrumentation_missing"
            if timing_gate_present
            else "project_open_timing_gate_missing"
        )
    elif not project_open_progressive_loading_present:
        blocked_reasons.append("project_open_progressive_loading_not_implemented")
    blocked_reasons.append("connected_ipad_project_open_proof_missing")
    if not pressed_feedback_present:
        blocked_reasons.insert(1, "project_browser_pressed_feedback_missing")
    first_unblock_action = (
        "Instrument project-open automation timestamps for tap-down, browser dismissal, interactive shell, first subtitle paint, media attach, waveform defer, and full open completion."
        if timing_gate_present
        else "Add a project-open timing gate that separates tap-to-shell, first subtitle paint, media readiness, and full project-open completion."
    )
    project_open_next_unblock_actions = [
        "Capture connected-iPad proof for perceived project-open latency and row tap feedback before closing the item.",
    ]
    if not project_open_progressive_loading_present:
        project_open_next_unblock_actions.insert(
            0,
            "Move heavy project parsing, reference-track loading, autosave restore, and media/waveform/VAD work off the initial tap reaction path.",
        )
    if not project_open_timing_instrumentation_present:
        project_open_next_unblock_actions.insert(0, first_unblock_action)
    return {
        "id": "project-open-time-to-interactive-and-browser-tap-feedback",
        "status": "blocked" if safely_blocked else "fail",
        "accepted": False,
        "safely_blocked": safely_blocked,
        "blocked_reasons": blocked_reasons,
        "next_unblock_actions": project_open_next_unblock_actions,
        "proof_boundary": [
            "This item tracks perceived project-open speed and tactile row feedback.",
            "It does not close Photos album video restore correctness, app launch, or timeline render-engine proof.",
        ],
        "facts": {
            "owner_report_present": action_item_present,
            "source_presence": source_presence,
            "project_open_timing_gate_present": timing_gate_present,
            "project_open_timing_instrumentation_present": project_open_timing_instrumentation_present,
            "project_open_progressive_loading_present": project_open_progressive_loading_present,
            "project_browser_pressed_feedback_present": pressed_feedback_present,
            "requires_connected_ipad_proof": True,
        },
    }


def audit_manual_vad_runtime_only(repo_root: Path) -> dict[str, Any]:
    test_path = repo_root / "ios/TaptionTests/UI/ContentViewModelTests+VoiceInput.swift"
    source_path = repo_root / "ios/Taption/UI/Release/ContentViewModel+Waveform.swift"
    test_source = read_text(test_path)
    source = read_text(source_path)
    required_test_snippets = [
        "subtitlesBeforeManualVAD",
        "exportSourceBeforeManualVAD",
        "exportRowsBeforeManualVAD",
        "srtExportBeforeManualVAD",
        "#expect(model.subtitles == subtitlesBeforeManualVAD)",
        "#expect(model.burnedSubtitleVideoExportSource == exportSourceBeforeManualVAD)",
        "#expect(model.correctedSubtitlesForCurrentFPS().filter { !$0.isGap } == exportRowsBeforeManualVAD)",
        "#expect(model.srtExportContent(for: model.effectiveSRTSaveFormat) == srtExportBeforeManualVAD)",
        "#expect(model.displayedSubtitles.isEmpty)",
        ".trimmingCharacters(in: .whitespacesAndNewlines)",
    ]
    required_source_snippets = [
        "func applyWaveformSpeechRegionLoadResult",
        "waveformSpeechRanges = snapAndMergeSpeechRanges",
        "waveformSpeechRegionLoadState = waveformSpeechRanges.isEmpty",
    ]
    missing_test_snippets = [
        snippet for snippet in required_test_snippets if snippet not in test_source
    ]
    missing_source_snippets = [
        snippet for snippet in required_source_snippets if snippet not in source
    ]
    return {
        "source": str(source_path),
        "test": str(test_path),
        "source_only_commits_speech_ranges": not missing_source_snippets,
        "test_preserves_subtitle_rows": "#expect(model.subtitles == subtitlesBeforeManualVAD)" in test_source,
        "test_preserves_export_rows": "#expect(model.correctedSubtitlesForCurrentFPS().filter { !$0.isGap } == exportRowsBeforeManualVAD)" in test_source,
        "test_preserves_export_source": "#expect(model.burnedSubtitleVideoExportSource == exportSourceBeforeManualVAD)" in test_source,
        "test_preserves_srt_export_content": "#expect(model.srtExportContent(for: model.effectiveSRTSaveFormat) == srtExportBeforeManualVAD)" in test_source,
        "test_empty_manual_vad_creates_no_display_or_srt_rows": "#expect(model.displayedSubtitles.isEmpty)" in test_source
            and ".trimmingCharacters(in: .whitespacesAndNewlines)" in test_source,
        "missing_source_snippets": missing_source_snippets,
        "missing_test_snippets": missing_test_snippets,
        "present": not missing_source_snippets and not missing_test_snippets,
    }


def manual_vad_item(repo_root: Path) -> dict[str, Any]:
    runtime_only = audit_manual_vad_runtime_only(repo_root)
    next_unblock_actions = [
        "Capture connected-iPad visual proof that media open does not automatically run VAD and the bottom VAD popup starts detection only after confirmation.",
        "Capture connected-iPad trim/move/delete proof that VAD overlay bands stay aligned after physical multiclip edits.",
    ]
    if not runtime_only["present"]:
        next_unblock_actions.append(
            "Verify the manual VAD result remains runtime-only and does not create subtitle rows or export data by itself."
        )
    return static_blocked_item(
        "manual-vad-menu-and-explicit-speech-region-detection",
        blocked_reasons=[
            "connected_ipad_manual_vad_visual_proof_missing",
            "connected_ipad_vad_overlay_edit_sync_proof_missing",
        ],
        next_unblock_actions=next_unblock_actions,
        proof_boundary=[
            "Local source/tests now cover manual VAD entry points, runtime-only subtitle/export preservation, and NLE runtime speech-range remapping.",
            "They do not replace current connected-iPad visual proof for the actual VAD popup and physical multiclip edit routes.",
        ],
        facts={
            "runtime_only_source_test": runtime_only,
        },
    )


def manual_vad_cut_boundary_item(repo_root: Path) -> dict[str, Any]:
    source_paths = [
        repo_root / "ios/Taption/Core/Release/Media/VideoCutBoundaryBackgroundDetector.swift",
        repo_root / "ios/Taption/UX/Release/SubtitleBoundarySnapping.swift",
    ]
    present_sources = [str(path) for path in source_paths if path.exists()]
    return static_blocked_item(
        "manual-vad-cut-boundary-detection-ruler-snap-and-stt-alignment",
        blocked_reasons=[
            "manual_vad_precise_cut_detection_not_implemented",
            "cut_boundaries_not_persisted_as_editable_project_state",
            "ruler_cut_boundary_handle_and_snap_proof_missing",
            "stt_cut_alignment_connected_ipad_proof_missing",
        ],
        next_unblock_actions=[
            "Run precise cut-boundary detection when manual VAD is confirmed, without overwriting saved exact/user cut boundaries.",
            "Persist detected/exact cut boundaries through project save, autosave, and reopen.",
            "Add ruler triangle handles, drag/delete interactions, magnetic snapping, and STT boundary alignment proof.",
        ],
        proof_boundary=[
            "Existing background cut candidate sources and snap candidate names do not complete manual-VAD-triggered precise cut detection.",
            "Completion requires project persistence, ruler UI, snapping, STT alignment, and connected-iPad proof.",
        ],
        facts={
            "existing_cut_boundary_sources": present_sources,
        },
    )


def recognition_item(repo_root: Path) -> dict[str, Any]:
    medium = audit_medium(repo_root, repo_root / DEFAULT_MEDIUM_EVIDENCE)
    storage = analyze_whisper_storage(repo_root)
    vad_benchmark = audit_whisper_vad(repo_root, repo_root / DEFAULT_WHISPER_VAD_BENCHMARK)
    accepted = (
        medium["accepted"] is True
        and storage["status"] == "pass"
        and vad_benchmark["accepted"] is True
    )
    safely_blocked = (
        not accepted
        and storage["status"] == "pass"
        and medium["status"] != "fail"
        and vad_benchmark["status"] != "fail"
        and (medium["safely_blocked"] is True or vad_benchmark["safely_blocked"] is True)
    )
    medium_facts = medium.get("facts", {})
    local_manifest_ready = all(
        medium_facts.get(field) is True
        for field in [
            "taption_controlled_manifest_entry_present",
            "expected_checksum_proof_present",
            "expected_byte_count_proof_present",
            "local_manifest_acceptance_code_proof_present",
        ]
    )
    blocked_reasons: list[str] = []
    next_unblock_actions: list[str] = []
    if not accepted:
        if not local_manifest_ready:
            blocked_reasons.append("medium_local_manifest_entry_or_code_proof_missing")
            next_unblock_actions.append(
                "Attach a Taption-controlled Medium manifest entry with checksum, byte count, repository, and non-executable download metadata."
            )
        if medium_facts.get("connected_ipad_manifest_accepted_download_proof_present") is not True:
            blocked_reasons.append("medium_manifest_accepted_download_proof_missing")
            next_unblock_actions.append("Run connected-iPad Medium manifest-accepted download proof.")
        if medium_facts.get("post_relaunch_small_medium_large_connected_ipad_proof_present") is not True:
            blocked_reasons.append("post_relaunch_small_medium_large_connected_ipad_proof_missing")
            next_unblock_actions.append("Relaunch the app and prove Small/Medium/Large hydrate with no redownload.")
        if vad_benchmark["accepted"] is not True:
            blocked_reasons.append("whisper_vad_accuracy_benchmark_not_accepted")
            next_unblock_actions.append(
                "Attach accepted reference transcript/timed transcript proof, rerun the same-media VAD benchmark, and pass audit_whisper_vad_benchmark.py."
            )
    return {
        "id": "recognition-model-lifecycle-hardening",
        "status": "accepted" if accepted else ("blocked" if safely_blocked else "fail"),
        "accepted": accepted,
        "safely_blocked": safely_blocked,
        "blocked_reasons": blocked_reasons,
        "next_unblock_actions": next_unblock_actions,
        "facts": {
            "medium_enablement": medium,
            "whisper_storage_surface": storage,
            "whisper_vad_benchmark": vad_benchmark,
        },
    }


def app_store_item(repo_root: Path) -> dict[str, Any]:
    account = analyze_app_store_account(repo_root, repo_root / DEFAULT_ACCOUNT_PROBE)
    packet = load_dict(repo_root / DEFAULT_APP_STORE_PACKET)
    packet_ready = packet.get("ready_for_account_entry") is True
    accepted = account["accepted"] is True
    safely_blocked = account["safely_blocked"] is True and packet_ready
    current_version = account.get("facts", {}).get("current_version") or account.get("facts", {}).get("version") or "current version"
    return {
        "id": "app-store-closeout",
        "status": "accepted" if accepted else ("blocked" if safely_blocked else "fail"),
        "accepted": accepted,
        "safely_blocked": safely_blocked,
        "blocked_reasons": [] if accepted else account.get("facts", {}).get("blocked_reasons", []),
        "next_unblock_actions": [] if accepted else [
            f"Create App Store Text for version {current_version} in App Store Connect.",
            "Paste the generated local account-entry packet values into App Store Connect.",
            "Verify account-side metadata, privacy answers, screenshots, review notes, and paid pricing tier.",
        ],
        "facts": {
            "account_probe": account,
            "text_packet": {
                "path": str(repo_root / DEFAULT_APP_STORE_PACKET),
                "ready_for_account_entry": packet_ready,
                "version": packet.get("version"),
                "build": packet.get("build"),
                "delivery_uuid": packet.get("delivery_uuid"),
                "account_side_closeout_ready": packet.get("account_side_closeout_ready"),
            },
        },
    }


def photos_album_project_reopen_item(repo_root: Path) -> dict[str, Any]:
    source_paths = {
        "project_imports": repo_root / "ios/Taption/UI/Release/ContentViewModel+ProjectImports.swift",
        "nle_multiclip": repo_root / "ios/Taption/UI/Release/ContentViewModel+NLEMulticlip.swift",
        "photo_pipeline": repo_root / "ios/Taption/Core/Release/Media/PhotoLibraryVideoPlaybackPipeline.swift",
        "project_store": repo_root / "ios/Taption/Core/Common/Project/LocalAISSProjectStore.swift",
        "field_mapping": repo_root / "ios/Taption/Core/Common/Project/AISSProjectFieldMapping.swift",
    }
    source_presence = {name: path.is_file() for name, path in source_paths.items()}
    action_item_present = "photos-album-project-reopen-video-restore-regression" in action_items_live_order(repo_root)
    safely_blocked = action_item_present and all(source_presence.values())
    blocked_reasons = [
        "connected_ipad_album_project_reopen_proof_missing",
        "photos_project_restore_recovery_routing_unverified",
    ]
    return {
        "id": "photos-album-project-reopen-video-restore-regression",
        "status": "blocked" if safely_blocked else "fail",
        "accepted": False,
        "safely_blocked": safely_blocked,
        "blocked_reasons": blocked_reasons,
        "next_unblock_actions": [
            "Collect fresh connected-iPad logs for reopening a project backed by a Photos album video.",
            "Separate Photos permission/limited-library failure from saved ph:// identifier mapping and NLE runtime reattachment failures.",
            "Patch only after the current-session failure chain is known, then prove project reopen restores video playback on device.",
        ],
        "proof_boundary": [
            "C168 source/simulator/build proof does not close this owner-reported album project reopen regression.",
            "Direct Photos picker success does not replace project-file, recent-project, or autosave reopen proof.",
        ],
        "facts": {
            "owner_report_present": action_item_present,
            "source_presence": source_presence,
            "requires_current_session_connected_ipad_logs": True,
        },
    }


def nle_project_compatibility_item(repo_root: Path) -> dict[str, Any]:
    design_path = repo_root / DEFAULT_NLE_COMPATIBILITY_DESIGN
    report_path = repo_root / DEFAULT_NLE_COMPATIBILITY_REPORT
    design_text = read_text(design_path)
    design_present = bool(design_text.strip())
    design_has_core_gates = all(
        token in design_text
        for token in [
            "FCPXML",
            "Taption Native Package Draft",
            "round-trip loss",
            "media_relink_status",
            "caption_timing_status",
            "blocked_undocumented_project_format",
        ]
    )
    local_gate_ready = design_present and design_has_core_gates
    report = load_dict(report_path)
    package_report = report.get("taption_native_package") if isinstance(report, dict) else {}
    fcpxml_report = report.get("fcpxml") if isinstance(report, dict) else {}
    undocumented_project_format_gates = (
        report.get("undocumented_project_format_gates") if isinstance(report, dict) else {}
    )

    def local_report_passed(section: Any) -> bool:
        return (
            isinstance(section, dict)
            and section.get("validator_status") == "passed"
            and section.get("round_trip_loss_count") == 0
            and section.get("media_relink_status") == "passed"
            and section.get("clip_order_status") == "passed"
            and section.get("clip_boundary_status") == "passed"
            and section.get("timeline_timebase_status") == "passed"
            and section.get("caption_text_status") == "passed"
            and section.get("caption_timing_status") == "passed"
        )

    package_report_present = local_report_passed(package_report)
    fcpxml_report_present = local_report_passed(fcpxml_report)

    def undocumented_project_format_blocks_present(value: Any) -> bool:
        if not isinstance(value, dict):
            return False
        expected_workflows = ["rendered_video", "srt_sidecar", "fcpxml_sidecar"]
        required_to_unblock = [
            "documented_schema",
            "vendor_permission",
            "accepted_user_owned_export_samples",
        ]
        for gate_name in ["lumafusion_lfpackage", "vllo_project"]:
            gate = value.get(gate_name)
            if not isinstance(gate, dict):
                return False
            if gate.get("status") != "blocked_undocumented_project_format":
                return False
            if gate.get("native_project_compatibility_claimed") is not False:
                return False
            if gate.get("private_bundle_synthesis_allowed") is not False:
                return False
            if gate.get("allowed_workflows") != expected_workflows:
                return False
            if gate.get("required_to_unblock") != required_to_unblock:
                return False
        return True

    format_blocks_present = undocumented_project_format_blocks_present(undocumented_project_format_gates)
    connected_touch_proof_present = bool(
        isinstance(report, dict)
        and report.get("connected_device_multiclip_touch_proof_present")
    )
    accepted = False
    blocked_reasons: list[str] = []
    next_unblock_actions: list[str] = []
    if not local_gate_ready:
        blocked_reasons.append("nle_compatibility_gate_design_missing_or_incomplete")
        next_unblock_actions.append(
            "Document safe external NLE compatibility targets, Taption package structure, and import/export report fields."
        )
    if not package_report_present:
        blocked_reasons.append("taption_native_package_round_trip_gate_missing")
        next_unblock_actions.append("Implement Taption native package round-trip fixture/reporting.")
    if not fcpxml_report_present:
        blocked_reasons.append("fcpxml_compatibility_report_missing")
        next_unblock_actions.append(
            "Implement FCPXML compatibility reporting for media relinking, clip order, clip boundaries, timebase, caption text/timing, and round-trip loss."
        )
    if not format_blocks_present:
        blocked_reasons.append("undocumented_project_format_blocks_missing")
        next_unblock_actions.append(
            "Record blocked_undocumented_project_format gates for LumaFusion .lfpackage and VLLO project formats before claiming native project compatibility."
        )
    if not connected_touch_proof_present:
        blocked_reasons.append("connected_device_multiclip_touch_proof_missing")
        next_unblock_actions.append(
            "Capture connected-device touch proof for visible multiclip controls and the top/right X clip-delete route."
        )
    accepted = (
        local_gate_ready
        and package_report_present
        and fcpxml_report_present
        and format_blocks_present
        and connected_touch_proof_present
    )
    return {
        "id": "nle-project-compatibility-and-multiclip-editing",
        "status": "accepted" if accepted else "blocked",
        "accepted": accepted,
        "safely_blocked": (
            local_gate_ready
            and package_report_present
            and fcpxml_report_present
            and format_blocks_present
        ),
        "blocked_reasons": blocked_reasons,
        "next_unblock_actions": next_unblock_actions,
        "facts": {
            "design_path": str(design_path),
            "design_present": design_present,
            "design_has_core_gates": design_has_core_gates,
            "local_gate_ready": local_gate_ready,
            "report_path": str(report_path),
            "report_status": report.get("status") if isinstance(report, dict) else "",
            "taption_package_round_trip_report_present": package_report_present,
            "fcpxml_compatibility_report_present": fcpxml_report_present,
            "undocumented_project_format_blocks_present": format_blocks_present,
            "connected_device_multiclip_touch_proof_present": connected_touch_proof_present,
            "taption_package_round_trip_report": package_report if isinstance(package_report, dict) else {},
            "fcpxml_compatibility_report": fcpxml_report if isinstance(fcpxml_report, dict) else {},
            "undocumented_project_format_gates": (
                undocumented_project_format_gates
                if isinstance(undocumented_project_format_gates, dict)
                else {}
            ),
        },
        "proof_boundary": [
            "Local Taption package/FCPXML compatibility reports are local fixture gates.",
            "LumaFusion .lfpackage and VLLO native project compatibility remain blocked undocumented formats.",
            "They do not prove real Final Cut Pro import or connected-device multiclip touch interaction.",
        ],
    }


def future_device_item(repo_root: Path) -> dict[str, Any]:
    result = audit_future_device(repo_root, repo_root / DEFAULT_FUTURE_DEVICE_EVIDENCE)
    return {
        "id": "ipad-portrait-refinement-and-iphone-support",
        "status": result["status"],
        "accepted": result["accepted"],
        "safely_blocked": result["safely_blocked"],
        "blocked_reasons": result.get("facts", {}).get("blocked_reasons", []),
        "next_unblock_actions": [] if result["accepted"] else [
            "Capture representative low-end phone connected-device performance proof with memory, thermal, battery, playback, and Recognition metrics.",
            "Keep Release target device family iPad-only until the low-end phone proof passes.",
        ],
        "facts": result,
    }


def high_tier_item(repo_root: Path) -> dict[str, Any]:
    result = analyze_high_tier(repo_root, repo_root / DEFAULT_HIGH_TIER_PROOF)
    blocked_reasons = result.get("blocked_reasons", [])
    next_unblock_actions: list[str] = []
    if not result["accepted"]:
        if "owner enablement decision is not present" in blocked_reasons:
            next_unblock_actions.append(
                "Record owner enablement decision before exposing high-tier STT2 as public/default UI."
            )
        if "connected-device cold Large STT2 prepare mitigation proof is not present" in blocked_reasons:
            next_unblock_actions.append(
                "Run connected-device cold Large prepare mitigation proof and show reduced wait, persistent prepared-cache reuse, or owner-approved queued UI behavior."
            )
    return {
        "id": "high-tier-stt1-stt2-vad-ensemble",
        "status": result["status"],
        "accepted": result["accepted"],
        "safely_blocked": result["safely_blocked"],
        "blocked_reasons": blocked_reasons,
        "next_unblock_actions": next_unblock_actions,
        "facts": result,
    }


def rnnoise_item(repo_root: Path) -> dict[str, Any]:
    result = audit_rnnoise(repo_root / DEFAULT_RNNOISE_EVIDENCE, repo_root)
    return {
        "id": "rnnoise-audio-noise-reduction",
        "status": result["status"],
        "accepted": result["accepted"],
        "safely_blocked": result["safely_blocked"],
        "blocked_reasons": result.get("facts", {}).get("blocked_reasons", []),
        "next_unblock_actions": [] if result["accepted"] else [
            "Attach reviewed RNNoise model artifact license and acceptance evidence.",
            "Approve App Review/privacy wording for RNNoise.",
            "Run connected-device and low-end-device performance proof without playback/edit regression.",
        ],
        "facts": result,
    }


def commercial_nle_editing_ux_adoption_item(repo_root: Path) -> dict[str, Any]:
    action_text = read_text(repo_root / "docs/planning_queue/ACTION_ITEMS.md")
    item_id = "commercial-nle-editing-ux-adoption"
    action_item_present = item_id in action_items_live_order(repo_root)
    candidate_markers = {
        "edge_auto_scroll": "Drag edge auto-scroll",
        "standing_snap_indicator": "Standing snap indicator",
        "timeline_markers": "markers / user bookmarks",
        "ripple_edit": "Ripple edit",
        "shortcuts_dialog": "shortcuts help dialog",
        "context_actions": "Context actions on segment",
        "playhead_page_jump": "auto-scroll page-jump",
    }
    marker_presence = {
        f"{key}_candidate": find_phrase_ignoring_whitespace(action_text, marker) != -1
        for key, marker in candidate_markers.items()
    }
    clean_room_only = "Clean-room" in action_text or "clean-room" in action_text
    marker_presence["clean_room_boundary"] = clean_room_only
    candidate_status = {}
    for key, marker in candidate_markers.items():
        marker_index = find_phrase_ignoring_whitespace(action_text, marker)
        if marker_index == -1:
            candidate_status[key] = "missing"
            continue
        candidate_window = action_text[max(0, marker_index - 220): marker_index + 260]
        if "[LANDED" in candidate_window:
            candidate_status[key] = "landed"
        elif "Owner-deferred" in candidate_window or "owner-deferred" in candidate_window:
            candidate_status[key] = "deferred"
        elif "In progress" in candidate_window or "in progress" in candidate_window:
            candidate_status[key] = "in_progress"
        else:
            candidate_status[key] = "planned"
    landed_candidate_count = sum(
        1
        for status in candidate_status.values()
        if status == "landed"
    )
    in_progress_candidates = [
        key
        for key, status in candidate_status.items()
        if status == "in_progress"
    ]
    deferred_candidates = [
        key
        for key, status in candidate_status.items()
        if status == "deferred"
    ]
    blocked_reasons = []
    if landed_candidate_count == 0:
        blocked_reasons.append("commercial_nle_uiux_slices_not_implemented")
    if in_progress_candidates:
        blocked_reasons.append("commercial_nle_uiux_slices_still_in_progress")
    if deferred_candidates:
        blocked_reasons.append("commercial_nle_uiux_slices_owner_deferred")
    blocked_reasons.append("connected_ipad_ux_proof_missing")
    safely_blocked = (
        action_item_present
        and all(marker_presence.values())
        and landed_candidate_count > 0
        and bool(blocked_reasons)
    )
    return {
        "id": item_id,
        "status": "blocked" if safely_blocked else "fail",
        "accepted": False,
        "safely_blocked": safely_blocked,
        "blocked_reasons": blocked_reasons,
        "next_unblock_actions": [
            "Capture connected-iPad visual/touch proof for the landed commercial-NLE UI/UX slices before closing this item.",
            "Run the context-actions route through the same connected-iPad proof as the other landed slices.",
            "Keep per-slice owner verdicts and rollback/default-off flags distinct from implementation commits.",
        ],
        "proof_boundary": [
            "Several owner-approved commercial-NLE UI/UX slices are implemented, but the live item stays blocked until device UX proof and remaining slice disposition are recorded.",
            "External projects may be used only as clean-room interaction references; no external code or private format behavior is imported.",
            "Each visible behavior needs its own owner verdict and connected-iPad proof.",
        ],
        "facts": {
            "owner_request_present": action_item_present,
            "candidate_marker_presence": marker_presence,
            "candidate_status": candidate_status,
            "landed_candidate_count": landed_candidate_count,
            "in_progress_candidates": in_progress_candidates,
            "deferred_candidates": deferred_candidates,
            "clean_room_only": clean_room_only,
        },
    }


def audit(args: argparse.Namespace) -> dict[str, Any]:
    repo_root = Path(args.repo_root).resolve()
    report_dir = resolve(repo_root, args.report_dir)
    if (
        report_dir is None
        and args.host_automation_status_log is None
        and args.developer_tools_status_log is None
        and args.device_lock_state_log is None
        and not args.use_live_host_status
        and not args.use_live_device_lock
    ):
        report_dir = latest_touch_keyboard_report_dir(repo_root)
    host_status_log = (
        resolve(repo_root, args.host_automation_status_log)
        or latest_report_file(report_dir, "host-automation-mode-current*.log")
    )
    developer_tools_status_log = (
        resolve(repo_root, args.developer_tools_status_log)
        or latest_report_file(report_dir, "host-developer-tools-security*.log")
    )
    device_lock_state_log = (
        resolve(repo_root, args.device_lock_state_log)
        or latest_report_file(report_dir, "device-lock-state*.log")
        or latest_file(repo_root / "docs/validation_evidence", "connected_ipad_device_lock_state_*.log")
    )
    host_status = host_automation_status(
        repo_root,
        host_status_log,
        report_dir,
        args.use_live_host_status,
        developer_tools_status_log,
    )
    lock_status = device_lock_status(
        args.device_id,
        args.use_live_device_lock,
        device_lock_state_log,
    )
    slice_replay_report_dir = two_finger_slice_replay_report_dir(repo_root, report_dir)
    touch_analysis = touch_keyboard_lhandle_analysis(report_dir)
    slice_replay_analysis = trackpad_two_finger_slice_replay_analysis(slice_replay_report_dir)
    comprehensive_touch_analysis = comprehensive_touch_report_analysis(
        resolve(repo_root, args.comprehensive_report) or comprehensive_report_file(report_dir)
    )
    items = [
        nle_render_engine_restructure_item(repo_root),
        xcui_item(
            "touch-latency-procreate-class-input-pipeline",
            host_status,
            lock_status,
            proof_requirement=(
                "connected-iPad multitouch, boundary/slice handle, and "
                "playback-running/stopped touch proof"
            ),
            touch_analysis=touch_analysis,
            slice_replay_analysis=slice_replay_analysis,
            comprehensive_touch_analysis=comprehensive_touch_analysis,
        ),
        photos_album_project_reopen_item(repo_root),
        project_open_time_to_interactive_item(repo_root),
        keyboard_spurious_popup_item(
            keyboard_focus_incident_facts(latest_keyboard_focus_incident(repo_root))
        ),
        restore_external_keyboard_input_regression_item(repo_root),
        hardware_keyboard_inline_subtitle_edit_mode_item(repo_root),
        manual_vad_item(repo_root),
        manual_vad_cut_boundary_item(repo_root),
        recognition_item(repo_root),
        app_store_item(repo_root),
        nle_project_compatibility_item(repo_root),
        future_device_item(repo_root),
        high_tier_item(repo_root),
        rnnoise_item(repo_root),
        commercial_nle_editing_ux_adoption_item(repo_root),
    ]
    unexpected = [
        item for item in items
        if item["status"] not in {"accepted", "blocked", "ready_for_device_proof"}
    ]
    unaccounted_blockers = [
        item for item in items
        if item["status"] == "blocked" and item["safely_blocked"] is not True
    ]
    actual_live_order = action_items_live_order(repo_root) or LIVE_ORDER
    item_ids = [item["id"] for item in items]
    order_matches = item_ids == actual_live_order
    all_local_gates_accounted = order_matches and not unexpected and not unaccounted_blockers
    accepted_count = sum(1 for item in items if item["accepted"])
    safely_blocked_count = sum(1 for item in items if item["safely_blocked"])
    ready_for_device_proof_count = sum(1 for item in items if item["status"] == "ready_for_device_proof")
    overall_status = (
        "accepted" if accepted_count == len(items)
        else "blocked_external_gates" if all_local_gates_accounted
        else "fail"
    )
    return {
        "schema": "taption.live_action_item_gates.v1",
        "status": overall_status,
        "all_local_gates_accounted": all_local_gates_accounted,
        "item_order_matches_action_items": order_matches,
        "accepted_count": accepted_count,
        "safely_blocked_count": safely_blocked_count,
        "ready_for_device_proof_count": ready_for_device_proof_count,
        "item_count": len(items),
        "action_items_order": actual_live_order,
        "audit_item_order": item_ids,
        "missing_audit_items": [item for item in actual_live_order if item not in item_ids],
        "audit_items_not_in_action_items": [item for item in item_ids if item not in actual_live_order],
        "items": items,
        "unexpected_items": unexpected,
        "unaccounted_blockers": unaccounted_blockers,
        "notes": [
            "Blocked external gates are not completed action items.",
            "This audit prevents local/source gates from being confused with account, device, owner, or license proof.",
        ],
    }


def parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--repo-root", default=".", help="Taption repository root")
    parser.add_argument("--report-dir", help="Beta device report directory with host preflight files")
    parser.add_argument("--host-automation-status-log", help="Explicit automationmodetool status log")
    parser.add_argument("--developer-tools-status-log", help="Explicit DevToolsSecurity -status output log")
    parser.add_argument("--comprehensive-report", help="Explicit comprehensive XCUITest report JSON")
    parser.add_argument("--use-live-host-status", action="store_true", help="Run automationmodetool status now")
    parser.add_argument("--device-id", help="Connected device UDID for live lock-state check")
    parser.add_argument("--device-lock-state-log", help="Explicit devicectl lockState output log")
    parser.add_argument("--use-live-device-lock", action="store_true", help="Run devicectl lockState now")
    parser.add_argument("--output", help="Optional JSON output path")
    parser.add_argument("--require-accounted", action="store_true", help="Exit 5 unless all live items are accounted")
    return parser.parse_args()


def main() -> int:
    args = parse_args()
    result = audit(args)
    text = json.dumps(result, ensure_ascii=False, indent=2, sort_keys=True)
    print(text)
    if args.output:
        output_path = resolve(Path(args.repo_root).resolve(), args.output)
        assert output_path is not None
        output_path.parent.mkdir(parents=True, exist_ok=True)
        output_path.write_text(text + "\n", encoding="utf-8")
    if args.require_accounted and not result["all_local_gates_accounted"]:
        return 5
    return 0 if result["status"] in {"accepted", "blocked_external_gates"} else 5


if __name__ == "__main__":
    sys.exit(main())
