#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
COLLECT_SCRIPT="${COLLECT_SCRIPT:-$ROOT_DIR/Scripts/collect_device_automation_log.sh}"
EXTRACTOR_SCRIPT="${EXTRACTOR_SCRIPT:-$ROOT_DIR/Scripts/extract_keyboard_focus_incident.py}"
OUTPUT_DIR="${OUTPUT_DIR:-$ROOT_DIR/Reports/Automation}"
DEVICE_LABEL="${DEVICE_LABEL:-keyboard-focus-proof}"
KEYBOARD_FOCUS_LANE="${KEYBOARD_FOCUS_LANE:-external_keyboard_route_restore}"
DRY_RUN="${DRY_RUN:-0}"

case "$KEYBOARD_FOCUS_LANE" in
  external_keyboard_route_restore|hardware_keyboard_inline_no_software_lift|explicit_keyboard_hide)
    ;;
  *)
    cat >&2 <<EOF
Unsupported KEYBOARD_FOCUS_LANE: $KEYBOARD_FOCUS_LANE
Allowed lanes:
  external_keyboard_route_restore
  hardware_keyboard_inline_no_software_lift
  explicit_keyboard_hide
EOF
    exit 2
    ;;
esac

safe_label="$(printf '%s' "$DEVICE_LABEL" | tr -c '[:alnum:]_.-' '_')"

quote_command() {
  local first=1
  for part in "$@"; do
    if (( first == 0 )); then
      printf ' '
    fi
    printf '%q' "$part"
    first=0
  done
  printf '\n'
}

write_failure_summary() {
  local reason="$1"
  local latest_path="${2:-}"
  local input_path="${3:-}"
  local summary_path="${SUMMARY_JSON:-$OUTPUT_DIR/${safe_label}-keyboard-focus-summary.json}"
  mkdir -p "$(dirname "$summary_path")"
  python3 - "$summary_path" "$reason" "$KEYBOARD_FOCUS_LANE" "$latest_path" "$input_path" <<'PY'
import json
import sys

summary_path, reason, lane, latest_path, input_path = sys.argv[1:6]
payload = {
    "schema": "taption.keyboard_focus_proof_gate.v1",
    "status": "failed",
    "reason": reason,
    "keyboard_focus_lane": lane,
    "latest_log": latest_path,
    "input_log": input_path,
    "proof_boundary": [
        "This wrapper only collects and classifies connected-device keyboard/focus logs.",
        "It does not replace real iPad external-keyboard behavior observation.",
    ],
}
with open(summary_path, "w", encoding="utf-8") as handle:
    json.dump(payload, handle, ensure_ascii=False, indent=2, sort_keys=True)
    handle.write("\n")
PY
  echo "$summary_path"
}

latest_file() {
  local pattern="$1"
  python3 - "$OUTPUT_DIR" "$pattern" <<'PY'
from pathlib import Path
import sys

root = Path(sys.argv[1])
pattern = sys.argv[2]
matches = [path for path in root.glob(pattern) if path.is_file()]
matches.sort(key=lambda path: path.stat().st_mtime, reverse=True)
print(matches[0] if matches else "")
PY
}

dry_run_latest="$OUTPUT_DIR/<timestamp>-${safe_label}-latest.jsonl"
dry_run_input="$OUTPUT_DIR/<timestamp>-${safe_label}-input.jsonl"
dry_run_summary="$OUTPUT_DIR/<timestamp>-${safe_label}-keyboard-focus-summary.json"

collect_command=(
  env
  "DEVICE_ID=${DEVICE_ID:-<device-id>}"
  "DEVICE_LABEL=$DEVICE_LABEL"
  "STABLE_LOG_COPY=1"
  "OUTPUT_DIR=$OUTPUT_DIR"
  "$COLLECT_SCRIPT"
)
analyze_command=(
  python3
  "$EXTRACTOR_SCRIPT"
  --latest
  "$dry_run_latest"
  --input
  "$dry_run_input"
  --latest-session
  --require-keyboard-focus-matrix
  --require-matrix-lane
  "$KEYBOARD_FOCUS_LANE"
  --output
  "$dry_run_summary"
)

if [[ "$DRY_RUN" == "1" ]]; then
  echo "Collect command:"
  quote_command "${collect_command[@]}"
  echo "Analyze command:"
  quote_command "${analyze_command[@]}"
  exit 0
fi

if [[ -z "${DEVICE_ID:-}" ]]; then
  echo "DEVICE_ID is required unless DRY_RUN=1." >&2
  exit 2
fi

mkdir -p "$OUTPUT_DIR"

set +e
env \
  "DEVICE_ID=$DEVICE_ID" \
  "DEVICE_LABEL=$DEVICE_LABEL" \
  "STABLE_LOG_COPY=1" \
  "OUTPUT_DIR=$OUTPUT_DIR" \
  "$COLLECT_SCRIPT"
collect_status=$?
set -e
if (( collect_status != 0 )); then
  summary_path="$(write_failure_summary "collect_device_automation_log_failed")"
  echo "Keyboard focus proof collection failed; summary: $summary_path" >&2
  exit "$collect_status"
fi

latest_log="$(latest_file "*-${safe_label}-latest.jsonl")"
input_log="$(latest_file "*-${safe_label}-input.jsonl")"

if [[ -z "$latest_log" ]]; then
  summary_path="$(write_failure_summary "latest_automation_log_missing" "" "$input_log")"
  echo "Keyboard focus latest log missing; summary: $summary_path" >&2
  exit 4
fi

if [[ -z "$input_log" ]]; then
  summary_path="$(write_failure_summary "input_automation_log_missing" "$latest_log" "")"
  echo "Keyboard focus input log missing; summary: $summary_path" >&2
  exit 4
fi

SUMMARY_JSON="${SUMMARY_JSON:-${latest_log%-latest.jsonl}-keyboard-focus-summary.json}"
analyze_command=(
  python3
  "$EXTRACTOR_SCRIPT"
  --latest
  "$latest_log"
  --input
  "$input_log"
  --latest-session
  --require-keyboard-focus-matrix
  --require-matrix-lane
  "$KEYBOARD_FOCUS_LANE"
  --output
  "$SUMMARY_JSON"
)

set +e
"${analyze_command[@]}"
analyze_status=$?
set -e

if (( analyze_status != 0 )); then
  if [[ ! -f "$SUMMARY_JSON" ]]; then
    summary_path="$(write_failure_summary "keyboard_focus_analysis_failed" "$latest_log" "$input_log")"
  else
    summary_path="$SUMMARY_JSON"
  fi
  echo "Keyboard focus proof gate failed for lane $KEYBOARD_FOCUS_LANE; summary: $summary_path" >&2
  exit "$analyze_status"
fi

echo "Keyboard focus proof gate accepted for lane $KEYBOARD_FOCUS_LANE"
echo "latest_log=$latest_log"
echo "input_log=$input_log"
echo "summary=$SUMMARY_JSON"
