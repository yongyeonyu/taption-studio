#!/usr/bin/env python3
from __future__ import annotations

import importlib.util
from pathlib import Path
import unittest


MODULE_PATH = Path(__file__).with_name("lib") / "test_lane_manifest.py"


def _load_module():
    spec = importlib.util.spec_from_file_location("test_lane_manifest", MODULE_PATH)
    assert spec is not None and spec.loader is not None
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


MANIFEST = _load_module()


# A few methods that MUST be real-touch (genuine physical gesture / owner pain).
KNOWN_REAL_TOUCH = [
    "TaptionUITests/TaptionUITests/testPhysicalDeviceTrackpadMultiTouchPinchProof",
    "TaptionUITests/TaptionUITests/testPhysicalDeviceTimelineTouchKeyboardEditProof",
    "TaptionUITests/TaptionUITests/testLHandleNormalActualDragAndNoStealProof",
    "TaptionUITests/TaptionUITests/testPlayButtonAdvancesVideoClock",
    "TaptionUITests/TaptionUITests/testSelectIPadDownloadsVideoByPrefix",
    "TaptionUITests/PlayheadSnapInteractionUITests/testDragEndArrowToCenteredPlayheadKeepsSnapTouchingTail",
    "TaptionUITests/HelpScreenshotCaptureUITests/testCaptureRequestedHelpScreenshot",
    "TaptionUITests/CutBoundaryDragUITests/testCutBoundaryPinRealDragMovesBoundaryAndLongPressAdds",
    "TaptionUITests/ProjectOpenVideoLoadUITests/testOpeningProjectLoadsVideoAndPlayheadIsUsable",
    "TaptionUITests/ProjectOpenVideoLoadUITests/testProjectBrowserRowTapOpensSavedLargeProject",
    "TaptionUITests/ScrubResponsivenessUITests/testTimelineScrubTracksPlayheadResponsively",
]

# A few methods that MUST NOT be real-touch: identifier-existence /
# forced-fixture assertion checks already covered by the console (LANE B).
KNOWN_FUNCTION_LEVEL = [
    "TaptionUITests/TaptionUITests/testEditorAutomationIdentifiersExist",
    "TaptionUITests/TaptionUITests/testPortraitEditorAutomationIdentifiersExist",
    "TaptionUITests/TaptionUITests/testNLEClipControlsAndMergePopupForcedFixture",
    "TaptionUITests/TaptionUITests/testModelStorageDeleteUnusedForcedFixture",
    "TaptionUITests/TaptionUITests/testVoiceBoundaryPanelCreatesTemporarySegment",
    "TaptionUITests/TaptionUITests/testLaunchPerformance",
]


class TestLaneManifestTests(unittest.TestCase):
    def test_manifest_non_empty(self) -> None:
        self.assertTrue(MANIFEST.REAL_TOUCH_XCUI_TESTS)
        self.assertGreater(len(MANIFEST.REAL_TOUCH_XCUI_TESTS), 20)

    def test_filters_are_well_formed(self) -> None:
        for flt in MANIFEST.REAL_TOUCH_XCUI_TESTS:
            self.assertIsInstance(flt, str)
            parts = flt.split("/")
            self.assertEqual(len(parts), 3, f"bad filter shape: {flt}")
            bundle, cls, method = parts
            self.assertEqual(bundle, "TaptionUITests", f"bad bundle: {flt}")
            self.assertTrue(cls, f"empty class: {flt}")
            self.assertTrue(method.startswith("test"), f"method must start with test: {flt}")

    def test_no_duplicate_filters(self) -> None:
        filters = MANIFEST.REAL_TOUCH_XCUI_TESTS
        self.assertEqual(len(filters), len(set(filters)))

    def test_helper_returns_copy(self) -> None:
        first = MANIFEST.real_touch_test_filters()
        first.append("MUTATED")
        self.assertNotIn("MUTATED", MANIFEST.REAL_TOUCH_XCUI_TESTS)
        self.assertEqual(
            MANIFEST.real_touch_test_filters(), list(MANIFEST.REAL_TOUCH_XCUI_TESTS)
        )

    def test_known_real_touch_present(self) -> None:
        for flt in KNOWN_REAL_TOUCH:
            self.assertIn(flt, MANIFEST.REAL_TOUCH_XCUI_TESTS, f"missing real-touch: {flt}")

    def test_known_function_level_absent(self) -> None:
        for flt in KNOWN_FUNCTION_LEVEL:
            self.assertNotIn(flt, MANIFEST.REAL_TOUCH_XCUI_TESTS, f"should be LANE B: {flt}")

    def test_function_level_note_and_owner_pain_present(self) -> None:
        self.assertIn("TAPTION_TEST_CONSOLE_AUTORUN=all", MANIFEST.FUNCTION_LEVEL_NOTE)
        self.assertTrue(MANIFEST.OWNER_PAIN_REAL_TOUCH_PRIORITIES)
        ids = {p["id"] for p in MANIFEST.OWNER_PAIN_REAL_TOUCH_PRIORITIES}
        self.assertIn("playback_playhead_follow", ids)
        self.assertIn("cut_boundary_pin_drag", ids)
        self.assertIn("project_open_video_load", ids)
        self.assertIn("large_project_scrub_responsiveness", ids)

    def test_owner_pain_recommended_new_marked_done(self) -> None:
        done_ids = {
            p["id"]
            for p in MANIFEST.OWNER_PAIN_REAL_TOUCH_PRIORITIES
            if p["recommended_new"].startswith("DONE:")
        }
        for expected in (
            "playback_playhead_follow",
            "cut_boundary_pin_drag",
            "project_open_video_load",
            "large_project_scrub_responsiveness",
        ):
            self.assertIn(expected, done_ids, f"owner pain not marked DONE: {expected}")


if __name__ == "__main__":
    unittest.main(verbosity=2)
