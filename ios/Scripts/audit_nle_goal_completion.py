#!/usr/bin/env python3
"""Audit Complete NLE Transition completion criteria against current evidence."""

from __future__ import annotations

import argparse
import hashlib
import json
from pathlib import Path
import re
import subprocess
import sys
from typing import Any


CHECKPOINT_RE = re.compile(r"NLE_C(?P<number>\d+)")
ENV_ASSIGNMENT_RE = re.compile(r"(?:^|\s)(?P<key>[A-Z0-9_]+)=(?P<value>\"[^\"]+\"|'[^']+'|\S+)")
NON_DEVICE_PROOF_RELEVANT_PREFIXES = (
    "ios/Taption/",
    "ios/TaptionTests/",
    "ios/TaptionUITests/",
    "ios/Reports/Fixtures/",
    "ios/taption.xcodeproj/",
    "ios/Scripts/analyze_device_timeline_log.py",
    "ios/Scripts/audit_av1_current_path.py",
    "ios/Scripts/audit_nle_device_launch_precondition.py",
    "ios/Scripts/audit_nle_current_snapshot.py",
    "ios/Scripts/audit_software_codec_release_gate.py",
    "ios/Scripts/audit_nle_real_device_visual_proof.py",
    "ios/Scripts/lib/xcode_logging.sh",
    "ios/Scripts/run_av1_hevc_rehearsal.sh",
    "ios/Scripts/run_nle_goal_protocol_non_device_rehearsal.sh",
    "ios/Scripts/run_nle_goal_protocol_preflight.sh",
    "ios/Scripts/run_nle_timeline_playback_rehearsal.sh",
    "ios/Scripts/test_audit_nle_current_snapshot.py",
    "ios/Scripts/test_analyze_device_timeline_log.py",
    "ios/Scripts/test_audit_av1_current_path.py",
    "ios/Scripts/test_audit_nle_device_launch_precondition.py",
    "ios/Scripts/test_audit_software_codec_release_gate.py",
    "ios/Scripts/test_audit_nle_real_device_visual_proof.py",
    "ios/Scripts/test_write_software_codec_release_approval_packet.py",
    "ios/Scripts/validate_version.sh",
    "ios/Scripts/write_software_codec_release_approval_packet.py",
    "docs/nle_engine/",
)
DIRTY_SCOPE_RULES = (
    (
        "recognition_stt",
        (
            "Whisper",
            "/Speech/",
            "SharedEditorBottomMenuViews.swift",
            "ContentViewModel+Whisper",
        ),
    ),
    (
        "nle_playback_touch_editor",
        (
            "Timeline",
            "Trackpad",
            "SubtitleFrame",
            "SubtitleEditor",
            "EditorCanvas",
            "EditorWidgetLayout",
            "VideoPlayerPanel",
            "ContentViewModel+Playback",
            "ContentViewModel+SubtitleSegmentEdit",
            "Playhead",
            "BottomMenu",
            "VideoInfoPopup",
        ),
    ),
    (
        "media_waveform_export",
        (
            "AudioWaveform",
            "Waveform",
            "Export",
            "BurnedSubtitle",
        ),
    ),
    (
        "release_appstore_help_monetization",
        (
            "AppStore",
            "Help",
            "Monetization",
            "AdMob",
            "AppEnvironment",
            "Info.plist",
        ),
    ),
    (
        "validation_infra",
        (
            "ios/Scripts/",
            "ios/Taption/test/",
            "ios/TaptionTests/",
            "ios/TaptionUITests/",
        ),
    ),
    (
        "project_config",
        (
            ".xcodeproj/",
            "Package.resolved",
        ),
    ),
)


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


def sha256_file(path: Path) -> str | None:
    try:
        return hashlib.sha256(path.read_bytes()).hexdigest()
    except OSError:
        return None


def current_git_sha(repo_root: Path) -> str | None:
    completed = subprocess.run(
        ["git", "-C", str(repo_root), "rev-parse", "HEAD"],
        check=False,
        text=True,
        capture_output=True,
    )
    if completed.returncode != 0:
        return None
    return completed.stdout.strip()


def changed_files_since(repo_root: Path, base_sha: str | None) -> list[str] | None:
    if not base_sha:
        return None
    completed = subprocess.run(
        ["git", "-C", str(repo_root), "diff", "--name-only", f"{base_sha}..HEAD"],
        check=False,
        text=True,
        capture_output=True,
    )
    if completed.returncode != 0:
        return None
    return [line.strip() for line in completed.stdout.splitlines() if line.strip()]


def working_tree_changed_files(repo_root: Path) -> list[str] | None:
    completed = subprocess.run(
        [
            "git",
            "-C",
            str(repo_root),
            "status",
            "--porcelain=v1",
            "--untracked-files=all",
        ],
        check=False,
        text=True,
        capture_output=True,
    )
    if completed.returncode != 0:
        return None
    paths: list[str] = []
    for line in completed.stdout.splitlines():
        if len(line) < 4:
            continue
        payload = line[3:].strip()
        if " -> " in payload:
            paths.extend(part.strip() for part in payload.split(" -> ") if part.strip())
        elif payload:
            paths.append(payload)
    return list(dict.fromkeys(paths))


def is_non_device_proof_relevant_path(path: str) -> bool:
    return path.startswith(NON_DEVICE_PROOF_RELEVANT_PREFIXES)


def dirty_scope_buckets(paths: list[str] | None) -> list[dict[str, Any]]:
    if paths is None:
        return []
    buckets: dict[str, list[str]] = {}
    for path in paths:
        bucket_name = "other_proof_relevant"
        for candidate, markers in DIRTY_SCOPE_RULES:
            if any(marker in path for marker in markers):
                bucket_name = candidate
                break
        buckets.setdefault(bucket_name, []).append(path)
    return [
        {
            "bucket": bucket_name,
            "count": len(files),
            "files": sorted(files),
        }
        for bucket_name, files in sorted(buckets.items())
    ]


def latest_checkpoint_number(repo_root: Path) -> int | None:
    numbers: list[int] = []
    for path in (repo_root / "docs/nle_engine").glob("NLE_C*.md"):
        match = CHECKPOINT_RE.search(path.name)
        if match:
            numbers.append(int(match.group("number")))
    return max(numbers) if numbers else None


def file_exists(repo_root: Path, relative_path: str) -> bool:
    return (repo_root / relative_path).exists()


def docs_contain(repo_root: Path, needle: str) -> bool:
    for path in [
        repo_root / "docs/nle_engine/NLE_GOAL_PROTOCOL.md",
        repo_root / "docs/nle_engine/NLE_EXECUTION_PROTOCOL.md",
        repo_root / "docs/nle_engine/optimize.md",
        repo_root / "docs/planning_queue/ACTION_ITEMS.md",
        repo_root / "docs/quality_validation/test_result.md",
    ]:
        if needle in read_text(path):
            return True
    return False


