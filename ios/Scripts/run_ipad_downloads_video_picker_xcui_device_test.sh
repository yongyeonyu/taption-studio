#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
PROJECT_PATH="$ROOT_DIR/taption.xcodeproj"
SCHEME="${SCHEME:-TaptionPhysicalUITests}"
CONFIGURATION="${CONFIGURATION:-Debug}"
TEST_TARGET_NAME="${TEST_TARGET_NAME:-Taption Tests}"
REUSE_BUILD_FOR_TESTING="${REUSE_BUILD_FOR_TESTING:-0}"
RUN_ID="${RUN_ID:-$(date -u +%Y%m%dT%H%M%SZ)-ipad-downloads-video-picker-xcui}"
REPORT_DIR="${REPORT_DIR:-$ROOT_DIR/Reports/BetaDeviceTest/$RUN_ID}"
DERIVED_DATA_PATH="${DERIVED_DATA_PATH:-$ROOT_DIR/build/IPadDownloadsVideoPickerXCUITestDerivedData}"
SOURCE_PACKAGES_PATH="$DERIVED_DATA_PATH/SourcePackages"
PACKAGE_RESOLVE_LOG_PATH="$REPORT_DIR/device-package-resolve.log"
BUILD_FOR_TESTING_LOG_PATH="$REPORT_DIR/device-build-for-testing.log"
XCUITEST_LOG_PATH="$REPORT_DIR/xcui-device-test.log"
XCUITEST_RESULT_BUNDLE_PATH="$REPORT_DIR/xcui-device-test.xcresult"
DEVICE_DETAILS_LOG_PATH="$REPORT_DIR/device-details.log"
TEST_FILTER="${TEST_FILTER:-TaptionUITests/TaptionUITests/testSelectIPadDownloadsVideoByPrefix}"
DOWNLOADS_VIDEO_PREFIXES="${DOWNLOADS_VIDEO_PREFIXES:-${TAPTION_XCUI_DOWNLOADS_VIDEO_PREFIXES:-디자인_주행성능_안정성까지|디자인, 주행 성능, 안정성까지|디자인}}"

mkdir -p "$REPORT_DIR"

# shellcheck disable=SC1091
source "$ROOT_DIR/Scripts/lib/xcode_logging.sh"

if [[ -z "${DEVICE_ID:-}" ]]; then
  echo "DEVICE_ID is not set. Connected devices:" >&2
  xcrun devicectl list devices >&2 || true
  echo "Run again with DEVICE_ID=<device-id> Scripts/run_ipad_downloads_video_picker_xcui_device_test.sh" >&2
  exit 2
fi

resolve_xcode_destination_id() {
  local requested_id="$1"
  xcrun devicectl device info details --device "$requested_id" >"$DEVICE_DETAILS_LOG_PATH" 2>&1 || {
    printf '%s\n' "$requested_id"
    return
  }
  local hardware_udid
  hardware_udid="$(sed -n 's/.*udid: //p' "$DEVICE_DETAILS_LOG_PATH" | head -1 | tr -d '[:space:]')"
  if [[ -n "$hardware_udid" ]]; then
    printf '%s\n' "$hardware_udid"
  else
    printf '%s\n' "$requested_id"
  fi
}

XCODE_DESTINATION_ID="${XCODE_DESTINATION_ID:-$(resolve_xcode_destination_id "$DEVICE_ID")}"
if [[ "$XCODE_DESTINATION_ID" != "$DEVICE_ID" ]]; then
  echo "Using hardware UDID for xcodebuild destination: $XCODE_DESTINATION_ID (requested DEVICE_ID=$DEVICE_ID)" >&2
fi

write_lock_state() {
  xcrun devicectl device info lockState --device "$DEVICE_ID" >"$REPORT_DIR/device-lock-state.log" 2>&1 || true
}

device_is_locked() {
  write_lock_state
  grep -q "passcodeRequired: true" "$REPORT_DIR/device-lock-state.log"
}

if device_is_locked; then
  echo "device locked; unlock the device and rerun. lock log: $REPORT_DIR/device-lock-state.log" >&2
  exit 3
fi

if command -v automationmodetool >/dev/null 2>&1; then
  AUTOMATION_MODE_STATUS="$(automationmodetool status 2>&1 || true)"
  printf '%s\n' "$AUTOMATION_MODE_STATUS" >"$REPORT_DIR/host-automation-mode.log"
  if printf '%s\n' "$AUTOMATION_MODE_STATUS" | grep -qi "Automation Mode is disabled"; then
    if printf '%s\n' "$AUTOMATION_MODE_STATUS" | grep -q "DOES NOT REQUIRE user authentication"; then
      cat >&2 <<EOF
host Automation Mode is currently disabled, but the host is configured to allow XCUITest to enable it without user authentication.
Continuing so xcodebuild can enable Automation Mode on demand. status log: $REPORT_DIR/host-automation-mode.log
EOF
    else
    cat >&2 <<EOF
