#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
BUNDLE_ID="${BUNDLE_ID:-com.taption.studio}"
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
REMOTE_AUTOMATION_DIR="${REMOTE_AUTOMATION_DIR:-tmp/TaptionTemporaryWorkspace/Diagnostics/Automation}"
REMOTE_AUTOMATION_LOG_PATH="${REMOTE_AUTOMATION_LOG_PATH:-$REMOTE_AUTOMATION_DIR/latest.jsonl}"
FIXTURE_READY_TIMEOUT_SECONDS="${FIXTURE_READY_TIMEOUT_SECONDS:-30}"
FIXTURE_READY_POLL_SECONDS="${FIXTURE_READY_POLL_SECONDS:-1}"
REQUIRE_TOUCH_FIXTURE_READY="${REQUIRE_TOUCH_FIXTURE_READY:-1}"
POST_MANUAL_GESTURE_SETTLE_SECONDS="${POST_MANUAL_GESTURE_SETTLE_SECONDS:-2}"
INTERACTIVE_MANUAL_PROOF="${INTERACTIVE_MANUAL_PROOF:-auto}"
STABLE_LOG_COPY="${STABLE_LOG_COPY:-1}"
STABLE_LOG_COPY_DELAY_SECONDS="${STABLE_LOG_COPY_DELAY_SECONDS:-1}"
DRY_RUN="${DRY_RUN:-0}"
DEVICE_ID="${DEVICE_ID:-}"
MANUAL_PROOF_WAIT_SECONDS="${MANUAL_PROOF_WAIT_SECONDS:-90}"

if [[ "$DRY_RUN" == "1" ]]; then
  dry_run_device_id="${DEVICE_ID:-<DEVICE_ID>}"
  cat <<EOF
DRY_RUN physical two-finger slice manual gate

No device copy, app launch, manual wait, or log collection will run.

Planned configuration:
  DEVICE_ID=${dry_run_device_id}
  BUNDLE_ID=${BUNDLE_ID}
  MEDIA_PATH=${MEDIA_PATH}
  SUBTITLE_PATH=${SUBTITLE_PATH}
  PROOF_LOG_FILENAME=${PROOF_LOG_FILENAME}
  REMOTE_TEST_DIR=${REMOTE_TEST_DIR}
  PREPARE_TOUCH_FIXTURE_FIRST=${PREPARE_TOUCH_FIXTURE_FIRST}
  INSTALL_AND_LAUNCH_FIRST=${INSTALL_AND_LAUNCH_FIRST:-0}
  FIXTURE_READY_TIMEOUT_SECONDS=${FIXTURE_READY_TIMEOUT_SECONDS}
  MANUAL_PROOF_WAIT_SECONDS=${MANUAL_PROOF_WAIT_SECONDS}
  POST_MANUAL_GESTURE_SETTLE_SECONDS=${POST_MANUAL_GESTURE_SETTLE_SECONDS}

Would run, if not dry:
  DEVICE_ID=${dry_run_device_id} ${ROOT_DIR}/Scripts/install_connected_device.sh   # only when INSTALL_AND_LAUNCH_FIRST=1
  xcrun devicectl device copy to --device ${dry_run_device_id} --domain-type appDataContainer --domain-identifier ${BUNDLE_ID} --destination ${REMOTE_TEST_DIR}
  xcrun devicectl device process launch --device ${dry_run_device_id} --terminate-existing ${BUNDLE_ID}
  ${ROOT_DIR}/Scripts/collect_device_automation_log.sh

Acceptance still requires current-session UITouch logs with:
  touch_event_source=ui_touch
  touch_surface_event_path=physical_uikit_callback
EOF
  exit 0
fi

if [[ -z "$DEVICE_ID" ]]; then
  echo "DEVICE_ID is required unless DRY_RUN=1. Connected devices:" >&2
  xcrun devicectl list devices >&2 || true
  echo "Run again after setting DEVICE_ID to the connected iPad." >&2
  exit 2
fi

export DEVICE_LABEL="${DEVICE_LABEL:-ipad-physical-two-finger-slice-manual}"
export ANALYZE_NLE_TIMELINE_LOG=1
export NLE_ANALYZER_ARGS="${NLE_ANALYZER_ARGS:---require-fresh --require-touch-drag-summary-evidence --require-touch-drag-summary-detail-fields --require-xcui-trackpad-two-finger-slice-proof}"
export STABLE_LOG_COPY
export STABLE_LOG_COPY_DELAY_SECONDS

mkdir -p "$LOG_DIR"

