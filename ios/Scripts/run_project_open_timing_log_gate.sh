#!/usr/bin/env bash
# Connected-iPad log gate for project-open time-to-interactive proof.
#
# This wrapper collects app-container automation logs and immediately runs the
# project-open timing analyzer with explicit thresholds. It intentionally fails
# closed when thresholds are omitted so existence-only logs cannot be mistaken
# for UX closure.
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
OUTPUT_DIR="${OUTPUT_DIR:-$ROOT_DIR/Reports/Automation}"
DEVICE_LABEL="${DEVICE_LABEL:-project-open-timing-proof}"
COLLECT_SCRIPT="${COLLECT_DEVICE_AUTOMATION_LOG_SCRIPT:-$ROOT_DIR/Scripts/collect_device_automation_log.sh}"
ANALYZER_SCRIPT="${PROJECT_OPEN_TIMING_ANALYZER:-$ROOT_DIR/Scripts/analyze_project_open_timing.py}"
PYTHON_BIN="${PYTHON_BIN:-python3}"

safe_label="$(printf '%s' "$DEVICE_LABEL" | tr -c '[:alnum:]_.-' '_')"

list_connected_devices() {
  if [[ -x "$ROOT_DIR/Scripts/list_test_devices.sh" ]]; then
    "$ROOT_DIR/Scripts/list_test_devices.sh" >&2 || true
  else
    xcrun devicectl list devices >&2 || true
  fi
}

latest_for_label() {
  local suffix="$1"
  find "$OUTPUT_DIR" -maxdepth 1 -type f -name "*-${safe_label}-${suffix}.jsonl" -print 2>/dev/null \
    | sort \
    | tail -1
}

require_env() {
  local name="$1"
  if [[ -z "${!name:-}" ]]; then
    echo "$name is required for project-open timing proof." >&2
    return 1
  fi
}

if [[ -z "${DEVICE_ID:-}" ]]; then
  echo "DEVICE_ID is not set. Connected devices:" >&2
  list_connected_devices
  echo "Run with DEVICE_ID=<device-id> MAX_* thresholds Scripts/run_project_open_timing_log_gate.sh" >&2
  exit 2
fi

missing_threshold=0
for threshold_name in \
  MAX_BROWSER_DISMISS_START_MS \
  MAX_TAP_TO_SHELL_MS \
  MAX_TAP_TO_FIRST_SUBTITLE_PAINT_MS \
  MAX_MEDIA_ATTACH_DURATION_MS \
  MAX_TAP_TO_PROJECT_OPEN_COMPLETE_MS
do
  require_env "$threshold_name" || missing_threshold=1
done
if [[ "$missing_threshold" != "0" ]]; then
  exit 2
fi

mkdir -p "$OUTPUT_DIR"

before_latest="$(latest_for_label latest || true)"
before_input="$(latest_for_label input || true)"

collect_cmd=("$COLLECT_SCRIPT")
analyze_template=(
  "$PYTHON_BIN"
  "$ANALYZER_SCRIPT"
  "--log" "$OUTPUT_DIR/<timestamp>-${safe_label}-latest.jsonl"
  "--log" "$OUTPUT_DIR/<timestamp>-${safe_label}-input.jsonl"
  "--latest-trace"
  "--require-deferred-work-after-shell"
  "--max-browser-dismiss-start-ms" "$MAX_BROWSER_DISMISS_START_MS"
  "--max-tap-to-shell-ms" "$MAX_TAP_TO_SHELL_MS"
  "--max-tap-to-first-subtitle-paint-ms" "$MAX_TAP_TO_FIRST_SUBTITLE_PAINT_MS"
  "--max-media-attach-duration-ms" "$MAX_MEDIA_ATTACH_DURATION_MS"
  "--max-tap-to-project-open-complete-ms" "$MAX_TAP_TO_PROJECT_OPEN_COMPLETE_MS"
)

if [[ "${DRY_RUN:-0}" == "1" ]]; then
  echo "DRY_RUN=1"
  echo "Collect command:"
  printf 'DEVICE_ID=%q DEVICE_LABEL=%q OUTPUT_DIR=%q STABLE_LOG_COPY=1 %q' \
    "$DEVICE_ID" "$DEVICE_LABEL" "$OUTPUT_DIR" "${collect_cmd[0]}"
  printf '\n'
  echo "Analyze command after collection:"
  printf '%q ' "${analyze_template[@]}"
  printf '\n'
  exit 0
fi

echo "Project-open timing log gate"
echo "Device: $DEVICE_ID"
echo "Device label: $DEVICE_LABEL"
echo "Output directory: $OUTPUT_DIR"

DEVICE_ID="$DEVICE_ID" \
DEVICE_LABEL="$DEVICE_LABEL" \
OUTPUT_DIR="$OUTPUT_DIR" \
STABLE_LOG_COPY=1 \
  "${collect_cmd[@]}"

latest_log="$(latest_for_label latest || true)"
input_log="$(latest_for_label input || true)"

if [[ -z "$latest_log" || "$latest_log" == "$before_latest" ]]; then
  echo "No fresh automation latest log was collected for label '$DEVICE_LABEL'." >&2
  exit 4
fi

if [[ -z "$input_log" || "$input_log" == "$before_input" ]]; then
  echo "No fresh interaction input log was collected for label '$DEVICE_LABEL'." >&2
  exit 4
fi

analysis_path="${latest_log%.jsonl}-project-open-timing-analysis.json"

set +e
"$PYTHON_BIN" "$ANALYZER_SCRIPT" \
  --log "$latest_log" \
  --log "$input_log" \
  --latest-trace \
  --require-deferred-work-after-shell \
  --max-browser-dismiss-start-ms "$MAX_BROWSER_DISMISS_START_MS" \
  --max-tap-to-shell-ms "$MAX_TAP_TO_SHELL_MS" \
  --max-tap-to-first-subtitle-paint-ms "$MAX_TAP_TO_FIRST_SUBTITLE_PAINT_MS" \
  --max-media-attach-duration-ms "$MAX_MEDIA_ATTACH_DURATION_MS" \
  --max-tap-to-project-open-complete-ms "$MAX_TAP_TO_PROJECT_OPEN_COMPLETE_MS" \
  --summary "$analysis_path"
analyzer_status=$?
set -e

if [[ ! -s "$analysis_path" ]]; then
  echo "Analyzer did not write summary output at '$analysis_path'." >&2
  exit 5
fi

classification="$("$PYTHON_BIN" - "$analysis_path" <<'PY'
import json
import re
import sys
from pathlib import Path

payload = json.loads(Path(sys.argv[1]).read_text(encoding="utf-8"))
if payload.get("status") == "pass" and not payload.get("failures"):
    print("passed_project_open_timing")
elif payload.get("selected_project_open_event_count") == 0:
    print("blocked_no_current_project_open_attempt")
else:
    failures = payload.get("failures") or ["unknown"]
    primary = str(failures[0])
    slug = re.sub(r"[^A-Za-z0-9_.-]+", "_", primary).strip("_").lower() or "unknown"
    print(f"failed_{slug}")
PY
)"

echo "Project-open timing analysis: $analysis_path"
echo "Project-open timing log gate classification: $classification"
echo "Analyzer exit status: $analyzer_status"

case "$classification" in
  passed_project_open_timing)
    exit 0
    ;;
  blocked_no_current_project_open_attempt)
    echo "blocked_no_current_project_open_attempt: collected logs contain no current project-open attempt." >&2
    exit 5
    ;;
  *)
    exit 5
    ;;
esac
