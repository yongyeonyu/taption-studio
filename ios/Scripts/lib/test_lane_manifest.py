#!/usr/bin/env python3
"""Two-lane hybrid test architecture manifest (pure, importable, device-free).

This module is the single source of truth that SEPARATES Taption's tests into
two lanes by *need*, so the real-touch lane can be run owner-free by Dex and the
function-level lane stays fast/in-process.

    LANE A — "real-touch" (this manifest, REAL_TOUCH_XCUI_TESTS)
        XCUITest methods that need GENUINE physical input or that verify the
        OWNER-REPORTED-BROKEN behaviors. Driven out-of-process by the XCUITest
        runner app on a connected physical iPad
        (ios/Scripts/run_connected_ipad_taption_ui_tests.py --lane real-touch).

    LANE B — "function-level" (NOT listed here; the in-app Test Console `=all`)
        Logic/state measurement that drives ContentViewModel in-process via the
        built-in Test Console (TAPTION_TEST_CONSOLE_AUTORUN=all). The catalog of
        those plans lives in ios/Taption/test/TestConsoleCatalog.swift
        (`allPlans`). This module intentionally does NOT re-list them — the
        console catalog is their source of truth. See FUNCTION_LEVEL_NOTE.

SPLIT CRITERION (owner's rule, verbatim):
    - new-release / has-test-record  -> function-level  (LANE B, console =all)
    - owner-reported-broken          -> real-touch      (LANE A, XCUITest)

    In other words the lane split is NOT merely "uses a gesture API vs not."
    Features that are newly released or already carry an established regression
    record run fast in-process on the function-level lane. The things the owner
    reports as "not working well" ('잘 안된다') get REAL physical-touch
    verification, because a function-level assertion can miss real-UI /
    real-interaction / motion bugs. The real-touch lane therefore contains:
      (1) the irreducible physical-gesture set — press(forDuration:thenDragTo:)
          drags/scrubs, XCUICoordinate drags, multi-finger/trackpad pinch,
          real hardware keyboard (typeText/typeKey) + keyboard-visibility
          audits, timeline touch-target selection (touch IS the assertion),
          cross-app Files/Downloads/Photos pickers, and screenshot capture; AND
      (2) the owner's CURRENT reported pain points (playback follow/freeze,
          cut-boundary pin drag, project-open video load, timeline scrub
          responsiveness) — verified through real touch + motion capture.
"""

from __future__ import annotations

