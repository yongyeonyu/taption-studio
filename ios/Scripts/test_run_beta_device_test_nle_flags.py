#!/usr/bin/env python3
"""Locks the reactive-body reeval bench flag plumbing in run_beta_device_test.sh.

The device bench gate (analyze_reactive_body_reeval_cost.py) buckets rows by
`flag_state`, which the app derives from AISS_NLE_REACTIVE_BODY_FLAG_STATE
(explicit) or AISS_NLE_PERF_OVERHAUL — NOT from AISS_NLE_RENDER_SPINE, the flag
that actually toggles the overhaul code path. If the harness only forwarded
render-spine, a paired baseline(off)/candidate(on) run would label both logs the
same and the gate would be meaningless. These tests fix that the harness resolves
a consistent, capture-enabled set of flags.
"""
from __future__ import annotations

import json
from pathlib import Path
import subprocess
import unittest


REPO_ROOT = Path(__file__).resolve().parents[2]
SCRIPT = REPO_ROOT / "ios/Scripts/run_beta_device_test.sh"


def resolve_flags(**env: str) -> dict:
    """Run the harness's device-free flag-resolution seam and parse the JSON."""
    completed = subprocess.run(
        ["bash", str(SCRIPT)],
        check=False,
        text=True,
        capture_output=True,
        env={"PATH": "/usr/bin:/bin", "PRINT_RESOLVED_NLE_FLAGS": "1", **env},
    )
    assert completed.returncode == 0, completed.stderr + completed.stdout
    return json.loads(completed.stdout.strip().splitlines()[-1])


