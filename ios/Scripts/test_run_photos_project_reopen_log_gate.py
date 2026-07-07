#!/usr/bin/env python3

from __future__ import annotations

import os
from pathlib import Path
import subprocess
import tempfile
import textwrap
import unittest


SCRIPT = Path(__file__).with_name("run_photos_project_reopen_log_gate.sh")


class PhotosProjectReopenLogGateWrapperTests(unittest.TestCase):
    def run_gate(
        self,
        *,
        output_dir: Path,
        collect_script: Path | None = None,
        dry_run: bool = False,
        device_id: str | None = "fixture-device",
    ) -> subprocess.CompletedProcess[str]:
        env = os.environ.copy()
        env["OUTPUT_DIR"] = str(output_dir)
        if device_id is None:
            env.pop("DEVICE_ID", None)
        else:
            env["DEVICE_ID"] = device_id
        if collect_script is not None:
            env["COLLECT_DEVICE_AUTOMATION_LOG_SCRIPT"] = str(collect_script)
        if dry_run:
            env["DRY_RUN"] = "1"
        return subprocess.run(
            [str(SCRIPT)],
            check=False,
            text=True,
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            env=env,
        )

    def write_collect_script(self, path: Path, body: str) -> Path:
        path.write_text(
            "#!/usr/bin/env bash\n"
            "set -euo pipefail\n"
            "mkdir -p \"$OUTPUT_DIR\"\n"
            f"{body}\n",
            encoding="utf-8",
        )
        path.chmod(0o755)
        return path

    def test_shell_script_has_valid_bash_syntax(self) -> None:
        result = subprocess.run(
            ["bash", "-n", str(SCRIPT)],
            check=False,
            text=True,
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
        )
        self.assertEqual(result.returncode, 0, result.stderr)

    def test_missing_device_id_is_fail_closed_by_contract(self) -> None:
        source = SCRIPT.read_text(encoding="utf-8")
        self.assertIn("DEVICE_ID is not set. Connected devices:", source)
        self.assertIn("list_connected_devices", source)
        self.assertIn("exit 2", source)

    def test_dry_run_prints_collect_and_analyze_commands_without_collecting(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            output_dir = Path(temp) / "automation"
            fake_collect = Path(temp) / "fake_collect.sh"
            result = self.run_gate(
                output_dir=output_dir,
                collect_script=fake_collect,
                dry_run=True,
            )

        self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
        self.assertIn("DRY_RUN=1", result.stdout)
        self.assertIn("STABLE_LOG_COPY=1", result.stdout)
        self.assertIn(str(fake_collect), result.stdout)
        self.assertIn("analyze_photos_project_reopen_log.py", result.stdout)
        self.assertIn("--latest-trace", result.stdout)
        self.assertIn("photos-project-reopen-proof-latest.jsonl", result.stdout)
        self.assertIn("photos-project-reopen-proof-input.jsonl", result.stdout)

    def test_successful_project_reopen_passes_after_collection(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            output_dir = Path(temp) / "automation"
            env_log = Path(temp) / "collector-env.txt"
            collect_script = self.write_collect_script(
                Path(temp) / "collect.sh",
                textwrap.dedent(
                    f"""
                    printf 'DEVICE_ID=%s\\nDEVICE_LABEL=%s\\nSTABLE_LOG_COPY=%s\\n' "$DEVICE_ID" "$DEVICE_LABEL" "$STABLE_LOG_COPY" > {env_log}
                    cat > "$OUTPUT_DIR/20260707-030000-${{DEVICE_LABEL}}-latest.jsonl" <<'JSONL'
                    {{"event":"recent_project_opened","automation_session_id":"launch-session","project_open_trace_id":"project-reopen","timestamp_ms":1000,"status":"requested"}}
                    {{"event":"project_loaded","automation_session_id":"launch-session","project_open_trace_id":"project-reopen","timestamp_ms":1010,"status":"ok"}}
                    {{"event":"project_photo_video_restore_requested","automation_session_id":"launch-session","project_open_trace_id":"project-reopen","timestamp_ms":1020,"source":"photo_library_project","status":"requested"}}
                    {{"event":"project_photo_video_loaded","automation_session_id":"launch-session","project_open_trace_id":"project-reopen","timestamp_ms":1040,"source":"photo_library","playback_source":"photos_project_restore","status":"ok","is_player_ready":true}}
                    {{"event":"project_photo_video_restored","automation_session_id":"launch-session","project_open_trace_id":"project-reopen","timestamp_ms":1055,"source":"photo_library_project","status":"ok","is_player_ready":true,"nle_runtime_attached_clip_count":2,"nle_video_clip_count":2}}
                    {{"event":"nle_photo_library_runtime_asset_attached","automation_session_id":"launch-session","project_open_trace_id":"project-reopen","timestamp_ms":1070,"status":"ok","attached_clip_count":2}}
                    {{"event":"nle_multisource_composition_rebuild_completed","automation_session_id":"launch-session","project_open_trace_id":"project-reopen","timestamp_ms":1130,"status":"ok","is_player_ready":true,"item_status":"ready_to_play","composition_rebuild_elapsed_ms":40}}
                    {{"event":"nle_multisource_player_ready","automation_session_id":"launch-session","project_open_trace_id":"project-reopen","timestamp_ms":1140,"status":"ready","player_ready":true,"item_status":"ready_to_play"}}
                    JSONL
                    : > "$OUTPUT_DIR/20260707-030000-${{DEVICE_LABEL}}-input.jsonl"
                    """
                ).strip(),
            )
            result = self.run_gate(output_dir=output_dir, collect_script=collect_script)

            self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
            self.assertIn("classification: passed_multiclip_nle_ready", result.stdout)
            self.assertIn("Analyzer exit status: 0", result.stdout)
            self.assertIn("DEVICE_ID=fixture-device", env_log.read_text(encoding="utf-8"))
            self.assertIn("DEVICE_LABEL=photos-project-reopen-proof", env_log.read_text(encoding="utf-8"))
            self.assertIn("STABLE_LOG_COPY=1", env_log.read_text(encoding="utf-8"))
            self.assertTrue(
                (output_dir / "20260707-030000-photos-project-reopen-proof-latest-photos-project-reopen-analysis.json").exists()
            )

    def test_recovered_project_level_fallback_reports_recovered_classification(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            output_dir = Path(temp) / "automation"
            collect_script = self.write_collect_script(
                Path(temp) / "collect.sh",
                textwrap.dedent(
                    """
                    cat > "$OUTPUT_DIR/20260707-030100-${DEVICE_LABEL}-latest.jsonl" <<'JSONL'
                    {"event":"recent_project_opened","automation_session_id":"launch-session","project_open_trace_id":"project-reopen","timestamp_ms":1000,"status":"requested"}
                    {"event":"project_loaded","automation_session_id":"launch-session","project_open_trace_id":"project-reopen","timestamp_ms":1010,"status":"ok"}
                    {"event":"project_photo_video_restore_requested","automation_session_id":"launch-session","project_open_trace_id":"project-reopen","timestamp_ms":1020,"source":"photo_library_project","status":"requested"}
                    {"event":"nle_multisource_composition_rebuild_skipped","automation_session_id":"launch-session","project_open_trace_id":"project-reopen","timestamp_ms":1030,"status":"missing_runtime_asset","missing_clip_ids":"clip_0_001,clip_0_001_cut_3269"}
                    {"event":"project_photo_video_loaded","automation_session_id":"launch-session","project_open_trace_id":"project-reopen","timestamp_ms":1040,"source":"photo_library","playback_source":"photos_project_restore","status":"ok","is_player_ready":true}
                    {"event":"project_photo_video_restored","automation_session_id":"launch-session","project_open_trace_id":"project-reopen","timestamp_ms":1055,"source":"photo_library_project","status":"ok","is_player_ready":true,"nle_runtime_attached_clip_count":2,"nle_video_clip_count":2}
                    {"event":"nle_photo_library_runtime_reattachment_completed","automation_session_id":"launch-session","project_open_trace_id":"project-reopen","timestamp_ms":1070,"status":"recovered_project_level_fallback","reattached_clip_count":0,"failed_clip_count":2,"project_level_fallback_attached_clip_count":2}
                    {"event":"nle_multisource_composition_rebuild_completed","automation_session_id":"launch-session","project_open_trace_id":"project-reopen","timestamp_ms":1130,"status":"ok","is_player_ready":true,"item_status":"ready_to_play","composition_rebuild_elapsed_ms":40}
                    {"event":"nle_multisource_player_ready","automation_session_id":"launch-session","project_open_trace_id":"project-reopen","timestamp_ms":1140,"status":"ready","player_ready":true,"item_status":"ready_to_play"}
                    JSONL
                    : > "$OUTPUT_DIR/20260707-030100-${DEVICE_LABEL}-input.jsonl"
                    """
                ).strip(),
            )
            result = self.run_gate(output_dir=output_dir, collect_script=collect_script)

        self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
        self.assertIn(
            "classification: passed_multiclip_nle_ready_recovered_project_level_fallback",
            result.stdout,
        )

    def test_successful_single_clip_project_reopen_reports_direct_ready(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            output_dir = Path(temp) / "automation"
            collect_script = self.write_collect_script(
                Path(temp) / "collect.sh",
                textwrap.dedent(
                    """
                    cat > "$OUTPUT_DIR/20260707-030500-${DEVICE_LABEL}-latest.jsonl" <<'JSONL'
                    {"event":"recent_project_opened","automation_session_id":"launch-session","project_open_trace_id":"single-reopen","timestamp_ms":1000,"status":"requested"}
                    {"event":"project_loaded","automation_session_id":"launch-session","project_open_trace_id":"single-reopen","timestamp_ms":1010,"status":"ok"}
                    {"event":"project_photo_video_restore_requested","automation_session_id":"launch-session","project_open_trace_id":"single-reopen","timestamp_ms":1020,"source":"photo_library_project","status":"requested"}
                    {"event":"project_photo_video_loaded","automation_session_id":"launch-session","project_open_trace_id":"single-reopen","timestamp_ms":1040,"source":"photo_library","playback_source":"photos_project_restore","status":"ok","is_player_ready":true}
                    {"event":"project_photo_video_restored","automation_session_id":"launch-session","project_open_trace_id":"single-reopen","timestamp_ms":1055,"source":"photo_library_project","status":"no_nle_video_clips","runtime_attachment_status":"no_nle_video_clips","is_player_ready":true,"nle_runtime_attached_clip_count":0,"nle_video_clip_count":0}
                    {"event":"project_photo_video_player_ready","automation_session_id":"launch-session","project_open_trace_id":"single-reopen","timestamp_ms":1140,"source":"photo_library_project","status":"ready","player_ready":true,"item_status":"ready_to_play"}
                    JSONL
                    : > "$OUTPUT_DIR/20260707-030500-${DEVICE_LABEL}-input.jsonl"
                    """
                ).strip(),
            )
            result = self.run_gate(output_dir=output_dir, collect_script=collect_script)

        self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
        self.assertIn("classification: passed_single_clip_direct_ready", result.stdout)

    def test_no_current_reopen_attempt_blocks(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            output_dir = Path(temp) / "automation"
            collect_script = self.write_collect_script(
                Path(temp) / "collect.sh",
                textwrap.dedent(
                    """
                    cat > "$OUTPUT_DIR/20260707-031000-${DEVICE_LABEL}-latest.jsonl" <<'JSONL'
                    {"event":"app_launched","automation_session_id":"launch-only","timestamp_ms":1000,"status":"ok"}
                    JSONL
                    : > "$OUTPUT_DIR/20260707-031000-${DEVICE_LABEL}-input.jsonl"
                    """
                ).strip(),
            )
            result = self.run_gate(output_dir=output_dir, collect_script=collect_script)

        self.assertEqual(result.returncode, 5, result.stderr + result.stdout)
        self.assertIn("blocked_no_current_reopen_attempt", result.stdout + result.stderr)

    def test_direct_picker_control_only_blocks(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            output_dir = Path(temp) / "automation"
            collect_script = self.write_collect_script(
                Path(temp) / "collect.sh",
                textwrap.dedent(
                    """
                    cat > "$OUTPUT_DIR/20260707-032000-${DEVICE_LABEL}-latest.jsonl" <<'JSONL'
                    {"event":"photo_video_open_requested","automation_session_id":"picker","timestamp_ms":1000,"status":"requested"}
                    {"event":"photo_video_loaded","automation_session_id":"picker","timestamp_ms":1100,"status":"ok","is_player_ready":true}
                    JSONL
                    : > "$OUTPUT_DIR/20260707-032000-${DEVICE_LABEL}-input.jsonl"
                    """
                ).strip(),
            )
            result = self.run_gate(output_dir=output_dir, collect_script=collect_script)

        self.assertEqual(result.returncode, 5, result.stderr + result.stdout)
        self.assertIn("blocked_direct_picker_control_only", result.stdout + result.stderr)

    def test_missing_input_log_fails_closed(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            output_dir = Path(temp) / "automation"
            collect_script = self.write_collect_script(
                Path(temp) / "collect.sh",
                textwrap.dedent(
                    """
                    cat > "$OUTPUT_DIR/20260707-033000-${DEVICE_LABEL}-latest.jsonl" <<'JSONL'
                    {"event":"project_loaded","automation_session_id":"project-reopen","timestamp_ms":1000,"status":"ok"}
                    JSONL
                    """
                ).strip(),
            )
            result = self.run_gate(output_dir=output_dir, collect_script=collect_script)

        self.assertEqual(result.returncode, 4, result.stderr + result.stdout)
        self.assertIn("No fresh interaction input log", result.stderr)

    def test_session_id_only_reopen_chain_fails_closed(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            output_dir = Path(temp) / "automation"
            collect_script = self.write_collect_script(
                Path(temp) / "collect.sh",
                textwrap.dedent(
                    """
                    cat > "$OUTPUT_DIR/20260707-034000-${DEVICE_LABEL}-latest.jsonl" <<'JSONL'
                    {"event":"recent_project_opened","automation_session_id":"launch-session","timestamp_ms":1000,"status":"requested"}
                    {"event":"project_loaded","automation_session_id":"launch-session","timestamp_ms":1010,"status":"ok"}
                    {"event":"project_photo_video_restore_requested","automation_session_id":"launch-session","timestamp_ms":1020,"source":"photo_library_project","status":"requested"}
                    {"event":"project_photo_video_loaded","automation_session_id":"launch-session","timestamp_ms":1040,"source":"photo_library","playback_source":"photos_project_restore","status":"ok","is_player_ready":true}
                    {"event":"project_photo_video_restored","automation_session_id":"launch-session","timestamp_ms":1055,"source":"photo_library_project","status":"ok","is_player_ready":true,"nle_runtime_attached_clip_count":2,"nle_video_clip_count":2}
                    {"event":"nle_photo_library_runtime_asset_attached","automation_session_id":"launch-session","timestamp_ms":1070,"status":"ok","attached_clip_count":2}
                    {"event":"nle_multisource_composition_rebuild_completed","automation_session_id":"launch-session","timestamp_ms":1130,"status":"ok","is_player_ready":true,"item_status":"ready_to_play","composition_rebuild_elapsed_ms":40}
                    {"event":"nle_multisource_player_ready","automation_session_id":"launch-session","timestamp_ms":1140,"status":"ready","player_ready":true,"item_status":"ready_to_play"}
                    JSONL
                    : > "$OUTPUT_DIR/20260707-034000-${DEVICE_LABEL}-input.jsonl"
                    """
                ).strip(),
            )
            result = self.run_gate(output_dir=output_dir, collect_script=collect_script)

        self.assertEqual(result.returncode, 5, result.stderr + result.stdout)
        self.assertIn("failed_project_open_trace_id_missing", result.stdout)

    def test_missing_nle_player_ready_marker_fails_closed(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            output_dir = Path(temp) / "automation"
            collect_script = self.write_collect_script(
                Path(temp) / "collect.sh",
                textwrap.dedent(
                    """
                    cat > "$OUTPUT_DIR/20260707-035000-${DEVICE_LABEL}-latest.jsonl" <<'JSONL'
                    {"event":"recent_project_opened","automation_session_id":"launch-session","project_open_trace_id":"project-reopen","timestamp_ms":1000,"status":"requested"}
                    {"event":"project_loaded","automation_session_id":"launch-session","project_open_trace_id":"project-reopen","timestamp_ms":1010,"status":"ok"}
                    {"event":"project_photo_video_restore_requested","automation_session_id":"launch-session","project_open_trace_id":"project-reopen","timestamp_ms":1020,"source":"photo_library_project","status":"requested"}
                    {"event":"project_photo_video_loaded","automation_session_id":"launch-session","project_open_trace_id":"project-reopen","timestamp_ms":1040,"source":"photo_library","playback_source":"photos_project_restore","status":"ok","is_player_ready":true}
                    {"event":"project_photo_video_restored","automation_session_id":"launch-session","project_open_trace_id":"project-reopen","timestamp_ms":1055,"source":"photo_library_project","status":"ok","is_player_ready":true,"nle_runtime_attached_clip_count":2,"nle_video_clip_count":2}
                    {"event":"nle_photo_library_runtime_asset_attached","automation_session_id":"launch-session","project_open_trace_id":"project-reopen","timestamp_ms":1070,"status":"ok","attached_clip_count":2}
                    {"event":"nle_multisource_composition_rebuild_completed","automation_session_id":"launch-session","project_open_trace_id":"project-reopen","timestamp_ms":1130,"status":"ok","is_player_ready":true,"item_status":"ready_to_play","composition_rebuild_elapsed_ms":40}
                    JSONL
                    : > "$OUTPUT_DIR/20260707-035000-${DEVICE_LABEL}-input.jsonl"
                    """
                ).strip(),
            )
            result = self.run_gate(output_dir=output_dir, collect_script=collect_script)

        self.assertEqual(result.returncode, 5, result.stderr + result.stdout)
        self.assertIn("failed_nle_multisource_player_ready_missing", result.stdout)


if __name__ == "__main__":
    unittest.main(verbosity=2)
