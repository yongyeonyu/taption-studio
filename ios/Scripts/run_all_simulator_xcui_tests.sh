#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
REPORT_DIR="${REPORT_DIR:-$ROOT_DIR/Reports/BetaDeviceTest/all-simulator-xcui-tests}"
DESTINATION="${SIMULATOR_DESTINATION:-platform=iOS Simulator,name=iPad Air 11-inch (M4),OS=26.5}"
DERIVED_DATA_PATH="${DERIVED_DATA_PATH:-$ROOT_DIR/build/AllSimulatorXCUITestsDerivedData}"
CLONED_SOURCE_PACKAGES_DIR_PATH="${CLONED_SOURCE_PACKAGES_DIR_PATH:-}"
ENABLE_CODE_COVERAGE="${ENABLE_CODE_COVERAGE:-}"
RESULT_BUNDLE_PATH="${RESULT_BUNDLE_PATH:-$REPORT_DIR/xcui-device-test.xcresult}"
LOG_PATH="${XCODEBUILD_LOG_PATH:-$REPORT_DIR/xcui-simulator-test.log}"
BUILD_FOR_TESTING_LOG_PATH="${BUILD_FOR_TESTING_LOG_PATH:-$REPORT_DIR/xcui-simulator-build-for-testing.log}"
PRIVACY_PREFLIGHT_LOG_PATH="${PRIVACY_PREFLIGHT_LOG_PATH:-$REPORT_DIR/simulator-privacy-preflight.log}"
PREGRANT_SIMULATOR_PRIVACY="${PREGRANT_SIMULATOR_PRIVACY:-1}"
PARALLEL_TESTING_ENABLED="${PARALLEL_TESTING_ENABLED:-YES}"
PARALLEL_WORKER_COUNT="${PARALLEL_WORKER_COUNT:-2}"
TIMING_SHARD_MANIFEST="${TIMING_SHARD_MANIFEST:-}"
SHARD_COUNT="${SHARD_COUNT:-1}"
SHARD_INDEX="${SHARD_INDEX:-0}"

# xcodebuild forwards only TEST_RUNNER_-prefixed variables into the XCTest
# runner, stripping that prefix before the test process reads them.
if [[ -n "${TAPTION_UI_TEST_BENCH_VIDEO:-}" ]]; then
  export TEST_RUNNER_TAPTION_UI_TEST_BENCH_VIDEO="$TAPTION_UI_TEST_BENCH_VIDEO"
fi
if [[ -n "${TAPTION_UI_TEST_BENCH_SRT:-}" ]]; then
  export TEST_RUNNER_TAPTION_UI_TEST_BENCH_SRT="$TAPTION_UI_TEST_BENCH_SRT"
fi

# shellcheck disable=SC1091
source "$ROOT_DIR/Scripts/lib/xcode_logging.sh"

mkdir -p "$REPORT_DIR"
rm -rf "$RESULT_BUNDLE_PATH"

physical_only_tests=(
  "testPhysicalHardwareKeyboardKeepsNormalEditorLayoutDuringInlineEditing"
  "testSTTInstalledSmallPrewarmOverlapsRealTrackpadDrag"
  "testTrackpadDragKeepsMovedFrameAfterRelease"
  "testNLEClipLeadingTrimEdgeAutoScrollConsumesViewportAndCommits"
  "testNLEClipTrimForcedRippleDeletesContainedSubtitleFromFivePerClipFixture"
  "testNLEClipTrimForcedRippleKeepsFollowingClipTouchingOnPhysicalFixture"
  "testNLEClipTrimHandleTapArmsStagedStateForcedFixture"
  "testNLEClipTrimSelectedArrowDragMovesSelectedClipBoundary"
  "testNLEClipTrimSlowOutwardDragLengthensSelectedClipBoundary"
  "testPhysicalDeviceEditModeEnterExitCyclesKeepSoftwareKeyboardContract"
  "testPhysicalDeviceKeyboardToolbarFloatsSnapsAndPersists"
  "testPhysicalDeviceVideoInfoButtonTapOpensPopup"
  "testPhysicalDeviceAutoTranslationContinuesAfterBackgrounding"
  "testPhysicalDeviceClipTouchEditingWorksDuringSoftwareKeyboardEditing"
  "testPhysicalDeviceCutAnalysisContinuesAfterBackgrounding"
  "testPhysicalDevicePlaybackAndTrackpadMovePlayheadInRealTime"
  "testPhysicalDeviceSTTContinuesAfterBackgrounding"
  "testPhysicalDeviceSTTInstalledSmallPrewarmOverlapsRealTrackpadDrag"
  "testPhysicalDeviceSoftKeyboardPlaybackDragAndExplicitHideContract"
  "testPhysicalDeviceSpeakerRecognitionContinuesAfterBackgrounding"
  "testPhysicalDeviceSubtitleCaretRestoresAfterManualStopAndNaturalEnd"
  "testPhysicalDeviceSystemKeyboardHideExitsSubtitleEditingOnce"
  "testPhysicalDeviceTimelineTouchKeyboardEditProof"
  "testPhysicalDeviceTouchWidgetShowsCompleteSubtitleAndLiveLineBreak"
  "testPhysicalDeviceTrackpadDragKeepsMovedFrameAfterRelease"
  "testPhysicalDeviceTrackpadMultiTouchPinchProof"
  "testPhysicalDeviceTrackpadTwoFingerSliceReplayProof"
  "testPhysicalDeviceThemeAIAndNoiseFilterSurfacesAreReachable"
  "testPhysicalDeviceVADContinuesAfterBackgrounding"
  "testPhysicalDeviceVideoAnalysisMenuAndStorageAudit"
  "testPhysicalDeviceVideoExportContinuesAfterBackgrounding"
  "testPhysicalDeviceWebRTCAPMNoiseSuppressionVAD"
  "testSelectIPadDownloadsVideoByPrefix"
  "testLHandleNormalActualDragAndNoStealProof"
  "testLHandleLandscapeEditingActualDragAndNoStealProof"
  "testPortraitEditorAutomationIdentifiersExist"
)

