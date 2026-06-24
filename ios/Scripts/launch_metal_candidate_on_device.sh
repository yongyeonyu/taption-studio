#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
BUNDLE_ID="${BUNDLE_ID:-com.taption.app}"
LOG_DIR="$ROOT_DIR/Reports/Logs"
DEVICE_LABEL="${DEVICE_LABEL:-ipad-metal-candidate}"
COLLECT_LOGS="${COLLECT_LOGS:-1}"

mkdir -p "$LOG_DIR"

if [[ -z "${DEVICE_ID:-}" ]]; then
  echo "DEVICE_ID is not set. Connected devices:" >&2
  xcrun devicectl list devices >&2 || true
  echo "Run again with DEVICE_ID=<device-id> Scripts/launch_metal_candidate_on_device.sh" >&2
  exit 2
fi

environment_json='{
  "AISS_PERSIST_TIMELINE_RENDER_OVERRIDES": "'${AISS_PERSIST_TIMELINE_RENDER_OVERRIDES:-1}'",
  "AISS_TIMELINE_RENDER_BACKEND": "metal",
  "AISS_TIMELINE_DIAGNOSTICS_LOGGING": "'${AISS_TIMELINE_DIAGNOSTICS_LOGGING:-1}'",
  "AISS_TIMELINE_PLAYBACK_HITCH_DIAGNOSTICS": "'${AISS_TIMELINE_PLAYBACK_HITCH_DIAGNOSTICS:-1}'",
  "AISS_PLAYBACK_RENDER_FPS_CAP": "'${AISS_PLAYBACK_RENDER_FPS_CAP:-120}'",
  "AISS_TIMELINE_UIKIT_INPUT_OVERLAY": "'${AISS_TIMELINE_UIKIT_INPUT_OVERLAY:-1}'",
  "AISS_TIMELINE_METAL_BOUNDARY_HANDLE_CHROME": "'${AISS_TIMELINE_METAL_BOUNDARY_HANDLE_CHROME:-1}'",
  "AISS_TIMELINE_ON_DEMAND_HANDLES": "'${AISS_TIMELINE_ON_DEMAND_HANDLES:-0}'",
  "AISS_TIMELINE_ON_DEMAND_CHROME_OVERLAYS": "'${AISS_TIMELINE_ON_DEMAND_CHROME_OVERLAYS:-0}'",
  "AISS_SUBTITLE_DRAG_RENDER_ONLY_PREVIEW": "'${AISS_SUBTITLE_DRAG_RENDER_ONLY_PREVIEW:-0}'",
  "AISS_DISABLE_SYSTEM_VOLUME_BRIDGE": "1"
}'

launch_log="$LOG_DIR/device-metal-candidate-launch.log"

xcrun devicectl device process launch \
  --device "$DEVICE_ID" \
  --terminate-existing \
  --environment-variables "$environment_json" \
  "$BUNDLE_ID" >"$launch_log" 2>&1
echo "metal candidate launch succeeded: $launch_log"

if [[ "$COLLECT_LOGS" == "1" ]]; then
  DEVICE_ID="$DEVICE_ID" \
  DEVICE_LABEL="$DEVICE_LABEL" \
  REQUIRE_BACKEND=metal \
  "$ROOT_DIR/Scripts/collect_device_automation_log.sh"
fi
