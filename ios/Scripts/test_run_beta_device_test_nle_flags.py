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

    def test_default_is_off_when_render_spine_unset(self) -> None:
        flags = resolve_flags()
        self.assertEqual(flags["AISS_NLE_RENDER_SPINE"], "0")
        self.assertEqual(flags["AISS_NLE_REACTIVE_BODY_FLAG_STATE"], "off")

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

    def test_waveform_source_reuse_flag_keeps_tristate_contract(self) -> None:
        # rev10 device A/B: unset omits the flag (device default OFF), explicit
        # 0/1 is validated and forwarded verbatim.
        self.assertEqual(
            resolve_flags()["AISS_NLE_WAVEFORM_SOURCE_REUSE"],
            "unset",
        )
        self.assertEqual(
            resolve_flags(AISS_NLE_WAVEFORM_SOURCE_REUSE="0")[
                "AISS_NLE_WAVEFORM_SOURCE_REUSE"
            ],
            "0",
        )
        self.assertEqual(
            resolve_flags(AISS_NLE_WAVEFORM_SOURCE_REUSE="1")[
                "AISS_NLE_WAVEFORM_SOURCE_REUSE"
            ],
            "1",
        )

    def test_waveform_parallel_decode_flag_keeps_tristate_contract(self) -> None:
        self.assertEqual(
            resolve_flags()["AISS_WAVEFORM_PARALLEL_DECODE"],
            "unset",
        )
        self.assertEqual(
            resolve_flags(AISS_WAVEFORM_PARALLEL_DECODE="0")[
                "AISS_WAVEFORM_PARALLEL_DECODE"
            ],
            "0",
        )
        self.assertEqual(
            resolve_flags(AISS_WAVEFORM_PARALLEL_DECODE="1")[
                "AISS_WAVEFORM_PARALLEL_DECODE"
            ],
            "1",
        )

    def test_waveform_reuse_flags_independent(self) -> None:
        # One flag explicit must not force a default onto the other; the unset
        # one still omits so the device keeps its own compiled default.
        flags = resolve_flags(AISS_NLE_WAVEFORM_SOURCE_REUSE="1")
        self.assertEqual(flags["AISS_NLE_WAVEFORM_SOURCE_REUSE"], "1")
        self.assertEqual(flags["AISS_WAVEFORM_PARALLEL_DECODE"], "unset")

    def test_invalid_waveform_source_reuse_fails_closed(self) -> None:
        completed = subprocess.run(
            ["bash", str(SCRIPT)],
            check=False,
            text=True,
            capture_output=True,
            env={
                "PATH": "/usr/bin:/bin",
                "PRINT_RESOLVED_NLE_FLAGS": "1",
                "AISS_NLE_WAVEFORM_SOURCE_REUSE": "2",
            },
        )
        self.assertEqual(completed.returncode, 2, completed.stdout + completed.stderr)
        self.assertIn("AISS_NLE_WAVEFORM_SOURCE_REUSE must be 0 or 1", completed.stderr)

    def test_invalid_waveform_parallel_decode_fails_closed(self) -> None:
        completed = subprocess.run(
            ["bash", str(SCRIPT)],
            check=False,
            text=True,
            capture_output=True,
            env={
                "PATH": "/usr/bin:/bin",
                "PRINT_RESOLVED_NLE_FLAGS": "1",
                "AISS_WAVEFORM_PARALLEL_DECODE": "yes",
            },
        )
        self.assertEqual(completed.returncode, 2, completed.stdout + completed.stderr)
        self.assertIn("AISS_WAVEFORM_PARALLEL_DECODE must be 0 or 1", completed.stderr)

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
