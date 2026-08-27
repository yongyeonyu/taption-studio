#!/usr/bin/env python3
from __future__ import annotations

import json
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest


SCRIPT = Path(__file__).with_name("analyze_beta_device_test.py")


class AnalyzeBetaDeviceTestTests(unittest.TestCase):
    def run_analyzer(self, records: list[dict], *args: str) -> subprocess.CompletedProcess[str]:
        with tempfile.TemporaryDirectory() as temp:
            log_path = Path(temp) / "proof.jsonl"
            log_path.write_text(
                "".join(json.dumps(record, sort_keys=True) + "\n" for record in records),
                encoding="utf-8",
            )
            return subprocess.run(
                [
                    sys.executable,
                    str(SCRIPT),
                    "--log",
                    str(log_path),
                    "--require-ok",
                    *args,
                ],
                check=False,
                text=True,
                capture_output=True,
            )

    def whisper_recognition_started_record(
        self,
        *,
        model_id: str = "small_multilingual",
        progress_fraction: float = 0.08,
        progress_visible: bool = True,
        installed_version: str | None = None,
        available_version: str | None = None,
    ) -> dict:
        record = {
            "event": "whisper_recognition_started",
            "model_id": model_id,
            "progress_accessibility_id": "progress.stt_recognition",
            "progress_fraction": progress_fraction,
            "progress_sample_after_render_turn": True,
            "progress_surface": "bottom_menu",
            "progress_visible": progress_visible,
            "status": "success",
        }
        if installed_version is not None:
            record["installed_version"] = installed_version
        if available_version is not None:
            record["available_version"] = available_version
        return record

    def blank_subtitle_assertion(
        self,
        *,
        close_required: bool = True,
        used_paired_subtitle: bool = True,
        subtitle_count_before_close: int = 4,
        subtitle_count_after_close: int = 0,
    ) -> dict:
        return {
            "assertion": "stt_menu_pair_subtitles_closed_before_generation",
            "blank_state_status": "blank_state_ready",
            "close_required": close_required,
            "event": "beta_device_test_assertion",
            "status": "ok",
            "subtitle_count_after_close": subtitle_count_after_close,
            "subtitle_count_before_close": subtitle_count_before_close,
            "used_paired_subtitle": used_paired_subtitle,
            "video_still_loaded": True,
        }

    def close_indicator_visual_contract_assertion(
        self,
        *,
        red_dim_opacity: float = 0.50,
        red_dim_inside_hit_target: bool = True,
        interface_orientation: str = "",
        viewport_orientation: str = "",
        required_interface_orientation: str = "",
        required_interface_orientation_passed: bool = True,
    ) -> dict:
        return {
            "assertion": "close_indicator_red_dim_visual_contract",
            "event": "beta_device_test_assertion",
            "interface_orientation": interface_orientation,
            "hit_target_size": 34.0,
            "loaded_subtitle_visible": True,
            "loaded_video_visible": True,
            "preserves_close_action": True,
            "preserves_z_index": True,
            "probe_status": "ok",
            "proof_kind": "shared_view_contract_plus_loaded_snapshot",
            "red_dim_diameter": 24.0,
            "red_dim_inside_hit_target": red_dim_inside_hit_target,
            "red_dim_opacity": red_dim_opacity,
            "red_dim_scope": "x_indicator_only",
            "required_interface_orientation": required_interface_orientation,
            "required_interface_orientation_passed": required_interface_orientation_passed,
            "shared_view_type": "EditorCloseIndicatorView",
            "snapshot_covers_loaded_video_and_subtitle": True,
            "snapshot_label": "basic_video_loaded",
            "status": "ok",
            "subtitle_close_control_identifier": "button.subtitle_editor.close_subtitles",
            "symbol_size": 13.0,
            "video_close_control_identifier": "button.video.close",
            "viewport_orientation": viewport_orientation,
        }

    def visual_snapshot_record(
        self,
        *,
        label: str = "basic_video_loaded",
        interface_orientation: str = "portrait",
        viewport_orientation: str = "portrait",
        required_interface_orientation: str = "portrait",
        required_interface_orientation_passed: bool = True,
    ) -> dict:
        return {
            "event": "beta_device_test_visual_snapshot",
            "filename": f"beta-device-test-{label}.png",
            "interface_orientation": interface_orientation,
            "label": label,
            "required_interface_orientation": required_interface_orientation,
            "required_interface_orientation_passed": required_interface_orientation_passed,
            "status": "ok",
            "viewport_orientation": viewport_orientation,
        }

    def test_encoded_video_matrix_fields_are_preserved_in_summary(self) -> None:
        result = self.run_analyzer([
            {
                "event": "beta_device_test_completed",
                "status": "ok",
                "workflow": "burned_subtitle_export",
                "export_mode": "burned",
                "audio_mode": "edited_aac",
                "expected_codec": "hevc",
                "output_codec_fourcc": "hvc1",
                "source_audio_track_count": 1,
                "output_audio_track_count": 1,
                "source_audio_codec_fourcc": "lpcm",
                "output_audio_codec_fourcc": "aac ",
                "audio_contract_preserved": True,
                "audio_passthrough_format_matches": False,
                "alpha_channel_preserved": True,
                "alpha_frame_probe_count": 3,
                "alpha_frame_pass_count": 3,
                "cancellation_clean": True,
            }
        ])

        self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
        summary = json.loads(result.stdout)
        self.assertEqual(summary["encoded_video_export_mode"], "burned")
        self.assertEqual(summary["encoded_video_audio_mode"], "edited_aac")
        self.assertEqual(summary["encoded_video_expected_codec"], "hevc")
        self.assertEqual(summary["encoded_video_output_codec_fourcc"], "hvc1")
        self.assertEqual(summary["encoded_video_source_audio_codec_fourcc"], "lpcm")
        self.assertEqual(summary["encoded_video_output_audio_codec_fourcc"], "aac ")
        self.assertTrue(summary["encoded_video_alpha_channel_preserved"])
        self.assertEqual(summary["encoded_video_alpha_frame_probe_count"], 3)
        self.assertEqual(summary["encoded_video_alpha_frame_pass_count"], 3)
        self.assertTrue(summary["encoded_video_cancellation_clean"])

    def test_encoded_video_codec_mismatch_fails_even_when_completed_claims_ok(self) -> None:
        result = self.run_analyzer([{
            "event": "beta_device_test_completed",
            "status": "ok",
            "workflow": "burned_subtitle_export",
            "export_mode": "burned",
            "audio_mode": "passthrough",
            "expected_codec": "h264",
            "output_codec_fourcc": "hvc1",
            "source_audio_track_count": 1,
            "output_audio_track_count": 1,
            "source_audio_codec_fourcc": "aac ",
            "output_audio_codec_fourcc": "aac ",
            "audio_contract_preserved": True,
            "audio_passthrough_format_matches": True,
            "cancellation_clean": True,
        }])

        self.assertNotEqual(result.returncode, 0)
        summary = json.loads(result.stdout)
        self.assertIn(
            "encoded_video_codec_mismatch:h264:hvc1",
            summary["failures"],
        )

    def test_alpha_requires_three_passing_frames(self) -> None:
        result = self.run_analyzer([{
            "event": "beta_device_test_completed",
            "status": "ok",
            "workflow": "burned_subtitle_export",
            "export_mode": "alpha",
            "audio_mode": "passthrough",
            "expected_codec": "hevc",
            "output_codec_fourcc": "hvc1",
            "source_audio_track_count": 1,
            "output_audio_track_count": 0,
            "source_audio_codec_fourcc": "aac ",
            "output_audio_codec_fourcc": "",
            "audio_contract_preserved": True,
            "alpha_channel_preserved": True,
            "alpha_frame_probe_count": 2,
            "alpha_frame_pass_count": 2,
            "cancellation_clean": True,
        }])

        self.assertNotEqual(result.returncode, 0)
        summary = json.loads(result.stdout)
        self.assertIn(
            "encoded_video_alpha_multiframe_contract_failed",
            summary["failures"],
        )

    def test_alpha_requires_three_samples_at_each_of_three_cues(self) -> None:
        result = self.run_analyzer([{
            "event": "beta_device_test_completed",
            "status": "ok",
            "workflow": "burned_subtitle_export",
            "export_mode": "alpha",
            "audio_mode": "passthrough",
            "expected_codec": "hevc",
            "output_codec_fourcc": "hvc1",
            "source_audio_track_count": 1,
            "output_audio_track_count": 0,
            "source_audio_codec_fourcc": "aac ",
            "output_audio_codec_fourcc": "",
            "audio_contract_preserved": True,
            "alpha_channel_preserved": True,
            "alpha_frame_probe_count": 3,
            "alpha_frame_pass_count": 3,
            "alpha_sample_count": 8,
            "alpha_sample_pass_count": 8,
            "cancellation_clean": True,
        }])

        self.assertNotEqual(result.returncode, 0)
        summary = json.loads(result.stdout)
        self.assertEqual(summary["encoded_video_alpha_sample_count"], 8)
        self.assertEqual(summary["encoded_video_alpha_sample_pass_count"], 8)
        self.assertIn(
            "encoded_video_alpha_multiframe_contract_failed",
            summary["failures"],
        )

    def test_alpha_accepts_three_passing_samples_at_each_of_three_cues(self) -> None:
        result = self.run_analyzer([{
            "event": "beta_device_test_completed",
            "status": "ok",
            "workflow": "burned_subtitle_export",
            "export_mode": "alpha",
            "audio_mode": "passthrough",
            "expected_codec": "hevc",
            "output_codec_fourcc": "hvc1",
            "source_audio_track_count": 1,
            "output_audio_track_count": 0,
            "source_audio_codec_fourcc": "aac ",
            "output_audio_codec_fourcc": "",
            "audio_contract_preserved": True,
            "alpha_channel_preserved": True,
            "alpha_frame_probe_count": 3,
            "alpha_frame_pass_count": 3,
            "alpha_sample_count": 9,
            "alpha_sample_pass_count": 9,
            "cancellation_clean": True,
        }])

        self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
        summary = json.loads(result.stdout)
        self.assertEqual(summary["encoded_video_alpha_sample_count"], 9)
        self.assertEqual(summary["encoded_video_alpha_sample_pass_count"], 9)

    def test_forced_hardware_unavailable_requires_failure_and_notice(self) -> None:
        result = self.run_analyzer([{
            "event": "beta_device_test_completed",
            "status": "ok",
            "workflow": "burned_subtitle_export",
            "hardware_unavailable_expected": True,
            "hardware_unavailable_failed_closed": False,
            "hardware_unavailable_notice_visible": True,
        }])

        self.assertNotEqual(result.returncode, 0)
        summary = json.loads(result.stdout)
        self.assertIn(
            "encoded_video_hardware_unavailable_not_failed_closed",
            summary["failures"],
        )

    def test_background_cut_detection_sample_count_failure_is_separated(self) -> None:
        result = self.run_analyzer([
            {
                "assertion": "background_cut_detection",
                "event": "beta_device_test_assertion",
                "failure_category": "simulator_sample_count",
                "failure_reason": "sample_count_missing",
                "runtime_environment": "simulator",
                "sample_count": 0,
                "sample_count_passed": False,
                "scan_status": "ok",
                "status": "failed",
                "terminal_status_passed": True,
            },
            {
                "event": "beta_device_test_completed",
                "status": "ok",
            },
        ])

        self.assertEqual(result.returncode, 1)
        payload = json.loads(result.stdout)
        self.assertEqual(payload["background_cut_detection_assertion_count"], 1)
        self.assertEqual(payload["background_cut_detection_sample_count_failure_count"], 1)
        self.assertEqual(payload["background_cut_detection_app_logic_failure_count"], 0)
        self.assertIn("assertion_failure_count_1", payload["failures"])

    def test_background_cut_detection_app_logic_failure_is_separated(self) -> None:
        result = self.run_analyzer([
            {
                "assertion": "background_cut_detection",
                "event": "beta_device_test_assertion",
                "failure_category": "app_logic",
                "failure_reason": "non_terminal_status",
                "runtime_environment": "device",
                "sample_count": 6,
                "sample_count_passed": True,
                "scan_status": "running",
                "status": "failed",
                "terminal_status_passed": False,
            },
            {
                "event": "beta_device_test_completed",
                "status": "ok",
            },
        ])

        self.assertEqual(result.returncode, 1)
        payload = json.loads(result.stdout)
        self.assertEqual(payload["background_cut_detection_assertion_count"], 1)
        self.assertEqual(payload["background_cut_detection_sample_count_failure_count"], 0)
        self.assertEqual(payload["background_cut_detection_app_logic_failure_count"], 1)
        self.assertIn("assertion_failure_count_1", payload["failures"])

    def test_stt_needs_bundled_speech_sample_skip_is_intentional(self) -> None:
        # An STT real-recognition plan over the synthetic SILENT fixture with no
        # bundled speech sample records a terminal `skipped` /
        # `needs_bundled_speech_sample`. Its own pre-skip failed live-snapshot
        # assertion must NOT fail the verdict (is_intentional_skip exemption),
        # mirroring the AV1 `needs_bundled_av1_asset` skip.
        result = self.run_analyzer([
            {
                "assertion": "stt_installed_small_live_subtitle_snapshot",
                "event": "beta_device_test_assertion",
                "status": "waiting",
                "visible_generated_row_count": 0,
                "workflow": "stt_installed_small_prewarm",
            },
            {
                "event": "beta_device_test_stt_installed_small_prewarm_completed",
                "reason": "needs_bundled_speech_sample",
                "status": "skipped",
                "workflow": "stt_installed_small_prewarm",
            },
            {
                "event": "beta_device_test_completed",
                "reason": "needs_bundled_speech_sample",
                "status": "skipped",
                "workflow": "stt_installed_small_prewarm",
            },
        ])

        self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
        payload = json.loads(result.stdout)
        self.assertEqual(payload["failures"], [])

    def test_stt_needs_installed_whisper_model_skip_is_intentional(self) -> None:
        # No installed Whisper model (runtime download unavailable/offline): the
        # STT plan records a terminal `skipped` / `needs_installed_whisper_model`.
        result = self.run_analyzer([
            {
                "assertion": "stt_installed_small_model_available",
                "event": "beta_device_test_assertion",
                "status": "failed",
                "workflow": "stt_large_document_picker_repro",
            },
            {
                "event": "beta_device_test_stt_installed_small_prewarm_completed",
                "reason": "needs_installed_whisper_model",
                "status": "skipped",
                "workflow": "stt_large_document_picker_repro",
            },
            {
                "event": "beta_device_test_completed",
                "reason": "needs_installed_whisper_model",
                "status": "skipped",
                "workflow": "stt_large_document_picker_repro",
            },
        ])

        self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
        payload = json.loads(result.stdout)
        self.assertEqual(payload["failures"], [])

    def test_close_indicator_visual_contract_accepts_red_dim_behind_x(self) -> None:
        result = self.run_analyzer([
            self.close_indicator_visual_contract_assertion(),
            {
                "event": "beta_device_test_completed",
                "status": "ok",
            },
        ],
            "--require-close-indicator-red-dim-visual-contract",
        )

        self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
        payload = json.loads(result.stdout)
        self.assertTrue(payload["close_indicator_visual_contract_required"])
        self.assertTrue(payload["close_indicator_visual_contract_present"])
        self.assertTrue(payload["close_indicator_visual_contract_passed"])

    def test_close_indicator_visual_contract_rejects_wrong_dim_opacity(self) -> None:
        result = self.run_analyzer([
            self.close_indicator_visual_contract_assertion(red_dim_opacity=1.0),
            {
                "event": "beta_device_test_completed",
                "status": "ok",
            },
        ],
            "--require-close-indicator-red-dim-visual-contract",
        )

        self.assertEqual(result.returncode, 1)
        payload = json.loads(result.stdout)
        self.assertIn(
            "close_indicator_red_dim_visual_contract_red_dim_opacity_1.0_expected_0.5",
            payload["failures"],
        )

    def test_portrait_loaded_video_snapshot_accepts_matching_orientation(self) -> None:
        result = self.run_analyzer([
            self.visual_snapshot_record(),
            self.close_indicator_visual_contract_assertion(
                interface_orientation="portrait",
                viewport_orientation="portrait",
                required_interface_orientation="portrait",
                required_interface_orientation_passed=True,
            ),
            {
                "event": "beta_device_test_completed",
                "status": "ok",
            },
        ],
            "--require-close-indicator-red-dim-visual-contract",
            "--require-portrait-loaded-video-snapshot",
        )

        self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
        payload = json.loads(result.stdout)
        self.assertTrue(payload["portrait_loaded_video_snapshot_required"])
        self.assertEqual(payload["portrait_loaded_video_snapshot_count"], 1)
        self.assertTrue(payload["close_indicator_visual_contract_passed"])

    def test_portrait_loaded_video_snapshot_rejects_landscape_snapshot(self) -> None:
        result = self.run_analyzer([
            self.visual_snapshot_record(
                interface_orientation="landscape_left",
                viewport_orientation="landscape",
                required_interface_orientation_passed=False,
            ),
            self.close_indicator_visual_contract_assertion(
                interface_orientation="landscape_left",
                viewport_orientation="landscape",
                required_interface_orientation="portrait",
                required_interface_orientation_passed=False,
            ),
            {
                "event": "beta_device_test_completed",
                "status": "ok",
            },
        ],
            "--require-close-indicator-red-dim-visual-contract",
            "--require-portrait-loaded-video-snapshot",
        )

        self.assertEqual(result.returncode, 1)
        payload = json.loads(result.stdout)
        self.assertIn("missing_portrait_basic_video_loaded_snapshot", payload["failures"])
        self.assertIn("close_indicator_visual_contract_not_portrait", payload["failures"])

    def test_media_open_waveform_vad_auto_start_accepts_started_and_loaded_evidence(self) -> None:
        result = self.run_analyzer([
            {
                "event": "waveform_speech_region_auto_start_requested",
                "speech_region_request_id": "speech-region-request",
                "status": "starting_on_media_open",
                "waveform_request_id": "waveform-request",
            },
            {
                "async": True,
                "event": "waveform_speech_region_load_started",
                "filename": "clip.mp4",
                "status": "loading",
            },
            {
                "async": True,
                "event": "waveform_load_started",
                "filename": "clip.mp4",
                "status": "loading",
            },
            {
                "cache_level_count": 1,
                "duration": 12.0,
                "elapsed_ms": 90,
                "event": "waveform_partial_loaded",
                "peak_count": 96,
                "status": "partial",
            },
            {
                "event": "beta_device_test_completed",
                "status": "ok",
            },
        ],
            "--require-media-open-waveform-vad-auto-start",
        )

        self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
        payload = json.loads(result.stdout)
        self.assertEqual(payload["waveform_speech_region_auto_start_requested_count"], 1)
        self.assertEqual(payload["waveform_speech_region_load_started_count"], 1)
        self.assertEqual(payload["waveform_load_started_count"], 1)
        self.assertEqual(payload["waveform_partial_loaded_count"], 1)
        self.assertEqual(payload["waveform_visible_partial_loaded_count"], 1)
        self.assertTrue(payload["media_open_waveform_vad_auto_start_required"])

    def test_media_open_waveform_vad_auto_start_rejects_progress_only_partial(self) -> None:
        result = self.run_analyzer([
            {
                "event": "waveform_speech_region_auto_start_requested",
                "speech_region_request_id": "speech-region-request",
                "status": "starting_on_media_open",
                "waveform_request_id": "waveform-request",
            },
            {
                "async": True,
                "event": "waveform_speech_region_load_started",
                "filename": "clip.mp4",
                "status": "loading",
            },
            {
                "async": True,
                "event": "waveform_load_started",
                "filename": "clip.mp4",
                "status": "loading",
            },
            {
                "cache_level_count": 0,
                "duration": 12.0,
                "elapsed_ms": 90,
                "event": "waveform_partial_loaded",
                "peak_count": 96,
                "render_applied": False,
                "status": "partial",
            },
            {
                "event": "beta_device_test_completed",
                "status": "ok",
            },
        ],
            "--require-media-open-waveform-vad-auto-start",
        )

        self.assertEqual(result.returncode, 1)
        payload = json.loads(result.stdout)
        self.assertEqual(payload["waveform_partial_loaded_count"], 1)
        self.assertEqual(payload["waveform_visible_partial_loaded_count"], 0)
        self.assertIn("missing_waveform_visible_or_final_loaded", payload["failures"])

    def test_media_open_waveform_vad_auto_start_accepts_state_assertion(self) -> None:
        result = self.run_analyzer([
            {
                "assertion": "media_open_waveform_vad_auto_start",
                "event": "beta_device_test_assertion",
                "proof_kind": "state_route_plus_media_open_schedule",
                "speech_region_started_or_available": True,
                "speech_region_state": "loading 0%",
                "status": "ok",
                "vad_enabled": True,
                "waveform_started_or_available": True,
                "waveform_state": "loading",
            },
            {
                "event": "beta_device_test_completed",
                "status": "ok",
            },
        ],
            "--require-media-open-waveform-vad-auto-start",
        )

        self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
        payload = json.loads(result.stdout)
        self.assertEqual(payload["media_open_waveform_vad_auto_start_assertion_count"], 1)
        self.assertTrue(payload["media_open_waveform_vad_auto_start_assertion_passed"])

    def test_media_open_waveform_vad_idle_accepts_state_assertion(self) -> None:
        result = self.run_analyzer([
            {
                "assertion": "media_open_waveform_vad_idle",
                "event": "beta_device_test_assertion",
                "proof_kind": "state_route_plus_media_open_idle",
                "speech_region_idle_on_media_open": True,
                "speech_region_range_count": 0,
                "speech_region_started_or_available": False,
                "speech_region_state": "idle",
                "status": "ok",
                "vad_enabled": True,
                "waveform_started_or_available": True,
                "waveform_state": "loading",
            },
            {
                "event": "beta_device_test_completed",
                "status": "ok",
            },
        ],
            "--require-media-open-waveform-vad-idle",
        )

        self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
        payload = json.loads(result.stdout)
        self.assertEqual(payload["media_open_waveform_vad_idle_assertion_count"], 1)
        self.assertTrue(payload["media_open_waveform_vad_idle_assertion_passed"])
        self.assertTrue(payload["media_open_waveform_vad_idle_passed"])

    def test_media_open_waveform_vad_idle_rejects_auto_start(self) -> None:
        result = self.run_analyzer([
            {
                "event": "waveform_speech_region_auto_start_requested",
                "speech_region_request_id": "speech-region-request",
                "status": "starting_on_media_open",
                "waveform_request_id": "waveform-request",
            },
            {
                "async": True,
                "event": "waveform_speech_region_load_started",
                "filename": "clip.mp4",
                "status": "loading",
            },
            {
                "async": True,
                "event": "waveform_load_started",
                "filename": "clip.mp4",
                "status": "loading",
            },
            {
                "event": "beta_device_test_completed",
                "status": "ok",
            },
        ],
            "--require-media-open-waveform-vad-idle",
        )

        self.assertEqual(result.returncode, 1)
        payload = json.loads(result.stdout)
        self.assertIn("unexpected_waveform_speech_region_auto_start_requested", payload["failures"])
        self.assertIn("unexpected_waveform_speech_region_load_started", payload["failures"])

    def test_portrait_media_open_waveform_vad_auto_start_requires_portrait_and_vad(self) -> None:
        result = self.run_analyzer([
            self.visual_snapshot_record(),
            {
                "assertion": "media_open_waveform_vad_auto_start",
                "event": "beta_device_test_assertion",
                "proof_kind": "state_route_plus_media_open_schedule",
                "speech_region_started_or_available": True,
                "speech_region_state": "loading 0%",
                "status": "ok",
                "vad_enabled": True,
                "waveform_started_or_available": True,
                "waveform_state": "loading",
            },
            {
                "event": "beta_device_test_completed",
                "status": "ok",
            },
        ],
            "--require-portrait-media-open-waveform-vad-auto-start",
        )

        self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
        payload = json.loads(result.stdout)
        self.assertTrue(payload["portrait_media_open_waveform_vad_auto_start_required"])
        self.assertTrue(payload["portrait_media_open_waveform_vad_auto_start_passed"])

    def test_portrait_media_open_waveform_vad_idle_requires_portrait_and_idle(self) -> None:
        result = self.run_analyzer([
            self.visual_snapshot_record(),
            {
                "assertion": "media_open_waveform_vad_idle",
                "event": "beta_device_test_assertion",
                "proof_kind": "state_route_plus_media_open_idle",
                "speech_region_idle_on_media_open": True,
                "speech_region_range_count": 0,
                "speech_region_started_or_available": False,
                "speech_region_state": "idle",
                "status": "ok",
                "vad_enabled": True,
                "waveform_started_or_available": True,
                "waveform_state": "loading",
            },
            {
                "event": "beta_device_test_completed",
                "status": "ok",
            },
        ],
            "--require-portrait-media-open-waveform-vad-idle",
        )

        self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
        payload = json.loads(result.stdout)
        self.assertTrue(payload["portrait_media_open_waveform_vad_idle_required"])
        self.assertTrue(payload["portrait_media_open_waveform_vad_idle_passed"])

    def test_portrait_media_open_waveform_vad_auto_start_rejects_landscape_snapshot(self) -> None:
        result = self.run_analyzer([
            self.visual_snapshot_record(
                interface_orientation="landscape_left",
                viewport_orientation="landscape",
                required_interface_orientation_passed=False,
            ),
            {
                "assertion": "media_open_waveform_vad_auto_start",
                "event": "beta_device_test_assertion",
                "proof_kind": "state_route_plus_media_open_schedule",
                "speech_region_started_or_available": True,
                "speech_region_state": "loading 0%",
                "status": "ok",
                "vad_enabled": True,
                "waveform_started_or_available": True,
                "waveform_state": "loading",
            },
            {
                "event": "beta_device_test_completed",
                "status": "ok",
            },
        ],
            "--require-portrait-media-open-waveform-vad-auto-start",
        )

        self.assertEqual(result.returncode, 1)
        payload = json.loads(result.stdout)
        self.assertIn(
            "missing_portrait_basic_video_loaded_snapshot_for_waveform_vad",
            payload["failures"],
        )

    def test_portrait_media_open_waveform_vad_auto_start_rejects_missing_vad(self) -> None:
        result = self.run_analyzer([
            self.visual_snapshot_record(),
            {
                "event": "beta_device_test_completed",
                "status": "ok",
            },
        ],
            "--require-portrait-media-open-waveform-vad-auto-start",
        )

        self.assertEqual(result.returncode, 1)
        payload = json.loads(result.stdout)
        self.assertIn("missing_portrait_media_open_waveform_vad_auto_start", payload["failures"])

    def test_portrait_real_device_keyboard_and_touch_target_gates_pass(self) -> None:
        result = self.run_analyzer([
            self.visual_snapshot_record(label="real_device_09_edit_mode_subtitle_editor"),
            self.visual_snapshot_record(label="real_device_14_layout_visual_probe"),
            {
                "assertion": "real_device_edit_mode_subtitle_editor_focus",
                "event": "beta_device_test_assertion",
                "probe_surface": "subtitleEditor",
                "status": "ok",
            },
            {
                "active_subtitle_id": "segment-a",
                "assertion": "real_device_edit_mode_playback_highlight",
                "event": "beta_device_test_assertion",
                "selected_subtitle_id": "segment-a",
                "status": "ok",
            },
            {
                "assertion": "real_device_keyboard_hide_routes",
                "event": "beta_device_test_assertion",
                "normal_mode_after_stopped_hide_model": True,
                "playback_continued_before_hide_model": True,
                "status": "ok",
            },
            {
                "assertion": "real_device_subtitle_editor_drag_and_resize_handle_visual_probe",
                "editing_l_handle_touch_target_height": 96,
                "editing_l_handle_touch_target_width": 96,
                "event": "beta_device_test_assertion",
                "l_handle_editing_visible_l_shape_covered": True,
                "l_handle_hit_test_priority": "frontmost_l_handle",
                "l_handle_normal_visible_l_shape_covered": True,
                "l_handle_topmost_z_index": 10000,
                "normal_l_handle_touch_target_height": 44,
                "normal_l_handle_touch_target_width": 44,
                "status": "ok",
            },
            {
                "event": "beta_device_test_completed",
                "status": "ok",
            },
        ],
            "--require-portrait-real-device-keyboard-flow",
            "--require-portrait-touch-target-overlap-proof",
        )

        self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
        payload = json.loads(result.stdout)
        self.assertTrue(payload["portrait_real_device_keyboard_flow_passed"])
        self.assertTrue(payload["portrait_touch_target_overlap_passed"])

    def test_portrait_real_device_keyboard_gate_rejects_missing_hide_route(self) -> None:
        result = self.run_analyzer([
            self.visual_snapshot_record(label="real_device_09_edit_mode_subtitle_editor"),
            {
                "assertion": "real_device_edit_mode_subtitle_editor_focus",
                "event": "beta_device_test_assertion",
                "probe_surface": "subtitleEditor",
                "status": "ok",
            },
            {
                "active_subtitle_id": "segment-a",
                "assertion": "real_device_edit_mode_playback_highlight",
                "event": "beta_device_test_assertion",
                "selected_subtitle_id": "segment-a",
                "status": "ok",
            },
            {
                "event": "beta_device_test_completed",
                "status": "ok",
            },
        ],
            "--require-portrait-real-device-keyboard-flow",
        )

        self.assertEqual(result.returncode, 1)
        payload = json.loads(result.stdout)
        self.assertIn("missing_portrait_real_device_keyboard_hide_routes", payload["failures"])

    def test_portrait_touch_target_gate_rejects_small_editing_target(self) -> None:
        result = self.run_analyzer([
            self.visual_snapshot_record(label="real_device_14_layout_visual_probe"),
            {
                "assertion": "real_device_subtitle_editor_drag_and_resize_handle_visual_probe",
                "editing_l_handle_touch_target_height": 80,
                "editing_l_handle_touch_target_width": 80,
                "event": "beta_device_test_assertion",
                "l_handle_editing_visible_l_shape_covered": True,
                "l_handle_hit_test_priority": "frontmost_l_handle",
                "l_handle_normal_visible_l_shape_covered": True,
                "l_handle_topmost_z_index": 10000,
                "normal_l_handle_touch_target_height": 44,
                "normal_l_handle_touch_target_width": 44,
                "status": "ok",
            },
            {
                "event": "beta_device_test_completed",
                "status": "ok",
            },
        ],
            "--require-portrait-touch-target-overlap-proof",
        )

        self.assertEqual(result.returncode, 1)
        payload = json.loads(result.stdout)
        self.assertIn("missing_portrait_touch_target_overlap_assertion", payload["failures"])

    def test_media_open_waveform_vad_auto_start_rejects_missing_vad_start(self) -> None:
        result = self.run_analyzer([
            {
                "async": True,
                "event": "waveform_load_started",
                "filename": "clip.mp4",
                "status": "loading",
            },
            {
                "event": "waveform_loaded",
                "peak_count": 96,
                "status": "ok",
            },
            {
                "event": "beta_device_test_completed",
                "status": "ok",
            },
        ],
            "--require-media-open-waveform-vad-auto-start",
        )

        self.assertEqual(result.returncode, 1)
        payload = json.loads(result.stdout)
        self.assertIn("missing_waveform_speech_region_auto_start_requested", payload["failures"])
        self.assertIn("missing_waveform_speech_region_load_started", payload["failures"])

    def test_speech_recognition_requires_blank_subtitle_assertion(self) -> None:
        result = self.run_analyzer([
            {
                "event": "beta_device_test_requested",
                "test_plan": "speech_recognition",
                "status": "started",
            },
            {
                "event": "beta_device_test_completed",
                "status": "ok",
            },
        ])

        self.assertEqual(result.returncode, 1)
        payload = json.loads(result.stdout)
        self.assertIn(
            "missing_assertion_speech_recognition_blank_subtitle_state_before_generation",
            payload["failures"],
        )

    def test_stt_menu_blank_subtitle_assertion_requires_paired_close_fields(self) -> None:
        result = self.run_analyzer([
            {
                "event": "beta_device_test_requested",
                "test_plan": "stt_menu_actions",
                "status": "started",
            },
            {
                "assertion": "stt_menu_pair_subtitles_closed_before_generation",
                "blank_state_status": "blank_state_ready",
                "close_required": True,
                "event": "beta_device_test_assertion",
                "status": "ok",
                "subtitle_count_after_close": 0,
                "subtitle_count_before_close": 4,
                "used_paired_subtitle": True,
                "video_still_loaded": True,
            },
            {
                "event": "beta_device_test_completed",
                "status": "ok",
            },
        ])

        self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
        payload = json.loads(result.stdout)
        self.assertEqual(payload["required_blank_state_assertions"], [
            "stt_menu_pair_subtitles_closed_before_generation",
        ])
        self.assertTrue(payload["blank_state_required_passed"])

    def test_installed_small_prewarm_plan_requires_blank_subtitle_assertion(self) -> None:
        result = self.run_analyzer([
            {
                "event": "beta_device_test_requested",
                "test_plan": "stt_installed_small_prewarm",
                "status": "started",
            },
            {
                "assertion": "stt_menu_pair_subtitles_closed_before_generation",
                "blank_state_status": "blank_state_ready",
                "close_required": True,
                "event": "beta_device_test_assertion",
                "status": "ok",
                "subtitle_count_after_close": 0,
                "subtitle_count_before_close": 4,
                "used_paired_subtitle": True,
                "video_still_loaded": True,
            },
            {
                "event": "whisper_menu_model_recognition_prepare_completed",
                "model_id": "small_multilingual",
                "recognition_prepare_source": "prewarm_task",
                "recognition_prepare_cache_hit": True,
                "status": "ok",
            },
            {
                "event": "beta_device_test_completed",
                "status": "ok",
            },
        ],
            "--require-whisper-menu-prepare-proof",
            "--expected-whisper-menu-prepare-source",
            "prewarm_task",
            "--require-whisper-menu-prepare-cache-hit",
            "--expected-whisper-menu-prepare-model-id",
            "small_multilingual",
        )

        self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
        payload = json.loads(result.stdout)
        self.assertEqual(payload["required_blank_state_assertions"], [
            "stt_menu_pair_subtitles_closed_before_generation",
        ])
        self.assertEqual(payload["matching_whisper_menu_prepare_record_count"], 1)
        self.assertTrue(payload["blank_state_required_passed"])

    def test_model_lifecycle_relaunch_requires_all_three_models_without_download(self) -> None:
        records = [
            {
                "event": "beta_device_test_requested",
                "test_plan": "stt_model_lifecycle_relaunch",
                "status": "started",
            },
        ]
        for model_id in ("small_multilingual", "medium_multilingual", "large_multilingual"):
            records.append({
                "assertion": f"stt_model_lifecycle_post_relaunch_model_available_{model_id}",
                "download_attempted_in_plan": False,
                "event": "beta_device_test_assertion",
                "install_info_checksum_present": True,
                "installed_after_hydrate": True,
                "model_directory_complete": True,
                "model_id": model_id,
                "status": "ok",
            })
        records.extend([
            {
                "event": "beta_device_test_stt_model_lifecycle_relaunch_completed",
                "post_relaunch_all_models_available": True,
                "post_relaunch_download_started_count": 0,
                "status": "ok",
            },
            {
                "event": "beta_device_test_completed",
                "status": "ok",
            },
        ])

        result = self.run_analyzer(
            records,
            "--require-whisper-model-lifecycle-post-relaunch",
        )

        self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
        payload = json.loads(result.stdout)
        self.assertEqual(payload["stt_model_lifecycle_post_relaunch_completed_count"], 1)
        self.assertEqual(payload["stt_model_lifecycle_post_relaunch_download_event_count"], 0)
        self.assertEqual(payload["stt_model_lifecycle_post_relaunch_ok_model_ids"], [
            "large_multilingual",
            "medium_multilingual",
            "small_multilingual",
        ])

    def test_model_lifecycle_relaunch_rejects_missing_medium_or_download_event(self) -> None:
        result = self.run_analyzer(
            [
                {
                    "event": "beta_device_test_requested",
                    "test_plan": "stt_model_lifecycle_relaunch",
                    "status": "started",
                },
                {
                    "assertion": "stt_model_lifecycle_post_relaunch_model_available_small_multilingual",
                    "download_attempted_in_plan": False,
                    "event": "beta_device_test_assertion",
                    "install_info_checksum_present": True,
                    "installed_after_hydrate": True,
                    "model_directory_complete": True,
                    "model_id": "small_multilingual",
                    "status": "ok",
                },
                {
                    "event": "whisper_menu_model_download_completed",
                    "model_id": "small_multilingual",
                    "status": "ok",
                },
                {
                    "event": "beta_device_test_stt_model_lifecycle_relaunch_completed",
                    "post_relaunch_all_models_available": False,
                    "post_relaunch_download_started_count": 1,
                    "status": "failed",
                },
                {
                    "event": "beta_device_test_completed",
                    "status": "failed",
                },
            ],
            "--require-whisper-model-lifecycle-post-relaunch",
        )

        self.assertEqual(result.returncode, 1)
        payload = json.loads(result.stdout)
        self.assertIn("completed_status_failed", payload["failures"])
        self.assertIn(
            "stt_model_lifecycle_post_relaunch_missing_models_large_multilingual,medium_multilingual",
            payload["failures"],
        )
        self.assertIn(
            "stt_model_lifecycle_post_relaunch_download_event_count_1",
            payload["failures"],
        )

    def test_medium_manifest_download_rejection_gate_requires_exact_reason(self) -> None:
        result = self.run_analyzer(
            [
                {
                    "event": "beta_device_test_requested",
                    "test_plan": "stt_installed_small_prewarm",
                    "status": "started",
                },
                self.blank_subtitle_assertion(close_required=False, used_paired_subtitle=False),
                {
                    "assertion": "stt_installed_small_model_download_unavailable_medium_multilingual",
                    "download_task_present": False,
                    "event": "beta_device_test_assertion",
                    "manifest_gate_reason": "medium_manifest_missing",
                    "model_gate_reason": "medium_manifest_missing",
                    "model_id": "medium_multilingual",
                    "phase": "failed",
                    "runtime_download_supported": False,
                    "status": "ok",
                    "status_detail": "download_blocked_without_wait",
                },
                {
                    "assertion": "stt_installed_small_model_available",
                    "event": "beta_device_test_assertion",
                    "manifest_gate_blocks_current_operation": True,
                    "manifest_gate_reason": "medium_manifest_missing",
                    "model_directory_complete": False,
                    "model_gate_reason": "medium_manifest_missing",
                    "model_id": "medium_multilingual",
                    "runtime_download_supported": False,
                    "status": "failed",
                },
                {
                    "assertion_failure_count": 1,
                    "event": "beta_device_test_stt_installed_small_prewarm_completed",
                    "model_id": "medium_multilingual",
                    "status": "failed",
                },
                {
                    "assertion_failure_count": 1,
                    "event": "beta_device_test_completed",
                    "model_id": "medium_multilingual",
                    "status": "failed",
                },
            ],
            "--require-medium-manifest-download-rejection",
        )

        self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
        payload = json.loads(result.stdout)
        self.assertEqual(payload["medium_manifest_download_rejection_record_count"], 1)

    def test_medium_manifest_download_rejection_gate_rejects_wrong_reason(self) -> None:
        result = self.run_analyzer(
            [
                {
                    "event": "beta_device_test_requested",
                    "test_plan": "stt_installed_small_prewarm",
                    "status": "started",
                },
                self.blank_subtitle_assertion(close_required=False, used_paired_subtitle=False),
                {
                    "assertion": "stt_installed_small_model_download_unavailable_medium_multilingual",
                    "download_task_present": False,
                    "event": "beta_device_test_assertion",
                    "manifest_gate_reason": "runtime_download_unsupported",
                    "model_gate_reason": "runtime_download_unsupported",
                    "model_id": "medium_multilingual",
                    "phase": "failed",
                    "runtime_download_supported": False,
                    "status": "ok",
                    "status_detail": "download_blocked_without_wait",
                },
                {
                    "event": "beta_device_test_completed",
                    "status": "ok",
                },
            ],
            "--require-medium-manifest-download-rejection",
        )

        self.assertEqual(result.returncode, 1)
        payload = json.loads(result.stdout)
        self.assertIn("missing_medium_manifest_download_rejection", payload["failures"])

    def test_min_subtitle_count_rejects_sparse_nle_playback(self) -> None:
        result = self.run_analyzer(
            [
                {
                    "event": "beta_device_test_requested",
                    "test_plan": "nle_playback",
                    "status": "started",
                },
                {
                    "event": "beta_device_test_completed",
                    "status": "ok",
                    "subtitle_count": 4,
                },
            ],
            "--min-subtitle-count",
            "36",
        )

        self.assertEqual(result.returncode, 1)
        payload = json.loads(result.stdout)
        self.assertEqual(payload["subtitle_count_max"], 4)
        self.assertIn("subtitle_count_below_min_max_4_min_36", payload["failures"])

    def test_whisper_menu_prepare_prewarm_reuse_gate_passes_matching_record(self) -> None:
        result = self.run_analyzer(
            [
                {
                    "event": "beta_device_test_requested",
                    "test_plan": "stt_menu_actions",
                    "status": "started",
                },
                {
                    "assertion": "stt_menu_pair_subtitles_closed_before_generation",
                    "blank_state_status": "blank_state_ready",
                    "close_required": True,
                    "event": "beta_device_test_assertion",
                    "status": "ok",
                    "subtitle_count_after_close": 0,
                    "subtitle_count_before_close": 4,
                    "used_paired_subtitle": True,
                    "video_still_loaded": True,
                },
                {
                    "event": "whisper_menu_model_recognition_prepare_completed",
                    "model_id": "small_multilingual",
                    "recognition_prepare_wait_elapsed_sec": 0.12,
                    "recognition_prepare_source": "prewarm_task",
                    "recognition_prepare_cache_hit": True,
                    "status": "ok",
                },
                {
                    "event": "beta_device_test_completed",
                    "status": "ok",
                },
            ],
            "--require-whisper-menu-prepare-proof",
            "--expected-whisper-menu-prepare-source",
            "prewarm_task",
            "--require-whisper-menu-prepare-cache-hit",
            "--expected-whisper-menu-prepare-model-id",
            "small_multilingual",
        )

        self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
        payload = json.loads(result.stdout)
        self.assertEqual(payload["whisper_menu_prepare_record_count"], 1)
        self.assertEqual(payload["matching_whisper_menu_prepare_record_count"], 1)
        self.assertEqual(payload["whisper_menu_prepare_cache_hit_count"], 1)
        self.assertEqual(payload["whisper_menu_prepare_sources"], ["prewarm_task"])

    def test_whisper_menu_prepare_prewarm_reuse_gate_rejects_direct_prepare(self) -> None:
        result = self.run_analyzer(
            [
                {
                    "event": "beta_device_test_requested",
                    "test_plan": "stt_menu_actions",
                    "status": "started",
                },
                {
                    "assertion": "stt_menu_pair_subtitles_closed_before_generation",
                    "blank_state_status": "blank_state_ready",
                    "close_required": True,
                    "event": "beta_device_test_assertion",
                    "status": "ok",
                    "subtitle_count_after_close": 0,
                    "subtitle_count_before_close": 4,
                    "used_paired_subtitle": True,
                    "video_still_loaded": True,
                },
                {
                    "event": "whisper_menu_model_recognition_prepare_completed",
                    "model_id": "small_multilingual",
                    "recognition_prepare_source": "direct_prepare",
                    "recognition_prepare_cache_hit": False,
                    "status": "ok",
                },
                {
                    "event": "beta_device_test_completed",
                    "status": "ok",
                },
            ],
            "--require-whisper-menu-prepare-proof",
            "--expected-whisper-menu-prepare-source",
            "prewarm_task",
            "--require-whisper-menu-prepare-cache-hit",
            "--expected-whisper-menu-prepare-model-id",
            "small_multilingual",
        )

        self.assertEqual(result.returncode, 1)
        payload = json.loads(result.stdout)
        self.assertEqual(payload["whisper_menu_prepare_record_count"], 1)
        self.assertEqual(payload["matching_whisper_menu_prepare_record_count"], 0)
        self.assertEqual(payload["required_whisper_menu_prepare_source"], "prewarm_task")
        self.assertIn(
            "missing_whisper_menu_model_recognition_prepare_completed",
            payload["failures"],
        )

    def test_installed_small_prewarm_gate_requires_visible_recognition_progress(self) -> None:
        result = self.run_analyzer(
            [
                {
                    "event": "beta_device_test_requested",
                    "test_plan": "stt_installed_small_prewarm",
                    "status": "started",
                },
                {
                    "assertion": "stt_menu_pair_subtitles_closed_before_generation",
                    "blank_state_status": "blank_state_ready",
                    "close_required": True,
                    "event": "beta_device_test_assertion",
                    "status": "ok",
                    "subtitle_count_after_close": 0,
                    "subtitle_count_before_close": 4,
                    "used_paired_subtitle": True,
                    "video_still_loaded": True,
                },
                self.whisper_recognition_started_record(),
                {
                    "event": "whisper_menu_model_recognition_prepare_completed",
                    "model_id": "small_multilingual",
                    "recognition_prepare_wait_elapsed_sec": 0.12,
                    "recognition_prepare_source": "prewarm_task",
                    "recognition_prepare_cache_hit": True,
                    "status": "ok",
                },
                {
                    "event": "beta_device_test_completed",
                    "status": "ok",
                },
            ],
            "--require-whisper-menu-prepare-proof",
            "--expected-whisper-menu-prepare-source",
            "prewarm_task",
            "--require-whisper-menu-prepare-cache-hit",
            "--expected-whisper-menu-prepare-model-id",
            "small_multilingual",
            "--max-whisper-menu-prepare-wait-sec",
            "0.5",
            "--require-whisper-menu-recognition-progress-visible",
        )

        self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
        payload = json.loads(result.stdout)
        self.assertEqual(payload["test_plan"], "stt_installed_small_prewarm")
        self.assertEqual(payload["whisper_menu_recognition_progress_visible_count"], 1)

    def test_installed_small_prewarm_gate_requires_live_snapshot_and_editability(self) -> None:
        result = self.run_analyzer(
            [
                {
                    "event": "beta_device_test_requested",
                    "test_plan": "stt_installed_small_prewarm",
                    "status": "started",
                },
                {
                    "assertion": "stt_menu_pair_subtitles_closed_before_generation",
                    "blank_state_status": "blank_state_ready",
                    "close_required": True,
                    "event": "beta_device_test_assertion",
                    "status": "ok",
                    "subtitle_count_after_close": 0,
                    "subtitle_count_before_close": 4,
                    "used_paired_subtitle": True,
                    "video_still_loaded": True,
                },
                self.whisper_recognition_started_record(),
                {
                    "event": "whisper_menu_model_recognition_prepare_completed",
                    "model_id": "small_multilingual",
                    "recognition_prepare_wait_elapsed_sec": 0.12,
                    "recognition_prepare_source": "prewarm_task",
                    "recognition_prepare_cache_hit": True,
                    "status": "ok",
                },
                {
                    "event": "whisper_progressive_review_snapshot",
                    "live_snapshot_elapsed_sec": 4.2,
                    "one_line_violation_count": 0,
                    "progress_fraction": 0.2,
                    "recognition_task_active": True,
                    "status": "ok",
                    "visible_generated_row_count": 2,
                },
                {
                    "assertion": "stt_installed_small_live_subtitle_editable_before_final",
                    "edited_segment_found": True,
                    "edited_segment_protected": True,
                    "edited_text_hash_matches": True,
                    "event": "beta_device_test_assertion",
                    "recognition_task_active": True,
                    "status": "ok",
                },
                {
                    "event": "beta_device_test_completed",
                    "status": "ok",
                },
            ],
            "--require-whisper-menu-prepare-proof",
            "--expected-whisper-menu-prepare-source",
            "prewarm_task",
            "--require-whisper-menu-prepare-cache-hit",
            "--expected-whisper-menu-prepare-model-id",
            "small_multilingual",
            "--require-whisper-menu-recognition-progress-visible",
            "--require-whisper-progressive-live-snapshot",
            "--require-whisper-progressive-one-line-clean",
            "--require-whisper-progressive-live-editable",
            "--max-whisper-progressive-live-snapshot-sec",
            "10",
        )

        self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
        payload = json.loads(result.stdout)
        self.assertEqual(payload["matching_whisper_progressive_live_snapshot_record_count"], 1)
        self.assertEqual(payload["whisper_progressive_one_line_violation_count_max"], 0)
        self.assertEqual(payload["matching_whisper_progressive_live_editable_record_count"], 1)
        self.assertEqual(payload["whisper_progressive_live_snapshot_elapsed_sec_min"], 4.2)

    def test_installed_small_prewarm_gate_rejects_missing_live_snapshot(self) -> None:
        result = self.run_analyzer(
            [
                {
                    "event": "beta_device_test_requested",
                    "test_plan": "stt_installed_small_prewarm",
                    "status": "started",
                },
                {
                    "assertion": "stt_menu_pair_subtitles_closed_before_generation",
                    "blank_state_status": "blank_state_ready",
                    "close_required": True,
                    "event": "beta_device_test_assertion",
                    "status": "ok",
                    "subtitle_count_after_close": 0,
                    "subtitle_count_before_close": 4,
                    "used_paired_subtitle": True,
                    "video_still_loaded": True,
                },
                self.whisper_recognition_started_record(),
                {
                    "event": "beta_device_test_completed",
                    "status": "ok",
                },
            ],
            "--require-whisper-menu-recognition-progress-visible",
            "--require-whisper-progressive-live-snapshot",
        )

        self.assertEqual(result.returncode, 1)
        payload = json.loads(result.stdout)
        self.assertIn("missing_whisper_progressive_live_snapshot", payload["failures"])

    def test_installed_small_prewarm_gate_rejects_live_snapshot_one_line_violation(self) -> None:
        result = self.run_analyzer(
            [
                {
                    "event": "beta_device_test_requested",
                    "test_plan": "stt_installed_small_prewarm",
                    "status": "started",
                },
                {
                    "event": "whisper_progressive_review_snapshot",
                    "one_line_violation_count": 1,
                    "progress_fraction": 0.25,
                    "recognition_task_active": True,
                    "status": "ok",
                    "visible_generated_row_count": 1,
                },
                {
                    "event": "beta_device_test_completed",
                    "status": "ok",
                },
            ],
            "--require-whisper-progressive-live-snapshot",
            "--require-whisper-progressive-one-line-clean",
        )

        self.assertEqual(result.returncode, 1)
        payload = json.loads(result.stdout)
        self.assertIn("whisper_progressive_one_line_violation_count_1", payload["failures"])

    def test_installed_small_prewarm_gate_rejects_missing_live_editability(self) -> None:
        result = self.run_analyzer(
            [
                {
                    "event": "beta_device_test_requested",
                    "test_plan": "stt_installed_small_prewarm",
                    "status": "started",
                },
                {
                    "event": "whisper_progressive_review_snapshot",
                    "one_line_violation_count": 0,
                    "progress_fraction": 0.25,
                    "recognition_task_active": True,
                    "status": "ok",
                    "visible_generated_row_count": 1,
                },
                {
                    "assertion": "stt_installed_small_live_subtitle_editable_before_final",
                    "edited_segment_found": True,
                    "edited_segment_protected": False,
                    "edited_text_hash_matches": True,
                    "event": "beta_device_test_assertion",
                    "recognition_task_active": True,
                    "status": "ok",
                },
                {
                    "event": "beta_device_test_completed",
                    "status": "ok",
                },
            ],
            "--require-whisper-progressive-live-snapshot",
            "--require-whisper-progressive-live-editable",
        )

        self.assertEqual(result.returncode, 1)
        payload = json.loads(result.stdout)
        self.assertIn("missing_whisper_progressive_live_editable", payload["failures"])

    def test_installed_small_prewarm_gate_requires_ui_responsiveness(self) -> None:
        result = self.run_analyzer(
            [
                {
                    "event": "beta_device_test_requested",
                    "test_plan": "stt_installed_small_prewarm",
                    "status": "started",
                },
                {
                    "assertion": "stt_menu_pair_subtitles_closed_before_generation",
                    "blank_state_status": "blank_state_ready",
                    "close_required": True,
                    "event": "beta_device_test_assertion",
                    "status": "ok",
                    "subtitle_count_after_close": 0,
                    "subtitle_count_before_close": 4,
                    "used_paired_subtitle": True,
                    "video_still_loaded": True,
                },
                {
                    "assertion": "stt_installed_small_prewarm_ui_responsiveness",
                    "event": "beta_device_test_assertion",
                    "main_actor_heartbeat_max_ms": 24.0,
                    "main_actor_heartbeat_p95_ms": 18.5,
                    "main_actor_heartbeat_sample_count": 12,
                    "status": "ok",
                },
                {
                    "event": "beta_device_test_completed",
                    "status": "ok",
                },
            ],
            "--require-whisper-menu-prewarm-ui-responsiveness",
            "--max-whisper-menu-prewarm-heartbeat-p95-ms",
            "50",
            "--max-whisper-menu-prewarm-heartbeat-max-ms",
            "120",
        )

        self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
        payload = json.loads(result.stdout)
        self.assertEqual(payload["whisper_menu_prewarm_ui_responsiveness_record_count"], 1)
        self.assertEqual(payload["matching_whisper_menu_prewarm_ui_responsiveness_record_count"], 1)
        self.assertEqual(payload["main_actor_heartbeat_p95_ms_max"], 18.5)
        self.assertEqual(payload["main_actor_heartbeat_max_ms_max"], 24.0)

    def test_installed_small_prewarm_gate_rejects_slow_ui_responsiveness(self) -> None:
        result = self.run_analyzer(
            [
                {
                    "event": "beta_device_test_requested",
                    "test_plan": "stt_installed_small_prewarm",
                    "status": "started",
                },
                {
                    "assertion": "stt_menu_pair_subtitles_closed_before_generation",
                    "blank_state_status": "blank_state_ready",
                    "close_required": True,
                    "event": "beta_device_test_assertion",
                    "status": "ok",
                    "subtitle_count_after_close": 0,
                    "subtitle_count_before_close": 4,
                    "used_paired_subtitle": True,
                    "video_still_loaded": True,
                },
                {
                    "assertion": "stt_installed_small_prewarm_ui_responsiveness",
                    "event": "beta_device_test_assertion",
                    "main_actor_heartbeat_max_ms": 140.0,
                    "main_actor_heartbeat_p95_ms": 72.0,
                    "main_actor_heartbeat_sample_count": 12,
                    "status": "ok",
                },
                {
                    "event": "beta_device_test_completed",
                    "status": "ok",
                },
            ],
            "--require-whisper-menu-prewarm-ui-responsiveness",
            "--max-whisper-menu-prewarm-heartbeat-p95-ms",
            "50",
            "--max-whisper-menu-prewarm-heartbeat-max-ms",
            "120",
        )

        self.assertEqual(result.returncode, 1)
        payload = json.loads(result.stdout)
        self.assertEqual(payload["main_actor_heartbeat_p95_ms_max"], 72.0)
        self.assertEqual(payload["main_actor_heartbeat_max_ms_max"], 140.0)
        self.assertIn(
            "main_actor_heartbeat_p95_ms too high value=72.0 max=50.0",
            payload["failures"],
        )
        self.assertIn(
            "main_actor_heartbeat_max_ms too high value=140.0 max=120.0",
            payload["failures"],
        )

    def test_installed_small_prewarm_gate_rejects_missing_ui_responsiveness(self) -> None:
        result = self.run_analyzer(
            [
                {
                    "event": "beta_device_test_requested",
                    "test_plan": "stt_installed_small_prewarm",
                    "status": "started",
                },
                {
                    "assertion": "stt_menu_pair_subtitles_closed_before_generation",
                    "blank_state_status": "blank_state_ready",
                    "close_required": True,
                    "event": "beta_device_test_assertion",
                    "status": "ok",
                    "subtitle_count_after_close": 0,
                    "subtitle_count_before_close": 4,
                    "used_paired_subtitle": True,
                    "video_still_loaded": True,
                },
                {
                    "event": "beta_device_test_completed",
                    "status": "ok",
                },
            ],
            "--require-whisper-menu-prewarm-ui-responsiveness",
        )

        self.assertEqual(result.returncode, 1)
        payload = json.loads(result.stdout)
        self.assertIn(
            "missing_stt_installed_small_prewarm_ui_responsiveness",
            payload["failures"],
        )

    def test_installed_small_prewarm_gate_rejects_hidden_recognition_progress(self) -> None:
        result = self.run_analyzer(
            [
                {
                    "event": "beta_device_test_requested",
                    "test_plan": "stt_installed_small_prewarm",
                    "status": "started",
                },
                {
                    "assertion": "stt_menu_pair_subtitles_closed_before_generation",
                    "blank_state_status": "blank_state_ready",
                    "close_required": True,
                    "event": "beta_device_test_assertion",
                    "status": "ok",
                    "subtitle_count_after_close": 0,
                    "subtitle_count_before_close": 4,
                    "used_paired_subtitle": True,
                    "video_still_loaded": True,
                },
                self.whisper_recognition_started_record(
                    progress_fraction=0.0,
                    progress_visible=False,
                ),
                {
                    "event": "whisper_menu_model_recognition_prepare_completed",
                    "model_id": "small_multilingual",
                    "recognition_prepare_wait_elapsed_sec": 0.12,
                    "recognition_prepare_source": "prewarm_task",
                    "recognition_prepare_cache_hit": True,
                    "status": "ok",
                },
                {
                    "event": "beta_device_test_completed",
                    "status": "ok",
                },
            ],
            "--require-whisper-menu-prepare-proof",
            "--expected-whisper-menu-prepare-source",
            "prewarm_task",
            "--require-whisper-menu-prepare-cache-hit",
            "--expected-whisper-menu-prepare-model-id",
            "small_multilingual",
            "--require-whisper-menu-recognition-progress-visible",
        )

        self.assertEqual(result.returncode, 1)
        payload = json.loads(result.stdout)
        self.assertIn(
            "missing_whisper_menu_recognition_started_progress_visible",
            payload["failures"],
        )

    def test_installed_small_prewarm_gate_rejects_slow_prepare_wait(self) -> None:
        result = self.run_analyzer(
            [
                {
                    "event": "beta_device_test_requested",
                    "test_plan": "stt_installed_small_prewarm",
                    "status": "started",
                },
                {
                    "assertion": "stt_menu_pair_subtitles_closed_before_generation",
                    "blank_state_status": "blank_state_ready",
                    "close_required": True,
                    "event": "beta_device_test_assertion",
                    "status": "ok",
                    "subtitle_count_after_close": 0,
                    "subtitle_count_before_close": 4,
                    "used_paired_subtitle": True,
                    "video_still_loaded": True,
                },
                self.whisper_recognition_started_record(),
                {
                    "event": "whisper_menu_model_recognition_prepare_completed",
                    "model_id": "small_multilingual",
                    "recognition_prepare_wait_elapsed_sec": 1.25,
                    "recognition_prepare_source": "prewarm_task",
                    "recognition_prepare_cache_hit": True,
                    "status": "ok",
                },
                {
                    "event": "beta_device_test_completed",
                    "status": "ok",
                },
            ],
            "--require-whisper-menu-prepare-proof",
            "--expected-whisper-menu-prepare-source",
            "prewarm_task",
            "--require-whisper-menu-prepare-cache-hit",
            "--expected-whisper-menu-prepare-model-id",
            "small_multilingual",
            "--max-whisper-menu-prepare-wait-sec",
            "0.5",
            "--require-whisper-menu-recognition-progress-visible",
        )

        self.assertEqual(result.returncode, 1)
        payload = json.loads(result.stdout)
        self.assertEqual(payload["whisper_menu_prepare_wait_elapsed_sec_max"], 1.25)
        self.assertIn(
            "whisper_menu_prepare_wait_elapsed_sec too high value=1.25 max=0.5",
            payload["failures"],
        )

    def test_large_stt_gate_accepts_version_and_post_completion_playback(self) -> None:
        result = self.run_analyzer(
            [
                {
                    "event": "beta_device_test_requested",
                    "test_plan": "stt_large_document_picker_repro",
                    "status": "started",
                },
                self.blank_subtitle_assertion(
                    close_required=False,
                    used_paired_subtitle=False,
                    subtitle_count_before_close=24,
                ),
                {
                    "assertion": "stt_installed_small_model_available",
                    "event": "beta_device_test_assertion",
                    "installed_before_test": True,
                    "model_id": "large_multilingual",
                    "status": "ok",
                },
                self.whisper_recognition_started_record(
                    model_id="large_multilingual",
                    progress_fraction=0.12,
                    installed_version="CoreML-large_multilingual-v1",
                    available_version="CoreML-large_multilingual-v1",
                ),
                {
                    "event": "whisper_menu_recognition_background_lane_started",
                    "model_id": "large_multilingual",
                    "resource_governor_edit_active": False,
                    "resource_governor_playback_active": False,
                    "shared_clip_audio_cache_task_priority": "utility_heavy_model",
                    "status": "started",
                },
                {
                    "event": "whisper_progressive_review_snapshot",
                    "live_snapshot_elapsed_sec": 8.4,
                    "one_line_violation_count": 0,
                    "progress_fraction": 0.3,
                    "recognition_task_active": True,
                    "real_time_factor": 0.2,
                    "resource_governor_edit_active": False,
                    "resource_governor_playback_active": False,
                    "resource_governor_policy": "standard",
                    "resource_governor_throttled": False,
                    "resource_governor_worker_count": 2,
                    "resource_governor_edit_active_during_recognition": False,
                    "resource_governor_playback_active_during_recognition": True,
                    "resource_governor_throttle_policy_during_recognition": "interactive_throttle",
                    "resource_governor_throttled_during_recognition": True,
                    "resource_governor_worker_count_during_recognition": 1,
                    "runtime_audio_extraction_elapsed_sec": 0.1,
                    "runtime_clip_audio_cache_elapsed_sec": 0.3,
                    "runtime_clip_audio_cache_used": True,
                    "runtime_vad_elapsed_sec": 0.12,
                    "runtime_transcription_elapsed_sec": 0.8,
                    "status": "ok",
                    "vad_range_count": 3,
                    "vad_runtime_status": "complete",
                    "vad_shared_clip_audio_cache_elapsed_sec": 0.3,
                    "vad_uses_shared_clip_audio_cache": True,
                    "visible_generated_row_count": 3,
                },
                {
                    "assertion": "stt_installed_small_live_subtitle_editable_before_final",
                    "edited_segment_found": True,
                    "edited_segment_protected": True,
                    "edited_text_hash_matches": True,
                    "event": "beta_device_test_assertion",
                    "recognition_task_active": True,
                    "status": "ok",
                },
                {
                    "assertion": "stt_playback_subtitle_editor_follow_during_recognition",
                    "event": "beta_device_test_assertion",
                    "playback_active": True,
                    "playback_controller_active": True,
                    "playback_follow_active_subtitle_id": "segment-1",
                    "playback_follow_selected_subtitle_id": "segment-1",
                    "playback_follow_segment_id": "segment-1",
                    "playback_subtitle_editor_follow_active": True,
                    "recognition_task_active": True,
                    "status": "ok",
                },
                {
                    "assertion": "stt_large_post_completion_playback_responsive",
                    "event": "beta_device_test_assertion",
                    "main_actor_heartbeat_max_ms": 42.0,
                    "main_actor_heartbeat_p95_ms": 20.0,
                    "playback_active_after_start": True,
                    "playback_follow_active_subtitle_id": "segment-1",
                    "playback_follow_selected_subtitle_id": "segment-1",
                    "playback_follow_segment_id": "segment-1",
                    "playback_subtitle_editor_follow_active": True,
                    "playback_start_latency_ms": 180.0,
                    "status": "ok",
                },
                {
                    "event": "beta_device_test_completed",
                    "status": "ok",
                },
            ],
            "--expected-whisper-menu-prepare-model-id",
            "large_multilingual",
            "--require-whisper-menu-recognition-progress-visible",
            "--require-whisper-background-lane-priority",
            "--expected-whisper-background-task-priority",
            "utility_heavy_model",
            "--require-whisper-model-installed-before-test",
            "--require-whisper-model-version-info",
            "--require-whisper-progressive-live-snapshot",
            "--require-whisper-progressive-one-line-clean",
            "--require-whisper-progressive-live-editable",
            "--require-whisper-runtime-metrics",
            "--require-whisper-vad-runtime",
            "--require-whisper-resource-governor-throttle",
            "--require-stt-large-post-completion-playback",
            "--max-stt-large-playback-start-latency-ms",
            "250",
            "--max-stt-large-playback-heartbeat-p95-ms",
            "50",
            "--max-stt-large-playback-heartbeat-max-ms",
            "120",
        )

        self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
        payload = json.loads(result.stdout)
        self.assertEqual(payload["required_blank_state_assertions"], [
            "stt_menu_pair_subtitles_closed_before_generation",
        ])
        self.assertEqual(payload["whisper_model_installed_before_test_record_count"], 1)
        self.assertEqual(payload["whisper_runtime_metric_complete_record_count"], 1)
        self.assertEqual(payload["whisper_clip_audio_cache_used_record_count"], 1)
        self.assertEqual(payload["whisper_clip_audio_cache_elapsed_sec_max"], 0.3)
        self.assertEqual(payload["whisper_vad_runtime_complete_record_count"], 1)
        self.assertEqual(payload["whisper_vad_shared_clip_audio_cache_record_count"], 1)
        self.assertEqual(payload["whisper_resource_governor_throttle_record_count"], 1)
        self.assertEqual(payload["matching_whisper_background_lane_priority_record_count"], 1)
        self.assertEqual(payload["expected_whisper_background_task_priority"], "utility_heavy_model")
        self.assertEqual(payload["stt_playback_subtitle_editor_follow_record_count"], 2)
        self.assertEqual(
            payload["stt_playback_subtitle_editor_follow_during_recognition_record_count"],
            1,
        )
        self.assertEqual(payload["whisper_model_version_info_record_count"], 1)
        self.assertEqual(payload["matching_stt_large_post_completion_playback_record_count"], 1)
        self.assertEqual(payload["stt_large_playback_start_latency_ms_max"], 180.0)

    def test_large_stt_gate_rejects_missing_background_lane_priority(self) -> None:
        result = self.run_analyzer(
            [
                {
                    "event": "beta_device_test_requested",
                    "test_plan": "stt_large_document_picker_repro",
                    "status": "started",
                },
                self.whisper_recognition_started_record(
                    model_id="large_multilingual",
                    progress_fraction=0.12,
                    installed_version="CoreML-large_multilingual-v1",
                    available_version="CoreML-large_multilingual-v1",
                ),
                {
                    "event": "whisper_menu_recognition_background_lane_started",
                    "model_id": "large_multilingual",
                    "shared_clip_audio_cache_task_priority": "user_initiated_waiting",
                    "status": "started",
                },
                {
                    "event": "beta_device_test_completed",
                    "status": "ok",
                },
            ],
            "--expected-whisper-menu-prepare-model-id",
            "large_multilingual",
            "--require-whisper-background-lane-priority",
            "--expected-whisper-background-task-priority",
            "utility_heavy_model",
        )

        self.assertEqual(result.returncode, 1)
        payload = json.loads(result.stdout)
        self.assertEqual(payload["whisper_background_lane_record_count"], 1)
        self.assertEqual(payload["matching_whisper_background_lane_record_count"], 1)
        self.assertEqual(payload["matching_whisper_background_lane_priority_record_count"], 0)
        self.assertIn("missing_whisper_background_lane_priority_record", payload["failures"])

    def test_large_stt_gate_rejects_missing_persisted_model_and_slow_playback(self) -> None:
        result = self.run_analyzer(
            [
                {
                    "event": "beta_device_test_requested",
                    "test_plan": "stt_large_document_picker_repro",
                    "status": "started",
                },
                self.blank_subtitle_assertion(
                    close_required=False,
                    used_paired_subtitle=False,
                    subtitle_count_before_close=24,
                ),
                self.whisper_recognition_started_record(
                    model_id="large_multilingual",
                    progress_fraction=0.2,
                ),
                {
                    "assertion": "stt_large_post_completion_playback_responsive",
                    "event": "beta_device_test_assertion",
                    "main_actor_heartbeat_max_ms": 160.0,
                    "main_actor_heartbeat_p95_ms": 61.0,
                    "playback_active_after_start": True,
                    "playback_start_latency_ms": 310.0,
                    "status": "ok",
                },
                {
                    "event": "beta_device_test_completed",
                    "status": "ok",
                },
            ],
            "--expected-whisper-menu-prepare-model-id",
            "large_multilingual",
            "--require-whisper-model-installed-before-test",
            "--require-whisper-model-version-info",
            "--require-stt-large-post-completion-playback",
            "--max-stt-large-playback-start-latency-ms",
            "250",
            "--max-stt-large-playback-heartbeat-p95-ms",
            "50",
            "--max-stt-large-playback-heartbeat-max-ms",
            "120",
        )

        self.assertEqual(result.returncode, 1)
        payload = json.loads(result.stdout)
        self.assertIn("missing_whisper_model_installed_before_test", payload["failures"])
        self.assertIn("missing_whisper_model_version_info", payload["failures"])
        self.assertIn(
            "stt_large_playback_start_latency_ms too high value=310.0 max=250.0",
            payload["failures"],
        )
        self.assertIn(
            "stt_large_playback_heartbeat_p95_ms too high value=61.0 max=50.0",
            payload["failures"],
        )
        self.assertIn(
            "stt_large_playback_heartbeat_max_ms too high value=160.0 max=120.0",
            payload["failures"],
        )

    def test_failed_large_stt_playback_assertion_preserves_measured_values(self) -> None:
        result = self.run_analyzer(
            [
                {
                    "event": "beta_device_test_requested",
                    "test_plan": "stt_large_document_picker_repro",
                    "status": "started",
                },
                self.blank_subtitle_assertion(
                    close_required=False,
                    used_paired_subtitle=False,
                ),
                {
                    "assertion": "stt_large_post_completion_playback_responsive",
                    "event": "beta_device_test_assertion",
                    "main_actor_heartbeat_max_ms": 255.0,
                    "main_actor_heartbeat_p95_ms": 67.0,
                    "playback_active_after_start": True,
                    "playback_start_latency_ms": 23.0,
                    "status": "failed",
                },
                {
                    "event": "beta_device_test_completed",
                    "status": "ok",
                },
            ],
            "--require-stt-large-post-completion-playback",
            "--max-stt-large-playback-start-latency-ms",
            "250",
            "--max-stt-large-playback-heartbeat-p95-ms",
            "50",
            "--max-stt-large-playback-heartbeat-max-ms",
            "120",
        )

        self.assertEqual(result.returncode, 1)
        payload = json.loads(result.stdout)
        self.assertEqual(payload["stt_large_post_completion_playback_record_count"], 1)
        self.assertEqual(payload["matching_stt_large_post_completion_playback_record_count"], 0)
        self.assertEqual(payload["measured_stt_large_post_completion_playback_record_count"], 1)
        self.assertNotIn("missing_stt_large_post_completion_playback", payload["failures"])
        self.assertEqual(payload["stt_large_playback_start_latency_ms_max"], 23.0)
        self.assertEqual(payload["stt_large_playback_heartbeat_p95_ms_max"], 67.0)
        self.assertEqual(payload["stt_large_playback_heartbeat_max_ms_max"], 255.0)

    def test_required_media_filename_prefix_rejects_default_fixture(self) -> None:
        result = self.run_analyzer(
            [
                {
                    "event": "beta_device_test_requested",
                    "media_filename": "taption-heydealer-first180s.mp4",
                    "test_plan": "stt_large_document_picker_repro",
                    "status": "started",
                },
                {
                    "event": "beta_device_test_completed",
                    "status": "ok",
                },
            ],
            "--required-media-filename-prefix",
            "디자인_주행성능_안정성까지",
        )

        self.assertEqual(result.returncode, 1)
        payload = json.loads(result.stdout)
        self.assertIn(
            "media_filename_prefix_mismatch "
            "filename=taption-heydealer-first180s.mp4 "
            "prefix=디자인_주행성능_안정성까지",
            payload["failures"],
        )

    def test_required_media_filename_prefix_normalizes_unicode(self) -> None:
        decomposed_filename = "내프로젝트5_664MB.mp4"
        composed_prefix = "내프로젝트5"
        result = self.run_analyzer(
            [
                {
                    "event": "beta_device_test_requested",
                    "media_filename": decomposed_filename,
                    "test_plan": "stt_large_document_picker_repro",
                    "status": "started",
                },
                self.blank_subtitle_assertion(
                    close_required=False,
                    used_paired_subtitle=False,
                ),
                {
                    "event": "beta_device_test_completed",
                    "status": "ok",
                },
            ],
            "--required-media-filename-prefix",
            composed_prefix,
        )

        self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
        payload = json.loads(result.stdout)
        self.assertEqual(payload["media_filename"], decomposed_filename)
        self.assertEqual(payload["required_media_filename_prefix"], composed_prefix)



    def adaptive_budget_record(
        self,
        *,
        stage: str = "critical",
        shedding: int = 2,
        forced: bool = True,
        workers: int = 1,
    ) -> dict:
        return {
            "event": "adaptive_resource_budget_changed",
            "reason": "signal_change",
            "memory_pressure_stage": stage,
            "cache_shedding_level": shedding,
            "forced_stage": forced,
            "analysis_worker_count": workers,
            "analysis_task_priority": "background",
        }

    def test_adaptive_resource_stage_gate_accepts_forced_stage_run(self) -> None:
        result = self.run_analyzer(
            [
                self.adaptive_budget_record(stage="critical", shedding=2, forced=True),
                {"event": "beta_device_test_completed", "status": "ok"},
            ],
            "--require-adaptive-resource-budget-stage",
            "critical",
            "--require-adaptive-resource-forced-stage",
        )

        self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
        payload = json.loads(result.stdout)
        self.assertEqual(payload["adaptive_resource_budget_event_count"], 1)
        self.assertEqual(payload["adaptive_resource_budget_stage_match_count"], 1)
        self.assertEqual(payload["adaptive_resource_budget_required_stage"], "critical")

    def test_adaptive_resource_stage_gate_rejects_missing_stage(self) -> None:
        result = self.run_analyzer(
            [
                self.adaptive_budget_record(stage="normal", shedding=0, forced=False),
                {"event": "beta_device_test_completed", "status": "ok"},
            ],
            "--require-adaptive-resource-budget-stage",
            "critical",
        )

        self.assertEqual(result.returncode, 1)
        payload = json.loads(result.stdout)
        self.assertIn("missing_adaptive_resource_budget_stage_critical", payload["failures"])

    def test_adaptive_resource_stage_gate_rejects_shedding_mismatch_and_unforced(self) -> None:
        result = self.run_analyzer(
            [
                self.adaptive_budget_record(stage="warning", shedding=0, forced=False),
                {"event": "beta_device_test_completed", "status": "ok"},
            ],
            "--require-adaptive-resource-budget-stage",
            "warning",
            "--require-adaptive-resource-forced-stage",
        )

        self.assertEqual(result.returncode, 1)
        payload = json.loads(result.stdout)
        self.assertIn(
            "adaptive_resource_budget_stage_warning_shedding_mismatch_expected_1",
            payload["failures"],
        )
        self.assertIn("adaptive_resource_budget_stage_warning_not_forced", payload["failures"])



    def run_analyzer_with_aux(
        self,
        records: list[dict],
        aux_records: list[dict],
        *args: str,
    ) -> subprocess.CompletedProcess[str]:
        with tempfile.TemporaryDirectory() as temp:
            log_path = Path(temp) / "proof.jsonl"
            log_path.write_text(
                "".join(json.dumps(record, sort_keys=True) + "\n" for record in records),
                encoding="utf-8",
            )
            aux_path = Path(temp) / "automation-latest.jsonl"
            aux_path.write_text(
                "".join(json.dumps(record, sort_keys=True) + "\n" for record in aux_records),
                encoding="utf-8",
            )
            return subprocess.run(
                [
                    sys.executable,
                    str(SCRIPT),
                    "--log",
                    str(log_path),
                    "--adaptive-aux-log",
                    str(aux_path),
                    "--require-ok",
                    *args,
                ],
                check=False,
                text=True,
                capture_output=True,
            )

    def test_adaptive_stage_gate_reads_aux_log_latest_session_only(self) -> None:
        aux = [
            {"event": "app_launched", "automation_session_id": "old"},
            dict(self.adaptive_budget_record(stage="critical", shedding=2, forced=True), automation_session_id="old"),
            {"event": "app_launched", "automation_session_id": "new"},
            dict(self.adaptive_budget_record(stage="critical", shedding=2, forced=True), automation_session_id="new"),
        ]
        result = self.run_analyzer_with_aux(
            [{"event": "beta_device_test_completed", "status": "ok"}],
            aux,
            "--require-adaptive-resource-budget-stage",
            "critical",
            "--require-adaptive-resource-forced-stage",
        )

        self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
        payload = json.loads(result.stdout)
        self.assertEqual(payload["adaptive_resource_budget_stage_match_count"], 1)

    def test_adaptive_stage_gate_rejects_stale_session_only_aux_rows(self) -> None:
        aux = [
            {"event": "app_launched", "automation_session_id": "old"},
            dict(self.adaptive_budget_record(stage="critical", shedding=2, forced=True), automation_session_id="old"),
            {"event": "app_launched", "automation_session_id": "new"},
            dict(self.adaptive_budget_record(stage="normal", shedding=0, forced=True), automation_session_id="new"),
        ]
        result = self.run_analyzer_with_aux(
            [{"event": "beta_device_test_completed", "status": "ok"}],
            aux,
            "--require-adaptive-resource-budget-stage",
            "critical",
        )

        self.assertEqual(result.returncode, 1)
        payload = json.loads(result.stdout)
        self.assertIn("missing_adaptive_resource_budget_stage_critical", payload["failures"])

    def test_post_stt_playback_probe_surfaces_main_thread_attribution(self) -> None:
        # 658 failed the post-STT playback heartbeat gate (p95 103.37 /
        # max 178.55 ms on 730 subtitles) with nothing logged inside the
        # failing window. The probe now carries the main-run-loop pass
        # attribution; the report must surface it so the next device run
        # names the owning scope instead of leaving the stall unexplained.
        result = self.run_analyzer(
            [
                {
                    "assertion": "stt_large_post_completion_playback_responsive",
                    "event": "beta_device_test_assertion",
                    "main_actor_heartbeat_max_ms": 178.55,
                    "main_actor_heartbeat_p95_ms": 103.37,
                    "playback_active_after_start": True,
                    "playback_follow_active_subtitle_id": "segment-1",
                    "playback_follow_selected_subtitle_id": "segment-1",
                    "playback_follow_segment_id": "segment-1",
                    "playback_main_thread_busy_attribution": "timeline_cache_full_rebuild",
                    "playback_main_thread_busy_max_ms": 162.5,
                    "playback_main_thread_busy_unattributed_ms": 4.25,
                    "playback_subtitle_editor_follow_active": True,
                    "playback_start_latency_ms": 7.54,
                    "playback_timeline_full_rebuild_count": 3,
                    "post_stt_residual_recognition_task_active": True,
                    "status": "ok",
                },
                {"event": "beta_device_test_completed", "status": "ok"},
            ],
        )

        self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
        payload = json.loads(result.stdout)
        self.assertEqual(
            payload["stt_large_playback_main_thread_busy_attributions"],
            ["timeline_cache_full_rebuild"],
        )
        self.assertEqual(payload["stt_large_playback_main_thread_busy_max_ms_max"], 162.5)
        self.assertEqual(
            payload["stt_large_playback_main_thread_busy_unattributed_ms_max"],
            4.25,
        )
        self.assertEqual(payload["stt_large_playback_timeline_full_rebuild_count_max"], 3)
        self.assertEqual(
            payload["stt_large_playback_residual_recognition_task_active_count"],
            1,
        )