# Fully-qualified `-only-testing:` filters: TaptionUITests/<Class>/<method>.
# LANE A. Every entry needs genuine physical input OR verifies an
# owner-reported-broken behavior. Grouped by why it stays real-touch.
REAL_TOUCH_XCUI_TESTS: list[str] = [
    # --- Timeline touch-target selection (the TOUCH is the assertion) ---
    "TaptionUITests/TaptionUITests/testTouchingTimelineSubtitleSegmentSelectsIt",
    "TaptionUITests/TaptionUITests/testTouchingTimelineSilenceSegmentEdgeSelectsIt",
    "TaptionUITests/TaptionUITests/testSubtitleEditorSingleTapSelectsAndDoubleTapEdits",

    # --- NLE clip real-drag / real-tap latency proofs (press+drag / move / trim / split) ---
    "TaptionUITests/TaptionUITests/testNLETimelineDragLogsLatencyForcedFixture",
    "TaptionUITests/TaptionUITests/testNLEClipTapFocusLogsLatencyForcedFixture",
    "TaptionUITests/TaptionUITests/testNLEClipMoveLogsLatencyForcedFixture",
    "TaptionUITests/TaptionUITests/testNLEClipTrimAdjustLogsLatencyForcedFixture",
    "TaptionUITests/TaptionUITests/testNLEClipSplitLogsLatencyForcedFixture",

    # --- Real hardware keyboard + keyboard-visibility / floating-nav audits ---
    "TaptionUITests/TaptionUITests/testFloatingKeyboardNavigationOverlayAppearsForSubtitleEditorEdit",
    "TaptionUITests/TaptionUITests/testSubtitleEditorKeyboardNavigationKeepsKeyboardVisibleAcrossRows",
    "TaptionUITests/TaptionUITests/testSubtitleEditorKeyboardHideDismissesEditMode",
    "TaptionUITests/TaptionUITests/testSubtitleEditorReturnEndsTextInput",
    "TaptionUITests/TaptionUITests/testTimelineEditModeLandscapeKeyboardHideDismissesEditMode",
    "TaptionUITests/TaptionUITests/testFloatingKeyboardNavigationOverlayShowsControlsForTimelineEdit",
    "TaptionUITests/TaptionUITests/testTimelineEditModeLandscapeKeepsZoomWidgetBesideVideoRail",
    "TaptionUITests/TaptionUITests/testVideoWidgetTapKeepsSubtitleEditorKeyboardVisible",
    "TaptionUITests/TaptionUITests/testPortraitSubtitleEditorSpecialButtonsKeepKeyboardVisibleAcrossRows",

    # --- Landscape/Portrait timeline+editor keyboard/trackpad audit family ---
    "TaptionUITests/TaptionUITests/testLandscapeTimelineEditInteractionSmokeKeepsKeyboardForCursorDiamondAndRapidNext",
    "TaptionUITests/TaptionUITests/testLandscapeEditModeKeyboardAuditKeepsKeyboardForSpecialButtonsAndTrackpad",
    "TaptionUITests/TaptionUITests/testLandscapeEditModeKeyboardAuditKeepsKeyboardAfterRowNavigationThenGlobalCanvasScrub",
    "TaptionUITests/TaptionUITests/testLandscapeEditModeKeyboardAuditRowTapKeepsKeyboardVisible",
    "TaptionUITests/TaptionUITests/testLandscapeTimelineSpecialNextRecentersActiveInputInTimelineFrame",
    "TaptionUITests/TaptionUITests/testPortraitTimelineEditModeMatchesNormalSpecialWidgetGeometryAndLogsLayout",
    "TaptionUITests/TaptionUITests/testTimelineEditModeKeyboardAuditKeepsKeyboardAfterNextBurstThenGlobalCanvasScrub",
    "TaptionUITests/TaptionUITests/testTimelineEditModeKeyboardAuditKeepsNavigationContextAfterGlobalCanvasScrubThenNext",
    "TaptionUITests/TaptionUITests/testTimelineEditModeKeyboardAuditKeepsNavigationContextAfterBurstPauseAndExtraNext",
    "TaptionUITests/TaptionUITests/testTimelineEditModeKeyboardAuditAfterVolumeSliderOverlayKeepsNavigationContext",
    "TaptionUITests/TaptionUITests/testTimelineEditModeKeyboardAuditImmediatelyAfterVolumeSliderOverlayKeepsNavigationContext",
    "TaptionUITests/TaptionUITests/testTimelineEditModeKeyboardAuditRapidNextBurstOnIpadDerivedFixture",
    "TaptionUITests/TaptionUITests/testTimelineEditModeKeyboardAuditIpadDerivedBurstThenDelayedGlobalCanvasScrub",
    "TaptionUITests/TaptionUITests/testTimelineEditModeKeyboardAuditAfterNextBurstVolumeOverlayAndDelayedGlobalCanvasScrub",
    "TaptionUITests/TaptionUITests/testTimelineEditModeKeyboardAuditAfterNextBurstVolumeOverlayAndDelayedTrackpadScrub",
    "TaptionUITests/TaptionUITests/testTimelineEditModeKeyboardAuditAfterAutosaveDebounceKeepsNavigationContext",
    "TaptionUITests/TaptionUITests/testTimelineEditModeKeyboardAuditTextTapKeepsNavigationContext",
    "TaptionUITests/TaptionUITests/testTimelineEditModeKeyboardAuditKeepsKeyboardAfterSliderTouchThenSameTimelineFieldTap",
    "TaptionUITests/TaptionUITests/testTimelineEditModeKeyboardAuditSyntheticSameSegmentBlurAfterSliderTouchPreservesRefocus",
    "TaptionUITests/TaptionUITests/testPortraitEditModeKeyboardAuditKeepsKeyboardForSpecialButtonsAndTrackpad",
    "TaptionUITests/TaptionUITests/testPortraitTimelineEditModeSpecialNextAdvancesInlineEditorBeforeZoomOrScrub",
    "TaptionUITests/TaptionUITests/testPortraitTimelineEditModeKeyboardAuditKeepsNavigationContextAfterZoomAndScrub",

    # --- L-handle actual-drag no-steal proofs (real drag of the handle) ---
    "TaptionUITests/TaptionUITests/testLHandleNormalActualDragAndNoStealProof",
    "TaptionUITests/TaptionUITests/testLHandleLandscapeEditingActualDragAndNoStealProof",

    # --- OWNER PAIN #1: playback must FOLLOW + buttons stay live (KPD-211) ---
    "TaptionUITests/TaptionUITests/testPlayButtonAdvancesVideoClock",
    "TaptionUITests/TaptionUITests/testTrackpadSpecialAreaWholeBoxTogglesPlaybackState",
    "TaptionUITests/TaptionUITests/testTimelineInlineEditPlaybackKeepsLiveTextInputOwnerStableAcrossBoundaries",
    # Capture-then-analyze REAL-TOUCH playhead-motion proof: taps real Play,
    # samples the live playhead frame over ~2.4s and asserts it ADVANCES
    # monotonically (catches the KPD-211 freeze where the playhead stays put),
    # plus a mid-playback transport-control tap that must toggle state (UI not
    # frozen). Emits a `playhead_motion_series` JSONL row consumed by
    # ios/Scripts/analyze_playhead_motion.py. Satisfies owner-pain #1.
    "TaptionUITests/PlaybackMotionUITests/testPlaybackPlayheadAdvancesAndUIResponsive",

    # --- OWNER PAIN #2: cut-boundary pin real drag + long-press add (KPD-199) ---
    # Real press-and-drag of a ruler cut-boundary pin (multi-clip fixture seeds
    # the boundaries) that must MOVE the pin's anchored frame, plus a long-press
    # add that must produce a new pin. Emits a `cut_boundary_drag_series` JSONL
    # row consumed by ios/Scripts/analyze_cut_boundary_drag.py. Satisfies
    # owner-pain #2.
    "TaptionUITests/CutBoundaryDragUITests/testCutBoundaryPinRealDragMovesBoundaryAndLongPressAdds",

    # --- OWNER PAIN #3: project-open video-load (KPD-197/203) ---
    # Opens the multi-clip project fixture and asserts the video LOADS (positive
    # total frames, not blank) and the playhead is USABLE (Play advances the
    # frame). Emits a `project_open_video_series` row plus a reusable
    # `playhead_motion_series` row (ios/Scripts/analyze_playhead_motion.py).
    # Satisfies owner-pain #3.
    "TaptionUITests/ProjectOpenVideoLoadUITests/testOpeningProjectLoadsVideoAndPlayheadIsUsable",
    "TaptionUITests/ProjectOpenVideoLoadUITests/testProjectBrowserRowTapOpensSavedLargeProject",

    # --- OWNER PAIN #4: large-project scrub responsiveness (동작속도/스크럽) ---
    # Stepped real drag across the global-canvas timeline; samples the playhead
    # frame after each segment and asserts it TRACKS the drag (monotonic, not
    # stuck, lands near target). Emits a `scrub_responsiveness_series` row plus a
    # reusable `playhead_motion_series` row (ios/Scripts/analyze_playhead_motion.py).
    # Satisfies owner-pain #4.
    "TaptionUITests/ScrubResponsivenessUITests/testTimelineScrubTracksPlayheadResponsively",

    # --- G1 matrix extension: real-touch drag / scrub / pinch under the dense
    #     30min/1000-subtitle fixture (closes the matrix cells the in-app
    #     editing-latency matrix defers to XCUI: D2 nav drag, D3 global-canvas
    #     scrub, B4 pinch-zoom). Each emits an
    #     `interaction_matrix_realtouch_series` row (ios/Scripts/
    #     analyze_interaction_matrix_realtouch.py); the moving cases also emit a
    #     reusable `playhead_motion_series` row. Dex points these at the staged
    #     30min/1000-cue fixture via TAPTION_UI_TEST_BENCH_VIDEO/_SRT/
    #     _MAX_SEGMENTS. Selectors need the trailing "()" to actually run.
    "TaptionUITests/InteractionMatrixRealTouchUITests/testMatrixTrackpadNavigationDragMovesPlayheadRealTouch",
    "TaptionUITests/InteractionMatrixRealTouchUITests/testMatrixGlobalCanvasScrubTracksPlayheadRealTouch",
    "TaptionUITests/InteractionMatrixRealTouchUITests/testMatrixTimelinePinchZoomStaysResponsiveRealTouch",

    # --- Real trackpad drag / scrub / slider drag ---
    "TaptionUITests/TaptionUITests/testTrackpadDragKeepsMovedFrameAfterRelease",
    "TaptionUITests/TaptionUITests/testVideoPanelVolumeSliderCanBeDragged",
    "TaptionUITests/TaptionUITests/testSubtitleEditorScrollbarDragRevealsLowerRows",
    "TaptionUITests/TaptionUITests/testSTTInstalledSmallPrewarmOverlapsRealTrackpadDrag",

    # --- Tap-outside dismiss where the touch drives the behavior ---
    "TaptionUITests/TaptionUITests/testVoiceLiveVADPanelCancelsWhenTappingOutsidePanel",

    # --- Physical-device-only proofs (multi-touch / hardware keyboard / physical menus) ---
    "TaptionUITests/TaptionUITests/testPhysicalDeviceVideoInfoButtonTapOpensPopup",
    "TaptionUITests/TaptionUITests/testPhysicalDeviceSTTInstalledSmallPrewarmOverlapsRealTrackpadDrag",
    "TaptionUITests/TaptionUITests/testPhysicalDeviceTimelineTouchKeyboardEditProof",
    "TaptionUITests/TaptionUITests/testPhysicalDeviceTrackpadMultiTouchPinchProof",
    "TaptionUITests/TaptionUITests/testPhysicalDeviceTrackpadTwoFingerSliceReplayProof",
    "TaptionUITests/TaptionUITests/testPhysicalDeviceVideoAnalysisMenuAndStorageAudit",

    # --- Cross-app Files/Downloads document picker (real out-of-process picker) ---
    "TaptionUITests/TaptionUITests/testSelectIPadDownloadsVideoByPrefix",

    # --- Playhead-snap real drag interactions (separate class) ---
    "TaptionUITests/PlayheadSnapInteractionUITests/testDragEndArrowToCenteredPlayheadKeepsSnapTouchingTail",
    "TaptionUITests/PlayheadSnapInteractionUITests/testDragEndDiamondToCenteredPlayheadKeepsSnapTouchingTail",

    # --- Screenshot capture over the real UI (capture-then-analyze precedent) ---
    "TaptionUITests/HelpScreenshotCaptureUITests/testCaptureRequestedHelpScreenshot",
]


