#!/usr/bin/env bash
# run_all_taption_tests.sh — ONE command that runs every Taption test lane and
# collects all logs into a single unified report (KPD-219).
#
# Owner ask: consolidate testing so KPD/Dex — not the owner — run exactly the
# tests they want and pull one log bundle, with no permission stalls and only
# the "Taption Tests" surface left on the iPad afterward.
#
# It drives BOTH lanes and unifies them:
#   LANE B (console)    launch the app with TAPTION_TEST_CONSOLE_AUTORUN=all so
#                       the in-app console runs every BetaDeviceTest plan, then
#                       pull the on-device run store.
#   LANE A (real-touch) run_connected_ipad_taption_ui_tests.py --lane real-touch
#                       (finger/drag XCUITests: playback, cut-boundary, project
#                       open, scrub, keyboard, multitouch, ...).
# then, unless KEEP_RUNNER=1, UNINSTALL the com.taption.appUITests xctrunner so
# the iPad's steady state shows only "Taption Tests" (the consolidation ask —
# the runner is required by iOS *during* a real-touch run, never after).
#
# The real touches themselves are synthesized by iOS's XCUITest runner during
# LANE A — no app can do that from inside itself; this script makes that runner
# ephemeral instead of a permanent second icon.
#
# Usage:
#   DEVICE_ID=<udid> Scripts/run_all_taption_tests.sh
#   LANES=console DEVICE_ID=<udid> Scripts/run_all_taption_tests.sh   # one lane
#   KEEP_RUNNER=1 DEVICE_ID=<udid> Scripts/run_all_taption_tests.sh   # keep xctrunner
#
# Env:
#   DEVICE_ID           (required) physical iPad udid (xcrun devicectl list devices)
#   LANES               console | real-touch | both   (default both)
#   APP_BUNDLE_ID       app hosting the console        (default com.taption.app)
#   RUNNER_BUNDLE_ID    xctrunner to remove after      (default com.taption.appUITests)
#   CONSOLE_AUTORUN     autorun selector               (default all)
#   CONSOLE_TIMEOUT     max seconds to wait for autorun (default 1800)
#   CONSOLE_POLL_SECS   poll interval                  (default 20)
#   CONSOLE_QUIESCE     stable polls to call it done   (default 3)
#   KEEP_RUNNER         1 = do not uninstall xctrunner (default 0)
#   REPORT_ROOT         output dir (default Reports/AllTaptionTests/<run_id>)
#
# Exit: 0 all executed lanes passed; 1 a lane failed; 2 usage/precondition;
#       3 nothing executed (empty).
set -uo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TS="$(date -u +%Y%m%dT%H%M%SZ)"
RUN_ID="${RUN_ID:-${TS}-all-taption-tests}"
REPORT_ROOT="${REPORT_ROOT:-$ROOT_DIR/Reports/AllTaptionTests/$RUN_ID}"
LANES="${LANES:-both}"
APP_BUNDLE_ID="${APP_BUNDLE_ID:-com.taption.app}"
RUNNER_BUNDLE_ID="${RUNNER_BUNDLE_ID:-com.taption.appUITests}"
CONSOLE_AUTORUN="${CONSOLE_AUTORUN:-all}"
CONSOLE_TIMEOUT="${CONSOLE_TIMEOUT:-1800}"
CONSOLE_POLL_SECS="${CONSOLE_POLL_SECS:-20}"
CONSOLE_QUIESCE="${CONSOLE_QUIESCE:-3}"
KEEP_RUNNER="${KEEP_RUNNER:-0}"

if [[ -z "${DEVICE_ID:-}" ]]; then
  echo "DEVICE_ID is not set. Connected devices:" >&2
  xcrun devicectl list devices >&2 || true
  exit 2
fi

mkdir -p "$REPORT_ROOT"
run_console=0
run_realtouch=0
case "$LANES" in
  both) run_console=1; run_realtouch=1 ;;
  console) run_console=1 ;;
  real-touch|realtouch) run_realtouch=1 ;;
  *) echo "LANES must be both|console|real-touch (got '$LANES')" >&2; exit 2 ;;
esac

log() { echo "[$(date -u +%H:%M:%S)] $*" | tee -a "$REPORT_ROOT/orchestrator.log"; }