def active_subtitle_lookup_status(repo_root: Path) -> dict[str, Any]:
    frame_clock_text = read_text(repo_root / "ios/Taption/UX/Release/FrameClockSync.swift")
    playback_sync_text = read_text(repo_root / "ios/Taption/UX/Common/PlaybackSync/PlaybackSubtitleSync.swift")
    view_model_text = read_text(repo_root / "ios/Taption/UI/Release/ContentViewModel.swift")
    playback_view_model_text = read_text(repo_root / "ios/Taption/UI/Release/ContentViewModel+Playback.swift")
    test_text = read_text(repo_root / "ios/TaptionTests/UX/PlaybackSubtitleSyncTests.swift")

    checks = {
        "frame_index_owner": all(
            marker in frame_clock_text
            for marker in [
                "nonisolated struct FrameClockSegmentIndex",
                "prefixMaxUpperBound",
                "upperBound(forLowerBound",
                "activeSegmentID(currentFrame:",
            ]
        ),
        "playback_sync_index_overload": all(
            marker in playback_sync_text
            for marker in [
                "in index: FrameClockSegmentIndex",
                "index.activeSegmentID(currentFrame:",
                "index.segment(id:",
            ]
        ),
        "timeline_cache_holds_indexes": all(
            marker in view_model_text
            for marker in [
                "displayedSubtitleFrameIndex: FrameClockSegmentIndex",
                "timelineSubtitleFrameIndex: FrameClockSegmentIndex",
                "displayedSubtitleFrameIndex: FrameClockSegmentIndex(",
                "timelineSubtitleFrameIndex: FrameClockSegmentIndex(",
            ]
        ),
        "playback_hot_path_uses_index": all(
            marker in playback_view_model_text
            for marker in [
                "let selectionIndex = timelineState.timelineSubtitleFrameIndex",
                "playbackActiveSubtitleProjection(",
                "fallbackIndex: selectionIndex",
                "PlaybackSubtitleSync.activeSubtitleProjection(",
                "in: fallbackIndex",
            ]
        ),
        "focused_index_tests": all(
            marker in test_text
            for marker in [
                "frameIndexFindsActiveSubtitleByFrameIncludingSilenceRows",
                "frameIndexPreservesLinearSourceOrderForOverlaps",
                "PlaybackSubtitleSync.activeSubtitleID(in: index",
                "PlaybackSubtitleSync.resolvedActiveSubtitleID(",
            ]
        ),
    }
    missing = [name for name, passed in checks.items() if not passed]
    return {
        "status": "proved" if not missing else ("partial" if any(checks.values()) else "unproved"),
        "checks": checks,
        "missing": missing,
        "evidence": [
            "ios/Taption/UX/Release/FrameClockSync.swift:FrameClockSegmentIndex",
            "ios/Taption/UX/Common/PlaybackSync/PlaybackSubtitleSync.swift",
            "ios/Taption/UI/Release/ContentViewModel.swift:TimelineCache",
            "ios/Taption/UI/Release/ContentViewModel+Playback.swift:syncPlaybackActiveSubtitleIfNeeded",
            "ios/TaptionTests/UX/PlaybackSubtitleSyncTests.swift",
        ],
    }


def latest_manifest(repo_root: Path) -> dict[str, Any]:
    log_dir = repo_root / "ios/Reports/Logs"
    fallback_candidates = [
        log_dir / "nle-goal-full-non-device-manifest.json",
        log_dir / "nle-c43-full-non-device-goal-manifest.json",
    ]
    glob_candidates = sorted(log_dir.glob("*full-non-device*manifest.json"))
    candidate_paths = list(dict.fromkeys(glob_candidates + fallback_candidates))
    valid_candidates = [
        path
        for path in candidate_paths
        if path.exists()
        and load_json(path).get("scope_kind") == "full_non_device_goal_rehearsal"
    ]
    if valid_candidates:
        manifest_path = max(valid_candidates, key=lambda path: path.stat().st_mtime)
    else:
        existing_candidates = [path for path in fallback_candidates if path.exists()]
        manifest_path = (
            max(existing_candidates, key=lambda path: path.stat().st_mtime)
            if existing_candidates
            else fallback_candidates[0]
        )
    manifest = load_json(manifest_path)
    manifest["path"] = str(manifest_path)
    manifest["exists"] = manifest_path.exists()
    manifest["candidate_paths"] = [str(path) for path in candidate_paths]
    manifest["current_git_sha"] = current_git_sha(repo_root)
    manifest["git_sha_matches_head"] = bool(
        manifest.get("git_sha")
        and manifest.get("current_git_sha")
        and manifest.get("git_sha") == manifest.get("current_git_sha")
    )
    changed_files = changed_files_since(repo_root, manifest.get("git_sha"))
    dirty_files = working_tree_changed_files(repo_root)
    proof_relevant_changes = (
        [path for path in changed_files if is_non_device_proof_relevant_path(path)]
        if changed_files is not None
        else None
    )
    dirty_proof_relevant_changes = (
        [path for path in dirty_files if is_non_device_proof_relevant_path(path)]
        if dirty_files is not None
        else None
    )
    manifest["changes_since_manifest"] = changed_files
    manifest["dirty_changes"] = dirty_files
    manifest["proof_relevant_changes_since_manifest"] = proof_relevant_changes
    manifest["dirty_proof_relevant_changes"] = dirty_proof_relevant_changes
    manifest["dirty_proof_relevant_change_count"] = (
        len(dirty_proof_relevant_changes)
        if dirty_proof_relevant_changes is not None
        else None
    )
    manifest["dirty_proof_scope_buckets"] = dirty_scope_buckets(dirty_proof_relevant_changes)
    manifest["proof_scope_matches_head"] = bool(
        (
            manifest["git_sha_matches_head"]
            or (changed_files is not None and proof_relevant_changes == [])
        )
        and dirty_files is not None
        and dirty_proof_relevant_changes == []
    )
    if dirty_files is None:
        manifest["proof_scope_status"] = "unknown"
    elif dirty_proof_relevant_changes:
        manifest["proof_scope_status"] = "dirty_relevant_changes"
    elif manifest["git_sha_matches_head"]:
        manifest["proof_scope_status"] = "current_sha"
    elif changed_files is None:
        manifest["proof_scope_status"] = "unknown"
    elif proof_relevant_changes:
        manifest["proof_scope_status"] = "stale_relevant_changes"
    else:
        manifest["proof_scope_status"] = "compatible_non_runtime_changes"

    proof_file_keys = [
        "preflight_log",
        "generic_build_log",
        "timeline_suite_manifest",
        "av1_rehearsal_manifest",
    ]
    recorded_proof_files = manifest.get("proof_files")
    if not isinstance(recorded_proof_files, dict):
        recorded_proof_files = {}
    proof_files: list[dict[str, Any]] = []
    missing_proof_files: list[str] = []
    proof_file_hash_mismatches: list[str] = []
    proof_file_metadata_missing: list[str] = []
    proof_file_path_mismatches: list[str] = []
    for key in proof_file_keys:
        recorded = recorded_proof_files.get(key)
        recorded_path = recorded.get("path") if isinstance(recorded, dict) else None
        recorded_sha256 = recorded.get("sha256") if isinstance(recorded, dict) else None
        recorded_size = recorded.get("size_bytes") if isinstance(recorded, dict) else None
        top_level_path = manifest.get(key)
        raw_path = recorded_path or top_level_path
        if not isinstance(recorded, dict):
            proof_file_metadata_missing.append(key)
        else:
            if not isinstance(recorded_path, str) or not recorded_path.strip():
                proof_file_metadata_missing.append(f"{key}.path")
            if not isinstance(recorded_sha256, str) or not recorded_sha256.strip():
                proof_file_metadata_missing.append(f"{key}.sha256")
            if not isinstance(recorded_size, int):
                proof_file_metadata_missing.append(f"{key}.size_bytes")
        if isinstance(recorded_path, str) and isinstance(top_level_path, str):
            if str(Path(recorded_path)) != str(Path(top_level_path)):
                proof_file_path_mismatches.append(key)
        if not isinstance(raw_path, str) or not raw_path.strip():
            missing_proof_files.append(key)
            proof_files.append({
                "key": key,
                "path": raw_path,
                "exists": False,
                "recorded_sha256": recorded_sha256,
                "sha256": None,
                "sha256_matches": False,
                "recorded_size_bytes": recorded_size,
                "size_bytes": None,
                "size_matches": False,
            })
            continue
        path = Path(raw_path)
        if not path.is_absolute():
            path = repo_root / path
        exists = path.exists()
        if not exists:
            missing_proof_files.append(str(path))
        current_sha256 = sha256_file(path) if exists else None
        current_size = path.stat().st_size if exists else None
        sha256_matches = isinstance(recorded_sha256, str) and recorded_sha256 == current_sha256
        size_matches = isinstance(recorded_size, int) and recorded_size == current_size
        if exists and not sha256_matches:
            proof_file_hash_mismatches.append(str(path))
        proof_files.append({
            "key": key,
            "path": str(path),
            "top_level_path": top_level_path,
            "exists": exists,
            "recorded_sha256": recorded_sha256,
            "sha256": current_sha256,
            "sha256_matches": sha256_matches,
            "recorded_size_bytes": recorded_size,
            "size_bytes": current_size,
            "size_matches": size_matches,
        })
    manifest["proof_files"] = proof_files
    manifest["missing_proof_files"] = missing_proof_files
    manifest["proof_file_metadata_missing"] = proof_file_metadata_missing
    manifest["proof_file_path_mismatches"] = proof_file_path_mismatches
    manifest["proof_file_hash_mismatches"] = proof_file_hash_mismatches
    manifest["proof_files_exist"] = not missing_proof_files
    manifest["proof_file_hashes_match"] = (
        not proof_file_metadata_missing
        and not proof_file_path_mismatches
        and not proof_file_hash_mismatches
        and all(item.get("size_matches") for item in proof_files)
    )
    return manifest


