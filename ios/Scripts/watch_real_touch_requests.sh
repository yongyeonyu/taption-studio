#!/usr/bin/env bash
# watch_real_touch_requests.sh — make the in-app "Save run request" the actual
# EXECUTION TRIGGER for the real-touch lane (KPD-227).
#
# Apple does not let an app launch XCUITest by tapping its own icon, so a Mac
# must always drive xcodebuild. This wrapper closes that gap as far as iOS
# allows: Dex starts it ONCE on the Mac, and it polls the Taption Tests app's
# request file on the connected iPad. Whenever KPD/owner taps tiles and hits
# "Save run request" in the app, this detects the new request (nonce changes)
# and runs `REQUEST_FROM_APP=1 run_all_taption_tests.sh` automatically — so from
# the app side, the in-app tap triggers the run and the results come back to the
# tiles, with no per-run terminal command.
#
# Usage (Dex, once):
#   DEVICE_ID=<udid> ios/Scripts/watch_real_touch_requests.sh
#
# Env:
#   DEVICE_ID               (required) connected iPad udid
#   TAPTION_TESTS_BUNDLE_ID  console app bundle (default com.taption.tests)
#   POLL_SECS                poll interval seconds (default 30)
set -uo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
CONSOLE_BUNDLE="${TAPTION_TESTS_BUNDLE_ID:-com.taption.tests}"
POLL_SECS="${POLL_SECS:-30}"
STATE_DIR="$ROOT_DIR/Reports/AllTaptionTests/.watch"
mkdir -p "$STATE_DIR"
LAST_HASH_FILE="$STATE_DIR/last-serviced.hash"

if [[ -z "${DEVICE_ID:-}" ]]; then
  echo "DEVICE_ID is not set. Connected devices:" >&2
  xcrun devicectl list devices >&2 || true
  exit 2
fi

echo "[watch] polling $CONSOLE_BUNDLE on $DEVICE_ID every ${POLL_SECS}s for in-app real-touch requests"
echo "[watch] tap tiles + 'Save run request' in Taption Tests to trigger a run; Ctrl-C to stop"

while true; do
  req="$STATE_DIR/real-touch-requested.json"
  if xcrun devicectl device copy from --device "$DEVICE_ID" \
      --domain-type appDataContainer --domain-identifier "$CONSOLE_BUNDLE" \
      --source "Documents/TaptionTests/real-touch-requested.json" \
      --destination "$req" >"$STATE_DIR/pull.log" 2>&1; then
    new_hash="$(shasum "$req" 2>/dev/null | awk '{print $1}')"
    old_hash="$(cat "$LAST_HASH_FILE" 2>/dev/null || echo "")"
    if [[ -n "$new_hash" && "$new_hash" != "$old_hash" ]]; then
      echo "[watch] new in-app request detected ($new_hash); servicing it"
      REQUEST_FROM_APP=1 LANES=real-touch DEVICE_ID="$DEVICE_ID" \
        TAPTION_TESTS_BUNDLE_ID="$CONSOLE_BUNDLE" \
        "$ROOT_DIR/Scripts/run_all_taption_tests.sh" \
        >"$STATE_DIR/last-run.log" 2>&1 \
        && echo "[watch] run complete; results pushed back to the app tiles" \
        || echo "[watch] run returned non-zero (see $STATE_DIR/last-run.log)"
      echo "$new_hash" >"$LAST_HASH_FILE"
    fi
  fi
  sleep "$POLL_SECS"
done
