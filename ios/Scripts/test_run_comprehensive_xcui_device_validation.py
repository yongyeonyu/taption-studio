#!/usr/bin/env python3
from __future__ import annotations

from pathlib import Path
import re
import subprocess
import unittest


SCRIPT = Path(__file__).with_name("run_comprehensive_xcui_device_validation.sh")
ALL_SIMULATOR_SCRIPT = Path(__file__).with_name("run_all_simulator_xcui_tests.sh")
RUN_BETA_DEVICE_TEST = Path(__file__).with_name("run_beta_device_test.sh")
TAPTION_UI_TESTS = Path(__file__).parents[1] / "TaptionUITests" / "TaptionUITests.swift"
STT_DEVICE_SCRIPT = Path(__file__).with_name(
    "run_stt_prewarm_touch_overlap_xcui_device_test.sh"
)
DOWNLOADS_DEVICE_SCRIPT = Path(__file__).with_name(
    "run_ipad_downloads_video_picker_xcui_device_test.sh"
)
STALE_NAVIGATION_FLAGS = (
    "--require-real-device-navigation-responsiveness",
    "--max-real-device-first-response-ms",
    "--max-real-device-settle-ms",
)


class ComprehensiveXCUIDeviceValidationRunnerTests(unittest.TestCase):
    def test_shell_wrapper_has_valid_bash_syntax(self) -> None:
        result = subprocess.run(
            ["bash", "-n", str(SCRIPT)],
            check=False,
            text=True,
            capture_output=True,
        )

        self.assertEqual(result.returncode, 0, result.stderr)

    def test_beta_basic_features_uses_current_default_analyzer_args(self) -> None:
        source = SCRIPT.read_text(encoding="utf-8")

        self.assertIn('run_subrun "beta_basic_features"', source)
        self.assertIn('run_subrun "all_simulator_ui_tests"', source)
        self.assertIn('run_subrun "video_analysis_menu_storage"', source)
        self.assertIn('run_subrun "video_analysis_beta"', source)
        self.assertIn('run_subrun "downloads_video_picker"', source)
        self.assertIn('run_subrun "stt_small_prewarm"', source)
        self.assertIn('run_all_simulator_xcui_tests.sh', source)
        for flag in STALE_NAVIGATION_FLAGS:
            self.assertNotIn(flag, source)

    def test_all_simulator_runner_covers_class_and_skips_only_physical_tests(self) -> None:
        result = subprocess.run(
            ["bash", "-n", str(ALL_SIMULATOR_SCRIPT)],
            check=False,
            text=True,
            capture_output=True,
        )
        source = ALL_SIMULATOR_SCRIPT.read_text(encoding="utf-8")

        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn("-only-testing:TaptionUITests/TaptionUITests", source)
        self.assertIn('base_xcode_args+=("-skip-testing:TaptionUITests/TaptionUITests/$test_name")', source)
        self.assertIn("testSelectIPadDownloadsVideoByPrefix", source)
        self.assertIn("testPhysicalDeviceVideoInfoButtonTapOpensPopup", source)
        self.assertIn("testLHandleNormalActualDragAndNoStealProof", source)
        self.assertIn("testLHandleLandscapeEditingActualDragAndNoStealProof", source)
        self.assertNotIn("testSTTInstalledSmallPrewarmOverlapsRealTrackpadDrag\"\n", source)

        ui_test_source = TAPTION_UI_TESTS.read_text(encoding="utf-8")
        physical_methods = re.findall(
            r"\bfunc (testPhysicalDevice[A-Za-z0-9_]+)\(",
            ui_test_source,
        )
        self.assertGreater(len(physical_methods), 0)
        for method in physical_methods:
            self.assertIn(f'"{method}"', source)

    def test_physical_xcui_runners_forward_environment_and_skip_plugin_validation(self) -> None:
        stt_source = STT_DEVICE_SCRIPT.read_text(encoding="utf-8")
        downloads_source = DOWNLOADS_DEVICE_SCRIPT.read_text(encoding="utf-8")

        for key in (
            "TAPTION_XCUI_STAGED_MEDIA_FILENAME",
            "TAPTION_XCUI_STAGED_SUBTITLE_FILENAME",
            "TAPTION_XCUI_STAGED_PROOF_LOG_FILENAME",
            "TAPTION_XCUI_STT_PREWARM_DELAY_SECONDS",
            "TAPTION_XCUI_STT_TOUCH_DRAG_SETTLE_SECONDS",
            "TAPTION_XCUI_STT_TOUCH_DRAG_HOLD_SECONDS",
        ):
            self.assertIn(f"export TEST_RUNNER_{key}=", stt_source)
        self.assertIn(
            "export TEST_RUNNER_TAPTION_XCUI_DOWNLOADS_VIDEO_PREFIXES=",
            downloads_source,
        )
        for source in (stt_source, downloads_source):
            self.assertGreaterEqual(source.count("-skipPackagePluginValidation"), 3)
            self.assertGreaterEqual(source.count("-skipMacroValidation"), 3)

    def test_video_analysis_beta_path_is_reported_separately_from_xcui(self) -> None:
        source = SCRIPT.read_text(encoding="utf-8")
        self.assertIn('RUN_VIDEO_ANALYSIS_BETA="${RUN_VIDEO_ANALYSIS_BETA:-1}"', source)
        self.assertIn('report_args+=(--include-video-analysis-beta)', source)
        self.assertIn('"$ROOT_DIR/Scripts/run_video_analysis_device_test.sh"', source)

    def test_beta_device_default_analyzer_args_do_not_reintroduce_stale_navigation_flags(self) -> None:
        source = RUN_BETA_DEVICE_TEST.read_text(encoding="utf-8")

        self.assertIn("--require-media-open-waveform-vad-idle", source)
        self.assertNotIn("--require-media-open-waveform-vad-auto-start", source)
        for flag in STALE_NAVIGATION_FLAGS:
            self.assertNotIn(flag, source)


if __name__ == "__main__":
    unittest.main(verbosity=2)