def latest_real_device_manifest(repo_root: Path) -> dict[str, Any]:
    log_dir = repo_root / "ios/Reports/Logs"
    manifest_candidates: list[Path] = []
    for pattern in (
        "*real-device-proof*manifest.json",
        "*real-device-log*manifest.json",
    ):
        manifest_candidates.extend(path for path in log_dir.glob(pattern) if path.is_file())
    manifest_candidates = sorted(
        set(manifest_candidates),
        key=lambda path: path.stat().st_mtime,
        reverse=True,
    )
    fallback_path = log_dir / "nle-c45-real-device-proof-gate-manifest.json"
    manifest_path = manifest_candidates[0] if manifest_candidates else fallback_path
    manifest = load_json(manifest_path)
    manifest["path"] = str(manifest_path)
    manifest["exists"] = manifest_path.exists()
    manifest["candidate_paths"] = [str(path) for path in manifest_candidates] or [str(fallback_path)]
    manifest["current_git_sha"] = current_git_sha(repo_root)
    manifest["git_sha_matches_head"] = bool(
        manifest.get("git_sha")
        and manifest.get("current_git_sha")
        and manifest.get("git_sha") == manifest.get("current_git_sha")
    )
    return manifest


def latest_av1_device_matrix_manifest(repo_root: Path) -> dict[str, Any]:
    matrix_dir = repo_root / "ios/Reports/NLEValidationMatrix"
    manifest_candidates = sorted(
        (path for path in matrix_dir.glob("*/manifest.json") if path.is_file()),
        key=lambda path: path.stat().st_mtime,
        reverse=True,
    )
    selected_path: Path | None = None
    selected_manifest: dict[str, Any] = {}
    for manifest_path in manifest_candidates:
        manifest = load_json(manifest_path)
        commands = manifest.get("commands")
        if not isinstance(commands, list):
            continue
        names = {str(command.get("name", "")) for command in commands if isinstance(command, dict)}
        if {"device:av1_route", "device:av1_cancel_cleanup"}.issubset(names):
            selected_path = manifest_path
            selected_manifest = manifest
            break

    if selected_path is None:
        return {
            "path": str(matrix_dir),
            "exists": False,
            "candidate_paths": [str(path) for path in manifest_candidates],
            "current_git_sha": current_git_sha(repo_root),
            "git_sha_matches_head": False,
            "missing": ["No AV1 connected-device matrix manifest is recorded."],
        }

    selected_manifest["path"] = str(selected_path)
    selected_manifest["exists"] = True
    selected_manifest["candidate_paths"] = [str(path) for path in manifest_candidates]
    selected_manifest["current_git_sha"] = current_git_sha(repo_root)
    selected_manifest["git_sha_matches_head"] = bool(
        selected_manifest.get("git_sha")
        and selected_manifest.get("current_git_sha")
        and selected_manifest.get("git_sha") == selected_manifest.get("current_git_sha")
    )
    return selected_manifest


def command_env_value(command: str, key: str) -> str | None:
    for match in ENV_ASSIGNMENT_RE.finditer(command):
        if match.group("key") == key:
            return match.group("value").strip("\"'")
    return None


def resolve_maybe_repo_path(repo_root: Path, value: Any) -> Path | None:
    if not isinstance(value, str) or not value.strip():
        return None
    path = Path(value.strip())
    if path.is_absolute():
        return path
    return repo_root / path


def read_jsonl(path: Path | None) -> list[dict[str, Any]]:
    if path is None or not path.exists():
        return []
    records: list[dict[str, Any]] = []
    for line in path.read_text(encoding="utf-8", errors="replace").splitlines():
        line = line.strip()
        if not line:
            continue
        try:
            record = json.loads(line)
        except json.JSONDecodeError:
            continue
        if isinstance(record, dict):
            records.append(record)
    return records