class BetaDeviceTestNLEFlagsTests(unittest.TestCase):
    def test_render_spine_on_derives_on_label_and_overhaul(self) -> None:
        flags = resolve_flags(AISS_NLE_RENDER_SPINE="1")
        self.assertEqual(flags["AISS_NLE_RENDER_SPINE"], "1")
        self.assertEqual(flags["AISS_NLE_REACTIVE_BODY_FLAG_STATE"], "on")
        self.assertEqual(flags["AISS_NLE_PERF_OVERHAUL"], "1")

    def test_render_spine_off_derives_off_label_and_overhaul(self) -> None:
        flags = resolve_flags(AISS_NLE_RENDER_SPINE="0")
        self.assertEqual(flags["AISS_NLE_REACTIVE_BODY_FLAG_STATE"], "off")
        self.assertEqual(flags["AISS_NLE_PERF_OVERHAUL"], "0")

    def test_default_is_on_when_render_spine_unset(self) -> None:
        flags = resolve_flags()
        self.assertEqual(flags["AISS_NLE_RENDER_SPINE"], "1")
        self.assertEqual(flags["AISS_NLE_REACTIVE_BODY_FLAG_STATE"], "on")

    def test_render_spine_and_label_stay_consistent(self) -> None:
        # The core contract: without an explicit override, the app env's
        # render-spine flag and reactive-body label never disagree.
        for spine, label in (("0", "off"), ("1", "on")):
            flags = resolve_flags(AISS_NLE_RENDER_SPINE=spine)
            self.assertEqual(flags["AISS_NLE_RENDER_SPINE"], spine)
            self.assertEqual(flags["AISS_NLE_REACTIVE_BODY_FLAG_STATE"], label)

    def test_explicit_label_is_respected(self) -> None:
        # Advanced use: an explicit label wins even if it decouples from spine.
        flags = resolve_flags(
            AISS_NLE_RENDER_SPINE="0",
            AISS_NLE_REACTIVE_BODY_FLAG_STATE="on",
        )
        self.assertEqual(flags["AISS_NLE_REACTIVE_BODY_FLAG_STATE"], "on")

    def test_trace_toggle_is_forwarded(self) -> None:
        # The instrumentation only emits rows when the trace flag is truthy, so
        # the harness must forward it for a bench run to capture anything.
        self.assertEqual(
            resolve_flags(AISS_NLE_REACTIVE_BODY_TRACE="1")["AISS_NLE_REACTIVE_BODY_TRACE"],
            "1",
        )
        self.assertEqual(
            resolve_flags()["AISS_NLE_REACTIVE_BODY_TRACE"],
            "0",
        )

    def test_empty_text_pass_flag_keeps_tristate_contract(self) -> None:
        self.assertEqual(
            resolve_flags()["AISS_NLE_EMPTY_TEXT_PASS_FAST_PATH"],
            "unset",
        )
        self.assertEqual(
            resolve_flags(AISS_NLE_EMPTY_TEXT_PASS_FAST_PATH="0")[
                "AISS_NLE_EMPTY_TEXT_PASS_FAST_PATH"
            ],
            "0",
        )
        self.assertEqual(
            resolve_flags(AISS_NLE_EMPTY_TEXT_PASS_FAST_PATH="1")[
                "AISS_NLE_EMPTY_TEXT_PASS_FAST_PATH"
            ],
            "1",
        )

    def test_low_zoom_block_suppression_flag_keeps_tristate_contract(self) -> None:
        self.assertEqual(
            resolve_flags()["AISS_NLE_HIDE_LOW_ZOOM_BLOCKS"],
            "unset",
        )
        self.assertEqual(
            resolve_flags(AISS_NLE_HIDE_LOW_ZOOM_BLOCKS="0")[
                "AISS_NLE_HIDE_LOW_ZOOM_BLOCKS"
            ],
            "0",
        )
        self.assertEqual(
            resolve_flags(AISS_NLE_HIDE_LOW_ZOOM_BLOCKS="1")[
                "AISS_NLE_HIDE_LOW_ZOOM_BLOCKS"
            ],
            "1",
        )

    def test_low_zoom_stable_window_flag_keeps_tristate_contract(self) -> None:
        self.assertEqual(
            resolve_flags()["AISS_NLE_LOW_ZOOM_STABLE_WINDOW"],
            "unset",
        )
        self.assertEqual(
            resolve_flags(AISS_NLE_LOW_ZOOM_STABLE_WINDOW="0")[
                "AISS_NLE_LOW_ZOOM_STABLE_WINDOW"
            ],
            "0",
        )
        self.assertEqual(
            resolve_flags(AISS_NLE_LOW_ZOOM_STABLE_WINDOW="1")[
                "AISS_NLE_LOW_ZOOM_STABLE_WINDOW"
            ],
            "1",
        )

    def test_explicit_subtitle_path_stages_paired_fixture_by_default(self) -> None:
        self.assertEqual(
            resolve_flags(SUBTITLE_PATH="/tmp/paired.srt")["STAGE_PAIRED_SUBTITLE"],
            "1",
        )
        self.assertEqual(resolve_flags()["STAGE_PAIRED_SUBTITLE"], "0")

    def test_explicit_stage_override_can_disable_supplied_subtitle(self) -> None:
        self.assertEqual(
            resolve_flags(
                SUBTITLE_PATH="/tmp/paired.srt",
                STAGE_PAIRED_SUBTITLE="0",
            )["STAGE_PAIRED_SUBTITLE"],
            "0",
        )

    def test_encoded_video_matrix_defaults_and_explicit_modes_are_forwarded(self) -> None:
        defaults = resolve_flags()
        self.assertEqual(defaults["EXPORT_MODE"], "burned")
        self.assertEqual(defaults["EXPORT_AUDIO_MODE"], "passthrough")
        self.assertEqual(defaults["FORCE_HARDWARE_UNAVAILABLE"], "0")

        configured = resolve_flags(
            EXPECTED_CODEC="hevc",
            EXPORT_MODE="burned",
            EXPORT_AUDIO_MODE="edited_aac",
            FORCE_HARDWARE_UNAVAILABLE="1",
        )
        self.assertEqual(configured["EXPECTED_CODEC"], "hevc")
        self.assertEqual(configured["EXPORT_MODE"], "burned")
        self.assertEqual(configured["EXPORT_AUDIO_MODE"], "edited_aac")
        self.assertEqual(configured["FORCE_HARDWARE_UNAVAILABLE"], "1")

    def test_encoded_video_matrix_rejects_impossible_alpha_combinations(self) -> None:
        for environment, message in (
            ({"EXPORT_MODE": "alpha", "EXPECTED_CODEC": "h264"}, "requires EXPECTED_CODEC=hevc"),
            ({"EXPORT_MODE": "alpha", "EXPORT_AUDIO_MODE": "edited_aac"}, "does not contain audio"),
            ({"EXPORT_MODE": "alpha", "FORCE_HARDWARE_UNAVAILABLE": "1"}, "requires EXPORT_MODE=burned"),
        ):
            completed = subprocess.run(
                ["bash", str(SCRIPT)],
                check=False,
                text=True,
                capture_output=True,
                env={"PATH": "/usr/bin:/bin", "PRINT_RESOLVED_NLE_FLAGS": "1", **environment},
            )
            self.assertEqual(completed.returncode, 2, completed.stdout + completed.stderr)
            self.assertIn(message, completed.stderr)

    def test_speaker_ab_engine_and_ground_truth_gate_are_forwarded(self) -> None:
        flags = resolve_flags(
            SUBTITLE_PATH="/tmp/paired.srt",
            SPEAKER_DIARIZATION_ENGINE="fluidaudio_pyannote_community_1",
            REQUIRE_SPEAKER_GROUND_TRUTH="1",
        )
        self.assertEqual(
            flags["SPEAKER_DIARIZATION_ENGINE"],
            "fluidaudio_pyannote_community_1",
        )
        self.assertEqual(flags["REQUIRE_SPEAKER_GROUND_TRUTH"], "1")

    def test_strict_speaker_ground_truth_requires_explicit_engine(self) -> None:
        completed = subprocess.run(
            ["bash", str(SCRIPT)],
            check=False,
            text=True,
            capture_output=True,
            env={
                "PATH": "/usr/bin:/bin",
                "PRINT_RESOLVED_NLE_FLAGS": "1",
                "SUBTITLE_PATH": "/tmp/paired.srt",
                "REQUIRE_SPEAKER_GROUND_TRUTH": "1",
            },
        )
        self.assertEqual(completed.returncode, 2, completed.stdout + completed.stderr)
        self.assertIn("requires an explicit SPEAKER_DIARIZATION_ENGINE", completed.stderr)

    def test_strict_speaker_ground_truth_requires_paired_subtitle_staging(self) -> None:
        completed = subprocess.run(
            ["bash", str(SCRIPT)],
            check=False,
            text=True,
            capture_output=True,
            env={
                "PATH": "/usr/bin:/bin",
                "PRINT_RESOLVED_NLE_FLAGS": "1",
                "SUBTITLE_PATH": "/tmp/paired.srt",
                "STAGE_PAIRED_SUBTITLE": "0",
                "SPEAKER_DIARIZATION_ENGINE": "on_device_acoustic_window_cluster_v2",
                "REQUIRE_SPEAKER_GROUND_TRUTH": "1",
            },
        )
        self.assertEqual(completed.returncode, 2, completed.stdout + completed.stderr)
        self.assertIn("requires STAGE_PAIRED_SUBTITLE=1", completed.stderr)

    def test_invalid_speaker_ab_configuration_fails_closed(self) -> None:
        for environment, message in (
            (
                {"SPEAKER_DIARIZATION_ENGINE": "claimed_neural_engine"},
                "SPEAKER_DIARIZATION_ENGINE must be",
            ),
            (
                {"REQUIRE_SPEAKER_GROUND_TRUTH": "maybe"},
                "REQUIRE_SPEAKER_GROUND_TRUTH must be",
            ),
        ):
            completed = subprocess.run(
                ["bash", str(SCRIPT)],
                check=False,
                text=True,
                capture_output=True,
                env={
                    "PATH": "/usr/bin:/bin",
                    "PRINT_RESOLVED_NLE_FLAGS": "1",
                    **environment,
                },
            )
            self.assertEqual(
                completed.returncode,
                2,
                completed.stdout + completed.stderr,
            )
            self.assertIn(message, completed.stderr)

    def test_explicit_subtitle_staging_copies_taption_ground_truth_sidecar(self) -> None:
        script = SCRIPT.read_text(encoding="utf-8")
        self.assertIn('"TAPTION_XCUI_EDITOR_HOST":"1"', script)
        self.assertIn('"${SUBTITLE_PATH}.taption.json"', script)
        self.assertIn('"$STAGING_DIR/test/$SUBTITLE_FILENAME.taption.json"', script)
        self.assertIn(
            'TAPTION_BETA_DEVICE_TEST_REQUIRE_SPEAKER_GROUND_TRUTH',
            script,
        )

    def test_invalid_label_fails_closed(self) -> None:
        completed = subprocess.run(
            ["bash", str(SCRIPT)],
            check=False,
            text=True,
            capture_output=True,
            env={
                "PATH": "/usr/bin:/bin",
                "PRINT_RESOLVED_NLE_FLAGS": "1",
                "AISS_NLE_REACTIVE_BODY_FLAG_STATE": "maybe",
            },
        )
        self.assertEqual(completed.returncode, 2, completed.stdout + completed.stderr)

    def test_metal_present_mode_vocabulary_gates_before_device_work(self) -> None:
        # Mode A/B automation: AISS_METAL_PRESENT_MODE is forwarded verbatim
        # into the device ENV_JSON, so the harness must accept the app's exact
        # vocabulary (case-insensitive) and fail closed on anything else
        # before any device work instead of shipping an ignored value.
        for mode in ("a", "transaction", "ca", "sync", "B", "immediate", "async", "command_buffer"):
            completed = subprocess.run(
                ["bash", str(SCRIPT)],
                check=False,
                text=True,
                capture_output=True,
                env={
                    "PATH": "/usr/bin:/bin",
                    "PRINT_RESOLVED_NLE_FLAGS": "1",
                    "AISS_METAL_PRESENT_MODE": mode,
                },
            )
            self.assertEqual(
                completed.returncode, 0, completed.stdout + completed.stderr
            )

        completed = subprocess.run(
            ["bash", str(SCRIPT)],
            check=False,
            text=True,
            capture_output=True,
            env={
                "PATH": "/usr/bin:/bin",
                "PRINT_RESOLVED_NLE_FLAGS": "1",
                "AISS_METAL_PRESENT_MODE": "vsync",
            },
        )
        self.assertEqual(completed.returncode, 2, completed.stdout + completed.stderr)
        self.assertIn("AISS_METAL_PRESENT_MODE must be", completed.stderr)

    def test_invalid_expected_codec_fails_closed_before_device_work(self) -> None:
        completed = subprocess.run(
            ["bash", str(SCRIPT)],
            check=False,
            text=True,
            capture_output=True,
            env={
                "PATH": "/usr/bin:/bin",
                "PRINT_RESOLVED_NLE_FLAGS": "1",
                "EXPECTED_CODEC": "theora",
            },
        )
        self.assertEqual(completed.returncode, 2, completed.stdout + completed.stderr)
        self.assertIn("EXPECTED_CODEC must be", completed.stderr)

    def test_reused_remote_fixture_requires_skip_build(self) -> None:
        completed = subprocess.run(
            ["bash", str(SCRIPT)],
            check=False,
            text=True,
            capture_output=True,
            env={
                "PATH": "/usr/bin:/bin",
                "PRINT_RESOLVED_NLE_FLAGS": "1",
                "SKIP_MEDIA_COPY": "1",
                "SKIP_BUILD": "0",
            },
        )
        self.assertEqual(completed.returncode, 2, completed.stdout + completed.stderr)
        self.assertIn("SKIP_MEDIA_COPY=1 requires SKIP_BUILD=1", completed.stderr)


if __name__ == "__main__":
    unittest.main()
