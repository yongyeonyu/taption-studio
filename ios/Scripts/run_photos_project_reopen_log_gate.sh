#!/usr/bin/env bash
# Connected-iPad log gate for Photos-backed project reopen proof.
#
# This wrapper collects app-container automation logs and immediately classifies
# the fresh latest/input JSONL pair with analyze_photos_project_reopen_log.py.
# Direct Photos picker success remains control-only; it never closes project
# reopen proof.
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
OUTPUT_DIR="${OUTPUT_DIR:-$ROOT_DIR/Reports/Automation}"
DEVICE_LABEL="${DEVICE_LABEL:-photos-project-reopen-proof}"
COLLECT_SCRIPT="${COLLECT_DEVICE_AUTOMATION_LOG_SCRIPT:-$ROOT_DIR/Scripts/collect_device_automation_log.sh}"
ANALYZER_SCRIPT="${PHOTOS_PROJECT_REOPEN_ANALYZER:-$ROOT_DIR/Scripts/analyze_photos_project_reopen_log.py}"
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

if [[ -z "${DEVICE_ID:-}" ]]; then
  echo "DEVICE_ID is not set. Connected devices:" >&2
  list_connected_devices
  echo "Run with DEVICE_ID=<device-id> Scripts/run_photos_project_reopen_log_gate.sh" >&2
  exit 2
fi

mkdir -p "$OUTPUT_DIR"

before_latest="$(latest_for_label latest || true)"
before_input="$(latest_for_label input || true)"

collect_cmd=(
  "$COLLECT_SCRIPT"
)
analyze_template=(
  "$PYTHON_BIN"
  "$ANALYZER_SCRIPT"
  "--log" "$OUTPUT_DIR/<timestamp>-${safe_label}-latest.jsonl"
  "--log" "$OUTPUT_DIR/<timestamp>-${safe_label}-input.jsonl"
  "--latest-trace"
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

echo "Photos project reopen log gate"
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

analysis_path="${latest_log%.jsonl}-photos-project-reopen-analysis.json"

set +e
"$PYTHON_BIN" "$ANALYZER_SCRIPT" \
  --log "$latest_log" \
  --log "$input_log" \
  --latest-trace \
  --summary "$analysis_path"
analyzer_status=$?
set -e

if [[ ! -s "$analysis_path" ]]; then
  echo "Analyzer did not write summary output at '$analysis_path'." >&2
  exit 5
fi

classification="$("$PYTHON_BIN" - "$analysis_path" <<'PY'
import json
import sys
from pathlib import Path

payload = json.loads(Path(sys.argv[1]).read_text(encoding="utf-8"))
lanes = payload.get("reopen_type_matrix", {})

def lane_status(name):
    lane = lanes.get(name, {})
    return lane.get("status", "not_observed")

project_lane = lane_status("project_file_open")
recent_lane = lane_status("recent_project_open")
autosave_lane = lane_status("autosave_recovery")
picker_lane = lane_status("direct_photos_picker_control")
project_observed = project_lane != "not_observed"
recent_observed = recent_lane != "not_observed"
autosave_observed = autosave_lane != "not_observed"
picker_observed = picker_lane != "not_observed"

matrix = payload.get("project_reopen_matrix", {})
if payload.get("status") == "passed" and not payload.get("failures"):
    if matrix.get("recovered_project_level_fallback_observed"):
        classification = "passed_multiclip_nle_ready_recovered_project_level_fallback"
    elif matrix.get("requires_nle_multisource_player_ready"):
        classification = "passed_multiclip_nle_ready"
    elif matrix.get("requires_project_photo_video_player_ready"):
        classification = "passed_single_clip_direct_ready"
    else:
        classification = "passed"
elif not (project_observed or recent_observed or autosave_observed or picker_observed):
    classification = "blocked_no_current_reopen_attempt"
elif picker_observed and not (project_observed or recent_observed or autosave_observed):
    classification = "blocked_direct_picker_control_only"
else:
    primary = matrix.get("primary_failure_class") or payload.get("status") or "unknown"
    classification = f"failed_{primary}"

print(classification)
PY
)"

echo "Photos project reopen analysis: $analysis_path"
echo "Photos project reopen log gate classification: $classification"
echo "Analyzer exit status: $analyzer_status"

case "$classification" in
  passed|passed_multiclip_nle_ready|passed_multiclip_nle_ready_recovered_project_level_fallback|passed_single_clip_direct_ready)
    exit 0
    ;;
  blocked_no_current_reopen_attempt)
    echo "blocked_no_current_reopen_attempt: collected logs contain no current project/recent/autosave reopen attempt." >&2
    exit 5
    ;;
  blocked_direct_picker_control_only)
    echo "blocked_direct_picker_control_only: direct Photos picker success is not project reopen closure." >&2
    exit 5
    ;;
  *)
    exit 5
    ;;
esac