def av1_device_command_status(
    repo_root: Path,
    command_entry: dict[str, Any] | None,
    command_name: str,
) -> dict[str, Any]:
    missing: list[str] = []
    report_dir: Path | None = None
    analysis_path: Path | None = None
    log_path: Path | None = None
    analysis: dict[str, Any] = {}
    records: list[dict[str, Any]] = []

    if not isinstance(command_entry, dict):
        return {
            "name": command_name,
            "status": "unproved",
            "missing": [f"{command_name} command is missing from AV1 device matrix."],
        }

    if command_entry.get("required") is not True:
        missing.append(f"{command_name} is not marked required=true.")
    if command_entry.get("status") != "passed":
        missing.append(f"{command_name} status={command_entry.get('status')}.")
    if command_entry.get("exit_code") not in (0, None) or (
        command_entry.get("status") == "passed" and command_entry.get("exit_code") is None
    ):
        missing.append(f"{command_name} exit_code={command_entry.get('exit_code')}.")

    command_text = str(command_entry.get("command", ""))
    report_dir = resolve_maybe_repo_path(repo_root, command_env_value(command_text, "REPORT_DIR"))
    if report_dir is None:
        missing.append(f"{command_name} REPORT_DIR is missing.")
    elif not report_dir.exists():
        missing.append(f"{command_name} REPORT_DIR does not exist: {report_dir}")
    else:
        analysis_path = report_dir / "beta-device-test-analysis.json"
        analysis = load_json(analysis_path)
        if not analysis_path.exists():
            missing.append(f"{command_name} analysis JSON is missing: {analysis_path}")
        else:
            if analysis.get("failures"):
                missing.append(f"{command_name} analysis failures: {analysis.get('failures')}")
            for field in ("assertion_failure_count", "workflow_failure_count", "visual_snapshot_failure_count"):
                value = analysis.get(field)
                if value not in (0, None):
                    missing.append(f"{command_name} {field}={value}.")
            if analysis.get("completed_status") not in ("ok", None):
                missing.append(f"{command_name} completed_status={analysis.get('completed_status')}.")
            log_path = resolve_maybe_repo_path(repo_root, analysis.get("log"))

        if log_path is None:
            proof_log_filename = command_env_value(command_text, "PROOF_LOG_FILENAME")
            if proof_log_filename:
                log_path = report_dir / proof_log_filename
        records = read_jsonl(log_path)
        if not records:
            missing.append(f"{command_name} proof log is missing or empty.")

    assertion_names = {
        str(record.get("assertion"))
        for record in records
        if record.get("event") == "beta_device_test_assertion" and record.get("status") == "ok"
    }
    completed_records = [
        record
        for record in records
        if record.get("event") == "beta_device_test_completed" and record.get("status") == "ok"
    ]
    if not completed_records:
        missing.append(f"{command_name} has no ok beta_device_test_completed record.")
    if completed_records and not any(record.get("thermal_state_end") == "nominal" for record in completed_records):
        missing.append(f"{command_name} does not prove nominal thermal_state_end.")

    if command_name == "device:av1_route":
        required_assertions = {
            "av1_transcode_completed",
            "av1_output_codec_hevc",
            "av1_output_loaded_for_editing",
            "av1_output_artifact_copied",
        }
        missing_assertions = sorted(required_assertions - assertion_names)
        if missing_assertions:
            missing.append(f"{command_name} missing assertions: {missing_assertions}")
        route_completed = any(
            record.get("workflow") == "av1_route"
            and record.get("codec_route_source_codec") == "av1"
            and record.get("codec_route_output_codec") == "hevc"
            and record.get("codec_route_support") == "implemented"
            and record.get("codec_route_execution_kind") == "mixed"
            and record.get("player_ready") is True
            for record in completed_records
        )
        if not route_completed:
            missing.append(f"{command_name} does not prove AV1 -> HEVC loaded editing route.")
    elif command_name == "device:av1_cancel_cleanup":
        required_assertions = {
            "av1_transcode_started_before_cancel",
            "av1_cancel_state_cleared",
            "av1_cancel_output_removed",
            "av1_cancel_temp_cleanup",
            "av1_cancel_did_not_load_output",
        }
        missing_assertions = sorted(required_assertions - assertion_names)
        if missing_assertions:
            missing.append(f"{command_name} missing assertions: {missing_assertions}")
        cancel_completed = any(
            record.get("workflow") == "av1_cancel_cleanup"
            and record.get("codec_route_source_codec") == "av1"
            and record.get("codec_route_output_codec") == "hevc"
            and record.get("new_temp_file_count_after_cancel") == 0
            for record in completed_records
        )
        if not cancel_completed:
            missing.append(f"{command_name} does not prove cancel cleanup and temp cleanup.")

    return {
        "name": command_name,
        "status": "proved" if not missing else "partial",
        "report_dir": str(report_dir) if report_dir else None,
        "analysis_path": str(analysis_path) if analysis_path else None,
        "log_path": str(log_path) if log_path else None,
        "missing": missing,
    }


def av1_device_route_status(repo_root: Path) -> dict[str, Any]:
    manifest = latest_av1_device_matrix_manifest(repo_root)
    commands = manifest.get("commands")
    if not isinstance(commands, list):
        commands = []
    commands_by_name = {
        str(command.get("name", "")): command
        for command in commands
        if isinstance(command, dict)
    }
    command_statuses = [
        av1_device_command_status(repo_root, commands_by_name.get("device:av1_route"), "device:av1_route"),
        av1_device_command_status(
            repo_root,
            commands_by_name.get("device:av1_cancel_cleanup"),
            "device:av1_cancel_cleanup",
        ),
    ]
    missing: list[str] = []
    if not manifest.get("exists"):
        missing.extend(manifest.get("missing", []))
    elif manifest.get("status") != "passed":
        missing.append(f"AV1 device matrix status={manifest.get('status')}.")
    if manifest.get("exists") and not manifest.get("git_sha_matches_head"):
        missing.append("AV1 device matrix git_sha does not match current HEAD; treat it as stale proof.")
    for command_status in command_statuses:
        missing.extend(command_status.get("missing", []))

    if not manifest.get("exists"):
        status = "unproved"
    elif missing:
        status = "partial"
    else:
        status = "proved"
    return {
        "status": status,
        "manifest": manifest,
        "commands": command_statuses,
        "missing": missing,
    }


def evidence_ref_exists(repo_root: Path, ref: str) -> bool:
    if ref.startswith(("http://", "https://")):
        return True
    path = Path(ref)
    if path.is_absolute():
        return path.exists()
    return (repo_root / path).exists()


def run_software_codec_release_audit(repo_root: Path) -> dict[str, Any]:
    script_path = Path(__file__).with_name("audit_software_codec_release_gate.py")
    if not script_path.exists():
        return {
            "exit_code": 127,
            "error": f"missing {script_path}",
            "payload": {},
        }
    completed = subprocess.run(
        [sys.executable, str(script_path), "--repo-root", str(repo_root)],
        check=False,
        text=True,
        capture_output=True,
    )
    try:
        payload = json.loads(completed.stdout)
    except json.JSONDecodeError:
        payload = {}
    return {
        "exit_code": completed.returncode,
        "payload": payload if isinstance(payload, dict) else {},
        "stderr": completed.stderr,
    }


def run_real_device_visual_proof_audit(repo_root: Path) -> dict[str, Any]:
    script_path = Path(__file__).with_name("audit_nle_real_device_visual_proof.py")
    if not script_path.exists():
        return {
            "exit_code": 127,
            "payload": {
                "status": "unproved",
                "missing": [f"missing {script_path}"],
            },
            "stderr": "",
        }
    completed = subprocess.run(
        [sys.executable, str(script_path), "--repo-root", str(repo_root)],
        check=False,
        text=True,
        capture_output=True,
    )
    try:
        payload = json.loads(completed.stdout)
    except json.JSONDecodeError:
        payload = {
            "status": "unproved",
            "missing": ["visual proof audit output is not JSON"],
        }
    return {
        "exit_code": completed.returncode,
        "payload": payload if isinstance(payload, dict) else {},
        "stderr": completed.stderr,
    }


