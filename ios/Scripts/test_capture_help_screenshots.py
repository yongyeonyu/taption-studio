#!/usr/bin/env python3
"""Tests for capture_help_screenshots.sh plan/selection logic (DEX-176).

Exercises the device-free --print-commands seam: the per-image xcodebuild test
command contract, the resolved launch environment (fixture flags + fixture media
paths + internal-channel enablers + TAPTION_HELP_SHOT), the 28-immediate /
follow-up split read from the registry mirror, and usage errors. No device or
Xcode is required — the seam prints the plan as JSON and exits before any real
work. Also directly unit-tests the registry mirror shape (Scripts/lib).
"""
from __future__ import annotations

import importlib.util
import json
from pathlib import Path
import subprocess
import unittest


REPO_ROOT = Path(__file__).resolve().parents[2]
SCRIPT = REPO_ROOT / "ios/Scripts/capture_help_screenshots.sh"
REGISTRY_PY = REPO_ROOT / "ios/Scripts/lib/help_screenshot_registry.py"


def _load_registry():
    spec = importlib.util.spec_from_file_location("help_screenshot_registry", REGISTRY_PY)
    module = importlib.util.module_from_spec(spec)
    assert spec and spec.loader
    spec.loader.exec_module(module)
    return module


reg = _load_registry()


def run_print(*args: str, **env: str) -> subprocess.CompletedProcess[str]:
    return subprocess.run(
        ["bash", str(SCRIPT), "--print-commands", *args],
        check=False, text=True, capture_output=True,
        env={"PATH": "/usr/bin:/bin:/usr/local/bin", **env},
    )


def run_raw(*args: str, **env: str) -> subprocess.CompletedProcess[str]:
    return subprocess.run(
        ["bash", str(SCRIPT), *args],
        check=False, text=True, capture_output=True,
        env={"PATH": "/usr/bin:/bin:/usr/local/bin", **env},
    )


class RegistryMirrorTests(unittest.TestCase):
    def test_thirty_six_scenarios(self) -> None:
        self.assertEqual(len(reg.SCENARIOS), 36)
        self.assertEqual(len(set(reg.image_names())), 36)

    def test_immediate_and_followup_partition_all(self) -> None:
        immediate = set(reg.immediate_image_names())
        followup = set(reg.followup_image_names())
        self.assertEqual(immediate | followup, set(reg.image_names()))
        self.assertEqual(immediate & followup, set())
        # Every immediate scenario is launch_reproducible; every follow-up is not.
        for name in immediate:
            self.assertEqual(reg.scenario(name)["reachability"], reg.LAUNCH_REPRODUCIBLE)
        for name in followup:
            self.assertNotEqual(reg.scenario(name)["reachability"], reg.LAUNCH_REPRODUCIBLE)

    def test_no_followup_is_placeholdered(self) -> None:
        # Follow-up scenarios are skipped, never captured by --all-immediate.
        immediate = set(reg.immediate_image_names())
        self.assertNotIn("help_timeline_frame_scrub", immediate)
        self.assertNotIn("help_style_save_srt", immediate)

    def test_marker_id_format(self) -> None:
        self.assertEqual(
            reg.marker_id("help_getting_started_open_file"),
            "help.shot.ready.help_getting_started_open_file",
        )

    def test_resolved_env_carries_request_and_channel(self) -> None:
        env = reg.resolved_launch_env("help_getting_started_open_file")
        self.assertEqual(env["TAPTION_HELP_SHOT"], "help_getting_started_open_file")
        self.assertEqual(env["AISS_APP_CHANNEL"], "internal")

    def test_fixture_scenario_injects_media_paths(self) -> None:
        env = reg.resolved_launch_env(
            "help_getting_started_waveform_loaded", "/v.mp4", "/v.srt"
        )
        self.assertEqual(env["AISS_PRELOAD_LOCAL_FIXTURE"], "1")
        self.assertEqual(env["AISS_PRELOAD_VIDEO_PATH"], "/v.mp4")
        self.assertEqual(env["AISS_PRELOAD_SRT_PATH"], "/v.srt")

    def test_home_menu_scenario_needs_no_fixture(self) -> None:
        self.assertFalse(reg.needs_fixture("help_getting_started_open_file"))
        env = reg.resolved_launch_env("help_getting_started_open_file", "/v.mp4", "/v.srt")
        self.assertNotIn("AISS_PRELOAD_VIDEO_PATH", env)

    def test_multiclip_scenario_flags(self) -> None:
        env = reg.resolved_launch_env("help_clip_select_box", "/v.mp4", "/v.srt")
        self.assertEqual(env["AISS_FORCE_NLE_MULTICLIP_FIXTURE"], "1")
        self.assertEqual(
            env["AISS_FORCE_NLE_MULTICLIP_FIXTURE_FOCUS_SELECTED_MIDPOINT"], "1"
        )
        self.assertTrue(reg.needs_fixture("help_clip_select_box"))


