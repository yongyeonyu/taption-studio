#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

if [[ -z "${DEVICE_ID:-}" ]]; then
  echo "DEVICE_ID is not set. Connected devices:" >&2
  xcrun devicectl list devices >&2 || true
  echo "Run again after setting DEVICE_ID to the connected iPad." >&2
  exit 2
fi

export DEVICE_LABEL="${DEVICE_LABEL:-ipad-physical-two-finger-slice-manual}"
export ANALYZE_NLE_TIMELINE_LOG=1
export NLE_ANALYZER_ARGS="${NLE_ANALYZER_ARGS:---require-fresh --require-touch-drag-summary-evidence --require-touch-drag-summary-detail-fields --require-xcui-trackpad-two-finger-slice-proof}"
MANUAL_PROOF_WAIT_SECONDS="${MANUAL_PROOF_WAIT_SECONDS:-90}"

if [[ "${INSTALL_AND_LAUNCH_FIRST:-0}" == "1" ]]; then
  DEVICE_ID="$DEVICE_ID" "$ROOT_DIR/Scripts/install_connected_device.sh"
fi

if [[ "$MANUAL_PROOF_WAIT_SECONDS" != "0" ]]; then
  cat <<EOF
Manual physical two-finger slice proof gate

During this window on the connected iPad:
  1. Make sure Taption is in the editor with a loaded video.
  2. Confirm the timeline ruler and Timeline Trackpad are visible.
  3. Perform a real same-direction two-finger slice on the timeline trackpad.

Do not tap the internal replay trigger. Internal replay does not count for this
gate. The analyzer requires current-session UITouch logs with:
  touch_event_source=ui_touch
  touch_surface_event_path=physical_uikit_callback

If the editor is not already ready, rerun with INSTALL_AND_LAUNCH_FIRST=1 or
increase MANUAL_PROOF_WAIT_SECONDS.

Collecting logs in ${MANUAL_PROOF_WAIT_SECONDS}s...
EOF
  sleep "$MANUAL_PROOF_WAIT_SECONDS"
fi

exec "$ROOT_DIR/Scripts/collect_device_automation_log.sh"