phone_only_tests=(
  "testKeyboardFocusedLayoutShowsWaveformEditBar"
  "testPhoneLandscapePopupBudgetsStayInsideViewport"
  "testPhoneMoreTabOpensPopupContainingHome"
)

only_testing_args=(
  -only-testing:TaptionUITests/TaptionUITests
)
if [[ -n "$TIMING_SHARD_MANIFEST" ]]; then
  only_testing_args=()
  while IFS= read -r test_filter; do
    [[ -n "$test_filter" ]] && only_testing_args+=("-only-testing:$test_filter")
  done < <(
    python3 "$ROOT_DIR/Scripts/shard_xcui_test_filters.py" \
      --manifest "$TIMING_SHARD_MANIFEST" \
      --shard-count "$SHARD_COUNT" \
      --shard-index "$SHARD_INDEX"
  )
  if [[ "${#only_testing_args[@]}" -eq 0 ]]; then
    echo "timing shard selected no XCUITest filters" >&2
    exit 2
  fi
fi

base_xcode_args=(
  -project "$ROOT_DIR/taption.xcodeproj"
  -scheme Taption
  -configuration Debug
  -destination "$DESTINATION"
  -derivedDataPath "$DERIVED_DATA_PATH"
  -parallel-testing-enabled "$PARALLEL_TESTING_ENABLED"
  -skipPackagePluginValidation
  -skipMacroValidation
  -jobs 2
  COMPILER_INDEX_STORE_ENABLE=NO
  "${only_testing_args[@]}"
)
if [[ "$PARALLEL_TESTING_ENABLED" == "YES" ]]; then
  base_xcode_args+=(
    -parallel-testing-worker-count "$PARALLEL_WORKER_COUNT"
  )
fi
if [[ -n "$CLONED_SOURCE_PACKAGES_DIR_PATH" ]]; then
  base_xcode_args+=(
    -clonedSourcePackagesDirPath "$CLONED_SOURCE_PACKAGES_DIR_PATH"
  )
fi
if [[ -n "$ENABLE_CODE_COVERAGE" ]]; then
  base_xcode_args+=(
    -enableCodeCoverage "$ENABLE_CODE_COVERAGE"
  )
fi
for test_name in "${physical_only_tests[@]}"; do
  base_xcode_args+=("-skip-testing:TaptionUITests/TaptionUITests/$test_name")
done
if [[ "$DESTINATION" != *"iPhone"* ]]; then
  for test_name in "${phone_only_tests[@]}"; do
    base_xcode_args+=("-skip-testing:TaptionUITests/TaptionUITests/$test_name")
  done
fi

destination_value() {
  local wanted_key="$1"
  local part key
  local -a destination_parts
  IFS=',' read -r -a destination_parts <<< "$DESTINATION"
  for part in "${destination_parts[@]}"; do
    part="${part#"${part%%[![:space:]]*}"}"
    key="${part%%=*}"
    if [[ "$key" == "$wanted_key" ]]; then
      printf '%s\n' "${part#*=}"
      return 0
    fi
  done
  return 1
}

resolve_simulator_udid() {
  if [[ -n "${SIMULATOR_UDID:-}" ]]; then
    printf '%s\n' "$SIMULATOR_UDID"
    return 0
  fi

  local destination_id
  destination_id="$(destination_value id || true)"
  if [[ -n "$destination_id" ]]; then
    printf '%s\n' "$destination_id"
    return 0
  fi

  xcrun simctl list devices available -j \
    | python3 "$ROOT_DIR/Scripts/resolve_simulator_destination.py" \
        --destination "$DESTINATION"
}

pregrant_simulator_privacy() {
  local simulator_udid app_path service
  simulator_udid="$(resolve_simulator_udid)"
  app_path="$DERIVED_DATA_PATH/Build/Products/Debug-iphonesimulator/Taption.app"
  if [[ ! -d "$app_path" ]]; then
    echo "built simulator app not found: $app_path" >&2
    return 1
  fi

  xcrun simctl boot "$simulator_udid" >/dev/null 2>&1 || true
  xcrun simctl bootstatus "$simulator_udid" -b
  xcrun simctl install "$simulator_udid" "$app_path"
  for service in photos microphone; do
    xcrun simctl privacy "$simulator_udid" grant "$service" com.taption.studio
  done
}

run_xcodebuild_quiet \
  "$BUILD_FOR_TESTING_LOG_PATH" \
  "${base_xcode_args[@]}" \
  build-for-testing

if [[ "$PREGRANT_SIMULATOR_PRIVACY" == "1" ]]; then
  if ! pregrant_simulator_privacy >"$PRIVACY_PREFLIGHT_LOG_PATH" 2>&1; then
    echo "simulator privacy preflight failed: $PRIVACY_PREFLIGHT_LOG_PATH" >&2
    tail -n 80 "$PRIVACY_PREFLIGHT_LOG_PATH" >&2 || true
    exit 1
  fi
fi

run_xcodebuild_quiet \
  "$LOG_PATH" \
  "${base_xcode_args[@]}" \
  -resultBundlePath "$RESULT_BUNDLE_PATH" \
  test-without-building
