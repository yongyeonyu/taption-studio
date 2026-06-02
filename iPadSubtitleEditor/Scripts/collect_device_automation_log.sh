#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
BUNDLE_ID="${BUNDLE_ID:-com.soseolgayumossi.iPadSubtitleEditor}"
OUTPUT_DIR="${OUTPUT_DIR:-$ROOT_DIR/Reports/Automation}"
REMOTE_AUTOMATION_DIR="${REMOTE_AUTOMATION_DIR:-tmp/TaptionTemporaryWorkspace/Diagnostics/Automation}"
REMOTE_LOG_PATH="${REMOTE_LOG_PATH:-$REMOTE_AUTOMATION_DIR/latest.jsonl}"
DEVICE_LABEL="${DEVICE_LABEL:-${DEVICE_ID:-device}}"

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

xcrun devicectl device copy from \
  --device "$DEVICE_ID" \
  --domain-type appDataContainer \
  --domain-identifier "$BUNDLE_ID" \
  --source "$REMOTE_LOG_PATH" \
  --destination "$base_path-latest.jsonl" \
  --json-output "$base_path-copy.json" \
  --log-output "$base_path-copy.log"

echo "Automation log copied to: $base_path-latest.jsonl"
