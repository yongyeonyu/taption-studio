#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
REPORT_DIR="${REPORT_DIR:-$ROOT_DIR/Reports/BetaDeviceTest/all-simulator-xcui-tests}"
DESTINATION="${SIMULATOR_DESTINATION:-platform=iOS Simulator,name=iPad Air 11-inch (M4),OS=26.5}"
DERIVED_DATA_PATH="${DERIVED_DATA_PATH:-$ROOT_DIR/build/AllSimulatorXCUITestsDerivedData}"
RESULT_BUNDLE_PATH="${RESULT_BUNDLE_PATH:-$REPORT_DIR/xcui-device-test.xcresult}"
LOG_PATH="${XCODEBUILD_LOG_PATH:-$REPORT_DIR/xcui-simulator-test.log}"

# shellcheck disable=SC1091
source "$ROOT_DIR/Scripts/lib/xcode_logging.sh"

mkdir -p "$REPORT_DIR"
rm -rf "$RESULT_BUNDLE_PATH"

physical_only_tests=(
  "testPhysicalDeviceVideoInfoButtonTapOpensPopup"
  "testPhysicalDeviceSTTInstalledSmallPrewarmOverlapsRealTrackpadDrag"
  "testPhysicalDeviceTimelineTouchKeyboardEditProof"
  "testPhysicalDeviceTrackpadMultiTouchPinchProof"
  "testPhysicalDeviceTrackpadTwoFingerSliceReplayProof"
  "testPhysicalDeviceVideoAnalysisMenuAndStorageAudit"
  "testSelectIPadDownloadsVideoByPrefix"
  "testLHandleNormalActualDragAndNoStealProof"
  "testLHandleLandscapeEditingActualDragAndNoStealProof"
  "testPortraitEditorAutomationIdentifiersExist"
)

xcode_args=(
  -project "$ROOT_DIR/taption.xcodeproj"
  -scheme Taption
  -configuration Debug
  -destination "$DESTINATION"
  -derivedDataPath "$DERIVED_DATA_PATH"
  -parallel-testing-enabled NO
  -jobs 2
  -resultBundlePath "$RESULT_BUNDLE_PATH"
  -only-testing:TaptionUITests/TaptionUITests
)
for test_name in "${physical_only_tests[@]}"; do
  xcode_args+=("-skip-testing:TaptionUITests/TaptionUITests/$test_name")
done
xcode_args+=(test)

run_xcodebuild_quiet "$LOG_PATH" "${xcode_args[@]}"
