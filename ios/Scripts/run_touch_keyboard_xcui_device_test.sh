#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
RUN_ID="${RUN_ID:-$(date -u +%Y%m%dT%H%M%SZ)-touch-keyboard-xcui}"
REPORT_DIR="${REPORT_DIR:-$ROOT_DIR/Reports/BetaDeviceTest/$RUN_ID}"

export RUN_ID
export REPORT_DIR
export TEST_FILTER="${TEST_FILTER:-TaptionUITests/TaptionUITests/testPhysicalDeviceTimelineTouchKeyboardEditProof}"
export PROOF_LOG_FILENAME="${PROOF_LOG_FILENAME:-beta-device-test-touch-keyboard-xcui.jsonl}"
export DERIVED_DATA_PATH="${DERIVED_DATA_PATH:-$ROOT_DIR/build/TouchKeyboardXCUITestDerivedData}"
export ANALYZE_BETA_DEVICE_TEST="${ANALYZE_BETA_DEVICE_TEST:-0}"
export ANALYZE_STT_TOUCH_OVERLAP="${ANALYZE_STT_TOUCH_OVERLAP:-0}"

set +e
"$ROOT_DIR/Scripts/run_stt_prewarm_touch_overlap_xcui_device_test.sh"
xcui_status=$?
set -e

if [[ "$xcui_status" -ne 0 && ! -d "$REPORT_DIR/automation" ]]; then
  if [[ -f "$REPORT_DIR/host-automation-mode-preflight-analysis.json" ]]; then
    echo "host_automation_mode_preflight=$REPORT_DIR/host-automation-mode-preflight-analysis.json" >&2
  fi
  echo "xcui_status=$xcui_status" >&2
  exit "$xcui_status"
fi

latest_log="$(find "$REPORT_DIR/automation" -maxdepth 1 -name '*-latest.jsonl' -type f -print | sort | tail -1)"
input_log="$(find "$REPORT_DIR/automation" -maxdepth 1 -name '*-input.jsonl' -type f -print | sort | tail -1)"

if [[ -z "$latest_log" || -z "$input_log" ]]; then
  echo "missing collected automation logs under $REPORT_DIR/automation" >&2
  exit 6
fi

python3 "$ROOT_DIR/Scripts/analyze_device_timeline_log.py" \
  --latest "$latest_log" \
  --input "$input_log" \
  --require-fresh \
  --require-touch-latency-evidence \
  --require-touch-drag-summary-evidence \
  --require-touch-drag-summary-detail-fields \
  --require-timeline-visible-follow-evidence \
  --require-xcui-touch-keyboard-edit-proof \
  --require-xcui-edit-l-handle-proof \
  --require-xcui-subtitle-boundary-handle-proof \
  --require-touch-window-playback-state-split \
  --require-touch-drag-retained-render-packet-evidence \
  --max-timeline-visible-follow-dispatch-ms "${MAX_TIMELINE_VISIBLE_FOLLOW_DISPATCH_MS:-33.4}" \
  >"$REPORT_DIR/touch-keyboard-xcui-analysis.json" || analysis_status=$?

if [[ -d "$REPORT_DIR/xcui-device-test.xcresult" ]]; then
  rm -rf "$REPORT_DIR/xcresult-attachments"
  xcrun xcresulttool export attachments \
    --path "$REPORT_DIR/xcui-device-test.xcresult" \
    --output-path "$REPORT_DIR/xcresult-attachments" >/dev/null 2>&1 || true
fi

echo "touch_keyboard_analysis=$REPORT_DIR/touch-keyboard-xcui-analysis.json"

analysis_status="${analysis_status:-0}"
if [[ "$xcui_status" -ne 0 ]]; then
  echo "xcui_status=$xcui_status" >&2
  exit "$xcui_status"
fi
if [[ "$analysis_status" -ne 0 ]]; then
  echo "analysis_status=$analysis_status" >&2
  exit "$analysis_status"
fi