# The owner's four active pain points that the real-touch lane must PRIORITIZE.
# Each maps to existing coverage above and/or a recommended NEW real-touch test
# (see docs/testing/TWO_LANE_TEST_ARCHITECTURE.md "Recommended NEW real-touch
# tests"). Data only — kept here so tooling/docs share one source.
OWNER_PAIN_REAL_TOUCH_PRIORITIES: list[dict[str, str]] = [
    {
        "id": "playback_playhead_follow",
        "complaint": "Playback freeze: press Play, playhead must FOLLOW and buttons stay responsive (KPD-211).",
        "existing_real_touch": "testPlaybackPlayheadAdvancesAndUIResponsive, testPlayButtonAdvancesVideoClock",
        "recommended_new": "DONE: PlaybackMotionUITests/testPlaybackPlayheadAdvancesAndUIResponsive (real-touch playhead-motion capture, analyzed by ios/Scripts/analyze_playhead_motion.py).",
    },
    {
        "id": "cut_boundary_pin_drag",
        "complaint": "Cut-boundary adjustment '안 됨': drag the ruler cut-boundary pin, long-press to delete/add (KPD-199/201 covered the handlers function-level; the complaint is the real gesture).",
        "existing_real_touch": "testCutBoundaryPinRealDragMovesBoundaryAndLongPressAdds",
        "recommended_new": "DONE: CutBoundaryDragUITests/testCutBoundaryPinRealDragMovesBoundaryAndLongPressAdds (real pin press-drag move + long-press add, analyzed by ios/Scripts/analyze_cut_boundary_drag.py). NOTE: the multi-clip fixture seeds .exact (protected) boundaries, so real-touch delete is not asserted here — delete needs a .detected boundary fixture.",
    },
    {
        "id": "project_open_video_load",
        "complaint": "Project-open then video not loading / slow: open a saved project, verify video appears + playhead usable (KPD-197/203).",
        "existing_real_touch": "testOpeningProjectLoadsVideoAndPlayheadIsUsable",
        "recommended_new": "DONE: ProjectOpenVideoLoadUITests/testOpeningProjectLoadsVideoAndPlayheadIsUsable (multi-clip project fixture open -> video-loaded + playhead-usable capture, analyzed by ios/Scripts/analyze_playhead_motion.py).",
    },
    {
        "id": "large_project_scrub_responsiveness",
        "complaint": "Timeline scrub / large-project responsiveness under real drag.",
        "existing_real_touch": "testTimelineScrubTracksPlayheadResponsively, testTimelineEditModeKeyboardAuditKeepsNavigationContextAfterGlobalCanvasScrubThenNext",
        "recommended_new": "DONE: ScrubResponsivenessUITests/testTimelineScrubTracksPlayheadResponsively (stepped real global-canvas scrub -> playhead-tracks capture, analyzed by ios/Scripts/analyze_playhead_motion.py).",
    },
]


# LANE B lives in the console, not here. This note documents that boundary so a
# reader does not expect a function-level list in this module.
FUNCTION_LEVEL_NOTE = (
    "FUNCTION-LEVEL (LANE B) tests are NOT enumerated in this module. They are "
    "the in-app Test Console plans run via TAPTION_TEST_CONSOLE_AUTORUN=all; "
    "their source of truth is TestConsoleCatalog.allPlans "
    "(ios/Taption/test/TestConsoleCatalog.swift). Identifier-existence and "
    "forced-fixture state-assertion XCUITests (e.g. "
    "testEditorAutomationIdentifiersExist, the testNLE*ForcedFixture assertion "
    "checks, testModelStorageDeleteUnusedForcedFixture, the testVoice*Panel "
    "apply/insert assertions) are already migrated to console plans "
    "(KPD-187/190/191/199) and are therefore intentionally ABSENT from "
    "REAL_TOUCH_XCUI_TESTS."
)


def real_touch_test_filters() -> list[str]:
    """Return a copy of the LANE A `-only-testing:` filter strings."""
    return list(REAL_TOUCH_XCUI_TESTS)


if __name__ == "__main__":
    for _filter in real_touch_test_filters():
        print(_filter)