class PrintCommandsTests(unittest.TestCase):
    def plan(self, *args: str, **env: str) -> dict:
        result = run_print(*args, **env)
        self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
        return json.loads(result.stdout)

    def test_single_image_plan_shape(self) -> None:
        plan = self.plan("--image", "help_getting_started_open_file", "--device", "DEV1")
        self.assertEqual(plan["select"], "image")
        self.assertEqual(plan["device_id"], "DEV1")
        self.assertEqual(plan["images"], ["help_getting_started_open_file"])
        cap = plan["captures"][0]
        self.assertEqual(cap["marker_id"], "help.shot.ready.help_getting_started_open_file")
        self.assertEqual(cap["crop_region"], "homeMenu")
        self.assertEqual(
            cap["test_environment"]["HELP_SHOT_IMAGE"], "help_getting_started_open_file"
        )
        # The driver contract must be forwarded via the TEST_RUNNER_ prefix, the
        # only mechanism `xcodebuild test` injects into the test runner process.
        # A bare export never reaches the runner and the test would skip.
        self.assertEqual(
            cap["runner_environment"]["TEST_RUNNER_HELP_SHOT_IMAGE"],
            "help_getting_started_open_file",
        )
        # Always-set sentinel so a missing image is a hard failure, not a skip.
        self.assertEqual(cap["runner_environment"]["TEST_RUNNER_HELP_SHOT_REQUESTED"], "1")
        self.assertEqual(cap["test_environment"]["HELP_SHOT_REQUESTED"], "1")
        # Every driver input (not just the image) is forwarded to the runner.
        for key in (
            "HELP_SHOT_MARKER_ID",
            "HELP_SHOT_OUTPUT_DIR",
            "HELP_SHOT_MARKER_TIMEOUT",
            "HELP_SHOT_LAUNCH_ENV_JSON",
        ):
            self.assertIn("TEST_RUNNER_" + key, cap["runner_environment"])
            self.assertEqual(
                cap["runner_environment"]["TEST_RUNNER_" + key],
                cap["test_environment"][key],
            )
        self.assertIn("test", cap["xcodebuild_test_argv"])
        self.assertIn(
            "-only-testing:TaptionUITests/HelpScreenshotCaptureUITests/testCaptureRequestedHelpScreenshot",
            cap["xcodebuild_test_argv"],
        )

    def test_device_placeholder_when_unresolved(self) -> None:
        plan = self.plan("--image", "help_getting_started_open_file")
        self.assertEqual(plan["device_id"], "<device-id>")

    def test_device_from_env(self) -> None:
        plan = self.plan("--image", "help_getting_started_open_file", DEVICE_ID="ENVDEV")
        self.assertEqual(plan["device_id"], "ENVDEV")

    def test_all_immediate_matches_registry(self) -> None:
        plan = self.plan("--all-immediate", "--device", "D")
        self.assertEqual(plan["select"], "all_immediate")
        self.assertEqual(plan["images"], reg.immediate_image_names())
        self.assertEqual(plan["skipped_images"], reg.followup_image_names())
        self.assertEqual(plan["image_count"], len(reg.immediate_image_names()))
        self.assertEqual(plan["skipped_count"], len(reg.followup_image_names()))
        # Every captured scenario is launch_reproducible.
        for cap in plan["captures"]:
            self.assertEqual(cap["reachability"], reg.LAUNCH_REPRODUCIBLE)

    def test_all_immediate_flags_missing_fixture(self) -> None:
        # Without --video-path/--srt-path, fixture scenarios are reported.
        plan = self.plan("--all-immediate", "--device", "D")
        self.assertIn("help_getting_started_waveform_loaded", plan["missing_fixture_images"])
        # Home-menu scenarios never need a fixture.
        self.assertNotIn("help_getting_started_open_file", plan["missing_fixture_images"])

    def test_fixture_paths_injected_into_launch_env(self) -> None:
        plan = self.plan(
            "--image", "help_getting_started_waveform_loaded",
            "--device", "D", "--video-path", "/fix/v.mp4", "--srt-path", "/fix/v.srt",
        )
        cap = plan["captures"][0]
        self.assertEqual(cap["launch_environment"]["AISS_PRELOAD_VIDEO_PATH"], "/fix/v.mp4")
        self.assertEqual(cap["launch_environment"]["AISS_PRELOAD_SRT_PATH"], "/fix/v.srt")
        self.assertEqual(plan["missing_fixture_images"], [])
        env_json = json.loads(cap["test_environment"]["HELP_SHOT_LAUNCH_ENV_JSON"])
        self.assertEqual(env_json["TAPTION_HELP_SHOT"], "help_getting_started_waveform_loaded")

    def test_output_dir_forwarded(self) -> None:
        plan = self.plan(
            "--all-immediate", "--device", "D", "--output-dir", "/tmp/staging",
        )
        self.assertEqual(plan["output_dir"], "/tmp/staging")
        self.assertEqual(plan["captures"][0]["test_environment"]["HELP_SHOT_OUTPUT_DIR"], "/tmp/staging")

    def test_marker_timeout_forwarded(self) -> None:
        plan = self.plan(
            "--image", "help_getting_started_open_file", "--device", "D",
            "--marker-timeout", "45",
        )
        self.assertEqual(plan["marker_timeout"], "45")
        self.assertEqual(
            plan["captures"][0]["test_environment"]["HELP_SHOT_MARKER_TIMEOUT"], "45"
        )

    def test_skipped_logged_on_stderr(self) -> None:
        # In --print-commands mode skip lines go to stderr so stdout is pure JSON.
        result = run_print("--all-immediate", "--device", "D")
        self.assertEqual(result.returncode, 0)
        self.assertIn("follow_up_seam_pending", result.stderr)


