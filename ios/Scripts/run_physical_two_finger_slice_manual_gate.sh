#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
BUNDLE_ID="${BUNDLE_ID:-com.taption.app}"
LOG_DIR="$ROOT_DIR/Reports/Logs"
MEDIA_PATH="${MEDIA_PATH:-$ROOT_DIR/Reports/Fixtures/no_audio_fallback_8s.mp4}"
MEDIA_FILENAME="${MEDIA_FILENAME:-$(basename "$MEDIA_PATH")}"
SUBTITLE_PATH="${SUBTITLE_PATH:-$ROOT_DIR/Reports/Fixtures/${MEDIA_FILENAME%.*}.srt}"
SUBTITLE_FILENAME="${SUBTITLE_FILENAME:-$(basename "$SUBTITLE_PATH")}"
PROOF_LOG_FILENAME="${PROOF_LOG_FILENAME:-physical-two-finger-slice-manual.jsonl}"
REMOTE_TEST_DIR="${REMOTE_TEST_DIR:-Documents/test}"
PREPARE_TOUCH_FIXTURE_FIRST="${PREPARE_TOUCH_FIXTURE_FIRST:-1}"
COPY_MEDIA_LOG_PATH="${COPY_MEDIA_LOG_PATH:-$LOG_DIR/physical-two-finger-manual-copy-media.log}"
COPY_MEDIA_JSON_PATH="${COPY_MEDIA_JSON_PATH:-$LOG_DIR/physical-two-finger-manual-copy-media.json}"
LAUNCH_LOG_PATH="${LAUNCH_LOG_PATH:-$LOG_DIR/physical-two-finger-manual-launch.log}"
LAUNCH_JSON_PATH="${LAUNCH_JSON_PATH:-$LOG_DIR/physical-two-finger-manual-launch.json}"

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

mkdir -p "$LOG_DIR"

if [[ "${INSTALL_AND_LAUNCH_FIRST:-0}" == "1" ]]; then
  DEVICE_ID="$DEVICE_ID" "$ROOT_DIR/Scripts/install_connected_device.sh"
fi

if [[ "$PREPARE_TOUCH_FIXTURE_FIRST" == "1" ]]; then
  if [[ ! -f "$MEDIA_PATH" ]]; then
    echo "MEDIA_PATH does not exist: $MEDIA_PATH" >&2
    exit 2
  fi
  if [[ ! -f "$SUBTITLE_PATH" ]]; then
    echo "SUBTITLE_PATH does not exist: $SUBTITLE_PATH" >&2
    exit 2
  fi
  if [[ "$MEDIA_FILENAME" == *\"* || "$MEDIA_FILENAME" == *\\* || "$SUBTITLE_FILENAME" == *\"* || "$SUBTITLE_FILENAME" == *\\* || "$PROOF_LOG_FILENAME" == *\"* || "$PROOF_LOG_FILENAME" == *\\* ]]; then
    echo "MEDIA_FILENAME, SUBTITLE_FILENAME, and PROOF_LOG_FILENAME must not contain quotes or backslashes." >&2
    exit 2
  fi

  STAGING_DIR="$(mktemp -d "${TMPDIR:-/tmp}/taption-physical-slice-manual.XXXXXX")"
  trap 'rm -rf "$STAGING_DIR"' EXIT
  mkdir -p "$STAGING_DIR/test"
  cp "$MEDIA_PATH" "$STAGING_DIR/test/$MEDIA_FILENAME"
  cp "$SUBTITLE_PATH" "$STAGING_DIR/test/$SUBTITLE_FILENAME"
  : >"$STAGING_DIR/test/$PROOF_LOG_FILENAME"

  xcrun devicectl device copy to \
    --device "$DEVICE_ID" \
    --domain-type appDataContainer \
    --domain-identifier "$BUNDLE_ID" \
    --source "$STAGING_DIR/test" \
    --destination "$REMOTE_TEST_DIR" \
    --json-output "$COPY_MEDIA_JSON_PATH" \
    --log-output "$COPY_MEDIA_LOG_PATH" >/dev/null

  ENV_JSON="$(
    MEDIA_FILENAME="$MEDIA_FILENAME" \
    SUBTITLE_FILENAME="$SUBTITLE_FILENAME" \
    PROOF_LOG_FILENAME="$PROOF_LOG_FILENAME" \
    REMOTE_TEST_DIR="$REMOTE_TEST_DIR" \
    python3 - <<'PY'
import json
import os

print(json.dumps({
    "AISS_DEBUG_PREMIUM_OVERRIDE": "premium",
    "AISS_FORCE_LAUNCH_AD_MODE": "0",
    "AISS_SUPPRESS_STARTUP_FOLDER_ACCESS_PROMPT": "1",
    "AISS_APP_CHANNEL": "internal",
    "AISS_PRODUCT_SURFACE": "beta",
    "AISS_DISABLE_PLAYER_FOR_UI_TESTS": "0",
    "AISS_FORCE_PLAYHEAD_MOVEMENT_LOCK": "0",
    "TAPTION_BETA_DEVICE_TEST": "1",
    "TAPTION_BETA_DEVICE_TEST_PLAN": "touch_keyboard_fixture",
    "TAPTION_BETA_DEVICE_TEST_MEDIA_FILENAME": os.environ["MEDIA_FILENAME"],
    "TAPTION_BETA_DEVICE_TEST_SUBTITLE_FILENAME": os.environ["SUBTITLE_FILENAME"],
    "TAPTION_BETA_DEVICE_TEST_LOG_FILENAME": os.environ["PROOF_LOG_FILENAME"],
    "TAPTION_BETA_DEVICE_TEST_DIRECTORY": os.environ["REMOTE_TEST_DIR"],
    "TAPTION_BETA_DEVICE_TEST_VISUAL_SNAPSHOTS": "0",
}, sort_keys=True))
PY
  )"

  xcrun devicectl device process launch \
    --device "$DEVICE_ID" \
    --terminate-existing \
    --environment-variables "$ENV_JSON" \
    --json-output "$LAUNCH_JSON_PATH" \
    --log-output "$LAUNCH_LOG_PATH" \
    "$BUNDLE_ID" >/dev/null

  echo "prepared touch fixture launch: media=$MEDIA_FILENAME subtitle=$SUBTITLE_FILENAME remote=$REMOTE_TEST_DIR" >&2
fi

if [[ "$MANUAL_PROOF_WAIT_SECONDS" != "0" ]]; then
  cat <<EOF
Manual physical two-finger slice proof gate

During this window on the connected iPad:
  1. Make sure Taption is in the editor with a loaded video. With the default
     PREPARE_TOUCH_FIXTURE_FIRST=1 route, this should already be staged.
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
