#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
PROJECT_PATH="$ROOT_DIR/taption.xcodeproj"
# shellcheck disable=SC1091
source "$ROOT_DIR/Scripts/lib/ui_test_host.sh"
SCHEME="${SCHEME:-$UI_TEST_HOST_SCHEME}"
CONFIGURATION="${CONFIGURATION:-Debug}"
BUNDLE_ID="${BUNDLE_ID:-$UI_TEST_HOST_BUNDLE_ID}"
TEST_TARGET_NAME="${TEST_TARGET_NAME:-$UI_TEST_HOST_TEST_TARGET}"
REUSE_BUILD_FOR_TESTING="${REUSE_BUILD_FOR_TESTING:-0}"
MEDIA_PATH="${MEDIA_PATH:-}"
MEDIA_FILENAME="${MEDIA_FILENAME:-taption-heydealer-first180s.mp4}"
SUBTITLE_PATH="${SUBTITLE_PATH:-}"
SUBTITLE_FILENAME="${SUBTITLE_FILENAME:-${MEDIA_FILENAME%.*}.srt}"
PROOF_LOG_FILENAME="${PROOF_LOG_FILENAME:-beta-device-test-stt_installed_small_prewarm.jsonl}"
RUN_ID="${RUN_ID:-$(date -u +%Y%m%dT%H%M%SZ)-stt-prewarm-touch-overlap-xcui}"
REPORT_DIR="${REPORT_DIR:-$ROOT_DIR/Reports/BetaDeviceTest/$RUN_ID}"
DERIVED_DATA_PATH="${DERIVED_DATA_PATH:-$ROOT_DIR/build/STTPrewarmTouchXCUITestDerivedData}"
SOURCE_PACKAGES_PATH="$DERIVED_DATA_PATH/SourcePackages"
PACKAGE_RESOLVE_LOG_PATH="$REPORT_DIR/device-package-resolve.log"
BUILD_FOR_TESTING_LOG_PATH="$REPORT_DIR/device-build-for-testing.log"
BUILD_SETTINGS_LOG_PATH="$REPORT_DIR/device-build-settings.log"
INSTALL_LOG_PATH="$REPORT_DIR/device-install.log"
XCUITEST_LOG_PATH="$REPORT_DIR/xcui-device-test.log"
XCUITEST_RESULT_BUNDLE_PATH="$REPORT_DIR/xcui-device-test.xcresult"
COPY_MEDIA_LOG_PATH="$REPORT_DIR/device-copy-media.log"
COPY_MEDIA_JSON_PATH="$REPORT_DIR/device-copy-media.json"
COPY_PROOF_LOG_PATH="$REPORT_DIR/device-copy-proof-log.log"
COPY_PROOF_JSON_PATH="$REPORT_DIR/device-copy-proof-log.json"
COPY_OUTPUT_LOG_PATH="$REPORT_DIR/device-copy-test-output.log"
COPY_OUTPUT_JSON_PATH="$REPORT_DIR/device-copy-test-output.json"
HOST_AUTOMATION_MODE_LOG_PATH="$REPORT_DIR/host-automation-mode.log"
HOST_AUTOMATION_MODE_PREFLIGHT_PATH="$REPORT_DIR/host-automation-mode-preflight.json"
HOST_AUTOMATION_MODE_PREFLIGHT_ANALYSIS_PATH="$REPORT_DIR/host-automation-mode-preflight-analysis.json"
HOST_DEVELOPER_TOOLS_LOG_PATH="$REPORT_DIR/host-developer-tools-security.log"
REMOTE_AUTOMATION_DIR="${REMOTE_AUTOMATION_DIR:-tmp/TaptionTemporaryWorkspace/Diagnostics/Automation}"
REMOTE_AUTOMATION_LOG_PATH="${REMOTE_AUTOMATION_LOG_PATH:-$REMOTE_AUTOMATION_DIR/latest.jsonl}"
REMOTE_INPUT_LOG_PATH="${REMOTE_INPUT_LOG_PATH:-$REMOTE_AUTOMATION_DIR/input.jsonl}"
COPY_TIMEOUT_SECONDS="${COPY_TIMEOUT_SECONDS:-60}"
STT_PREWARM_DELAY_SECONDS="${STT_PREWARM_DELAY_SECONDS:-10.0}"
TOUCH_DRAG_SETTLE_SECONDS="${TOUCH_DRAG_SETTLE_SECONDS:-8.0}"
TOUCH_DRAG_HOLD_SECONDS="${TOUCH_DRAG_HOLD_SECONDS:-5.0}"
MIN_STT_PREWARM_TOUCH_OVERLAP_MS="${MIN_STT_PREWARM_TOUCH_OVERLAP_MS:-1}"
ANALYZE_BETA_DEVICE_TEST="${ANALYZE_BETA_DEVICE_TEST:-1}"
ANALYZE_STT_TOUCH_OVERLAP="${ANALYZE_STT_TOUCH_OVERLAP:-1}"
REQUIRE_HOST_AUTOMATION_MODE_ENABLED="${REQUIRE_HOST_AUTOMATION_MODE_ENABLED:-1}"
TEST_FILTER="${TEST_FILTER:-TaptionUITests/TaptionUITests/testPhysicalDeviceSTTInstalledSmallPrewarmOverlapsRealTrackpadDrag}"

