#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
BUNDLE_ID="${BUNDLE_ID:-com.taption.app}"
OUTPUT_DIR="${OUTPUT_DIR:-$ROOT_DIR/Reports/Automation}"
REMOTE_AUTOMATION_DIR="${REMOTE_AUTOMATION_DIR:-Documents/TaptionTemporaryWorkspace/Diagnostics/Automation}"
REMOTE_LOG_PATH="${REMOTE_LOG_PATH:-$REMOTE_AUTOMATION_DIR/latest.jsonl}"
REMOTE_INPUT_LOG_PATH="${REMOTE_INPUT_LOG_PATH:-$REMOTE_AUTOMATION_DIR/input.jsonl}"
DEVICE_LABEL="${DEVICE_LABEL:-${DEVICE_ID:-device}}"
COPY_TIMEOUT_SECONDS="${COPY_TIMEOUT_SECONDS:-60}"
COPY_RETRIES="${COPY_RETRIES:-3}"
MAX_LOG_AGE_SECONDS="${MAX_LOG_AGE_SECONDS:-7200}"
MIN_PLAYBACK_SAMPLES="${MIN_PLAYBACK_SAMPLES:-0}"
REQUIRE_BACKEND="${REQUIRE_BACKEND:-}"

mkdir -p "$OUTPUT_DIR"

if [[ -z "${DEVICE_ID:-}" ]]; then
  echo "DEVICE_ID is not set. Connected devices:" >&2
  xcrun devicectl list devices >&2 || true
  echo "Run again with DEVICE_ID=<device-id> Scripts/collect_device_automation_log.sh" >&2
  exit 2
fi

safe_label="$(printf '%s' "$DEVICE_LABEL" | tr -c '[:alnum:]_.-' '_')"
timestamp="$(date +%Y%m%d-%H%M%S)"
base_path="$OUTPUT_DIR/${timestamp}-${safe_label}"

echo "Collecting automation evidence from device: $DEVICE_ID"
echo "Bundle ID: $BUNDLE_ID"
echo "Remote log: $REMOTE_LOG_PATH"
echo "Remote input log: $REMOTE_INPUT_LOG_PATH"
echo "Output prefix: $base_path"

xcrun devicectl device info apps \
  --device "$DEVICE_ID" \
  --bundle-id "$BUNDLE_ID" \
  --json-output "$base_path-app.json" \
  | tee "$base_path-app.txt"

if ! xcrun devicectl device info files \
    --device "$DEVICE_ID" \
    --domain-type appDataContainer \
    --domain-identifier "$BUNDLE_ID" \
    --subdirectory "$REMOTE_AUTOMATION_DIR" \
    --json-output "$base_path-files.json" \
    | tee "$base_path-files.txt"; then
  echo "Automation log directory was not readable: $REMOTE_AUTOMATION_DIR" >&2
  echo "Launch the app on this device, wait for app_launched/current entitlement logging, then collect again." >&2
  echo "App metadata was saved with prefix: $base_path" >&2
  exit 3
fi

copy_device_file() {
  local label="$1"
  local source_path="$2"
  local destination_path="$3"
  local json_path="$4"
  local log_path="$5"
  local attempt=1

  while (( attempt <= COPY_RETRIES )); do
    if xcrun devicectl device copy from \
        --device "$DEVICE_ID" \
        --domain-type appDataContainer \
        --domain-identifier "$BUNDLE_ID" \
        --source "$source_path" \
        --destination "$destination_path" \
        --timeout "$COPY_TIMEOUT_SECONDS" \
        --json-output "$json_path" \
        --log-output "$log_path"; then
      echo "$label copied to: $destination_path"
      return 0
    fi
    echo "$label copy attempt $attempt/$COPY_RETRIES failed: $source_path" >&2
    attempt=$((attempt + 1))
    sleep 1
  done

  echo "$label could not be copied after $COPY_RETRIES attempts: $source_path" >&2
  return 1
}

input_copied=0
latest_copied=0
input_destination="$base_path-input.jsonl"
latest_destination="$base_path-latest.jsonl"

if copy_device_file \
    "Interaction input log" \
    "$REMOTE_INPUT_LOG_PATH" \
    "$input_destination" \
    "$base_path-input-copy.json" \
    "$base_path-input-copy.log"; then
  input_copied=1
fi

if copy_device_file \
    "Automation log" \
    "$REMOTE_LOG_PATH" \
    "$latest_destination" \
    "$base_path-copy.json" \
    "$base_path-copy.log"; then
  latest_copied=1
fi