# ---------------------------------------------------------------------------
# LANE B — in-app console =all autorun + run-store pull
# ---------------------------------------------------------------------------
console_lane() {
  local dir="$REPORT_ROOT/console"
  mkdir -p "$dir"
  local env_json
  env_json=$(printf '{"TAPTION_TEST_CONSOLE_AUTORUN":"%s","AISS_SUPPRESS_STARTUP_FOLDER_ACCESS_PROMPT":"1","AISS_DEBUG_PREMIUM_OVERRIDE":"premium","AISS_FORCE_LAUNCH_AD_MODE":"0"}' "$CONSOLE_AUTORUN")

  log "console: terminating any running $APP_BUNDLE_ID"
  xcrun devicectl device process terminate --device "$DEVICE_ID" \
    --bundle-identifier "$APP_BUNDLE_ID" >"$dir/terminate.log" 2>&1 || true

  log "console: launching $APP_BUNDLE_ID with TAPTION_TEST_CONSOLE_AUTORUN=$CONSOLE_AUTORUN"
  if ! xcrun devicectl device process launch --device "$DEVICE_ID" \
      --environment-variables "$env_json" "$APP_BUNDLE_ID" >"$dir/launch.log" 2>&1; then
    log "console: launch FAILED (see $dir/launch.log)"
    return 1
  fi

  # Wait for the autorun to quiesce: poll the run-store index and stop once the
  # run count stops growing for CONSOLE_QUIESCE consecutive polls. Honest by
  # construction — a run store that never grows yields an empty lane summary,
  # never a false pass.
  local waited=0 last=-1 stable=0 count
  while (( waited < CONSOLE_TIMEOUT )); do
    sleep "$CONSOLE_POLL_SECS"
    waited=$((waited + CONSOLE_POLL_SECS))
    count=$(BUNDLE_ID="$APP_BUNDLE_ID" "$ROOT_DIR/Scripts/pull_taption_tests_runs.sh" --list \
              >"$dir/index-poll.log" 2>&1; grep -c '"run_id"' "$ROOT_DIR/Reports/TaptionTests/index.jsonl" 2>/dev/null || echo 0)
    log "console: waited=${waited}s runs=${count}"
    if [[ "$count" == "$last" && "$count" -gt 0 ]]; then
      stable=$((stable + 1))
      (( stable >= CONSOLE_QUIESCE )) && break
    else
      stable=0
    fi
    last="$count"
  done

  log "console: pulling run store"
  BUNDLE_ID="$APP_BUNDLE_ID" "$ROOT_DIR/Scripts/pull_taption_tests_runs.sh" --all \
    >"$dir/pull.log" 2>&1 || log "console: pull returned non-zero (see $dir/pull.log)"

  python3 "$ROOT_DIR/Scripts/build_console_lane_summary.py" \
    --reports-dir "$ROOT_DIR/Reports/TaptionTests" \
    --out "$REPORT_ROOT/console-lane-summary.json" >"$dir/summary.log" 2>&1
  cat "$dir/summary.log" | tee -a "$REPORT_ROOT/orchestrator.log"
}

# ---------------------------------------------------------------------------
# LANE A — real-touch XCUITest (finger/drag), full manifest
# ---------------------------------------------------------------------------
real_touch_lane() {
  local dir="$REPORT_ROOT/real-touch"
  mkdir -p "$dir"
  log "real-touch: running full LANE A manifest via xcodebuild test"
  python3 "$ROOT_DIR/Scripts/run_connected_ipad_taption_ui_tests.py" \
    --lane real-touch \
    --device-id "$DEVICE_ID" \
    --report-dir "$dir" >"$dir/run.log" 2>&1
  local status=$?
  if [[ -f "$dir/real-touch-lane-summary.json" ]]; then
    cp "$dir/real-touch-lane-summary.json" "$REPORT_ROOT/real-touch-lane-summary.json"
  else
    log "real-touch: no lane summary produced (exit=$status, see $dir/run.log)"
  fi
  return $status
}

uninstall_runner() {
  [[ "$KEEP_RUNNER" == "1" ]] && { log "runner: KEEP_RUNNER=1, leaving $RUNNER_BUNDLE_ID installed"; return 0; }
  log "runner: uninstalling ephemeral xctrunner $RUNNER_BUNDLE_ID (consolidation)"
  xcrun devicectl device uninstall app --device "$DEVICE_ID" "$RUNNER_BUNDLE_ID" \
    >"$REPORT_ROOT/runner-uninstall.log" 2>&1 \
    && log "runner: removed — iPad now shows only Taption Tests" \
    || log "runner: uninstall skipped/failed (maybe not installed) — see runner-uninstall.log"
}

console_status="skipped"
realtouch_status="skipped"
if (( run_console )); then console_lane; console_status=$?; fi
if (( run_realtouch )); then real_touch_lane; realtouch_status=$?; uninstall_runner; fi

log "aggregating unified report"
python3 "$ROOT_DIR/Scripts/aggregate_all_taption_tests.py" \
  --report-root "$REPORT_ROOT" --run-id "$RUN_ID" --require-executed
agg_status=$?

{
  echo "run_id=$RUN_ID"
  echo "report_root=$REPORT_ROOT"
  echo "lanes=$LANES"
  echo "console_status=$console_status"
  echo "realtouch_status=$realtouch_status"
  echo "aggregate_status=$agg_status"
  echo "report=$REPORT_ROOT/ALL_TAPTION_TESTS_REPORT.md"
} | tee "$REPORT_ROOT/status.txt"

exit "$agg_status"