default_fixture_dirs=(
  "$ROOT_DIR/Reports/BetaDeviceTest/c131-selected-publish-deferral-nle-20260702T002211Z-nle_playback_snap_on/device-test-output"
  "$ROOT_DIR/Reports/BetaDeviceTest/20260705T104255Z-keyboard-stuck-postpatch/device-test-output"
  "/tmp"
)

resolve_default_fixture_pair() {
  local dir media subtitle
  for dir in "${default_fixture_dirs[@]}"; do
    media="$dir/taption-heydealer-first180s.mp4"
    subtitle="$dir/taption-heydealer-first180s.srt"
    if [[ -f "$media" && -f "$subtitle" ]]; then
      printf '%s\n%s\n' "$media" "$subtitle"
      return 0
    fi
  done
  return 1
}

if [[ -z "$MEDIA_PATH" && -z "$SUBTITLE_PATH" ]]; then
  default_fixture_pair=()
  while IFS= read -r default_fixture_item; do
    default_fixture_pair+=("$default_fixture_item")
  done < <(resolve_default_fixture_pair || true)
  if [[ "${#default_fixture_pair[@]}" -eq 2 ]]; then
    MEDIA_PATH="${default_fixture_pair[0]}"
    SUBTITLE_PATH="${default_fixture_pair[1]}"
  fi
elif [[ -n "$MEDIA_PATH" && -z "$SUBTITLE_PATH" ]]; then
  media_dir="$(dirname "$MEDIA_PATH")"
  media_base="$(basename "$MEDIA_PATH")"
  same_dir_subtitle="$media_dir/${media_base%.*}.srt"
  if [[ -f "$same_dir_subtitle" ]]; then
    SUBTITLE_PATH="$same_dir_subtitle"
  fi
elif [[ -z "$MEDIA_PATH" && -n "$SUBTITLE_PATH" ]]; then
  subtitle_dir="$(dirname "$SUBTITLE_PATH")"
  subtitle_base="$(basename "$SUBTITLE_PATH")"
  same_dir_media="$subtitle_dir/${subtitle_base%.*}.mp4"
  if [[ -f "$same_dir_media" ]]; then
    MEDIA_PATH="$same_dir_media"
  fi
fi

mkdir -p "$REPORT_DIR"

# shellcheck disable=SC1091
source "$ROOT_DIR/Scripts/lib/xcode_logging.sh"

if [[ -z "${DEVICE_ID:-}" ]]; then
  echo "DEVICE_ID is not set. Connected devices:" >&2
  xcrun devicectl list devices >&2 || true
  echo "Run again with DEVICE_ID=<device-id> Scripts/run_stt_prewarm_touch_overlap_xcui_device_test.sh" >&2
  exit 2
fi

