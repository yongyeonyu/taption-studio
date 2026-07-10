#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
RUN_ID="${RUN_ID:-$(date -u +%Y%m%dT%H%M%SZ)-comprehensive-xcui-device-validation}"
REPORT_ROOT="${REPORT_ROOT:-$ROOT_DIR/Reports/BetaDeviceTest/$RUN_ID}"
RUN_BETA_BASIC_FEATURES="${RUN_BETA_BASIC_FEATURES:-1}"
RUN_ALL_UI_TESTS="${RUN_ALL_UI_TESTS:-1}"
RUN_VIDEO_ANALYSIS_XCUI="${RUN_VIDEO_ANALYSIS_XCUI:-1}"
RUN_VIDEO_ANALYSIS_BETA="${RUN_VIDEO_ANALYSIS_BETA:-1}"
RUN_DOWNLOADS_PICKER_XCUI="${RUN_DOWNLOADS_PICKER_XCUI:-1}"
RUN_STT_SMALL_PREWARM_XCUI="${RUN_STT_SMALL_PREWARM_XCUI:-1}"

default_media_candidates=(
  "$ROOT_DIR/Reports/BetaDeviceTest/c112-boundary-owner-selection-pass-20260628T215848Z-basic_features/device-test-output/taption-heydealer-first180s.mp4"
  "/tmp/taption-heydealer-first180s.mp4"
)
default_subtitle_candidates=(
  "$ROOT_DIR/Reports/BetaDeviceTest/c112-boundary-owner-selection-pass-20260628T215848Z-basic_features/device-test-output/taption-heydealer-first180s.srt"
  "/tmp/taption-heydealer-first180s.srt"
)

first_existing() {
  local path
  for path in "$@"; do
    if [[ -f "$path" ]]; then
      printf '%s\n' "$path"
      return 0
    fi
  done
  return 1
}

MEDIA_PATH="${MEDIA_PATH:-$(first_existing "${default_media_candidates[@]}" || true)}"
SUBTITLE_PATH="${SUBTITLE_PATH:-$(first_existing "${default_subtitle_candidates[@]}" || true)}"

if [[ -z "${DEVICE_ID:-}" ]]; then
  echo "DEVICE_ID is not set. Connected devices:" >&2
  xcrun devicectl list devices >&2 || true
  exit 2
fi

if [[ -z "$MEDIA_PATH" || ! -f "$MEDIA_PATH" ]]; then
  echo "MEDIA_PATH is missing. Set MEDIA_PATH to a real MP4 fixture." >&2
  exit 2
fi

mkdir -p "$REPORT_ROOT"

status_names=()
status_values=()

run_subrun() {
  local name="$1"
  shift
  local log_path="$REPORT_ROOT/$name.log"
  echo "== $name ==" | tee "$log_path"
  set +e
  "$@" >>"$log_path" 2>&1
  local status=$?
  set -e
  status_names+=("$name")
  status_values+=("$status")
  echo "$name status=$status log=$log_path"
}

if [[ "$RUN_ALL_UI_TESTS" == "1" ]]; then
  run_subrun "all_simulator_ui_tests" \
    env \
      REPORT_DIR="$REPORT_ROOT/all_simulator_ui_tests" \
      DERIVED_DATA_PATH="$ROOT_DIR/build/ComprehensiveAllSimulatorUITestsDerivedData" \
      RESULT_BUNDLE_PATH="$REPORT_ROOT/all_simulator_ui_tests/xcui-device-test.xcresult" \
      "$ROOT_DIR/Scripts/run_all_simulator_xcui_tests.sh"
fi

run_subrun "touch_keyboard_lhandle" \
  env \
    DEVICE_ID="$DEVICE_ID" \
    RUN_ID="$RUN_ID-touch-keyboard-lhandle" \
    REPORT_DIR="$REPORT_ROOT/touch_keyboard_lhandle" \
    MEDIA_PATH="$MEDIA_PATH" \
    SUBTITLE_PATH="$SUBTITLE_PATH" \
    "$ROOT_DIR/Scripts/run_touch_keyboard_xcui_device_test.sh"

run_subrun "multitouch_pinch" \
  env \
    DEVICE_ID="$DEVICE_ID" \
    RUN_ID="$RUN_ID-multitouch-pinch" \
    REPORT_DIR="$REPORT_ROOT/multitouch_pinch" \
    MEDIA_PATH="$MEDIA_PATH" \
    SUBTITLE_PATH="$SUBTITLE_PATH" \
    "$ROOT_DIR/Scripts/run_multitouch_xcui_device_test.sh"

run_subrun "two_finger_slice_replay" \
  env \
    DEVICE_ID="$DEVICE_ID" \
    RUN_ID="$RUN_ID-two-finger-slice-replay" \
    REPORT_DIR="$REPORT_ROOT/two_finger_slice_replay" \
    MEDIA_PATH="$MEDIA_PATH" \
    SUBTITLE_PATH="$SUBTITLE_PATH" \
    "$ROOT_DIR/Scripts/run_two_finger_slice_xcui_device_test.sh"