wait_for_touch_fixture_ready() {
  local launch_epoch="$1"
  local deadline=$((SECONDS + FIXTURE_READY_TIMEOUT_SECONDS))
  local poll_path="$LOG_DIR/physical-two-finger-manual-readiness-latest.jsonl"
  local poll_json_path="$LOG_DIR/physical-two-finger-manual-readiness-copy.json"
  local poll_log_path="$LOG_DIR/physical-two-finger-manual-readiness-copy.log"

  while (( SECONDS <= deadline )); do
    if xcrun devicectl device copy from \
        --device "$DEVICE_ID" \
        --domain-type appDataContainer \
        --domain-identifier "$BUNDLE_ID" \
        --source "$REMOTE_AUTOMATION_LOG_PATH" \
        --destination "$poll_path" \
        --timeout 8 \
        --json-output "$poll_json_path" \
        --log-output "$poll_log_path" >/dev/null 2>&1; then
      if LAUNCH_EPOCH="$launch_epoch" READINESS_LOG_PATH="$poll_path" python3 - <<'PY'
import json
import os
import sys
from datetime import datetime, timezone

launch_epoch = float(os.environ["LAUNCH_EPOCH"])
path = os.environ["READINESS_LOG_PATH"]
ready_events = {
    "beta_device_test_touch_keyboard_fixture_ready",
    "beta_device_test_completed",
}

def timestamp_epoch(value):
    if not isinstance(value, str) or not value:
        return None
    try:
        return datetime.fromisoformat(value.replace("Z", "+00:00")).timestamp()
    except ValueError:
        return None

def positive_number(value):
    if isinstance(value, bool):
        return False
    try:
        return float(value) > 0
    except (TypeError, ValueError):
        return False

try:
    with open(path, "r", encoding="utf-8") as handle:
        for line in handle:
            try:
                record = json.loads(line)
            except json.JSONDecodeError:
                continue
            if record.get("event") not in ready_events:
                continue
            if record.get("workflow") != "touch_keyboard_fixture":
                continue
            if record.get("status") != "ok":
                continue
            if record.get("player_ready") is not True:
                continue
            if not positive_number(record.get("total_frames")):
                continue
            if not positive_number(record.get("subtitle_count")):
                continue
            timestamp = timestamp_epoch(record.get("timestamp"))
            if timestamp is not None and timestamp >= launch_epoch - 2:
                sys.exit(0)
except FileNotFoundError:
    pass
sys.exit(1)
PY
      then
        echo "touch fixture ready: $poll_path" >&2
        return 0
      fi
    fi
    sleep "$FIXTURE_READY_POLL_SECONDS"
  done

  echo "touch fixture readiness was not observed within ${FIXTURE_READY_TIMEOUT_SECONDS}s" >&2
  echo "readiness copy log: $poll_log_path" >&2
  return 1
}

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

  launch_epoch="$(date -u +%s)"
  xcrun devicectl device process launch \
    --device "$DEVICE_ID" \
    --terminate-existing \
    --environment-variables "$ENV_JSON" \
    --json-output "$LAUNCH_JSON_PATH" \
    --log-output "$LAUNCH_LOG_PATH" \
    "$BUNDLE_ID" >/dev/null

  echo "prepared touch fixture launch: media=$MEDIA_FILENAME subtitle=$SUBTITLE_FILENAME remote=$REMOTE_TEST_DIR" >&2
  if ! wait_for_touch_fixture_ready "$launch_epoch"; then
    if [[ "$REQUIRE_TOUCH_FIXTURE_READY" == "1" ]]; then
      "$ROOT_DIR/Scripts/collect_device_automation_log.sh" || true
      exit 5
    fi
    echo "continuing despite missing fixture readiness because REQUIRE_TOUCH_FIXTURE_READY=$REQUIRE_TOUCH_FIXTURE_READY" >&2
  fi
fi

if [[ "$MANUAL_PROOF_WAIT_SECONDS" != "0" ]]; then
  manual_window_started_at="$(date -u +"%Y-%m-%dT%H:%M:%SZ")"
  manual_window_deadline_at="$(
    MANUAL_WINDOW_STARTED_AT="$manual_window_started_at" \
    MANUAL_PROOF_WAIT_SECONDS="$MANUAL_PROOF_WAIT_SECONDS" \
    python3 - <<'PY'
import os
from datetime import datetime, timedelta, timezone

started = datetime.fromisoformat(
    os.environ["MANUAL_WINDOW_STARTED_AT"].replace("Z", "+00:00")
)
deadline = started + timedelta(seconds=float(os.environ["MANUAL_PROOF_WAIT_SECONDS"]))
print(deadline.astimezone(timezone.utc).isoformat().replace("+00:00", "Z"))
PY
  )"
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

If the editor is not already ready, rerun with INSTALL_AND_LAUNCH_FIRST=1,
PREPARE_TOUCH_FIXTURE_FIRST=1, or increase FIXTURE_READY_TIMEOUT_SECONDS.

For terminal runs, perform the gesture and press Enter to collect immediately.
If no input arrives, logs will be collected in ${MANUAL_PROOF_WAIT_SECONDS}s.

manual_window_started_at=${manual_window_started_at}
manual_window_deadline_at=${manual_window_deadline_at}
EOF
  collect_reason="timeout"
  if [[ "$INTERACTIVE_MANUAL_PROOF" == "1" || ( "$INTERACTIVE_MANUAL_PROOF" == "auto" && -t 0 ) ]]; then
    if read -r -t "$MANUAL_PROOF_WAIT_SECONDS" -p "Press Enter after the physical gesture, or wait for timeout: " _; then
      collect_reason="operator_enter"
    fi
    printf '\n'
  else
    sleep "$MANUAL_PROOF_WAIT_SECONDS"
  fi
  manual_collect_requested_at="$(date -u +"%Y-%m-%dT%H:%M:%SZ")"
  echo "manual_collect_requested_at=${manual_collect_requested_at} collect_reason=${collect_reason}" >&2
fi

if [[ "$POST_MANUAL_GESTURE_SETTLE_SECONDS" != "0" ]]; then
  echo "waiting ${POST_MANUAL_GESTURE_SETTLE_SECONDS}s for device log flush before collection..." >&2
  sleep "$POST_MANUAL_GESTURE_SETTLE_SECONDS"
fi

exec "$ROOT_DIR/Scripts/collect_device_automation_log.sh"
