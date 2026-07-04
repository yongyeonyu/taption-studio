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

exec "$ROOT_DIR/Scripts/collect_device_automation_log.sh"