if [[ "$RUN_VIDEO_ANALYSIS_XCUI" == "1" ]]; then
  run_subrun "video_analysis_menu_storage" \
    env \
      DEVICE_ID="$DEVICE_ID" \
      RUN_ID="$RUN_ID-video-analysis-menu-storage" \
      REPORT_DIR="$REPORT_ROOT/video_analysis_menu_storage" \
      MEDIA_PATH="$MEDIA_PATH" \
      SUBTITLE_PATH="$SUBTITLE_PATH" \
      TEST_FILTER="TaptionUITests/TaptionUITests/testPhysicalDeviceVideoAnalysisMenuAndStorageAudit" \
      "$ROOT_DIR/Scripts/run_two_finger_slice_xcui_device_test.sh"
fi

if [[ "$RUN_VIDEO_ANALYSIS_BETA" == "1" ]]; then
  run_subrun "video_analysis_beta" \
    env \
      DEVICE_ID="$DEVICE_ID" \
      RUN_ID="$RUN_ID-video-analysis-beta" \
      REPORT_DIR="$REPORT_ROOT/video_analysis_beta" \
      MEDIA_PATH="$MEDIA_PATH" \
      SUBTITLE_PATH="$SUBTITLE_PATH" \
      "$ROOT_DIR/Scripts/run_video_analysis_device_test.sh"
fi

if [[ "$RUN_DOWNLOADS_PICKER_XCUI" == "1" ]]; then
  run_subrun "downloads_video_picker" \
    env \
      DEVICE_ID="$DEVICE_ID" \
      RUN_ID="$RUN_ID-downloads-video-picker" \
      REPORT_DIR="$REPORT_ROOT/downloads_video_picker" \
      "$ROOT_DIR/Scripts/run_ipad_downloads_video_picker_xcui_device_test.sh"
fi

if [[ "$RUN_STT_SMALL_PREWARM_XCUI" == "1" ]]; then
  run_subrun "stt_small_prewarm" \
    env \
      DEVICE_ID="$DEVICE_ID" \
      RUN_ID="$RUN_ID-stt-small-prewarm" \
      REPORT_DIR="$REPORT_ROOT/stt_small_prewarm" \
      MEDIA_PATH="$MEDIA_PATH" \
      SUBTITLE_PATH="$SUBTITLE_PATH" \
      "$ROOT_DIR/Scripts/run_stt_prewarm_touch_overlap_xcui_device_test.sh"
fi

if [[ "$RUN_BETA_BASIC_FEATURES" == "1" ]]; then
  run_subrun "beta_basic_features" \
    env \
      DEVICE_ID="$DEVICE_ID" \
      RUN_ID="$RUN_ID-beta-basic-features" \
      REPORT_DIR="$REPORT_ROOT/beta_basic_features" \
      TEST_PLAN="basic_features" \
      MEDIA_PATH="$MEDIA_PATH" \
      SUBTITLE_PATH="$SUBTITLE_PATH" \
      PROOF_LOG_FILENAME="beta-device-test-basic-features.jsonl" \
      "$ROOT_DIR/Scripts/run_beta_device_test.sh"
fi

report_args=(
  --report-root "$REPORT_ROOT"
  --run-id "$RUN_ID"
)
if [[ "$RUN_ALL_UI_TESTS" == "1" ]]; then
  report_args+=(--include-all-simulator-ui-tests)
fi
if [[ "$RUN_VIDEO_ANALYSIS_XCUI" == "1" ]]; then
  report_args+=(--include-video-analysis-xcui)
fi
if [[ "$RUN_VIDEO_ANALYSIS_BETA" == "1" ]]; then
  report_args+=(--include-video-analysis-beta)
fi
if [[ "$RUN_DOWNLOADS_PICKER_XCUI" == "1" ]]; then
  report_args+=(--include-downloads-picker-xcui)
fi
if [[ "$RUN_STT_SMALL_PREWARM_XCUI" == "1" ]]; then
  report_args+=(--include-stt-small-prewarm-xcui)
fi
if [[ "$RUN_BETA_BASIC_FEATURES" == "1" ]]; then
  report_args+=(--include-beta-basic-features)
fi

set +e
python3 "$ROOT_DIR/Scripts/write_comprehensive_xcui_device_report.py" "${report_args[@]}" \
  >"$REPORT_ROOT/report-writer.log" 2>&1
report_status=$?
set -e

{
  echo "run_id=$RUN_ID"
  echo "report_root=$REPORT_ROOT"
  index=0
  while (( index < ${#status_names[@]} )); do
    echo "${status_names[$index]}=${status_values[$index]}"
    index=$((index + 1))
  done
  echo "report_writer=$report_status"
} | tee "$REPORT_ROOT/status.txt"

overall_status="$report_status"
for status in "${status_values[@]}"; do
  if [[ "$status" -ne 0 ]]; then
    overall_status="$status"
    break
  fi
done

echo "report=$REPORT_ROOT/COMPREHENSIVE_XCUI_DEVICE_VALIDATION_REPORT.md"
exit "$overall_status"