class SnapshotArtifactIntegrityTests(unittest.TestCase):
    """KPD-144 objective artifact gates: duplicated or missing snapshot
    evidence must hard-fail the analyzer, with or without --require-ok."""

    def snapshot_record(self, label: str) -> dict:
        return {
            "event": "beta_device_test_visual_snapshot",
            "filename": f"beta-device-test-{label}.png",
            "label": label,
            "status": "ok",
        }

    def run_with_artifacts(
        self,
        records: list[dict],
        artifact_files: dict[str, bytes],
        *args: str,
        require_ok: bool = True,
        paired_lanes: dict[str, dict[str, bytes]] | None = None,
    ) -> subprocess.CompletedProcess[str]:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            log_path = root / "proof.jsonl"
            log_path.write_text(
                "".join(json.dumps(record, sort_keys=True) + "\n" for record in records),
                encoding="utf-8",
            )
            artifact_dir = root / "device-test-output"
            artifact_dir.mkdir()
            for filename, content in artifact_files.items():
                (artifact_dir / filename).write_bytes(content)
            command = [
                sys.executable,
                str(SCRIPT),
                "--log",
                str(log_path),
                "--artifact-dir",
                str(artifact_dir),
            ]
            if require_ok:
                command.append("--require-ok")
            for lane_name, lane_files in (paired_lanes or {}).items():
                lane_dir = root / lane_name
                lane_dir.mkdir()
                for filename, content in lane_files.items():
                    (lane_dir / filename).write_bytes(content)
                command += ["--paired-artifact-dir", str(lane_dir)]
            command += list(args)
            return subprocess.run(
                command,
                check=False,
                text=True,
                capture_output=True,
            )

    def completed_ok(self) -> dict:
        return {"event": "beta_device_test_completed", "status": "ok"}

    def test_unique_snapshot_content_passes(self) -> None:
        result = self.run_with_artifacts(
            [
                self.snapshot_record("first"),
                self.snapshot_record("second"),
                self.completed_ok(),
            ],
            {
                "beta-device-test-first.png": b"png-bytes-first",
                "beta-device-test-second.png": b"png-bytes-second",
            },
        )

        self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
        payload = json.loads(result.stdout)
        self.assertEqual(payload["failures"], [])
        self.assertEqual(payload["snapshot_artifact_hash_count"], 2)
        self.assertEqual(payload["duplicate_snapshot_content_group_count"], 0)
        self.assertEqual(payload["snapshot_integrity_failures"], [])

    def test_duplicate_snapshot_content_hard_fails(self) -> None:
        result = self.run_with_artifacts(
            [
                self.snapshot_record("first"),
                self.snapshot_record("second"),
                self.completed_ok(),
            ],
            {
                "beta-device-test-first.png": b"identical-evidence-bytes",
                "beta-device-test-second.png": b"identical-evidence-bytes",
            },
        )

        self.assertEqual(result.returncode, 1, result.stderr + result.stdout)
        payload = json.loads(result.stdout)
        self.assertIn("duplicate_snapshot_content_group_count_1", payload["failures"])
        self.assertEqual(payload["duplicate_snapshot_content_group_count"], 1)
        group = payload["duplicate_snapshot_content_groups"][0]
        self.assertEqual(len(group["files"]), 2)
        self.assertTrue(group["md5"])

    def test_duplicate_snapshot_content_fails_even_without_require_ok(self) -> None:
        result = self.run_with_artifacts(
            [
                self.snapshot_record("first"),
                self.snapshot_record("second"),
                self.completed_ok(),
            ],
            {
                "beta-device-test-first.png": b"identical-evidence-bytes",
                "beta-device-test-second.png": b"identical-evidence-bytes",
            },
            require_ok=False,
        )

        self.assertEqual(result.returncode, 1, result.stderr + result.stdout)
        payload = json.loads(result.stdout)
        self.assertIn(
            "duplicate_snapshot_content_group_count_1",
            payload["snapshot_integrity_failures"],
        )

    def test_missing_snapshot_file_fails_even_without_require_ok(self) -> None:
        result = self.run_with_artifacts(
            [
                self.snapshot_record("first"),
                self.completed_ok(),
            ],
            {},
            require_ok=False,
        )

        self.assertEqual(result.returncode, 1, result.stderr + result.stdout)
        payload = json.loads(result.stdout)
        self.assertIn("missing_snapshot_files_1", payload["snapshot_integrity_failures"])
        self.assertEqual(payload["missing_snapshot_files"], ["beta-device-test-first.png"])

    def test_cross_lane_duplicate_snapshot_content_fails(self) -> None:
        result = self.run_with_artifacts(
            [
                self.snapshot_record("first"),
                self.completed_ok(),
            ],
            {"beta-device-test-first.png": b"lane-shared-bytes"},
            paired_lanes={
                "pass-lane": {"beta-device-test-pass-first.png": b"lane-shared-bytes"},
            },
        )

        self.assertEqual(result.returncode, 1, result.stderr + result.stdout)
        payload = json.loads(result.stdout)
        self.assertIn("duplicate_snapshot_content_group_count_1", payload["failures"])
        group = payload["duplicate_snapshot_content_groups"][0]
        self.assertEqual(len(group["files"]), 2)

    def test_missing_paired_artifact_dir_fails(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            log_path = root / "proof.jsonl"
            log_path.write_text(
                json.dumps(self.completed_ok()) + "\n",
                encoding="utf-8",
            )
            result = subprocess.run(
                [
                    sys.executable,
                    str(SCRIPT),
                    "--log",
                    str(log_path),
                    "--paired-artifact-dir",
                    str(root / "missing-lane"),
                    "--require-ok",
                ],
                check=False,
                text=True,
                capture_output=True,
            )

        self.assertEqual(result.returncode, 1, result.stderr + result.stdout)
        payload = json.loads(result.stdout)
        self.assertTrue(
            any(
                failure.startswith("missing_paired_artifact_dir_")
                for failure in payload["snapshot_integrity_failures"]
            ),
            payload["snapshot_integrity_failures"],
        )

    def test_allow_duplicate_snapshots_downgrades_to_report_only(self) -> None:
        result = self.run_with_artifacts(
            [
                self.snapshot_record("first"),
                self.snapshot_record("second"),
                self.completed_ok(),
            ],
            {
                "beta-device-test-first.png": b"identical-evidence-bytes",
                "beta-device-test-second.png": b"identical-evidence-bytes",
            },
            "--allow-duplicate-snapshots",
        )

        self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
        payload = json.loads(result.stdout)
        self.assertEqual(payload["failures"], [])
        self.assertTrue(payload["duplicate_snapshots_allowed"])
        self.assertEqual(payload["duplicate_snapshot_content_group_count"], 1)

    def test_same_filename_referenced_twice_is_not_a_duplicate(self) -> None:
        # Two log records pointing at the SAME artifact file must not trip the
        # duplicate gate; only distinct files with equal content hashes do.
        result = self.run_with_artifacts(
            [
                self.snapshot_record("first"),
                self.snapshot_record("first"),
                self.completed_ok(),
            ],
            {"beta-device-test-first.png": b"png-bytes-first"},
        )

        self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
        payload = json.loads(result.stdout)
        self.assertEqual(payload["snapshot_artifact_hash_count"], 1)
        self.assertEqual(payload["duplicate_snapshot_content_group_count"], 0)


class WhisperVADAudioReuseGateTests(unittest.TestCase):
    """The VAD reuse gate must accept every path that skips a second decode."""

    def run_analyzer(self, records: list[dict], *args: str) -> subprocess.CompletedProcess[str]:
        with tempfile.TemporaryDirectory() as temp:
            log_path = Path(temp) / "proof.jsonl"
            log_path.write_text(
                "".join(json.dumps(record, sort_keys=True) + "\n" for record in records),
                encoding="utf-8",
            )
            return subprocess.run(
                [
                    sys.executable,
                    str(SCRIPT),
                    "--log",
                    str(log_path),
                    "--require-ok",
                    *args,
                ],
                check=False,
                text=True,
                capture_output=True,
            )

    def vad_completed(
        self,
        *,
        vad_source: str,
        uses_shared_clip_audio_cache: bool = False,
        shared_clip_audio_cache_elapsed_sec: float = 0.0,
    ) -> dict:
        return {
            "event": "whisper_menu_vad_completed",
            "runtime_vad_elapsed_sec": 0.0,
            "status": "ok",
            "vad_coverage_sec": 42.0,
            "vad_range_count": 9,
            "vad_runtime_status": "complete",
            "vad_shared_clip_audio_cache_elapsed_sec": shared_clip_audio_cache_elapsed_sec,
            "vad_source": vad_source,
            "vad_uses_shared_clip_audio_cache": uses_shared_clip_audio_cache,
        }

    def completed_ok(self) -> dict:
        return {"event": "beta_device_test_completed", "status": "ok"}

    def test_open_project_waveform_reuse_satisfies_the_vad_gate(self) -> None:
        # 658~663 structural false failure: with the project already open the
        # waveform speech ranges are cached, so the plan never builds a shared
        # clip-audio cache and the old gate failed every cycle.
        result = self.run_analyzer(
            [
                self.vad_completed(vad_source="waveform_loaded_ranges"),
                self.completed_ok(),
            ],
            "--require-whisper-vad-runtime",
        )

        self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
        payload = json.loads(result.stdout)
        self.assertEqual(payload["failures"], [])
        self.assertEqual(payload["whisper_vad_shared_clip_audio_cache_record_count"], 0)
        self.assertEqual(payload["whisper_vad_waveform_reuse_record_count"], 1)
        self.assertEqual(payload["whisper_vad_audio_reuse_record_count"], 1)

    def test_in_flight_waveform_task_satisfies_the_vad_gate(self) -> None:
        result = self.run_analyzer(
            [
                self.vad_completed(vad_source="waveform_existing_task"),
                self.completed_ok(),
            ],
            "--require-whisper-vad-runtime",
        )

        self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
        payload = json.loads(result.stdout)
        self.assertEqual(payload["whisper_vad_waveform_reuse_record_count"], 1)

    def test_shared_clip_audio_cache_still_satisfies_the_vad_gate(self) -> None:
        result = self.run_analyzer(
            [
                self.vad_completed(
                    vad_source="shared_clip_audio_cache",
                    uses_shared_clip_audio_cache=True,
                    shared_clip_audio_cache_elapsed_sec=1.25,
                ),
                self.completed_ok(),
            ],
            "--require-whisper-vad-runtime",
        )

        self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
        payload = json.loads(result.stdout)
        self.assertEqual(payload["whisper_vad_shared_clip_audio_cache_record_count"], 1)
        self.assertEqual(payload["whisper_vad_waveform_reuse_record_count"], 0)
        self.assertEqual(payload["whisper_vad_audio_reuse_record_count"], 1)

    def test_unshared_cold_extraction_still_fails_the_vad_gate(self) -> None:
        # `speech_region_loader` decodes audio for VAD only and shares nothing,
        # so the gate must keep failing for it.
        result = self.run_analyzer(
            [
                self.vad_completed(vad_source="speech_region_loader"),
                self.completed_ok(),
            ],
            "--require-whisper-vad-runtime",
        )

        self.assertEqual(result.returncode, 1)
        payload = json.loads(result.stdout)
        self.assertIn(
            "missing_whisper_vad_shared_clip_audio_cache_record", payload["failures"]
        )

    def test_missing_complete_record_still_fails_first(self) -> None:
        result = self.run_analyzer(
            [
                {
                    "event": "whisper_menu_vad_completed",
                    "status": "ok",
                    "vad_runtime_status": "not_run",
                    "vad_source": "waveform_loaded_ranges",
                },
                self.completed_ok(),
            ],
            "--require-whisper-vad-runtime",
        )

        self.assertEqual(result.returncode, 1)
        payload = json.loads(result.stdout)
        self.assertIn("missing_whisper_vad_runtime_complete_record", payload["failures"])


class AppleRecognitionLaneTests(unittest.TestCase):
    """Gates for the physical Apple real-recognition lane
    (`stt_apple_recognition`): recognition completion, recognized subtitles,
    the recognized-subtitles/ SRT copy, engine=apple probe records, and the
    report-only confidence_sample_count fact."""

    SRT_FILENAME = "recognized-subtitles/stt_apple_recognition.srt"

    def apple_records(
        self,
        *,
        status: str = "ok",
        reason: str | None = None,
        recognized_subtitle_count: int = 5,
        apple_source_subtitle_count: int = 5,
        probe_record_count: int = 3,
        confidence_sample_count_max: int = 12,
        include_probe_summary: bool = True,
        include_srt_export: bool = True,
    ) -> list[dict]:
        terminal = {
            "event": "beta_device_test_stt_apple_recognition_completed",
            "workflow": "stt_apple_recognition",
            "model_id": "apple_speech_transcriber",
            "recognition_engine": "apple",
            "availability_status": "available",
            "recognized_subtitle_count": recognized_subtitle_count,
            "apple_source_subtitle_count": apple_source_subtitle_count,
            "apple_probe_record_count": probe_record_count,
            "confidence_sample_count_max": confidence_sample_count_max,
            "confidence_sample_count_total": confidence_sample_count_max,
            "apple_confidence_provided": confidence_sample_count_max > 0,
            "recognized_srt_filename": self.SRT_FILENAME if include_srt_export else "",
            "assertion_failure_count": 0,
            "anomaly_count": 0,
            "status": status,
        }
        if reason is not None:
            terminal["reason"] = reason
        records: list[dict] = [
            {
                "event": "beta_device_test_requested",
                "test_plan": "stt_apple_recognition",
                "media_filename": "beta-fixture.mp4",
            },
        ]
        if include_probe_summary:
            records.append(
                {
                    "event": "stt_apple_probe_window_summary",
                    "workflow": "stt_apple_recognition",
                    "recognition_engine": "apple",
                    "model_id": "apple_speech_transcriber",
                    "apple_probe_record_count": probe_record_count,
                    "confidence_sample_count_max": confidence_sample_count_max,
                    "confidence_sample_count_total": confidence_sample_count_max,
                    "apple_confidence_provided": confidence_sample_count_max > 0,
                    "confidence_note": (
                        "confidence_samples_present"
                        if confidence_sample_count_max > 0
                        else "apple_reported_no_confidence_samples"
                    ),
                    "status": "ok" if probe_record_count > 0 else "failed",
                }
            )
        if include_srt_export:
            records.append(
                {
                    "event": "beta_device_test_recognized_subtitles_exported",
                    "workflow": "stt_apple_recognition",
                    "recognition_engine": "apple",
                    "model_id": "apple_speech_transcriber",
                    "filename": self.SRT_FILENAME,
                    "subtitle_count": recognized_subtitle_count,
                    "byte_count": 128,
                    "sha256": "ab" * 32,
                    "status": "ok",
                }
            )
        records.append(terminal)
        records.append({**terminal, "event": "beta_device_test_completed"})
        return records

    def run_analyzer(
        self,
        records: list[dict],
        *args: str,
        artifact_files: dict[str, bytes] | None = None,
    ) -> subprocess.CompletedProcess[str]:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            log_path = root / "proof.jsonl"
            log_path.write_text(
                "".join(json.dumps(record, sort_keys=True) + "\n" for record in records),
                encoding="utf-8",
            )
            command = [
                sys.executable,
                str(SCRIPT),
                "--log",
                str(log_path),
                "--require-ok",
                *args,
            ]
            if artifact_files is not None:
                artifact_dir = root / "device-test-output"
                artifact_dir.mkdir()
                for filename, content in artifact_files.items():
                    target = artifact_dir / filename
                    target.parent.mkdir(parents=True, exist_ok=True)
                    target.write_bytes(content)
                command += ["--artifact-dir", str(artifact_dir)]
            return subprocess.run(
                command,
                check=False,
                text=True,
                capture_output=True,
            )

    def test_apple_recognition_gate_passes(self) -> None:
        result = self.run_analyzer(
            self.apple_records(),
            "--require-apple-recognition",
        )

        self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
        payload = json.loads(result.stdout)
        self.assertEqual(payload["apple_recognition_completed_status"], "ok")
        self.assertEqual(payload["apple_recognized_subtitle_count"], 5)
        self.assertEqual(payload["apple_probe_record_count"], 3)
        self.assertEqual(payload["apple_confidence_sample_count_max"], 12)
        self.assertIs(payload["apple_confidence_provided"], True)
        self.assertEqual(payload["apple_recognized_srt_filename"], self.SRT_FILENAME)

    def test_apple_recognition_gate_passes_with_srt_artifact(self) -> None:
        result = self.run_analyzer(
            self.apple_records(),
            "--require-apple-recognition",
            artifact_files={self.SRT_FILENAME: b"1\n00:00:00,000 --> 00:00:01,000\nhi\n"},
        )

        self.assertEqual(result.returncode, 0, result.stderr + result.stdout)

    def test_apple_recognition_missing_srt_artifact_fails(self) -> None:
        result = self.run_analyzer(
            self.apple_records(),
            "--require-apple-recognition",
            artifact_files={},
        )

        self.assertEqual(result.returncode, 1)
        payload = json.loads(result.stdout)
        self.assertIn("missing_apple_recognized_srt_artifact", payload["failures"])

    def test_apple_recognition_missing_srt_record_fails(self) -> None:
        result = self.run_analyzer(
            self.apple_records(include_srt_export=False),
            "--require-apple-recognition",
        )

        self.assertEqual(result.returncode, 1)
        payload = json.loads(result.stdout)
        self.assertIn("missing_apple_recognized_srt_record", payload["failures"])

    def test_apple_recognition_zero_probe_records_fails(self) -> None:
        result = self.run_analyzer(
            self.apple_records(probe_record_count=0),
            "--require-apple-recognition",
        )

        self.assertEqual(result.returncode, 1)
        payload = json.loads(result.stdout)
        self.assertIn("missing_apple_probe_engine_records", payload["failures"])

    def test_apple_recognition_mirrored_probe_rows_satisfy_the_probe_gate(self) -> None:
        # The terminal record and the mirrored row must agree: the analyzer
        # maxes the app's own aggregate together with per-window rows, so a
        # fixture that disagrees with itself would assert nothing real.
        records = self.apple_records(
            probe_record_count=0,
            include_probe_summary=False,
            confidence_sample_count_max=7,
        )
        records.insert(
            1,
            {
                "event": "stt_window_accuracy_probe",
                "engine": "apple",
                "model_id": "apple_speech_transcriber",
                "confidence_sample_count": 7,
                "mean_confidence": 0.83,
                "window_index": 0,
                "status": "ok",
            },
        )
        result = self.run_analyzer(records, "--require-apple-recognition")

        self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
        payload = json.loads(result.stdout)
        self.assertEqual(payload["apple_probe_record_count"], 1)
        self.assertEqual(payload["apple_confidence_sample_count_max"], 7)

    def test_apple_confidence_zero_is_reported_not_failed(self) -> None:
        result = self.run_analyzer(
            self.apple_records(confidence_sample_count_max=0),
            "--require-apple-recognition",
        )

        self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
        payload = json.loads(result.stdout)
        self.assertEqual(payload["apple_confidence_sample_count_max"], 0)
        self.assertIs(payload["apple_confidence_provided"], False)
        self.assertEqual(
            payload["apple_confidence_note"], "apple_reported_no_confidence_samples"
        )

    def test_apple_recognition_zero_recognized_subtitles_fails(self) -> None:
        result = self.run_analyzer(
            self.apple_records(
                recognized_subtitle_count=0,
                apple_source_subtitle_count=0,
            ),
            "--require-apple-recognition",
        )

        self.assertEqual(result.returncode, 1)
        payload = json.loads(result.stdout)
        self.assertIn(
            "apple_recognized_subtitle_count_below_min_0_min_1", payload["failures"]
        )

    def test_apple_recognition_honest_skip_is_exempt(self) -> None:
        result = self.run_analyzer(
            self.apple_records(
                status="skipped",
                reason="needs_ios26_speechanalyzer",
                recognized_subtitle_count=0,
                apple_source_subtitle_count=0,
                probe_record_count=0,
                confidence_sample_count_max=0,
                include_probe_summary=False,
                include_srt_export=False,
            ),
            "--require-apple-recognition",
        )

        self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
        payload = json.loads(result.stdout)
        self.assertEqual(payload["completed_status"], "skipped")
        self.assertEqual(payload["failures"], [])

    def test_apple_recognition_gate_off_reports_summary_only(self) -> None:
        result = self.run_analyzer(
            self.apple_records(probe_record_count=0, include_srt_export=False)
        )

        self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
        payload = json.loads(result.stdout)
        self.assertIs(payload["apple_recognition_required"], False)
        self.assertEqual(payload["apple_recognition_completed_count"], 1)


class WhisperRecognitionLaneTests(unittest.TestCase):
    """Gates for the physical Whisper WHOLE-MEDIA recognition lane
    (`stt_whisper_recognition`) — the mirror image of AppleRecognitionLaneTests:
    recognition completion, recognized subtitles, the recognized-subtitles/ SRT
    copy, engine=whisper probe records, and the report-only
    confidence_sample_count fact.

    The lane exists so the owner's Whisper-vs-Apple decision can compare TEXT
    over one identical fixture. `stt_installed_small_prewarm` is not that
    comparison: it stops recognition on purpose after its live snapshot. Cue
    COUNT/SHAPE is our shared packaging policy and is not an engine signal, so
    these tests pin plumbing and honest skips, never a cue-count quality bar."""

    SRT_FILENAME = "recognized-subtitles/stt_whisper_recognition.srt"

    def whisper_records(
        self,
        *,
        status: str = "ok",
        reason: str | None = None,
        recognized_subtitle_count: int = 5,
        whisper_source_subtitle_count: int = 5,
        probe_record_count: int = 3,
        confidence_sample_count_max: int = 12,
        include_probe_summary: bool = True,
        include_srt_export: bool = True,
    ) -> list[dict]:
        terminal = {
            "event": "beta_device_test_stt_whisper_recognition_completed",
            "workflow": "stt_whisper_recognition",
            "model_id": "small_multilingual",
            "recognition_engine": "whisper",
            "recognition_scope": "whole_media",
            "recognized_subtitle_count": recognized_subtitle_count,
            "whisper_source_subtitle_count": whisper_source_subtitle_count,
            "whisper_probe_record_count": probe_record_count,
            "confidence_sample_count_max": confidence_sample_count_max,
            "confidence_sample_count_total": confidence_sample_count_max,
            "whisper_confidence_provided": confidence_sample_count_max > 0,
            "recognized_srt_filename": self.SRT_FILENAME if include_srt_export else "",
            "assertion_failure_count": 0,
            "anomaly_count": 0,
            "status": status,
        }
        if reason is not None:
            terminal["reason"] = reason
        records: list[dict] = [
            {
                "event": "beta_device_test_requested",
                "test_plan": "stt_whisper_recognition",
                "media_filename": "taption-665-real-speech-proxy.mp4",
            },
        ]
        if include_probe_summary:
            records.append(
                {
                    "event": "stt_whisper_probe_window_summary",
                    "workflow": "stt_whisper_recognition",
                    "recognition_engine": "whisper",
                    "model_id": "small_multilingual",
                    "whisper_probe_record_count": probe_record_count,
                    "confidence_sample_count_max": confidence_sample_count_max,
                    "confidence_sample_count_total": confidence_sample_count_max,
                    "mean_confidence_max": 0.64,
                    "whisper_confidence_provided": confidence_sample_count_max > 0,
                    "confidence_note": (
                        "confidence_samples_present"
                        if confidence_sample_count_max > 0
                        else "whisper_reported_no_confidence_samples"
                    ),
                    "engine_comparison_scope": "recognized_text_only",
                    "status": "ok" if probe_record_count > 0 else "failed",
                }
            )
        if include_srt_export:
            records.append(
                {
                    "event": "beta_device_test_recognized_subtitles_exported",
                    "workflow": "stt_whisper_recognition",
                    "recognition_engine": "whisper",
                    "model_id": "small_multilingual",
                    "filename": self.SRT_FILENAME,
                    "subtitle_count": recognized_subtitle_count,
                    "byte_count": 128,
                    "sha256": "cd" * 32,
                    "status": "ok",
                }
            )
        records.append(terminal)
        records.append({**terminal, "event": "beta_device_test_completed"})
        return records

    def run_analyzer(
        self,
        records: list[dict],
        *args: str,
        artifact_files: dict[str, bytes] | None = None,
    ) -> subprocess.CompletedProcess[str]:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            log_path = root / "proof.jsonl"
            log_path.write_text(
                "".join(json.dumps(record, sort_keys=True) + "\n" for record in records),
                encoding="utf-8",
            )
            command = [
                sys.executable,
                str(SCRIPT),
                "--log",
                str(log_path),
                "--require-ok",
                *args,
            ]
            if artifact_files is not None:
                artifact_dir = root / "device-test-output"
                artifact_dir.mkdir()
                for filename, content in artifact_files.items():
                    target = artifact_dir / filename
                    target.parent.mkdir(parents=True, exist_ok=True)
                    target.write_bytes(content)
                command += ["--artifact-dir", str(artifact_dir)]
            return subprocess.run(
                command,
                check=False,
                text=True,
                capture_output=True,
            )

    def test_whisper_recognition_gate_passes(self) -> None:
        result = self.run_analyzer(
            self.whisper_records(),
            "--require-whisper-recognition",
        )

        self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
        payload = json.loads(result.stdout)
        self.assertEqual(payload["whisper_recognition_completed_status"], "ok")
        self.assertEqual(payload["whisper_recognized_subtitle_count"], 5)
        self.assertEqual(payload["whisper_source_subtitle_count"], 5)
        self.assertEqual(payload["whisper_probe_record_count"], 3)
        self.assertEqual(payload["whisper_confidence_sample_count_max"], 12)
        self.assertIs(payload["whisper_recognition_confidence_provided"], True)
        self.assertEqual(payload["whisper_mean_confidence_max"], 0.64)
        self.assertEqual(payload["whisper_recognized_srt_filename"], self.SRT_FILENAME)

    def test_whisper_summary_keys_mirror_the_apple_keys(self) -> None:
        # The whole point of the lane: the owner must be able to build a
        # contrast table by swapping one prefix. A renamed/omitted key silently
        # breaks that, so pin the symmetry explicitly.
        result = self.run_analyzer(
            self.whisper_records(),
            "--require-whisper-recognition",
        )

        self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
        payload = json.loads(result.stdout)
        for suffix in (
            "recognition_required",
            "recognition_completed_count",
            "recognition_completed_status",
            "recognized_subtitle_count",
            "source_subtitle_count",
            "probe_record_count",
            "probe_summary_record_count",
            "confidence_sample_count_max",
            "confidence_note",
            "recognized_srt_record_count",
            "recognized_srt_filename",
        ):
            self.assertIn(f"apple_{suffix}", payload)
            self.assertIn(f"whisper_{suffix}", payload)
        # Apple's own keys must keep their meaning when only Whisper ran.
        self.assertEqual(payload["apple_recognition_completed_count"], 0)
        self.assertEqual(payload["engine_comparison_scope"], "recognized_text_only")

    def test_whisper_recognition_gate_passes_with_srt_artifact(self) -> None:
        result = self.run_analyzer(
            self.whisper_records(),
            "--require-whisper-recognition",
            artifact_files={self.SRT_FILENAME: b"1\n00:00:00,000 --> 00:00:01,000\n\xed\x95\x9c\n"},
        )

        self.assertEqual(result.returncode, 0, result.stderr + result.stdout)

    def test_whisper_recognition_missing_srt_artifact_fails(self) -> None:
        result = self.run_analyzer(
            self.whisper_records(),
            "--require-whisper-recognition",
            artifact_files={},
        )

        self.assertEqual(result.returncode, 1)
        payload = json.loads(result.stdout)
        self.assertIn("missing_whisper_recognized_srt_artifact", payload["failures"])

    def test_whisper_recognition_missing_srt_record_fails(self) -> None:
        result = self.run_analyzer(
            self.whisper_records(include_srt_export=False),
            "--require-whisper-recognition",
        )

        self.assertEqual(result.returncode, 1)
        payload = json.loads(result.stdout)
        self.assertIn("missing_whisper_recognized_srt_record", payload["failures"])

    def test_whisper_recognition_zero_probe_records_fails(self) -> None:
        result = self.run_analyzer(
            self.whisper_records(probe_record_count=0),
            "--require-whisper-recognition",
        )

        self.assertEqual(result.returncode, 1)
        payload = json.loads(result.stdout)
        self.assertIn("missing_whisper_probe_engine_records", payload["failures"])

    def test_whisper_mirrored_probe_rows_satisfy_the_probe_gate(self) -> None:
        # Same self-consistency contract as the Apple fixture: the terminal
        # aggregate and the per-window rows must agree, so the max() over both
        # sources asserts something real.
        records = self.whisper_records(
            probe_record_count=0,
            include_probe_summary=False,
            confidence_sample_count_max=7,
        )
        records.insert(
            1,
            {
                "event": "stt_window_accuracy_probe",
                "engine": "whisper",
                "model_id": "small_multilingual",
                "confidence_sample_count": 7,
                "mean_confidence": 0.636,
                "window_index": 0,
                "status": "ok",
            },
        )
        result = self.run_analyzer(records, "--require-whisper-recognition")

        self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
        payload = json.loads(result.stdout)
        self.assertEqual(payload["whisper_probe_record_count"], 1)
        self.assertEqual(payload["whisper_confidence_sample_count_max"], 7)
        self.assertEqual(payload["whisper_mean_confidence_max"], 0.636)

    def test_whisper_probe_rows_do_not_leak_into_the_apple_counters(self) -> None:
        # Engine separation is what makes the contrast table trustworthy: a
        # whisper-only run must never inflate any apple_* counter.
        result = self.run_analyzer(
            self.whisper_records(),
            "--require-whisper-recognition",
        )

        self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
        payload = json.loads(result.stdout)
        self.assertEqual(payload["whisper_probe_record_count"], 3)
        self.assertEqual(payload["apple_probe_record_count"], 0)
        self.assertEqual(payload["apple_recognized_srt_record_count"], 0)
        self.assertEqual(payload["apple_recognized_srt_filename"], "")

    def test_whisper_confidence_zero_is_reported_not_failed(self) -> None:
        result = self.run_analyzer(
            self.whisper_records(confidence_sample_count_max=0),
            "--require-whisper-recognition",
        )

        self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
        payload = json.loads(result.stdout)
        self.assertEqual(payload["whisper_confidence_sample_count_max"], 0)
        self.assertIs(payload["whisper_recognition_confidence_provided"], False)
        self.assertEqual(
            payload["whisper_confidence_note"], "whisper_reported_no_confidence_samples"
        )

    def test_whisper_recognition_zero_recognized_subtitles_fails(self) -> None:
        result = self.run_analyzer(
            self.whisper_records(
                recognized_subtitle_count=0,
                whisper_source_subtitle_count=0,
            ),
            "--require-whisper-recognition",
        )

        self.assertEqual(result.returncode, 1)
        payload = json.loads(result.stdout)
        self.assertIn(
            "whisper_recognized_subtitle_count_below_min_0_min_1", payload["failures"]
        )

    def test_whisper_recognition_honest_skip_is_exempt(self) -> None:
        # A missing model is a precondition that cannot be cleared owner-free,
        # so it must end `skipped` — never a forced PASS, never a false red.
        result = self.run_analyzer(
            self.whisper_records(
                status="skipped",
                reason="needs_installed_whisper_model",
                recognized_subtitle_count=0,
                whisper_source_subtitle_count=0,
                probe_record_count=0,
                confidence_sample_count_max=0,
                include_probe_summary=False,
                include_srt_export=False,
            ),
            "--require-whisper-recognition",
        )

        self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
        payload = json.loads(result.stdout)
        self.assertEqual(payload["completed_status"], "skipped")
        self.assertEqual(
            payload["whisper_recognition_skip_reason"], "needs_installed_whisper_model"
        )
        self.assertEqual(payload["failures"], [])

    def test_whisper_recognition_failed_status_fails(self) -> None:
        result = self.run_analyzer(
            self.whisper_records(status="failed"),
            "--require-whisper-recognition",
        )

        self.assertEqual(result.returncode, 1)
        payload = json.loads(result.stdout)
        self.assertIn(
            "stt_whisper_recognition_completed_status_failed", payload["failures"]
        )

    def test_whisper_recognition_missing_terminal_fails(self) -> None:
        records = [
            record
            for record in self.whisper_records()
            if record["event"] != "beta_device_test_stt_whisper_recognition_completed"
        ]
        result = self.run_analyzer(records, "--require-whisper-recognition")

        self.assertEqual(result.returncode, 1)
        payload = json.loads(result.stdout)
        self.assertIn("missing_stt_whisper_recognition_completed", payload["failures"])

    def test_whisper_recognition_gate_off_reports_summary_only(self) -> None:
        result = self.run_analyzer(
            self.whisper_records(probe_record_count=0, include_srt_export=False)
        )

        self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
        payload = json.loads(result.stdout)
        self.assertIs(payload["whisper_recognition_required"], False)
        self.assertEqual(payload["whisper_recognition_completed_count"], 1)


class LaunchFlagDeliveryGateTests(unittest.TestCase):
    """664 invalid-A/B guard: a requested AISS_* flag that never reached the app
    must fail the run instead of letting it report numbers as if measured."""

    def run_analyzer(self, records: list[dict], *args: str) -> subprocess.CompletedProcess[str]:
        with tempfile.TemporaryDirectory() as temp:
            log_path = Path(temp) / "proof.jsonl"
            log_path.write_text(
                "".join(json.dumps(record, sort_keys=True) + "\n" for record in records),
                encoding="utf-8",
            )
            return subprocess.run(
                [sys.executable, str(SCRIPT), "--log", str(log_path), "--require-ok", *args],
                check=False,
                text=True,
                capture_output=True,
            )

    def flag_snapshot(
        self,
        *,
        priming_requested: str = "1",
        priming_effective: bool = True,
        density_requested: str = "",
        density_effective: bool = True,
        mismatches: list[str] | None = None,
    ) -> dict:
        mismatches = mismatches if mismatches is not None else []
        return {
            "event": "beta_device_test_flag_snapshot",
            "flag_aiss_release_seek_priming_requested": priming_requested,
            "flag_aiss_release_seek_priming_effective": priming_effective,
            "flag_aiss_subtitle_density_strip_requested": density_requested,
            "flag_aiss_subtitle_density_strip_effective": density_effective,
            "forwarded_aiss_flag_names": "AISS_RELEASE_SEEK_PRIMING",
            "forwarded_aiss_flag_count": 1,
            "verified_flag_count": 2,
            "flag_mismatch_count": len(mismatches),
            "flag_mismatches": ",".join(mismatches),
            "status": "ok" if not mismatches else "failed",
        }

    def completed_ok(self) -> dict:
        return {"event": "beta_device_test_completed", "status": "ok"}

    def test_delivered_flag_passes(self) -> None:
        result = self.run_analyzer(
            [self.flag_snapshot(), self.completed_ok()],
            "--require-requested-flag",
            "AISS_RELEASE_SEEK_PRIMING=1",
        )

        self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
        payload = json.loads(result.stdout)
        self.assertIs(payload["flag_snapshot_present"], True)
        self.assertEqual(payload["flag_mismatch_count"], 0)
        self.assertEqual(payload["requested_flag_checks"][0]["matched"], True)

    def test_dropped_flag_fails_the_run(self) -> None:
        # Exactly the 664 shape: requested 1, app resolved false.
        result = self.run_analyzer(
            [
                self.flag_snapshot(
                    priming_requested="1",
                    priming_effective=False,
                    mismatches=["AISS_RELEASE_SEEK_PRIMING"],
                ),
                self.completed_ok(),
            ],
            "--require-requested-flag",
            "AISS_RELEASE_SEEK_PRIMING=1",
        )

        self.assertEqual(result.returncode, 1)
        payload = json.loads(result.stdout)
        self.assertIn(
            "requested_flag_did_not_reach_app_AISS_RELEASE_SEEK_PRIMING",
            payload["failures"],
        )
        self.assertIn(
            "requested_flag_mismatch_AISS_RELEASE_SEEK_PRIMING_expected_True_effective_False",
            payload["failures"],
        )

    def test_snapshot_mismatch_fails_even_without_an_explicit_require(self) -> None:
        result = self.run_analyzer(
            [
                self.flag_snapshot(
                    priming_requested="1",
                    priming_effective=False,
                    mismatches=["AISS_RELEASE_SEEK_PRIMING"],
                ),
                self.completed_ok(),
            ]
        )

        self.assertEqual(result.returncode, 1)
        payload = json.loads(result.stdout)
        self.assertIn(
            "requested_flag_did_not_reach_app_AISS_RELEASE_SEEK_PRIMING",
            payload["failures"],
        )

    def test_missing_snapshot_fails_a_required_flag(self) -> None:
        result = self.run_analyzer(
            [self.completed_ok()],
            "--require-requested-flag",
            "AISS_RELEASE_SEEK_PRIMING=1",
        )

        self.assertEqual(result.returncode, 1)
        payload = json.loads(result.stdout)
        self.assertIs(payload["flag_snapshot_present"], False)
        self.assertIn(
            "missing_flag_snapshot_for_AISS_RELEASE_SEEK_PRIMING", payload["failures"]
        )

    def test_density_arm_records_its_effective_state(self) -> None:
        # The 664 density arm logged no density state at all; the snapshot must
        # carry it whether or not the flag was requested.
        result = self.run_analyzer(
            [
                self.flag_snapshot(density_requested="0", density_effective=False),
                self.completed_ok(),
            ],
            "--require-requested-flag",
            "AISS_SUBTITLE_DENSITY_STRIP=0",
        )

        self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
        payload = json.loads(result.stdout)
        self.assertEqual(payload["requested_flag_checks"][0]["effective"], False)


class EmptyTimelineHeartbeatPreconditionTests(unittest.TestCase):
    """664: a post-recognition heartbeat measured over 0 recognized subtitles
    must not count as a measurement, let alone a pass."""

    def run_analyzer(self, records: list[dict], *args: str) -> subprocess.CompletedProcess[str]:
        with tempfile.TemporaryDirectory() as temp:
            log_path = Path(temp) / "proof.jsonl"
            log_path.write_text(
                "".join(json.dumps(record, sort_keys=True) + "\n" for record in records),
                encoding="utf-8",
            )
            return subprocess.run(
                [sys.executable, str(SCRIPT), "--log", str(log_path), "--require-ok", *args],
                check=False,
                text=True,
                capture_output=True,
            )

    def playback_probe(
        self,
        *,
        precondition_met: bool = True,
        subtitle_count: int = 12,
        p95_ms: float = 22.9,
    ) -> dict:
        return {
            "assertion": "stt_large_post_completion_playback_responsive",
            "event": "beta_device_test_assertion",
            "playback_active_after_start": True,
            "playback_start_latency_ms": 90.0,
            "main_actor_heartbeat_p95_ms": p95_ms,
            "main_actor_heartbeat_max_ms": 60.0,
            "post_stt_measured_subtitle_count": subtitle_count,
            "heartbeat_precondition_met": precondition_met,
            "playback_subtitle_editor_follow_active": True,
            "playback_follow_active_subtitle_id": "seg-1",
            "playback_follow_selected_subtitle_id": "seg-1",
            "status": "ok" if precondition_met else "precondition_unmet",
        }

    def completed_ok(self) -> dict:
        return {"event": "beta_device_test_completed", "status": "ok"}

    def test_populated_timeline_still_measures(self) -> None:
        result = self.run_analyzer(
            [self.playback_probe(), self.completed_ok()],
            "--require-stt-large-post-completion-playback",
            "--max-stt-large-playback-heartbeat-p95-ms",
            "50",
        )

        self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
        payload = json.loads(result.stdout)
        self.assertEqual(
            payload["measured_stt_large_post_completion_playback_record_count"], 1
        )
        self.assertEqual(
            payload["precondition_unmet_stt_large_post_completion_playback_record_count"],
            0,
        )

    def test_empty_timeline_probe_is_not_a_measurement(self) -> None:
        # Exactly 664: 0 recognized subtitles, a comfortable p95, previously a
        # pass. It must now register as unmeasured and fail the required gate.
        result = self.run_analyzer(
            [
                self.playback_probe(precondition_met=False, subtitle_count=0),
                self.completed_ok(),
            ],
            "--require-stt-large-post-completion-playback",
            "--max-stt-large-playback-heartbeat-p95-ms",
            "50",
        )

        self.assertEqual(result.returncode, 1)
        payload = json.loads(result.stdout)
        self.assertEqual(
            payload["measured_stt_large_post_completion_playback_record_count"], 0
        )
        self.assertEqual(
            payload["precondition_unmet_stt_large_post_completion_playback_record_count"],
            1,
        )
        self.assertIn("missing_stt_large_post_completion_playback", payload["failures"])

    def test_priming_bench_limitation_is_stated_in_every_summary(self) -> None:
        result = self.run_analyzer([self.completed_ok()])

        self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
        payload = json.loads(result.stdout)
        self.assertIs(payload["release_seek_priming_measurable_by_bench"], False)
        self.assertIn("decelerating", payload["release_seek_priming_note"])


if __name__ == "__main__":
    unittest.main(verbosity=2)
