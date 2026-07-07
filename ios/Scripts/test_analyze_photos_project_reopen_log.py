#!/usr/bin/env python3

from __future__ import annotations

import json
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest


SCRIPT = Path(__file__).with_name("analyze_photos_project_reopen_log.py")


def write_jsonl(path: Path, rows: list[dict[str, object]]) -> None:
    path.write_text(
        "".join(json.dumps(row, sort_keys=True) + "\n" for row in rows),
        encoding="utf-8",
    )


def success_rows(trace_id: str = "project-reopen", start_ms: int = 1000) -> list[dict[str, object]]:
    def row(event: str, offset_ms: int, **fields: object) -> dict[str, object]:
        return {
            "event": event,
            "automation_session_id": "launch-session",
            "project_open_trace_id": trace_id,
            "timestamp_ms": start_ms + offset_ms,
            **fields,
        }

    return [
        row("recent_project_opened", 0, status="requested"),
        row("project_loaded", 10, status="ok"),
        row("project_photo_video_restore_requested", 20, source="photo_library_project", status="requested"),
        row("project_photo_video_loaded", 40, source="photo_library", playback_source="photos_project_restore", status="ok", is_player_ready=True),
        row("project_photo_video_restored", 55, source="photo_library_project", status="ok", is_player_ready=True, nle_runtime_attached_clip_count=2, nle_video_clip_count=2),
        row("nle_photo_library_runtime_asset_attached", 70, status="ok", attached_clip_count=2),
        row("nle_multiclip_autosave_restored", 80, status="ok", source_kind="project"),
        row("nle_multisource_composition_rebuild_started", 90, status="started"),
        row(
            "nle_multisource_composition_rebuild_completed",
            130,
            status="ok",
            is_player_ready=True,
            item_status="ready_to_play",
            composition_rebuild_elapsed_ms=40
        ),
        row(
            "nle_multisource_player_ready",
            140,
            status="ready",
            player_ready=True,
            item_status="ready_to_play",
        ),
    ]


def direct_restore_success_rows(
    trace_id: str = "single-project-reopen",
    start_ms: int = 1000,
) -> list[dict[str, object]]:
    def row(event: str, offset_ms: int, **fields: object) -> dict[str, object]:
        return {
            "event": event,
            "automation_session_id": "launch-session",
            "project_open_trace_id": trace_id,
            "timestamp_ms": start_ms + offset_ms,
            **fields,
        }

    return [
        row("recent_project_opened", 0, status="requested"),
        row("project_loaded", 10, status="ok"),
        row("project_photo_video_restore_requested", 20, source="photo_library_project", status="requested"),
        row("project_photo_video_loaded", 40, source="photo_library", playback_source="photos_project_restore", status="ok", is_player_ready=True),
        row(
            "project_photo_video_restored",
            55,
            source="photo_library_project",
            status="no_nle_video_clips",
            runtime_attachment_status="no_nle_video_clips",
            is_player_ready=True,
            nle_runtime_attached_clip_count=0,
            nle_video_clip_count=0,
        ),
        row(
            "project_photo_video_player_ready",
            140,
            source="photo_library_project",
            status="ready",
            player_ready=True,
            item_status="ready_to_play",
        ),
    ]