if (( input_copied == 0 && latest_copied == 0 )); then
  echo "No automation logs could be copied. App/file metadata was saved with prefix: $base_path" >&2
  exit 4
fi

if (( latest_copied == 1 )); then
  LOCAL_LATEST_LOG="$latest_destination" \
  LOCAL_INPUT_LOG="$input_destination" \
  INPUT_COPIED="$input_copied" \
  MAX_LOG_AGE_SECONDS="$MAX_LOG_AGE_SECONDS" \
  python3 - <<'PY'
import datetime
import json
import os
import pathlib
import sys

latest_path = pathlib.Path(os.environ["LOCAL_LATEST_LOG"])
input_path = pathlib.Path(os.environ["LOCAL_INPUT_LOG"])
input_copied = os.environ.get("INPUT_COPIED") == "1"
max_age_seconds = int(os.environ.get("MAX_LOG_AGE_SECONDS", "7200"))
session_anchor_events = {"app_launched", "diagnostic_session_started"}


def fail(message: str) -> None:
    print(f"Freshness check failed: {message}", file=sys.stderr)
    sys.exit(5)


def parse_timestamp(value):
    if not isinstance(value, str) or not value:
        return None
    try:
        return datetime.datetime.fromisoformat(value.replace("Z", "+00:00"))
    except ValueError:
        return None


latest_launch = None
latest_event_timestamp = None
line_count = 0
with latest_path.open(encoding="utf-8", errors="ignore") as handle:
    for line in handle:
        line = line.strip()
        if not line:
            continue
        try:
            record = json.loads(line)
        except json.JSONDecodeError:
            continue
        line_count += 1
        timestamp = parse_timestamp(record.get("timestamp"))
        if timestamp is not None:
            latest_event_timestamp = timestamp
        if record.get("event") in session_anchor_events:
            latest_launch = record

if line_count == 0:
    fail(f"{latest_path} is empty")
if latest_launch is None:
    fail(
        f"{latest_path} has no app_launched or diagnostic_session_started event; "
        "launch the app and collect again"
    )

launch_timestamp = parse_timestamp(latest_launch.get("timestamp"))
if launch_timestamp is None:
    fail("latest app_launched has no parseable timestamp")

session_id = latest_launch.get("automation_session_id")
if not isinstance(session_id, str) or not session_id:
    fail("latest session anchor has no automation_session_id")

now = datetime.datetime.now(datetime.timezone.utc)
age_seconds = (now - launch_timestamp).total_seconds()
if age_seconds < -300:
    fail(f"latest session anchor is in the future: {latest_launch.get('timestamp')}")
if age_seconds > max_age_seconds:
    fail(
        "latest session anchor is stale: "
        f"{latest_launch.get('timestamp')} age={int(age_seconds)}s "
        f"max={max_age_seconds}s"
    )

if latest_event_timestamp is not None and latest_event_timestamp < launch_timestamp:
    fail("latest event timestamp is older than latest app_launched")

if input_copied and input_path.exists() and input_path.stat().st_size > 0:
    input_sessions = set()
    with input_path.open(encoding="utf-8", errors="ignore") as handle:
        for line in handle:
            line = line.strip()
            if not line:
                continue
            try:
                record = json.loads(line)
            except json.JSONDecodeError:
                continue
            input_session = record.get("automation_session_id")
            if isinstance(input_session, str) and input_session:
                input_sessions.add(input_session)
    if input_sessions and input_sessions != {session_id}:
        fail(
            "input log session mismatch: "
            f"automation_session_id={session_id} input_sessions={sorted(input_sessions)}"
        )

print(
    "Freshness check OK: "
    f"automation_session_id={session_id} "
    f"session_anchor={latest_launch.get('event')} "
    f"timestamp={latest_launch.get('timestamp')} "
    f"age_seconds={int(age_seconds)}"
)
PY

  analyzer="$ROOT_DIR/Scripts/analyze_device_timeline_log.py"
  if [[ -x "$analyzer" ]]; then
    analyzer_args=(
      --latest "$latest_destination"
      --require-fresh
      --max-age-seconds "$MAX_LOG_AGE_SECONDS"
    )
    if [[ "$MIN_PLAYBACK_SAMPLES" != "0" ]]; then
      analyzer_args+=(--min-playback-samples "$MIN_PLAYBACK_SAMPLES")
    fi
    if [[ -n "$REQUIRE_BACKEND" ]]; then
      analyzer_args+=(--require-backend "$REQUIRE_BACKEND")
    fi
    if (( input_copied == 1 )); then
      analyzer_args+=(--input "$input_destination")
    fi
    "$analyzer" "${analyzer_args[@]}"
  fi
fi
