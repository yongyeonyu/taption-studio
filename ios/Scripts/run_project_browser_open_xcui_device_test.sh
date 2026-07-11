#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
RUN_ID="${RUN_ID:-$(date -u +%Y%m%dT%H%M%SZ)-project-browser-open-xcui}"
REPORT_DIR="${REPORT_DIR:-$ROOT_DIR/Reports/BetaDeviceTest/$RUN_ID}"

export RUN_ID
export REPORT_DIR
export TEST_FILTER="${TEST_FILTER:-TaptionUITests/ProjectOpenVideoLoadUITests/testProjectBrowserRowTapOpensSavedLargeProject}"
export PROOF_LOG_FILENAME="${PROOF_LOG_FILENAME:-beta-device-test-project-browser-open-xcui.jsonl}"
export DERIVED_DATA_PATH="${DERIVED_DATA_PATH:-$ROOT_DIR/build/ProjectBrowserOpenXCUITestDerivedData}"
export ANALYZE_BETA_DEVICE_TEST="${ANALYZE_BETA_DEVICE_TEST:-0}"
export ANALYZE_STT_TOUCH_OVERLAP="${ANALYZE_STT_TOUCH_OVERLAP:-0}"

set +e
"$ROOT_DIR/Scripts/run_stt_prewarm_touch_overlap_xcui_device_test.sh"
xcui_status=$?
set -e

if [[ "$xcui_status" -ne 0 && ! -d "$REPORT_DIR/automation" ]]; then
  echo "xcui_status=$xcui_status" >&2
  exit "$xcui_status"
fi

latest_log="$(find "$REPORT_DIR/automation" -maxdepth 1 -name '*-latest.jsonl' -type f -print | sort | tail -1)"
if [[ -z "$latest_log" ]]; then
  echo "missing collected automation log under $REPORT_DIR/automation" >&2
  exit 6
fi

analysis_status=0
python3 "$ROOT_DIR/Scripts/analyze_project_open_timing.py" \
  --log "$latest_log" \
  --latest-trace \
  --scenario large_subtitle_reference \
  --require-deferred-work-after-shell \
  --summary "$REPORT_DIR/project-browser-open-timing-analysis.json" \
  >"$REPORT_DIR/project-browser-open-timing-analysis.out" || analysis_status=$?

if [[ -d "$REPORT_DIR/xcui-device-test.xcresult" ]]; then
  rm -rf "$REPORT_DIR/xcresult-attachments"
  xcrun xcresulttool export attachments \
    --path "$REPORT_DIR/xcui-device-test.xcresult" \
    --output-path "$REPORT_DIR/xcresult-attachments" >/dev/null 2>&1 || true
fi

echo "project_browser_open_analysis=$REPORT_DIR/project-browser-open-timing-analysis.json"

if [[ "$xcui_status" -ne 0 ]]; then
  echo "xcui_status=$xcui_status" >&2
  exit "$xcui_status"
fi
if [[ "$analysis_status" -ne 0 ]]; then
  echo "analysis_status=$analysis_status" >&2
  exit "$analysis_status"
fi
