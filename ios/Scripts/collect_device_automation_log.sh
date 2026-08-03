#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
BUNDLE_ID="${BUNDLE_ID:-com.taption.studio}"
OUTPUT_DIR="${OUTPUT_DIR:-$ROOT_DIR/Reports/Automation}"
REMOTE_AUTOMATION_DIR="${REMOTE_AUTOMATION_DIR:-tmp/TaptionTemporaryWorkspace/Diagnostics/Automation}"
REMOTE_LOG_PATH="${REMOTE_LOG_PATH:-$REMOTE_AUTOMATION_DIR/latest.jsonl}"
REMOTE_INPUT_LOG_PATH="${REMOTE_INPUT_LOG_PATH:-$REMOTE_AUTOMATION_DIR/input.jsonl}"
DEVICE_LABEL="${DEVICE_LABEL:-${DEVICE_ID:-device}}"
COPY_TIMEOUT_SECONDS="${COPY_TIMEOUT_SECONDS:-60}"
COPY_RETRIES="${COPY_RETRIES:-3}"
STABLE_LOG_COPY="${STABLE_LOG_COPY:-0}"
STABLE_LOG_COPY_DELAY_SECONDS="${STABLE_LOG_COPY_DELAY_SECONDS:-1}"
REQUIRE_STABLE_LOG_COPY="${REQUIRE_STABLE_LOG_COPY:-0}"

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

copy_device_file_stable() {
  local label="$1"
  local source_path="$2"
  local destination_path="$3"
  local json_path="$4"
  local log_path="$5"

  if ! copy_device_file "$label" "$source_path" "$destination_path" "$json_path" "$log_path"; then
    return 1
  fi
  if [[ "$STABLE_LOG_COPY" != "1" ]]; then
    return 0
  fi

  local first_size
  local stable_destination_path="${destination_path}.stable"
  local stable_json_path="${json_path%.json}-stable.json"
  local stable_log_path="${log_path%.log}-stable.log"
  first_size="$(wc -c < "$destination_path" | tr -d '[:space:]')"
  sleep "$STABLE_LOG_COPY_DELAY_SECONDS"
  if ! copy_device_file "$label stable pass" "$source_path" "$stable_destination_path" "$stable_json_path" "$stable_log_path"; then
    if [[ "$REQUIRE_STABLE_LOG_COPY" == "1" ]]; then
      return 1
    fi
    echo "$label stable pass failed; using first copy: $destination_path" >&2
    return 0
  fi

  local second_size
  second_size="$(wc -c < "$stable_destination_path" | tr -d '[:space:]')"
  mv -f "$stable_destination_path" "$destination_path"
  echo "$label selected stable second copy: $destination_path"
  if [[ "$REQUIRE_STABLE_LOG_COPY" == "1" && "$first_size" != "$second_size" ]]; then
    echo "$label changed between stable-copy passes: first_bytes=$first_size second_bytes=$second_size" >&2
    return 1
  fi
  return 0
}

input_copied=0
latest_copied=0

if copy_device_file_stable \
    "Interaction input log" \
    "$REMOTE_INPUT_LOG_PATH" \
    "$base_path-input.jsonl" \
    "$base_path-input-copy.json" \
    "$base_path-input-copy.log"; then
  input_copied=1
fi

if copy_device_file_stable \
    "Automation log" \
    "$REMOTE_LOG_PATH" \
    "$base_path-latest.jsonl" \
    "$base_path-copy.json" \
    "$base_path-copy.log"; then
  latest_copied=1
fi

if (( input_copied == 0 && latest_copied == 0 )); then
  echo "No automation logs could be copied. App/file metadata was saved with prefix: $base_path" >&2
  exit 4
fi

if [[ "${ANALYZE_NLE_TIMELINE_LOG:-0}" == "1" && "$latest_copied" == "1" ]]; then
  analyzer_args=(--latest "$base_path-latest.jsonl")
  if (( input_copied == 1 )); then
    analyzer_args+=(--input "$base_path-input.jsonl")
  fi
  if [[ -n "${NLE_ANALYZER_ARGS:-}" ]]; then
    # shellcheck disable=SC2206
    extra_args=($NLE_ANALYZER_ARGS)
    analyzer_args+=("${extra_args[@]}")
  fi
  "$ROOT_DIR/Scripts/analyze_device_timeline_log.py" "${analyzer_args[@]}" \
    | tee "$base_path-nle-analysis.txt"
fi