host Automation Mode is disabled; XCUITest will time out before test code runs.
Run this once in Terminal, authenticate when prompted, then rerun this script:
  sudo automationmodetool enable-automationmode-without-authentication
status log: $REPORT_DIR/host-automation-mode.log
EOF
    exit 4
    fi
  fi
fi

if [[ "$REUSE_BUILD_FOR_TESTING" == "1" ]]; then
  XCTESTRUN_PATH="$(find "$DERIVED_DATA_PATH/Build/Products" -maxdepth 1 -type f \
    -name "${SCHEME}_*_iphoneos*.xctestrun" -print -quit 2>/dev/null || true)"
  if [[ -z "$XCTESTRUN_PATH" ]]; then
    echo "REUSE_BUILD_FOR_TESTING=1 but no $SCHEME physical xctestrun exists under $DERIVED_DATA_PATH" >&2
    exit 2
  fi
  printf 'reused_xctestrun=%s\n' "$XCTESTRUN_PATH" >"$BUILD_FOR_TESTING_LOG_PATH"
  printf 'package_resolution=reused\n' >"$PACKAGE_RESOLVE_LOG_PATH"
else
  if [[ -f "$SOURCE_PACKAGES_PATH/workspace-state.json" ]] && ! awk -v expected="\"path\" : \"$SOURCE_PACKAGES_PATH/artifacts/" '
    /"path" : "\// && index($0, expected) == 0 { invalid = 1 }
    END { exit invalid ? 1 : 0 }
  ' "$SOURCE_PACKAGES_PATH/workspace-state.json"; then
    echo "Resetting stale SourcePackages state under $SOURCE_PACKAGES_PATH" >&2
    rm -rf "$SOURCE_PACKAGES_PATH"
  fi

  run_xcodebuild_quiet "$PACKAGE_RESOLVE_LOG_PATH" \
    -resolvePackageDependencies \
    -project "$PROJECT_PATH" \
    -scheme "$SCHEME" \
    -derivedDataPath "$DERIVED_DATA_PATH" \
    -skipPackagePluginValidation \
    -skipMacroValidation

  run_xcodebuild_quiet "$BUILD_FOR_TESTING_LOG_PATH" \
    -project "$PROJECT_PATH" \
    -scheme "$SCHEME" \
    -configuration "$CONFIGURATION" \
    -destination "platform=iOS,id=$XCODE_DESTINATION_ID" \
    -derivedDataPath "$DERIVED_DATA_PATH" \
    -enableCodeCoverage NO \
    COMPILER_INDEX_STORE_ENABLE=NO \
    "TEST_TARGET_NAME=$TEST_TARGET_NAME" \
    -skipPackagePluginValidation \
    -skipMacroValidation \
    build-for-testing
fi

if device_is_locked; then
  echo "device locked after build-for-testing; unlock the device and rerun. lock log: $REPORT_DIR/device-lock-state.log" >&2
  exit 3
fi

export TEST_RUNNER_TAPTION_XCUI_DOWNLOADS_VIDEO_PREFIXES="$DOWNLOADS_VIDEO_PREFIXES"

rm -rf "$XCUITEST_RESULT_BUNDLE_PATH"
set +e
run_xcodebuild_quiet "$XCUITEST_LOG_PATH" \
  -project "$PROJECT_PATH" \
  -scheme "$SCHEME" \
  -configuration "$CONFIGURATION" \
  -destination "platform=iOS,id=$XCODE_DESTINATION_ID" \
  -derivedDataPath "$DERIVED_DATA_PATH" \
  -parallel-testing-enabled NO \
  -enableCodeCoverage NO \
  COMPILER_INDEX_STORE_ENABLE=NO \
  "TEST_TARGET_NAME=$TEST_TARGET_NAME" \
  -skipPackagePluginValidation \
  -skipMacroValidation \
  -collect-test-diagnostics never \
  -resultBundlePath "$XCUITEST_RESULT_BUNDLE_PATH" \
  "-only-testing:$TEST_FILTER" \
  test-without-building
xcui_status=$?
set -e

cat >"$REPORT_DIR/summary.txt" <<EOF
status=$([[ "$xcui_status" == "0" ]] && echo "passed" || echo "failed")
exit_status=$xcui_status
test_filter=$TEST_FILTER
device_id=$DEVICE_ID
xcode_destination_id=$XCODE_DESTINATION_ID
downloads_video_prefixes=$DOWNLOADS_VIDEO_PREFIXES
result_bundle=$XCUITEST_RESULT_BUNDLE_PATH
xcodebuild_log=$XCUITEST_LOG_PATH
EOF

echo "report_dir=$REPORT_DIR"
echo "summary=$REPORT_DIR/summary.txt"
exit "$xcui_status"