def run_av1_current_path_audit(repo_root: Path) -> dict[str, Any]:
    script_path = Path(__file__).with_name("audit_av1_current_path.py")
    if not script_path.exists():
        return {
            "exit_code": 127,
            "payload": {
                "status": "fail",
                "failures": [f"missing {script_path}"],
            },
            "stderr": "",
        }
    completed = subprocess.run(
        [sys.executable, str(script_path), "--repo-root", str(repo_root)],
        check=False,
        text=True,
        capture_output=True,
    )
    try:
        payload = json.loads(completed.stdout)
    except json.JSONDecodeError:
        payload = {
            "status": "fail",
            "failures": ["AV1 current-path audit output is not JSON"],
        }
    return {
        "exit_code": completed.returncode,
        "payload": payload if isinstance(payload, dict) else {},
        "stderr": completed.stderr,
    }


def run_device_launch_precondition_audit(repo_root: Path) -> dict[str, Any]:
    script_path = Path(__file__).with_name("audit_nle_device_launch_precondition.py")
    if not script_path.exists():
        return {
            "exit_code": 127,
            "payload": {
                "status": "unproved",
                "missing": [f"missing {script_path}"],
            },
            "stderr": "",
        }
    completed = subprocess.run(
        [sys.executable, str(script_path), "--repo-root", str(repo_root)],
        check=False,
        text=True,
        capture_output=True,
    )
    try:
        payload = json.loads(completed.stdout)
    except json.JSONDecodeError:
        payload = {
            "status": "unproved",
            "missing": ["device launch precondition audit output is not JSON"],
        }
    return {
        "exit_code": completed.returncode,
        "payload": payload if isinstance(payload, dict) else {},
        "stderr": completed.stderr,
    }


def software_codec_release_status(repo_root: Path) -> dict[str, Any]:
    evidence_path = repo_root / "docs/validation_evidence/software_codec_release_gate.json"
    evidence = load_json(evidence_path)
    release_audit = run_software_codec_release_audit(repo_root)
    release_audit_payload = release_audit.get("payload", {})
    release_ready_intent = evidence.get("release_ready_intent") is True
    required_gates = {
        "license_notice": "approved",
        "binary_size_review": "approved",
        "app_store_review": "approved",
        "real_device_proof": "pass",
    }
    gate_statuses: dict[str, Any] = {}
    gate_details: dict[str, Any] = {}
    missing_named_gates: list[str] = []
    incomplete_gates: list[str] = []
    for gate_name, required_status in required_gates.items():
        entry = evidence.get(gate_name)
        if not isinstance(entry, dict):
            missing_named_gates.append(gate_name)
            gate_statuses[gate_name] = None
            gate_details[gate_name] = {"missing": True}
            continue
        status = str(entry.get("status", "")).strip().lower()
        refs = entry.get("evidence_refs")
        valid_refs = (
            isinstance(refs, list)
            and bool(refs)
            and all(isinstance(ref, str) and ref.strip() and evidence_ref_exists(repo_root, ref.strip()) for ref in refs)
        )
        closed = status == required_status and valid_refs
        if not closed:
            incomplete_gates.append(gate_name)
        gate_statuses[gate_name] = status
        gate_details[gate_name] = {
            "required_status": required_status,
            "status": status,
            "has_valid_refs": valid_refs,
            "closed": closed,
        }
    all_closed = bool(release_audit_payload.get("release_ready") is True)
    return {
        "path": str(evidence_path),
        "exists": evidence_path.exists(),
        "release_ready_intent": release_ready_intent,
        "release_audit_exit_code": release_audit.get("exit_code"),
        "release_audit_status": release_audit_payload.get("status"),
        "release_ready": release_audit_payload.get("release_ready"),
        "runtime_dependency_present": release_audit_payload.get("runtime_dependency_present"),
        "release_audit_missing_gates": release_audit_payload.get("missing_gates", []),
        "release_audit_gates": release_audit_payload.get("gates", {}),
        "release_audit_gate_details": release_audit_payload.get("gate_details", {}),
        "release_audit_facts": release_audit_payload.get("facts", {}),
        "gate_statuses": gate_statuses,
        "gate_details": gate_details,
        "missing_named_gates": missing_named_gates,
        "incomplete_gates": incomplete_gates,
        "all_closed": all_closed,
    }


def agent_output_classification_status(repo_root: Path) -> dict[str, Any]:
    evidence_path = repo_root / "docs/validation_evidence/nle_agent_output_classification.json"
    evidence = load_json(evidence_path)
    required_sources = [
        "Architecture Explorer",
        "Validation Explorer",
        "Playback Explorer",
        "Render/Interaction Explorer",
        "Codec Explorer",
        "QA Evidence Explorer",
        "Device Log Analyst",
        "Euclid",
        "Raman",
        "Turing",
        "Laplace",
        "Tesla",
        "Bacon",
        "Kuhn",
        "C7 Explorer",
        "C7b Owner Lookup",
        "Godel",
        "Poincare",
        "Pasteur",
        "Nash",
        "Sentinel/Jammini AV1 Direct Playback Notes",
        "Hubble",
        "Halley",
        "Socrates",
        "Fermat",
        "Singer",
        "Erdos",
        "Aquinas",
        "Plato",
        "Curie",
        "Popper",
        "Jason",
        "Sartre",
        "Peirce",
        "Helmholtz",
        "Beauvoir",
        "Noether",
        "Chandrasekhar",
        "Cicero",
        "Huygens",
        "Locke",
    ]
    allowed_classifications = {"채택", "수정채택", "보류", "폐기"}
    classified_outputs = evidence.get("classified_outputs")
    if not isinstance(classified_outputs, list):
        classified_outputs = []

    entries_by_source: dict[str, dict[str, Any]] = {}
    invalid_entries: list[str] = []
    missing_refs: list[str] = []
    for entry in classified_outputs:
        if not isinstance(entry, dict):
            invalid_entries.append(str(entry))
            continue
        source = str(entry.get("source", "")).strip()
        classification = str(entry.get("classification", "")).strip()
        checkpoint = str(entry.get("checkpoint", "")).strip()
        refs = entry.get("evidence_refs", [])
        if not source:
            invalid_entries.append("missing source")
            continue
        if classification not in allowed_classifications:
            invalid_entries.append(f"{source}: invalid classification {classification!r}")
        if not checkpoint or not evidence_ref_exists(repo_root, checkpoint):
            missing_refs.append(f"{source}: checkpoint {checkpoint!r}")
        if not isinstance(refs, list):
            invalid_entries.append(f"{source}: evidence_refs is not a list")
            refs = []
        for ref in refs:
            if not isinstance(ref, str) or not ref.strip() or not evidence_ref_exists(repo_root, ref.strip()):
                missing_refs.append(f"{source}: evidence ref {ref!r}")
        entries_by_source[source] = entry

    missing_sources = [source for source in required_sources if source not in entries_by_source]
    open_outputs = evidence.get("open_outputs", [])
    if not isinstance(open_outputs, list):
        open_outputs = ["open_outputs is not a list"]

    missing: list[str] = []
    if evidence.get("schema_version") != 1:
        missing.append("schema_version must be 1")
    if missing_sources:
        missing.append(f"missing required sources: {missing_sources}")
    if invalid_entries:
        missing.append(f"invalid entries: {invalid_entries}")
    if missing_refs:
        missing.append(f"missing evidence refs: {missing_refs}")
    if open_outputs:
        missing.append(f"open outputs remain: {open_outputs}")

    return {
        "path": str(evidence_path),
        "exists": evidence_path.exists(),
        "status": "proved" if evidence_path.exists() and not missing else ("partial" if evidence_path.exists() else "unproved"),
        "required_sources": required_sources,
        "classified_sources": sorted(entries_by_source.keys()),
        "missing_sources": missing_sources,
        "open_outputs": open_outputs,
        "missing": missing,
    }