class RealRunForwardingTests(unittest.TestCase):
    """The real (device) code path must hand the driver contract to the test
    runner via the TEST_RUNNER_ prefix — the only env mechanism `xcodebuild
    test` forwards into the runner process. Asserted at the source level since a
    real run needs a device + Xcode."""

    SOURCE = SCRIPT.read_text()

    def test_real_run_exports_test_runner_prefixed_vars(self) -> None:
        for var in (
            "TEST_RUNNER_HELP_SHOT_REQUESTED",
            "TEST_RUNNER_HELP_SHOT_IMAGE",
            "TEST_RUNNER_HELP_SHOT_MARKER_ID",
            "TEST_RUNNER_HELP_SHOT_OUTPUT_DIR",
            "TEST_RUNNER_HELP_SHOT_MARKER_TIMEOUT",
            "TEST_RUNNER_HELP_SHOT_LAUNCH_ENV_JSON",
        ):
            self.assertIn("export " + var, self.SOURCE, f"{var} not exported")

    def test_real_run_does_not_rely_on_bare_export(self) -> None:
        # A bare `export HELP_SHOT_IMAGE=` in the run loop would never reach the
        # runner; the contract must go through the prefix.
        self.assertNotIn("export HELP_SHOT_IMAGE=", self.SOURCE)

    def test_requested_sentinel_always_set(self) -> None:
        self.assertIn('export TEST_RUNNER_HELP_SHOT_REQUESTED="1"', self.SOURCE)


class UsageTests(unittest.TestCase):
    def test_no_selection_is_usage_error(self) -> None:
        result = run_raw("--device", "D")
        self.assertEqual(result.returncode, 2)
        self.assertIn("exactly one", result.stderr)

    def test_two_selections_rejected(self) -> None:
        result = run_raw("--image", "help_getting_started_open_file", "--all-immediate")
        self.assertEqual(result.returncode, 2)

    def test_unknown_argument_rejected(self) -> None:
        result = run_raw("--nope")
        self.assertEqual(result.returncode, 2)

    def test_image_requires_value(self) -> None:
        result = run_raw("--image")
        self.assertEqual(result.returncode, 2)

    def test_unknown_image_rejected(self) -> None:
        result = run_print("--image", "help_not_a_real_slide", "--device", "D")
        self.assertEqual(result.returncode, 2)
        self.assertIn("unknown image_name", result.stderr)

    def test_help_exits_zero(self) -> None:
        result = run_raw("--help")
        self.assertEqual(result.returncode, 0)
        self.assertIn("capture_help_screenshots", result.stdout)


if __name__ == "__main__":
    unittest.main()
