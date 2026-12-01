#!/bin/zsh
# STRIPE1201: speech-cleanup timeline stripes tests plus source-pinned suites of touched files on the simulator (dd-sim lane, IPDGAT1130 flags).
set -uo pipefail
ROOT="/Users/u_mo_c/Documents/taption studio"; R="$ROOT/ios/Reports/STRIPE1201"
SIM=E71E995E-2FB2-4962-B819-04BAB4362268
cd "$ROOT/ios"
source Scripts/build_lock.sh
export TAPTION_BUILD_LOCK_TIMEOUT=14400 TMPDIR=/Volumes/QUEHDR1125/tmp LLVM_CAS_MAX_MAPPING_SIZE=4294967296
taption_build_lock_acquire || exit 1
xcrun simctl boot "$SIM" 2>/dev/null; xcrun simctl bootstatus "$SIM" -b >/dev/null 2>&1
rm -rf "$R/unit.xcresult"
xcodebuild test -project taption.xcodeproj -scheme Taption -configuration Debug -destination "platform=iOS Simulator,id=$SIM" \
  -derivedDataPath /Volumes/QUEHDR1125/dd-sim -parallel-testing-enabled NO -skipPackagePluginValidation -skipMacroValidation SWIFT_VERSION=5 \
  OTHER_SWIFT_FLAGS='-Xfrontend -disable-sandbox -Xfrontend -enable-experimental-feature -Xfrontend Lifetimes -enable-bare-slash-regex' \
  COMPILER_INDEX_STORE_ENABLE=NO -resultBundlePath "$R/unit.xcresult" \
  -only-testing:TaptionTests/SpeechCleanupCoordinatorTests \
  -only-testing:TaptionTests/AdaptiveRetainedPageCapacityPolicyTests \
  -only-testing:TaptionTests/BottomMenuPresentationTests \
  -only-testing:TaptionTests/ChapterMenuDiscoverabilityTests \
  -only-testing:TaptionTests/EditModeSubtitleOverlayEditingPolicyTests \
  -only-testing:TaptionTests/EditorAccentCyanSweepSourceTests \
  -only-testing:TaptionTests/EditorCanvasPopupKeyboardCleanupSourceTests \
  -only-testing:TaptionTests/EditorChromePaletteWhiteModeContrastTests \
  -only-testing:TaptionTests/EditorInputCallbackVisibilityContractTests \
  -only-testing:TaptionTests/EditorKeyboardExitContractSourceTests \
  -only-testing:TaptionTests/EditorPlayheadHighlightCaretRequestPolicyTests \
  -only-testing:TaptionTests/HomeRecentProjectRowCompositionTests \
  -only-testing:TaptionTests/HomeRecentProjectTrackpadRoutingPolicyTests \
  -only-testing:TaptionTests/KeyboardHideContextClassifierTests \
  -only-testing:TaptionTests/KeyboardLifecycleFunctionDiagnosticsSourceTests \
  -only-testing:TaptionTests/NLEClipBoundaryGhostBoundsTests \
  -only-testing:TaptionTests/NLEClipStripTimelineLayoutTests \
  -only-testing:TaptionTests/QUA015AFixesTests \
  -only-testing:TaptionTests/SegmentTimelineStaticSurfaceCoverageTests \
  -only-testing:TaptionTests/SegmentTimelineStaticSurfaceRebuildPolicyTests \
  -only-testing:TaptionTests/SubtitleLearningEntryPointTests \
  -only-testing:TaptionTests/SubtitleSegmentArrowVisibilityPolicyTests \
  -only-testing:TaptionTests/SubtitleTextLaneAndLoadingGridOwner0729Tests \
  -only-testing:TaptionTests/TaptionArchitectureBoundaryTests \
  -only-testing:TaptionTests/TaptionBottomMenuKitBoundaryTests \
  -only-testing:TaptionTests/TaptionStudioSoftVisualSystemTests \
  -only-testing:TaptionTests/TimelineNonColourStateCueSourceTests \
  -only-testing:TaptionTests/TimelineRenderSpineTests \
  -only-testing:TaptionTests/TimelineSurfaceSwapParityTests \
  -only-testing:TaptionTests/TimelineWaveformGPUScenePresentationTests \
  -only-testing:TaptionTests/TimelineWaveformLaneSharedProjectionTests \
  -only-testing:TaptionTests/TrackpadSpecialTouchAreaViewTests \
  -only-testing:TaptionTests/TransportEraserAndPencilPlacementSourceTests \
  -only-testing:TaptionTests/UISurfaceVisibilityCheckTests \
  -only-testing:TaptionTests/WaveformRetainedPageRefillDirectionPolicyTests \
  -only-testing:TaptionTests/WaveformRetainedRenderWindowPolicyTests > "$R/unit.log" 2>&1
rc=$?
echo "exit=$rc" >> "$R/unit.log"
taption_build_lock_release
grep -E "Test run with|Suite .*(passed|failed)|✘|error:" "$R/unit.log" | cut -c1-250 | tail -20
exit $rc