def owner_seam_status(repo_root: Path) -> dict[str, Any]:
    evidence_path = repo_root / "docs/validation_evidence/nle_owner_seams.json"
    evidence = load_json(evidence_path)
    required_owners = [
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
    owners = evidence.get("owners")
    if not isinstance(owners, list):
        owners = []

    entries_by_owner: dict[str, dict[str, Any]] = {}
    invalid_entries: list[str] = []
    missing_refs: list[str] = []
    for entry in owners:
        if not isinstance(entry, dict):
            invalid_entries.append(str(entry))
            continue
        owner = str(entry.get("owner", "")).strip()
        status = str(entry.get("status", "")).strip()
        if not owner:
            invalid_entries.append("missing owner")
            continue
        if status != "explicit":
            invalid_entries.append(f"{owner}: status must be explicit")
        for key in ["module_refs", "test_refs"]:
            refs = entry.get(key)
            if not isinstance(refs, list) or not refs:
                invalid_entries.append(f"{owner}: {key} must be a nonempty list")
                continue
            for ref in refs:
                if not isinstance(ref, str) or not ref.strip() or not evidence_ref_exists(repo_root, ref.strip()):
                    missing_refs.append(f"{owner}: {key} ref {ref!r}")
        entries_by_owner[owner] = entry

    missing_owners = [owner for owner in required_owners if owner not in entries_by_owner]
    open_owner_gaps = evidence.get("open_owner_gaps", [])
    if not isinstance(open_owner_gaps, list):
        open_owner_gaps = ["open_owner_gaps is not a list"]

    missing: list[str] = []
    if evidence.get("schema_version") != 1:
        missing.append("schema_version must be 1")
    if missing_owners:
        missing.append(f"missing required owners: {missing_owners}")
    if invalid_entries:
        missing.append(f"invalid entries: {invalid_entries}")
    if missing_refs:
        missing.append(f"missing owner seam refs: {missing_refs}")
    if open_owner_gaps:
        missing.append(f"open owner gaps remain: {open_owner_gaps}")

    return {
        "path": str(evidence_path),
        "exists": evidence_path.exists(),
        "status": "proved" if evidence_path.exists() and not missing else ("partial" if evidence_path.exists() else "unproved"),
        "required_owners": required_owners,
        "mapped_owners": sorted(entries_by_owner.keys()),
        "missing_owners": missing_owners,
        "open_owner_gaps": open_owner_gaps,
        "missing": missing,
    }


def criterion(
    criterion_id: str,
    description: str,
    status: str,
    evidence: list[str],
    missing: list[str] | None = None,
) -> dict[str, Any]:
    return {
        "id": criterion_id,
        "description": description,
        "status": status,
        "evidence": evidence,
        "missing": missing or [],
    }


def audit(repo_root: Path) -> dict[str, Any]:
    repo_root = repo_root.resolve()
    checkpoint = latest_checkpoint_number(repo_root)
    manifest = latest_manifest(repo_root)
    real_device_manifest = latest_real_device_manifest(repo_root)
    software_codec = software_codec_release_status(repo_root)
    visual_proof = run_real_device_visual_proof_audit(repo_root).get("payload", {})
    av1_current_path = run_av1_current_path_audit(repo_root).get("payload", {})
    av1_device_route = av1_device_route_status(repo_root)
    device_launch_precondition = run_device_launch_precondition_audit(repo_root).get("payload", {})
    active_subtitle_lookup = active_subtitle_lookup_status(repo_root)
    agent_output_classification = agent_output_classification_status(repo_root)
    owner_seams = owner_seam_status(repo_root)

    has_media_codec_owner = file_exists(
        repo_root,
        "ios/Taption/Core/Codecs/MediaCodecRouteOwner.swift",
    )
    has_frame_x_cache = "TimelineFrameXCoordinateCache" in read_text(
        repo_root / "ios/Taption/UI/Release/TimelineViewportCanvas.swift"
    )
    has_non_device_manifest = bool(
        manifest.get("exists")
        and manifest.get("proof_files_exist")
        and manifest.get("proof_file_hashes_match")
        and manifest.get("scope_kind") == "full_non_device_goal_rehearsal"
        and manifest.get("is_real_device_proof") is False
    )
    has_timeline_ui_drift = bool(manifest.get("includes_timeline_ui_drift") is True)
    has_av1_manifest = bool(manifest.get("includes_av1_rehearsal") is True)
    has_device_unavailable_checkpoint = file_exists(
        repo_root,
        "docs/nle_engine/NLE_C21_DEVICE_PROOF_UNAVAILABLE_CHECKPOINT_20260626.md",
    )
    manifest_missing = []
    if not manifest.get("exists"):
        manifest_missing.append("C43 top-level non-device manifest is missing.")
    if manifest.get("missing_proof_files"):
        manifest_missing.append(
            f"C43 manifest references missing proof files: {manifest.get('missing_proof_files')}"
        )
    if manifest.get("proof_file_hash_mismatches"):
        manifest_missing.append(
            f"Selected full non-device manifest proof file hashes do not match: {manifest.get('proof_file_hash_mismatches')}"
        )
    if manifest.get("proof_file_metadata_missing"):
        manifest_missing.append(
            f"Selected full non-device manifest proof file hash metadata is missing: {manifest.get('proof_file_metadata_missing')}"
        )
    if manifest.get("proof_file_path_mismatches"):
        manifest_missing.append(
            f"Selected full non-device manifest proof file paths disagree with top-level paths: {manifest.get('proof_file_path_mismatches')}"
        )
    if manifest.get("exists") and not manifest.get("proof_scope_matches_head"):
        relevant_changes = manifest.get("proof_relevant_changes_since_manifest")
        dirty_relevant_changes = manifest.get("dirty_proof_relevant_changes")
        detail = (
            f" proof-relevant changes: {relevant_changes}"
            if relevant_changes
            else ""
        )
        dirty_detail = (
            f" dirty proof-relevant changes: {dirty_relevant_changes}"
            if dirty_relevant_changes
            else ""
        )
        manifest_missing.append(
            "Selected full non-device manifest proof scope does not match current HEAD;"
            f" treat it as pre-commit or stale proof.{detail}{dirty_detail}"
        )
    device_precondition_proved = device_launch_precondition.get("status") == "proved"
    device_precondition_missing = []
    if not device_precondition_proved:
        device_precondition_missing.append(
            "Device install/launch precondition is not proved: "
            f"status={device_launch_precondition.get('status', 'unproved')} "
            f"launch_status={device_launch_precondition.get('launch_status')}"
        )
    visual_status = visual_proof.get("status", "unproved")
    gated_visual_status = (
        visual_status
        if device_precondition_proved
        else ("partial" if visual_status == "proved" else visual_status)
    )
    keyboard_focus_visual_proved = bool(
        gated_visual_status == "proved"
        and visual_proof.get("scenario_results", {})
        .get("keyboard_focus_edit_mode", {})
        .get("status")
        == "pass"
    )
    text_focus_stability_proved = bool(
        has_timeline_ui_drift
        and keyboard_focus_visual_proved
        and not manifest_missing
    )
    av1_device_route_proved = av1_device_route.get("status") == "proved"

    real_device_missing = []
    if real_device_manifest.get("exists"):
        if real_device_manifest.get("status") != "proved":
            real_device_missing.append(
                f"Real-device proof gate status={real_device_manifest.get('status')}"
            )
        if real_device_manifest.get("is_real_device_proof") is not True:
            real_device_missing.append(
                "Real-device proof gate manifest is not marked is_real_device_proof=true."
            )
        if not real_device_manifest.get("git_sha_matches_head"):
            real_device_missing.append(
                "Real-device proof gate git_sha does not match current HEAD; treat it as stale proof."
            )
        if real_device_manifest.get("final_gate") is not True:
            real_device_missing.append(
                "Real-device proof gate manifest is not marked final_gate=true."
            )
        if not real_device_manifest.get("expected_version") or not real_device_manifest.get("expected_build"):
            real_device_missing.append(
                "Real-device proof gate manifest lacks expected_version/expected_build."
            )
    else:
        real_device_missing.append("No real-device proof gate manifest is recorded.")
    real_device_missing.extend(device_precondition_missing)
    real_device_gate_proved = bool(
        real_device_manifest.get("exists")
        and real_device_manifest.get("status") == "proved"
        and real_device_manifest.get("is_real_device_proof") is True
        and real_device_manifest.get("git_sha_matches_head")
        and real_device_manifest.get("final_gate") is True
        and real_device_manifest.get("expected_version")
        and real_device_manifest.get("expected_build")
        and device_precondition_proved
    )
    real_device_log_status_missing = (
        "Current real-device log/gate exists but is not analyzer-passing behavior proof."
        if real_device_manifest.get("exists")
        else "No current real-device/iCloud Taption log is recorded for the selected proof gate."
    )

    criteria = [
        criterion(
            "owners-explicit-seams",
            "All core NLE owners exist as explicit seams or modules.",
            owner_seams["status"],
            [
                owner_seams["path"],
            ],
            owner_seams["missing"],
        ),
        criterion(
            "swiftui-hot-path-isolation",
            "High-frequency playback does not invalidate the full SwiftUI editor tree.",
            "proved"
            if docs_contain(repo_root, "C14") and docs_contain(repo_root, "C20") and real_device_gate_proved
            else ("partial" if docs_contain(repo_root, "C14") and docs_contain(repo_root, "C20") else "unproved"),
            [
                "docs/nle_engine/NLE_C14_PUBLISH_REBUILD_BUDGET_GUARD_CHECKPOINT_20260626.md",
                "docs/nle_engine/NLE_C20_FRAME_X_CACHE_REBUILD_DIAGNOSTICS_CHECKPOINT_20260626.md",
            ],
            [] if real_device_gate_proved else device_precondition_missing + [
                "Needs current real-device playback log proving publish/cache rebuild budgets.",
            ],
        ),
        criterion(
            "static-dynamic-layer-split",
            "Timeline static and dynamic layers are separated.",
            "proved"
            if has_non_device_manifest and gated_visual_status == "proved"
            else ("partial" if has_non_device_manifest else "unproved"),
            [str(manifest.get("path")), str(visual_proof.get("path"))],
            manifest_missing + device_precondition_missing + [
                "Needs real-device visual/runtime proof for blur, jitter, and dynamic overlay behavior.",
                f"visual proof status: {visual_status}",
                f"visual proof missing: {visual_proof.get('missing', [])}",
            ],
        ),
        criterion(
            "active-subtitle-indexed-lookup",
            "Active subtitle lookup is indexed or binary-search based.",
            active_subtitle_lookup["status"],
            active_subtitle_lookup["evidence"],
            [
                f"Missing active subtitle lookup proof checks: {active_subtitle_lookup['missing']}",
            ] if active_subtitle_lookup["missing"] else [],
        ),
        criterion(
            "frame-to-x-hot-path",
            "Frame-to-X or equivalent O(1) coordinate lookup is in the playback hot path.",
            "proved"
            if has_frame_x_cache and real_device_gate_proved
            else ("partial" if has_frame_x_cache else "unproved"),
            ["TimelineFrameXCoordinateCache in TimelineViewportCanvas.swift"],
            [] if real_device_gate_proved else device_precondition_missing + [
                "Needs current real-device log proving no per-tick frame-X rebuild churn.",
            ],
        ),
        criterion(
            "text-focus-stability",
            "Text focus owner is stable through playback boundary crossings.",
            "proved" if text_focus_stability_proved else ("partial" if has_timeline_ui_drift else "unproved"),
            [str(manifest.get("timeline_suite_manifest")), str(visual_proof.get("path"))],
            []
            if text_focus_stability_proved
            else manifest_missing
            + device_precondition_missing
            + [
                "Needs connected-iPad keyboard/focus proof.",
                f"keyboard_focus_edit_mode status: {visual_proof.get('scenario_results', {}).get('keyboard_focus_edit_mode', {}).get('status')}",
            ],
        ),
        criterion(
            "media-codec-route-owner-av1-hevc",
            "MediaCodecRouteOwner routes AV1 input to H.265/HEVC output and is additive for future codecs.",
            "proved"
            if (
                has_media_codec_owner
                and has_av1_manifest
                and av1_device_route_proved
                and device_precondition_proved
                and not manifest_missing
            )
            else ("partial" if has_media_codec_owner and has_av1_manifest else "unproved"),
            [
                "ios/Taption/Core/Codecs/MediaCodecRouteOwner.swift",
                str(manifest.get("av1_rehearsal_manifest")),
                str(av1_device_route.get("manifest", {}).get("path")),
            ],
            []
            if (
                has_media_codec_owner
                and has_av1_manifest
                and av1_device_route_proved
                and device_precondition_proved
                and not manifest_missing
            )
            else manifest_missing
            + device_precondition_missing
            + av1_device_route.get("missing", [])
            + [
                "Needs connected-device representative AV1 route, thermal/performance, cancellation/retry proof.",
            ],
        ),
        criterion(
            "av1-wording-current-path",
            "AV1 route wording matches compatibility transcode to HEVC then native AVPlayer editing.",
            "proved" if av1_current_path.get("status") == "pass" else "partial",
            [
                "ios/Scripts/audit_av1_current_path.py",
                "docs/nle_engine/NLE_C13_AV1_CURRENT_PATH_GUARD_CHECKPOINT_20260626.md",
            ],
            av1_current_path.get("failures", []),
        ),
        criterion(
            "software-codec-release-gate",
            "Pinned dav1d/libwebm/libvpx/Opus software-codec runtime passes release gate.",
            "proved" if software_codec["all_closed"] else "unproved",
            [software_codec["path"]],
            [
                "release_ready_intent is false",
                "license notice, binary size, App Store review-risk, and real-device proof are still open",
                f"release audit status: {software_codec.get('release_audit_status')}",
                f"release audit missing gates: {software_codec.get('release_audit_missing_gates')}",
                f"missing named gates: {software_codec['missing_named_gates']}",
                f"incomplete structured gates: {software_codec['incomplete_gates']}",
            ],
        ),
        criterion(
            "ipad-visual-cadence",
            "iPad Pro keeps max visual cadence without AVPlayer observer overdrive.",
            "proved" if real_device_gate_proved else "unproved",
            [
                "docs/nle_engine/NLE_C12_DISPLAY_OBSERVER_DECOUPLING_GUARD_CHECKPOINT_20260626.md",
                str(real_device_manifest.get("path")),
            ],
            [] if real_device_gate_proved else real_device_missing + [
                "Needs current connected-iPad log with display_fps/display_hz and observer_fps.",
            ],
        ),
        criterion(
            "real-device-display-observer-decoupling",
            "Real-device logs prove display cadence and observer cadence are decoupled.",
            "proved" if real_device_gate_proved else "unproved",
            [
                "ios/Scripts/analyze_device_timeline_log.py",
                str(real_device_manifest.get("path")),
            ],
            [] if real_device_gate_proved else real_device_missing + [
                real_device_log_status_missing,
            ],
        ),
        criterion(
            "real-device-cpu-frame-drop-improvement",
            "CPU/frame-drop metrics improve on real iPad versus broken build 73.",
            "proved" if real_device_gate_proved else "unproved",
            [
                "docs/quality_validation/test_result.md build 73 history",
                str(real_device_manifest.get("path")),
            ],
            [] if real_device_gate_proved else real_device_missing + ["Needs current real-iPad playback metric window."],
        ),
        criterion(
            "real-device-visual-proof",
            "Connected-device screenshots prove segment fill/border, playhead tail, resize dashes, move guide, handles, and edit focus.",
            gated_visual_status,
            [
                str(visual_proof.get("path")),
                "docs/nle_engine/NLE_GOAL_PROTOCOL.md manual visual proof requirements",
            ],
            device_precondition_missing + visual_proof.get("missing", []),
        ),
        criterion(
            "owner-requested-ui-ux-proof",
            "Owner-requested UI/UX behavior is proved with current device evidence.",
            "proved"
            if has_timeline_ui_drift and gated_visual_status == "proved"
            else ("partial" if has_timeline_ui_drift else "unproved"),
            [str(manifest.get("timeline_suite_manifest")), str(visual_proof.get("path"))],
            manifest_missing + device_precondition_missing + [
                "Simulator UI drift is not manual connected-device visual proof.",
                f"visual proof status: {visual_status}",
                f"visual proof missing: {visual_proof.get('missing', [])}",
            ],
        ),
        criterion(
            "agent-output-classification",
            "Dex has reviewed and classified every Jammini/subagent artifact.",
            agent_output_classification["status"],
            [
                "docs/nle_engine/NLE_C23_AGENT_ARTIFACT_CLASSIFICATION_CHECKPOINT_20260626.md",
                "docs/nle_engine/NLE_C24_NEXT_GATE_AGENT_CLASSIFICATION_CHECKPOINT_20260626.md",
                "docs/nle_engine/NLE_C42_SOFTWARE_CODEC_RELEASE_EVIDENCE_SCHEMA_CHECKPOINT_20260626.md",
                "docs/nle_engine/NLE_C44_GOAL_COMPLETION_AUDIT_CHECKPOINT_20260626.md",
                "docs/nle_engine/NLE_C46_ACTIVE_SUBTITLE_LOOKUP_PROOF_CHECKPOINT_20260626.md",
                agent_output_classification["path"],
            ],
            agent_output_classification["missing"],
        ),
    ]

    counts = {
        "proved": sum(1 for item in criteria if item["status"] == "proved"),
        "partial": sum(1 for item in criteria if item["status"] == "partial"),
        "unproved": sum(1 for item in criteria if item["status"] == "unproved"),
    }
    completion_status = "complete" if counts["partial"] == 0 and counts["unproved"] == 0 else "partial"
    return {
        "status": completion_status,
        "latest_checkpoint": checkpoint,
        "non_device_manifest": manifest,
        "real_device_manifest": real_device_manifest,
        "device_launch_precondition": device_launch_precondition,
        "real_device_visual_proof": visual_proof,
        "av1_current_path": av1_current_path,
        "av1_device_route": av1_device_route,
        "software_codec_release_gate": software_codec,
        "active_subtitle_lookup": active_subtitle_lookup,
        "agent_output_classification": agent_output_classification,
        "owner_seams": owner_seams,
        "device_proof_unavailable_checkpoint_exists": has_device_unavailable_checkpoint,
        "counts": counts,
        "criteria": criteria,
        "notes": [
            "This audit is a completion guard, not completion proof.",
            "Any partial or unproved real-device criterion keeps the NLE target run open.",
        ],
    }


def summarize(result: dict[str, Any]) -> dict[str, Any]:
    def compact_text(value: Any, limit: int = 240) -> str | None:
        if not isinstance(value, str):
            return None
        normalized = " ".join(value.split())
        if len(normalized) <= limit:
            return normalized
        return f"{normalized[:limit - 3]}..."

    open_criteria: list[dict[str, Any]] = []
    for item in result.get("criteria", []):
        status = item.get("status")
        if status == "proved":
            continue
        missing = item.get("missing", [])
        first_blocker = missing[0] if isinstance(missing, list) and missing else None
        open_criteria.append(
            {
                "id": item.get("id"),
                "status": status,
                "first_blocker": compact_text(first_blocker),
                "missing_count": len(missing) if isinstance(missing, list) else 0,
            }
        )
    return {
        "status": result.get("status"),
        "counts": result.get("counts", {}),
        "active_subtitle_lookup": result.get("active_subtitle_lookup", {}).get("status"),
        "real_device_visual_proof": result.get("real_device_visual_proof", {}).get("status"),
        "device_launch_precondition": result.get("device_launch_precondition", {}).get("status"),
        "non_device_proof_scope": {
            "status": result.get("non_device_manifest", {}).get("proof_scope_status"),
            "dirty_proof_relevant_change_count": result.get("non_device_manifest", {}).get(
                "dirty_proof_relevant_change_count"
            ),
            "dirty_scope_buckets": [
                {
                    "bucket": bucket.get("bucket"),
                    "count": bucket.get("count"),
                }
                for bucket in result.get("non_device_manifest", {}).get(
                    "dirty_proof_scope_buckets", []
                )
            ],
        },
        "open_criteria": open_criteria,
    }


def parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--repo-root", default=".", help="Taption repository root")
    parser.add_argument(
        "--summary-only",
        action="store_true",
        help="Print compact status and first blocker for open criteria.",
    )
    parser.add_argument(
        "--require-complete",
        action="store_true",
        help="Exit non-zero unless every completion criterion is proved.",
    )
    return parser.parse_args()


def main() -> int:
    args = parse_args()
    result = audit(Path(args.repo_root))
    output = summarize(result) if args.summary_only else result
    print(json.dumps(output, indent=2, sort_keys=True))
    if args.require_complete and result["status"] != "complete":
        return 5
    return 0


if __name__ == "__main__":
    sys.exit(main())