class PhotosProjectReopenLogAnalyzerTests(unittest.TestCase):
    def run_analyzer(self, log: Path, *args: str) -> subprocess.CompletedProcess[str]:
        return subprocess.run(
            [sys.executable, str(SCRIPT), "--log", str(log), *args],
            check=False,
            text=True,
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
        )

    def run_analyzer_with_logs(
        self,
        logs: list[Path],
        *args: str,
    ) -> subprocess.CompletedProcess[str]:
        command = [sys.executable, str(SCRIPT)]
        for log in logs:
            command.extend(["--log", str(log)])
        command.extend(args)
        return subprocess.run(
            command,
            check=False,
            text=True,
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
        )

    def test_passes_full_project_reopen_chain(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            log = Path(temp) / "photos-project.jsonl"
            write_jsonl(log, success_rows())
            result = self.run_analyzer(log, "--latest-trace")

        self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
        payload = json.loads(result.stdout)
        self.assertEqual(payload["schema"], "taption.photos_project_reopen_log.v1")
        self.assertEqual(payload["status"], "passed")
        self.assertEqual(payload["failures"], [])
        self.assertEqual(payload["project_reopen_matrix"]["status"], "passed")
        self.assertTrue(payload["project_reopen_matrix"]["requires_nle_multisource_player_ready"])
        self.assertTrue(payload["proof_boundary"]["requires_nle_multisource_player_ready"])
        self.assertFalse(payload["proof_boundary"]["direct_picker_success_closes_project_reopen"])
        self.assertEqual(
            payload["reopen_type_matrix"]["recent_project_open"]["status"],
            "observed",
        )
        self.assertEqual(
            payload["reopen_type_matrix"]["autosave_recovery"]["status"],
            "observed",
        )

    def test_recovered_project_level_fallback_chain_passes_after_early_skip(self) -> None:
        def extra(event: str, offset_ms: int, **fields: object) -> dict[str, object]:
            return {
                "event": event,
                "automation_session_id": "launch-session",
                "project_open_trace_id": "project-reopen",
                "timestamp_ms": 1000 + offset_ms,
                **fields,
            }

        with tempfile.TemporaryDirectory() as temp:
            log = Path(temp) / "photos-project-fallback.jsonl"
            rows = success_rows()
            rows.insert(2, extra(
                "nle_multisource_composition_rebuild_skipped",
                12,
                status="missing_runtime_asset",
                missing_clip_ids="clip_0_001,clip_0_001_cut_3269",
            ))
            rows.append(extra(
                "nle_photo_library_runtime_reattachment_completed",
                65,
                status="recovered_project_level_fallback",
                reattached_clip_count=0,
                failed_clip_count=2,
                failure_reasons="asset_not_found,asset_not_found",
                project_level_fallback_attached_clip_count=2,
            ))
            write_jsonl(log, rows)
            result = self.run_analyzer(log, "--latest-trace")

        self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
        payload = json.loads(result.stdout)
        self.assertEqual(payload["status"], "passed")
        self.assertEqual(payload["failures"], [])
        self.assertEqual(payload["project_reopen_matrix"]["status"], "passed")
        self.assertEqual(payload["project_reopen_matrix"]["success_mode"], "recovered_project_level_fallback")
        self.assertTrue(payload["project_reopen_matrix"]["recovered_project_level_fallback_observed"])
        self.assertTrue(payload["proof_boundary"]["recovered_project_level_fallback_observed"])
        self.assertTrue(payload["proof_boundary"]["pre_heal_source_project_required_for_fallback_recovery_proof"])
        self.assertTrue(payload["proof_boundary"]["recovered_project_level_fallback_requires_per_clip_visual_proof"])

    def test_recovered_skip_uses_timestamp_order_across_logs(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            success_log = Path(temp) / "success.jsonl"
            skip_log = Path(temp) / "skip.jsonl"
            write_jsonl(success_log, success_rows())
            filler = [
                {
                    "event": "input_noise",
                    "automation_session_id": "launch-session",
                    "project_open_trace_id": "project-reopen",
                    "timestamp_ms": 900 + index,
                }
                for index in range(50)
            ]
            write_jsonl(skip_log, [
                *filler,
                {
                    "event": "nle_multisource_composition_rebuild_skipped",
                    "automation_session_id": "launch-session",
                    "project_open_trace_id": "project-reopen",
                    "timestamp_ms": 1012,
                    "status": "missing_runtime_asset",
                    "missing_clip_ids": "clip_0_001,clip_0_001_cut_3269",
                },
            ])
            result = self.run_analyzer_with_logs(
                [success_log, skip_log],
                "--latest-trace",
            )

        self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
        payload = json.loads(result.stdout)
        self.assertEqual(payload["status"], "passed")
        self.assertEqual(payload["failures"], [])

    def test_missing_runtime_skip_accepts_statusless_completed_alias_only(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            log = Path(temp) / "statusless-completed.jsonl"
            rows = success_rows()
            rows.insert(2, {
                "event": "nle_multisource_composition_rebuild_skipped",
                "automation_session_id": "launch-session",
                "project_open_trace_id": "project-reopen",
                "timestamp_ms": 1012,
                "status": "missing_runtime_asset",
                "missing_clip_ids": "clip_0_001,clip_0_001_cut_3269",
            })
            for row in rows:
                if row["event"] == "nle_multisource_composition_rebuild_completed":
                    row.pop("status", None)
            write_jsonl(log, rows)
            result = self.run_analyzer(log, "--latest-trace")

        self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
        payload = json.loads(result.stdout)
        self.assertEqual(payload["status"], "passed")
        self.assertEqual(payload["project_reopen_matrix"]["success_mode"], "multiclip_nle_ready")

    def test_passes_direct_single_clip_project_reopen_chain(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            log = Path(temp) / "photos-single-project.jsonl"
            write_jsonl(log, direct_restore_success_rows())
            result = self.run_analyzer(log, "--latest-trace")

        self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
        payload = json.loads(result.stdout)
        matrix = payload["project_reopen_matrix"]
        self.assertEqual(payload["status"], "passed")
        self.assertEqual(matrix["status"], "passed")
        self.assertEqual(
            matrix["required_chain"],
            [
                "project_loaded",
                "project_photo_video_restore_requested",
                "project_photo_video_loaded",
                "project_photo_video_restored",
                "player_ready",
            ],
        )
        self.assertFalse(matrix["requires_nle_multisource_player_ready"])
        self.assertTrue(matrix["requires_project_photo_video_player_ready"])
        self.assertFalse(payload["proof_boundary"]["requires_nle_multisource_player_ready"])
        self.assertTrue(payload["proof_boundary"]["requires_project_photo_video_player_ready"])

    def test_direct_single_clip_reopen_requires_direct_ready_probe(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            log = Path(temp) / "photos-single-project-missing-ready.jsonl"
            rows = [
                row
                for row in direct_restore_success_rows()
                if row["event"] != "project_photo_video_player_ready"
            ]
            write_jsonl(log, rows)
            result = self.run_analyzer(log, "--latest-trace")

        self.assertEqual(result.returncode, 5)
        payload = json.loads(result.stdout)
        self.assertIn("project_photo_video_player_ready_missing", payload["failures"])
        self.assertIn("player_ready", payload["project_reopen_matrix"]["missing_required_steps"])

    def test_direct_picker_success_is_control_only_not_reopen_closure(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            log = Path(temp) / "picker.jsonl"
            write_jsonl(log, [
                {"event": "photo_video_open_requested", "automation_session_id": "picker", "timestamp_ms": 1000, "status": "requested"},
                {"event": "photo_video_loaded", "automation_session_id": "picker", "timestamp_ms": 1100, "status": "ok", "is_player_ready": True},
            ])
            result = self.run_analyzer(log, "--latest-trace")

        self.assertEqual(result.returncode, 5)
        payload = json.loads(result.stdout)
        self.assertEqual(payload["status"], "control_only_not_project_reopen")
        self.assertIn("direct_photos_picker_control_only", payload["failures"])
        self.assertEqual(
            payload["reopen_type_matrix"]["direct_photos_picker_control"]["status"],
            "control_passed_not_reopen_closure",
        )

    def test_permission_failure_classifies_photos_permission(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            log = Path(temp) / "permission.jsonl"
            rows = success_rows()
            rows = [row for row in rows if row["event"] not in {
                "project_photo_video_loaded",
                "project_photo_video_restored",
                "nle_photo_library_runtime_asset_attached",
                "nle_multisource_composition_rebuild_started",
                "nle_multisource_composition_rebuild_completed",
            }]
            rows.append({
                "event": "photo_library_access_checked",
                "automation_session_id": "project-reopen",
                "project_open_trace_id": "project-reopen",
                "timestamp_ms": 1030,
                "context": "project_photo_video_restore",
                "status_resolved": "denied",
            })
            rows.append({
                "event": "project_photo_video_restore_failed",
                "automation_session_id": "project-reopen",
                "project_open_trace_id": "project-reopen",
                "timestamp_ms": 1040,
                "status": "error",
                "reason": "Photo Library permission denied.",
            })
            write_jsonl(log, rows)
            result = self.run_analyzer(log, "--latest-trace")

        self.assertEqual(result.returncode, 5)
        payload = json.loads(result.stdout)
        self.assertEqual(payload["status"], "failed")
        self.assertEqual(
            payload["project_reopen_matrix"]["primary_failure_class"],
            "photos_permission_blocked",
        )

    def test_missing_project_restore_request_classifies_ph_identifier_mapping(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            log = Path(temp) / "mapping.jsonl"
            write_jsonl(log, [
                {
                    "event": "project_loaded",
                    "automation_session_id": "mapping",
                    "project_open_trace_id": "mapping",
                    "timestamp_ms": 1000,
                    "status": "ok",
                },
            ])
            result = self.run_analyzer(log, "--latest-trace")

        self.assertEqual(result.returncode, 5)
        payload = json.loads(result.stdout)
        self.assertIn("ph_identifier_mapping_missing", payload["failures"])
        self.assertIn(
            "project_photo_video_restore_requested",
            payload["project_reopen_matrix"]["missing_required_steps"],
        )

    def test_project_level_runtime_attach_failure_is_separate_from_load(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            log = Path(temp) / "project-attach.jsonl"
            rows = success_rows()
            for row in rows:
                if row["event"] == "project_photo_video_restored":
                    row["status"] = "partial_runtime_attach"
                    row["nle_runtime_attached_clip_count"] = 1
                    row["nle_video_clip_count"] = 2
            rows = [
                row for row in rows
                if row["event"] != "nle_multisource_composition_rebuild_completed"
            ]
            write_jsonl(log, rows)
            result = self.run_analyzer(log, "--latest-trace")

        self.assertEqual(result.returncode, 5)
        payload = json.loads(result.stdout)
        self.assertIn("project_runtime_asset_attach_failed", payload["failures"])

    def test_per_clip_reattach_failure_classifies_asset_missing(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            log = Path(temp) / "reattach.jsonl"
            rows = success_rows()
            rows = [row for row in rows if row["event"] != "nle_photo_library_runtime_asset_attached"]
            rows.append({
                "event": "nle_photo_library_runtime_reattachment_completed",
                "automation_session_id": "project-reopen",
                "project_open_trace_id": "project-reopen",
                "timestamp_ms": 1075,
                "status": "failed",
                "requested_clip_count": 2,
                "reattached_clip_count": 0,
                "failed_clip_count": 2,
                "failure_reasons": "asset_not_found,asset_not_found",
            })
            rows.append({
                "event": "nle_photo_library_runtime_reattachment_recovery_needed",
                "automation_session_id": "project-reopen",
                "project_open_trace_id": "project-reopen",
                "timestamp_ms": 1080,
                "status": "missing_photo_asset",
            })
            rows = [
                row for row in rows
                if row["event"] != "nle_multisource_composition_rebuild_completed"
            ]
            write_jsonl(log, rows)
            result = self.run_analyzer(log, "--latest-trace")

        self.assertEqual(result.returncode, 5)
        payload = json.loads(result.stdout)
        self.assertIn("photos_limited_library_or_asset_missing", payload["failures"])

    def test_composition_missing_runtime_asset_failure_is_explicit(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            log = Path(temp) / "composition.jsonl"
            rows = success_rows()
            rows = [
                row for row in rows
                if row["event"] != "nle_multisource_composition_rebuild_completed"
            ]
            rows.append({
                "event": "nle_multisource_composition_rebuild_skipped",
                "automation_session_id": "project-reopen",
                "project_open_trace_id": "project-reopen",
                "timestamp_ms": 1110,
                "status": "missing_runtime_asset",
                "missing_clip_ids": "clip_a,clip_b",
            })
            write_jsonl(log, rows)
            result = self.run_analyzer(log, "--latest-trace")

        self.assertEqual(result.returncode, 5)
        payload = json.loads(result.stdout)
        self.assertIn("composition_rebuild_blocked_missing_runtime_asset", payload["failures"])

    def test_player_not_ready_after_rebuild_is_not_closed(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            log = Path(temp) / "player.jsonl"
            rows = success_rows()
            for row in rows:
                if row["event"] in {
                    "nle_multisource_composition_rebuild_completed",
                    "nle_multisource_player_ready",
                }:
                    row["is_player_ready"] = True
                    row["item_status"] = "failed"
            write_jsonl(log, rows)
            result = self.run_analyzer(log, "--latest-trace")

        self.assertEqual(result.returncode, 5)
        payload = json.loads(result.stdout)
        self.assertIn("player_not_ready_after_composition_rebuild", payload["failures"])
        self.assertIn("player_ready", payload["project_reopen_matrix"]["missing_required_steps"])

    def test_player_object_without_ready_item_status_is_not_closed(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            log = Path(temp) / "player-object-only.jsonl"
            rows = success_rows()
            for row in rows:
                if row["event"] in {
                    "nle_multisource_composition_rebuild_completed",
                    "nle_multisource_player_ready",
                }:
                    row.pop("item_status", None)
                    row["is_player_ready"] = True
            write_jsonl(log, rows)
            result = self.run_analyzer(log, "--latest-trace")

        self.assertEqual(result.returncode, 5)
        payload = json.loads(result.stdout)
        self.assertIn("player_not_ready_after_composition_rebuild", payload["failures"])
        self.assertIn("player_ready", payload["project_reopen_matrix"]["missing_required_steps"])

    def test_post_rebuild_player_ready_event_can_close_ready_step(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            log = Path(temp) / "post-ready.jsonl"
            rows = [
                row
                for row in success_rows()
                if row["event"] != "nle_multisource_player_ready"
            ]
            for row in rows:
                if row["event"] == "nle_multisource_composition_rebuild_completed":
                    row["item_status"] = "unknown"
            rows.append({
                "event": "nle_multisource_player_ready",
                "automation_session_id": "launch-session",
                "project_open_trace_id": "project-reopen",
                "timestamp_ms": 1140,
                "status": "ready",
                "player_ready": True,
                "item_status": "ready_to_play",
            })
            write_jsonl(log, rows)
            result = self.run_analyzer(log, "--latest-trace")

        self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
        payload = json.loads(result.stdout)
        self.assertEqual(payload["project_reopen_matrix"]["status"], "passed")

    def test_ready_composition_without_nle_player_ready_event_is_not_closed(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            log = Path(temp) / "missing-nle-player-ready.jsonl"
            rows = [
                row
                for row in success_rows()
                if row["event"] != "nle_multisource_player_ready"
            ]
            write_jsonl(log, rows)
            result = self.run_analyzer(log, "--latest-trace")

        self.assertEqual(result.returncode, 5)
        payload = json.loads(result.stdout)
        self.assertIn("nle_multisource_player_ready_missing", payload["failures"])
        self.assertIn("player_ready", payload["project_reopen_matrix"]["missing_required_steps"])

    def test_restored_ok_and_composition_ready_still_requires_ready_player_item(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            log = Path(temp) / "not-ready-player-item.jsonl"
            rows = success_rows()
            for row in rows:
                if row["event"] == "nle_multisource_player_ready":
                    row["status"] = "not_ready"
                    row["player_ready"] = True
                    row["item_status"] = "unknown"
            write_jsonl(log, rows)
            result = self.run_analyzer(log, "--latest-trace")

        self.assertEqual(result.returncode, 5)
        payload = json.loads(result.stdout)
        self.assertIn("player_not_ready_after_composition_rebuild", payload["failures"])
        self.assertEqual(payload["project_reopen_matrix"]["status"], "failed")

    def test_launch_session_id_without_project_open_trace_is_not_closed(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            log = Path(temp) / "session-only.jsonl"
            rows = success_rows()
            for row in rows:
                row.pop("project_open_trace_id", None)
                row["automation_session_id"] = "launch-session"
            write_jsonl(log, rows)
            result = self.run_analyzer(log, "--latest-trace")

        self.assertEqual(result.returncode, 5)
        payload = json.loads(result.stdout)
        self.assertIn("missing_per_reopen_project_open_trace_id", payload["failures"])

    def test_latest_trace_ignores_stale_direct_picker_control(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            log = Path(temp) / "latest.jsonl"
            write_jsonl(log, [
                {"event": "photo_video_open_requested", "automation_session_id": "old", "timestamp_ms": 10},
                {"event": "photo_video_loaded", "automation_session_id": "old", "timestamp_ms": 20, "is_player_ready": True},
                *success_rows(trace_id="new", start_ms=1000),
            ])
            result = self.run_analyzer(log, "--latest-trace")

        self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
        payload = json.loads(result.stdout)
        self.assertEqual(payload["selected_trace_id"], "new")
        self.assertEqual(payload["status"], "passed")

    def test_latest_trace_ignores_project_trace_before_latest_app_launch(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            log = Path(temp) / "stale-project-before-launch.jsonl"
            write_jsonl(log, [
                *success_rows(trace_id="old-project", start_ms=1000),
                {
                    "event": "app_launched",
                    "automation_session_id": "fresh-launch",
                    "timestamp_ms": 5000,
                    "status": "ok",
                },
            ])
            result = self.run_analyzer(log, "--latest-trace")

        self.assertEqual(result.returncode, 5)
        payload = json.loads(result.stdout)
        self.assertEqual(payload["status"], "not_observed")
        self.assertIn("no_current_project_reopen_attempt", payload["failures"])
        self.assertIsNone(payload["selected_trace_id"])
        self.assertEqual(payload["selected_event_count"], 0)
        self.assertEqual(payload["latest_app_launch_timestamp_ms"], 5000)
        self.assertEqual(
            payload["stale_trace_ids_ignored_after_latest_app_launch"],
            ["old-project"],
        )
        self.assertEqual(
            payload["reopen_type_matrix"]["recent_project_open"]["status"],
            "not_observed",
        )

    def test_latest_trace_accepts_project_trace_after_latest_app_launch(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            log = Path(temp) / "fresh-project-after-launch.jsonl"
            write_jsonl(log, [
                *success_rows(trace_id="old-project", start_ms=1000),
                {
                    "event": "app_launched",
                    "automation_session_id": "fresh-launch",
                    "timestamp_ms": 5000,
                    "status": "ok",
                },
                *success_rows(trace_id="fresh-project", start_ms=6000),
            ])
            result = self.run_analyzer(log, "--latest-trace")

        self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
        payload = json.loads(result.stdout)
        self.assertEqual(payload["selected_trace_id"], "fresh-project")
        self.assertEqual(payload["status"], "passed")
        self.assertEqual(
            payload["stale_trace_ids_ignored_after_latest_app_launch"],
            ["old-project"],
        )

    def test_limited_picker_marks_manual_required(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            log = Path(temp) / "manual.jsonl"
            rows = [
                {"event": "project_loaded", "automation_session_id": "manual", "project_open_trace_id": "manual", "timestamp_ms": 1000, "status": "ok"},
                {"event": "project_photo_video_restore_requested", "automation_session_id": "manual", "project_open_trace_id": "manual", "timestamp_ms": 1010, "status": "requested"},
                {"event": "project_photo_video_restore_failed", "automation_session_id": "manual", "project_open_trace_id": "manual", "timestamp_ms": 1020, "status": "error", "reason": "Selected Photos video was not found."},
                {"event": "photo_library_limited_picker_presented", "automation_session_id": "manual", "project_open_trace_id": "manual", "timestamp_ms": 1030, "context": "project_photo_video_restore"},
            ]
            write_jsonl(log, rows)
            result = self.run_analyzer(log, "--latest-trace")

        self.assertEqual(result.returncode, 5)
        payload = json.loads(result.stdout)
        self.assertEqual(payload["status"], "manual_required")
        self.assertTrue(
            payload["proof_boundary"]["manual_photos_selection_required_when_automation_cannot_drive_picker"]
        )

    def test_session_scoped_project_chain_without_reopen_trace_is_rejected(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            log = Path(temp) / "session-only.jsonl"
            rows = success_rows()
            for row in rows:
                row.pop("project_open_trace_id", None)
            write_jsonl(log, rows)
            result = self.run_analyzer(log, "--latest-trace")

        self.assertEqual(result.returncode, 5)
        payload = json.loads(result.stdout)
        self.assertIn("project_open_trace_id_missing", payload["failures"])
        self.assertFalse(payload["project_reopen_matrix"]["project_open_trace_id_present"])
        self.assertTrue(payload["project_reopen_matrix"]["requires_project_open_trace_id"])


if __name__ == "__main__":
    unittest.main(verbosity=2)