if [[ ! -f "$MEDIA_PATH" ]]; then
  echo "MEDIA_PATH does not exist: ${MEDIA_PATH:-<unset>}" >&2
  exit 2
fi

if [[ "$MEDIA_FILENAME" == *\"* || "$MEDIA_FILENAME" == *\\* || "$SUBTITLE_FILENAME" == *\"* || "$SUBTITLE_FILENAME" == *\\* || "$PROOF_LOG_FILENAME" == *\"* || "$PROOF_LOG_FILENAME" == *\\* ]]; then
  echo "MEDIA_FILENAME, SUBTITLE_FILENAME, and PROOF_LOG_FILENAME must not contain quotes or backslashes." >&2
  exit 2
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

write_host_automation_mode_preflight() {
  local status="$1"
  local reason="$2"
  local tool_available="$3"
  local developer_tools_enabled="${4:-unknown}"
  HOST_AUTOMATION_MODE_LOG_PATH="$HOST_AUTOMATION_MODE_LOG_PATH" \
  HOST_AUTOMATION_MODE_PREFLIGHT_PATH="$HOST_AUTOMATION_MODE_PREFLIGHT_PATH" \
  HOST_DEVELOPER_TOOLS_LOG_PATH="$HOST_DEVELOPER_TOOLS_LOG_PATH" \
  HOST_AUTOMATION_MODE_STATUS="$status" \
  HOST_AUTOMATION_MODE_REASON="$reason" \
  HOST_AUTOMATION_MODE_TOOL_AVAILABLE="$tool_available" \
  HOST_DEVELOPER_TOOLS_ENABLED="$developer_tools_enabled" \
  REQUIRE_HOST_AUTOMATION_MODE_ENABLED="$REQUIRE_HOST_AUTOMATION_MODE_ENABLED" \
    python3 - <<'PY'
import json
import os
from pathlib import Path

status_text = Path(os.environ["HOST_AUTOMATION_MODE_LOG_PATH"]).read_text(encoding="utf-8")
developer_tools_text = Path(os.environ["HOST_DEVELOPER_TOOLS_LOG_PATH"]).read_text(encoding="utf-8")
lower = status_text.lower()
developer_tools_lower = developer_tools_text.lower()
payload = {
    "status": os.environ["HOST_AUTOMATION_MODE_STATUS"],
    "reason": os.environ["HOST_AUTOMATION_MODE_REASON"],
    "tool_available": os.environ["HOST_AUTOMATION_MODE_TOOL_AVAILABLE"] == "1",
    "require_enabled": os.environ["REQUIRE_HOST_AUTOMATION_MODE_ENABLED"] == "1",
    "automation_mode_disabled": "automation mode is disabled" in lower,
    "automation_mode_enabled": "automation mode is enabled" in lower and "automation mode is disabled" not in lower,
    "authentication_bypass_enabled": "does not require user authentication" in lower,
    "developer_tools_security_enabled": os.environ["HOST_DEVELOPER_TOOLS_ENABLED"] == "1",
    "developer_tools_security_disabled": "developer mode is currently disabled" in developer_tools_lower,
    "status_excerpt": " ".join(status_text.split())[:240],
    "developer_tools_status_excerpt": " ".join(developer_tools_text.split())[:240],
}
Path(os.environ["HOST_AUTOMATION_MODE_PREFLIGHT_PATH"]).write_text(
    json.dumps(payload, ensure_ascii=False, indent=2, sort_keys=True) + "\n",
    encoding="utf-8",
)
PY
}

run_host_automation_mode_preflight() {
  local developer_tools_enabled="unknown"
  if command -v /usr/sbin/DevToolsSecurity >/dev/null 2>&1; then
    /usr/sbin/DevToolsSecurity -status >"$HOST_DEVELOPER_TOOLS_LOG_PATH" 2>&1 || true
    if grep -qi "Developer mode is currently enabled" "$HOST_DEVELOPER_TOOLS_LOG_PATH"; then
      developer_tools_enabled="1"
    elif grep -qi "Developer mode is currently disabled" "$HOST_DEVELOPER_TOOLS_LOG_PATH"; then
      developer_tools_enabled="0"
    fi
  else
    printf 'DevToolsSecurity not found\n' >"$HOST_DEVELOPER_TOOLS_LOG_PATH"
  fi

  if ! command -v automationmodetool >/dev/null 2>&1; then
    printf 'automationmodetool not found\n' >"$HOST_AUTOMATION_MODE_LOG_PATH"
    write_host_automation_mode_preflight "skipped" "automationmodetool_unavailable" "0" "$developer_tools_enabled"
    return 0
  fi

  local automation_mode_status
  automation_mode_status="$(automationmodetool status 2>&1 || true)"
  printf '%s\n' "$automation_mode_status" >"$HOST_AUTOMATION_MODE_LOG_PATH"
  if [[ "$developer_tools_enabled" == "0" ]]; then
    write_host_automation_mode_preflight "blocked" "host_developer_tools_security_disabled" "1" "$developer_tools_enabled"
    cat >&2 <<EOF
host Developer Tools security is disabled; xcodebuild times out while enabling Automation Mode for physical-device UI tests.
Run this once in Terminal, authenticate when prompted, then rerun this script:
  ios/Scripts/enable_xcui_host_automation.sh
developer tools log: $HOST_DEVELOPER_TOOLS_LOG_PATH
automation status log: $HOST_AUTOMATION_MODE_LOG_PATH
EOF
    exit 4
  fi
  if printf '%s\n' "$automation_mode_status" | grep -qi "Automation Mode is disabled"; then
    if printf '%s\n' "$automation_mode_status" | grep -q "DOES NOT REQUIRE user authentication"; then
      write_host_automation_mode_preflight "warning" "host_automation_mode_disabled_auth_bypass_on_demand" "1" "$developer_tools_enabled"
      cat >&2 <<EOF
host Automation Mode is currently disabled, but this host allows XCUITest to enable it without user authentication.
Continuing so xcodebuild can enable Automation Mode on demand. status log: $HOST_AUTOMATION_MODE_LOG_PATH
EOF
    elif [[ "$REQUIRE_HOST_AUTOMATION_MODE_ENABLED" == "1" ]]; then
      write_host_automation_mode_preflight "blocked" "host_automation_mode_disabled" "1" "$developer_tools_enabled"
      python3 "$ROOT_DIR/Scripts/audit_xcui_automation_mode_preflight.py" \
        --report-dir "$REPORT_DIR" \
        --require-enabled \
        >"$HOST_AUTOMATION_MODE_PREFLIGHT_ANALYSIS_PATH" || true
      cat >&2 <<EOF
host Automation Mode is disabled; physical-device touch XCUITest cannot be counted as behavior proof until the test body can start.
Run /usr/bin/automationmodetool status and enable Automation Mode before rerunning.
status log: $HOST_AUTOMATION_MODE_LOG_PATH
preflight: $HOST_AUTOMATION_MODE_PREFLIGHT_ANALYSIS_PATH
EOF
      exit 4
    else
      write_host_automation_mode_preflight "warning" "host_automation_mode_disabled_best_effort" "1" "$developer_tools_enabled"
    fi
  else
    write_host_automation_mode_preflight "ready" "host_automation_mode_available" "1" "$developer_tools_enabled"
  fi
}

run_host_automation_mode_preflight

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
    /"path" : "\// && index($0, "/artifacts/") > 0 && index($0, expected) == 0 { invalid = 1 }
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
    -destination "platform=iOS,id=$DEVICE_ID" \
    -derivedDataPath "$DERIVED_DATA_PATH" \
    -enableCodeCoverage NO \
    COMPILER_INDEX_STORE_ENABLE=NO \
    "TEST_TARGET_NAME=$TEST_TARGET_NAME" \
    -skipPackagePluginValidation \
    -skipMacroValidation \
    build-for-testing
fi

BUILT_PRODUCTS_DIR="$(read_xcode_build_setting BUILT_PRODUCTS_DIR "$BUILD_SETTINGS_LOG_PATH" \
  -project "$PROJECT_PATH" \
  -scheme "$SCHEME" \
  -configuration "$CONFIGURATION" \
  -destination "platform=iOS,id=$DEVICE_ID" \
  -derivedDataPath "$DERIVED_DATA_PATH")"
FULL_PRODUCT_NAME="$(read_xcode_build_setting FULL_PRODUCT_NAME "$BUILD_SETTINGS_LOG_PATH" \
  -project "$PROJECT_PATH" \
  -scheme "$SCHEME" \
  -configuration "$CONFIGURATION" \
  -destination "platform=iOS,id=$DEVICE_ID" \
  -derivedDataPath "$DERIVED_DATA_PATH")"
APP_PATH="$BUILT_PRODUCTS_DIR/$FULL_PRODUCT_NAME"
if [[ ! -d "$APP_PATH" ]]; then
  echo "Built test host app does not exist: $APP_PATH" >&2
  exit 2
fi
if ! ui_test_host_assert_seam "$APP_PATH"; then
  echo "UI test host does not carry the staged-fixture seam; refusing to install." >&2
  exit 5
fi

xcrun devicectl device install app --device "$DEVICE_ID" "$APP_PATH" >"$INSTALL_LOG_PATH" 2>&1

STAGING_DIR="$REPORT_DIR/staging"
rm -rf "$STAGING_DIR"
mkdir -p "$STAGING_DIR/test"
cp "$MEDIA_PATH" "$STAGING_DIR/test/$MEDIA_FILENAME"
if [[ -n "$SUBTITLE_PATH" ]]; then
  if [[ ! -f "$SUBTITLE_PATH" ]]; then
    echo "SUBTITLE_PATH does not exist: $SUBTITLE_PATH" >&2
    exit 2
  fi
  cp "$SUBTITLE_PATH" "$STAGING_DIR/test/$SUBTITLE_FILENAME"
else
  python3 - "$STAGING_DIR/test/$SUBTITLE_FILENAME" <<'PY'
from pathlib import Path
import sys

Path(sys.argv[1]).write_text(
    "1\n00:00:00,000 --> 00:00:02,000\nPhysical STT touch proof subtitle 1\n\n"
    "2\n00:00:02,000 --> 00:00:04,000\nPhysical STT touch proof subtitle 2\n\n",
    encoding="utf-8",
)
PY
fi
: >"$STAGING_DIR/test/$PROOF_LOG_FILENAME"

xcrun devicectl device copy to \
  --device "$DEVICE_ID" \
  --domain-type appDataContainer \
  --domain-identifier "$BUNDLE_ID" \
  --source "$STAGING_DIR/test" \
  --destination "$UI_TEST_HOST_FIXTURE_DIR" \
  --json-output "$COPY_MEDIA_JSON_PATH" \
  --log-output "$COPY_MEDIA_LOG_PATH" >/dev/null

# Decision (2026-10-24, Q10 = A): staging is owned by the runner library and is
# verified by readback. Exit 7 = staged fixture missing/short on device.
if ! ui_test_host_stage_readback_verify "$DEVICE_ID" "$STAGING_DIR" "$UI_TEST_HOST_FIXTURE_DIR"; then
  echo "staged fixture did not survive the copy; refusing to launch. copy log: $COPY_MEDIA_LOG_PATH" >&2
  exit 7
fi

if device_is_locked; then
  echo "device locked after media copy; unlock the device and rerun. lock log: $REPORT_DIR/device-lock-state.log" >&2
  exit 3
fi

export TEST_RUNNER_UI_TEST_HOST_BUNDLE_ID="$BUNDLE_ID"
export TEST_RUNNER_TAPTION_XCUI_STAGED_MEDIA_FILENAME="$MEDIA_FILENAME"
export TEST_RUNNER_TAPTION_XCUI_STAGED_SUBTITLE_FILENAME="$SUBTITLE_FILENAME"
export TEST_RUNNER_TAPTION_XCUI_STAGED_PROOF_LOG_FILENAME="$PROOF_LOG_FILENAME"
export TEST_RUNNER_TAPTION_XCUI_STAGED_DURATION_SECONDS="${TAPTION_XCUI_STAGED_DURATION_SECONDS:-}"
export TEST_RUNNER_TAPTION_XCUI_STT_PREWARM_DELAY_SECONDS="$STT_PREWARM_DELAY_SECONDS"
export TEST_RUNNER_TAPTION_XCUI_STT_TOUCH_DRAG_SETTLE_SECONDS="$TOUCH_DRAG_SETTLE_SECONDS"
export TEST_RUNNER_TAPTION_XCUI_STT_TOUCH_DRAG_HOLD_SECONDS="$TOUCH_DRAG_HOLD_SECONDS"

rm -rf "$XCUITEST_RESULT_BUNDLE_PATH"
set +e
run_xcodebuild_quiet "$XCUITEST_LOG_PATH" \
  -project "$PROJECT_PATH" \
  -scheme "$SCHEME" \
  -configuration "$CONFIGURATION" \
  -destination "platform=iOS,id=$DEVICE_ID" \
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
if [[ "$xcui_status" != "0" ]]; then
  echo "xcodebuild UI test failed; continuing to collect app-container logs. log=$XCUITEST_LOG_PATH" >&2
fi

REMOTE_PROOF_LOG_PATH="Documents/test/$PROOF_LOG_FILENAME"
if xcrun devicectl device copy from \
    --timeout "$COPY_TIMEOUT_SECONDS" \
    --device "$DEVICE_ID" \
    --domain-type appDataContainer \
    --domain-identifier "$BUNDLE_ID" \
    --source "$REMOTE_PROOF_LOG_PATH" \
    --destination "$REPORT_DIR/$PROOF_LOG_FILENAME" \
    --json-output "$COPY_PROOF_JSON_PATH" \
    --log-output "$COPY_PROOF_LOG_PATH" >/dev/null; then
  echo "proof_log=$REPORT_DIR/$PROOF_LOG_FILENAME"
else
  echo "proof_log=missing" >&2
fi

OUTPUT_COPY_DIR="$REPORT_DIR/device-test-output"
rm -rf "$OUTPUT_COPY_DIR"
mkdir -p "$OUTPUT_COPY_DIR"
xcrun devicectl device copy from \
  --timeout "$COPY_TIMEOUT_SECONDS" \
  --device "$DEVICE_ID" \
  --domain-type appDataContainer \
  --domain-identifier "$BUNDLE_ID" \
  --source "Documents/test" \
  --destination "$OUTPUT_COPY_DIR" \
  --json-output "$COPY_OUTPUT_JSON_PATH" \
  --log-output "$COPY_OUTPUT_LOG_PATH" >/dev/null 2>&1 || true
echo "output_dir=$OUTPUT_COPY_DIR"

AUTOMATION_OUTPUT_DIR="$REPORT_DIR/automation"
OUTPUT_DIR="$AUTOMATION_OUTPUT_DIR" \
DEVICE_LABEL="$RUN_ID" \
REMOTE_AUTOMATION_DIR="$REMOTE_AUTOMATION_DIR" \
REMOTE_LOG_PATH="$REMOTE_AUTOMATION_LOG_PATH" \
REMOTE_INPUT_LOG_PATH="$REMOTE_INPUT_LOG_PATH" \
COPY_TIMEOUT_SECONDS="$COPY_TIMEOUT_SECONDS" \
COPY_RETRIES=3 \
DEVICE_ID="$DEVICE_ID" \
BUNDLE_ID="$BUNDLE_ID" \
  "$ROOT_DIR/Scripts/collect_device_automation_log.sh" | tee "$REPORT_DIR/collect-device-automation-log.txt"

latest_log="$(find "$AUTOMATION_OUTPUT_DIR" -maxdepth 1 -name '*-latest.jsonl' -type f -print | sort | tail -1)"
input_log="$(find "$AUTOMATION_OUTPUT_DIR" -maxdepth 1 -name '*-input.jsonl' -type f -print | sort | tail -1)"

beta_analysis_status=0
stt_touch_analysis_status=0
if [[ "$ANALYZE_BETA_DEVICE_TEST" == "1" ]]; then
  if [[ ! -f "$REPORT_DIR/$PROOF_LOG_FILENAME" ]]; then
    echo "ANALYZE_BETA_DEVICE_TEST=1 but proof log was not copied" >&2
    beta_analysis_status=5
  else
    beta_analyzer_args=(
      --log "$REPORT_DIR/$PROOF_LOG_FILENAME"
      --artifact-dir "$OUTPUT_COPY_DIR"
      --summary "$REPORT_DIR/beta-device-test-analysis.json"
      --require-ok
    )
    if [[ -z "${BETA_ANALYZER_ARGS:-}" ]]; then
      beta_analyzer_args+=(
        --require-whisper-menu-prepare-proof
        --expected-whisper-menu-prepare-source prewarm_task
        --require-whisper-menu-prepare-cache-hit
        --expected-whisper-menu-prepare-model-id small_multilingual
        --max-whisper-menu-prepare-wait-sec 0.5
        --require-whisper-menu-recognition-progress-visible
        --require-whisper-menu-prewarm-ui-responsiveness
        --max-whisper-menu-prewarm-heartbeat-p95-ms 50
        --max-whisper-menu-prewarm-heartbeat-max-ms 120
        --require-whisper-progressive-live-snapshot
        --require-whisper-progressive-one-line-clean
        --require-whisper-progressive-live-editable
      )
    else
      # shellcheck disable=SC2206
      extra_beta_analyzer_args=($BETA_ANALYZER_ARGS)
      beta_analyzer_args+=("${extra_beta_analyzer_args[@]}")
    fi
    set +e
    python3 "$ROOT_DIR/Scripts/analyze_beta_device_test.py" "${beta_analyzer_args[@]}"
    beta_analysis_status=$?
    set -e
  fi
fi

if [[ "$ANALYZE_STT_TOUCH_OVERLAP" == "1" ]]; then
  if [[ ! -f "$latest_log" || ! -f "$input_log" ]]; then
    echo "ANALYZE_STT_TOUCH_OVERLAP=1 but automation latest/input logs were not copied" >&2
    stt_touch_analysis_status=6
  else
    nle_analyzer_args=(
      --latest "$latest_log"
      --input "$input_log"
      --require-fresh
      --require-touch-latency-evidence
      --require-touch-drag-summary-evidence
      --require-touch-drag-summary-detail-fields
      --require-stt-prewarm-touch-overlap
      --min-stt-prewarm-touch-overlap-ms "$MIN_STT_PREWARM_TOUCH_OVERLAP_MS"
      --max-touch-first-preview-p95-ms "${MAX_TOUCH_FIRST_PREVIEW_P95_MS:-8.3}"
      --max-touch-mode-lock-p95-ms "${MAX_TOUCH_MODE_LOCK_P95_MS:-8.3}"
    )
    if [[ -n "${NLE_ANALYZER_ARGS:-}" ]]; then
      # shellcheck disable=SC2206
      extra_nle_analyzer_args=($NLE_ANALYZER_ARGS)
      nle_analyzer_args+=("${extra_nle_analyzer_args[@]}")
    fi
    set +e
    python3 "$ROOT_DIR/Scripts/analyze_device_timeline_log.py" "${nle_analyzer_args[@]}" \
      | tee "$REPORT_DIR/stt-prewarm-touch-overlap-analysis.txt"
    stt_touch_analysis_status=${PIPESTATUS[0]}
    set -e
  fi
fi

echo "report=$REPORT_DIR"
echo "xcresult=$XCUITEST_RESULT_BUNDLE_PATH"
echo "xcui_status=$xcui_status"
echo "beta_analysis_status=$beta_analysis_status"
echo "stt_touch_analysis_status=$stt_touch_analysis_status"

if [[ "$xcui_status" != "0" ]]; then
  exit "$xcui_status"
fi
if [[ "$beta_analysis_status" != "0" ]]; then
  exit "$beta_analysis_status"
fi
if [[ "$stt_touch_analysis_status" != "0" ]]; then
  exit "$stt_touch_analysis_status"
fi
