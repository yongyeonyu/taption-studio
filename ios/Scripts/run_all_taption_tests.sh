#!/usr/bin/env bash
# run_all_taption_tests.sh — ONE command that runs every Taption test lane and
# collects all logs into a single unified report.
#
# Consolidates testing so the operator can run exactly the requested tests and
# pull one log bundle, with no permission stalls and only the "Taption Tests"
# surface left on the iPad afterward.
#
# It drives BOTH lanes and unifies them:
#   LANE B (console)    launch the app with TAPTION_TEST_CONSOLE_AUTORUN=all so
#                       the in-app console runs every BetaDeviceTest plan, then
#                       pull the on-device run store.
#   LANE A (real-touch) run_connected_ipad_taption_ui_tests.py --lane real-touch
#                       (finger/drag XCUITests: playback, cut-boundary, project
#                       open, scrub, keyboard, multitouch, ...).
# then, unless KEEP_RUNNER=1, UNINSTALL the com.taption.studioUITests xctrunner so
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
#   TESTS               comma-separated -only-testing filters to run EXACTLY
#                       (e.g. TaptionUITests/PlaybackMotionUITests); empty = full
#                       manifest. Console subset: set CONSOLE_AUTORUN=<planRawValue>.
#   REQUEST_FROM_APP    1 = pull the in-app selection saved from the Taption Tests
#                       tiles (Documents/TaptionTests/real-touch-requested.json)
#                       and run exactly those. TESTS overrides this.
#   APP_BUNDLE_ID       app hosting the console        (default com.taption.studio.tests)
#   RUNNER_BUNDLE_ID    xctrunner to remove after      (default com.taption.studioUITests)
#   CONSOLE_AUTORUN     autorun selector               (default all)
#   CONSOLE_TIMEOUT     max seconds to wait for autorun (default 1800)
#   CONSOLE_POLL_SECS   poll interval                  (default 20)
#   CONSOLE_EXPECTED_RUNS override expected completed run rows (default:
#                       catalog count for "all", otherwise 1)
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
APP_BUNDLE_ID="${APP_BUNDLE_ID:-com.taption.studio.tests}"
RUNNER_BUNDLE_ID="${RUNNER_BUNDLE_ID:-com.taption.studioUITests}"
CONSOLE_AUTORUN="${CONSOLE_AUTORUN:-all}"
CONSOLE_TIMEOUT="${CONSOLE_TIMEOUT:-1800}"
CONSOLE_POLL_SECS="${CONSOLE_POLL_SECS:-20}"
CONSOLE_EXPECTED_RUNS="${CONSOLE_EXPECTED_RUNS:-}"
KEEP_RUNNER="${KEEP_RUNNER:-0}"
DRY_RUN="${DRY_RUN:-0}"

# DRY_RUN=1 validates the full wiring WITHOUT a device: it checks every
# dependency script/analyzer exists and is runnable, prints the exact devicectl
# / xcodebuild commands it *would* run, exercises the aggregator on a synthetic
# lane summary, and exits 0. This is the pre-device proof that a first real run
# on Dex's iPad will not fail on a typo or a missing file.
if [[ "$DRY_RUN" == "1" ]]; then
  DEVICE_ID="${DEVICE_ID:-DRYRUN-UDID}"
fi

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
# DRY RUN — device-free wiring verification
# ---------------------------------------------------------------------------
if [[ "$DRY_RUN" == "1" ]]; then
  log "DRY_RUN: verifying dependencies and command wiring (no device touched)"
  deps=(
    "$ROOT_DIR/Scripts/pull_taption_tests_runs.sh"
    "$ROOT_DIR/Scripts/run_connected_ipad_taption_ui_tests.py"
    "$ROOT_DIR/Scripts/build_console_lane_summary.py"
    "$ROOT_DIR/Scripts/aggregate_all_taption_tests.py"
  )
  missing=0
  for dep in "${deps[@]}"; do
    if [[ -f "$dep" ]]; then log "DRY_RUN: found $(basename "$dep")"; else log "DRY_RUN: MISSING $dep"; missing=1; fi
  done
  python3 -c "import ast,sys; [ast.parse(open(p).read()) for p in sys.argv[1:]]" \
    "$ROOT_DIR/Scripts/build_console_lane_summary.py" \
    "$ROOT_DIR/Scripts/aggregate_all_taption_tests.py" \
    && log "DRY_RUN: python analyzers parse clean" || { log "DRY_RUN: python parse FAILED"; missing=1; }
  # DEX-200: the preflight must inspect the real-touch fixture contract, not
  # just command wiring, before claiming "ready for a real run".
  bench_fixture="$ROOT_DIR/Taption/Resources/taption_test_sample.mp4"
  if [[ -f "$bench_fixture" ]]; then
    bench_srt="$ROOT_DIR/Taption/Resources/taption_test_sample.srt"
    if [[ -f "$bench_srt" ]]; then
      log "DRY_RUN: LANE A fixture present ($bench_fixture) with paired SRT — owner-pain tests preload it on-device"
    else
      # DEX-203: no bundled SRT ships; this is a VALID video-only contract
      # (playback/scrub/cut-boundary need no subtitles). The app omits the
      # unreachable host SRT under AISS_PRELOAD_BUNDLED_SAMPLE rather than
      # logging missing_fixture_files.
      log "DRY_RUN: LANE A fixture present ($bench_fixture) — VIDEO-ONLY (no bundled SRT; owner-pain tests need none)"
    fi
  else
    log "DRY_RUN: LANE A fixture MISSING ($bench_fixture) — real-touch lane would be BLOCKED, not failed"
    missing=1
  fi
  if [[ -n "${TAPTION_UI_TEST_BENCH_VIDEO:-}" && ! -f "${TAPTION_UI_TEST_BENCH_VIDEO}" ]]; then
    log "DRY_RUN: configured TAPTION_UI_TEST_BENCH_VIDEO unreadable ($TAPTION_UI_TEST_BENCH_VIDEO)"; missing=1
  fi
  log "DRY_RUN: LANE B would launch $APP_BUNDLE_ID with TAPTION_TEST_CONSOLE_AUTORUN=$CONSOLE_AUTORUN"
  dry_run_realtouch_args=(--lane real-touch)
  if [[ -n "${TESTS:-}" ]]; then
    IFS=',' read -r -a dry_run_tests <<<"$TESTS"
    for test_filter in "${dry_run_tests[@]}"; do
      [[ -n "$test_filter" ]] && dry_run_realtouch_args+=(--test-filter "$test_filter")
    done
  fi
  log "DRY_RUN: LANE A would run run_connected_ipad_taption_ui_tests.py ${dry_run_realtouch_args[*]} --device-id $DEVICE_ID"
  [[ "$KEEP_RUNNER" == "1" ]] || log "DRY_RUN: would uninstall $RUNNER_BUNDLE_ID after LANE A"
  # Prove the aggregator end-to-end on a synthetic lane summary.
  printf '{"lane":"dry-run","counts":{"passed":1,"failed":0,"skipped":0,"unknown":0},"per_test":[{"name":"wiring_ok","outcome":"passed"}]}\n' \
    > "$REPORT_ROOT/dryrun-lane-summary.json"
  python3 "$ROOT_DIR/Scripts/aggregate_all_taption_tests.py" --report-root "$REPORT_ROOT" --run-id "$RUN_ID" >/dev/null \
    && log "DRY_RUN: aggregator produced $REPORT_ROOT/ALL_TAPTION_TESTS_REPORT.md" || missing=1
  if [[ "$missing" == "0" ]]; then log "DRY_RUN: OK — wiring verified, ready for a real DEVICE_ID run"; exit 0; fi
  log "DRY_RUN: FAILED — fix the missing pieces above"; exit 2
fi

# ---------------------------------------------------------------------------
# LANE B — in-app console =all autorun + run-store pull
# ---------------------------------------------------------------------------
console_lane() {
  local dir="$REPORT_ROOT/console"
  mkdir -p "$dir"
  local env_json
  local expected_runs baseline_count target_count count waited
  env_json=$(printf '{"TAPTION_TEST_CONSOLE_AUTORUN":"%s","AISS_SUPPRESS_STARTUP_FOLDER_ACCESS_PROMPT":"1","AISS_DEBUG_PREMIUM_OVERRIDE":"premium","AISS_FORCE_LAUNCH_AD_MODE":"0","AISS_PREVIEW_PROXY_MAX_WIDTH":"960","AISS_PREVIEW_PROXY_MAX_HEIGHT":"540"}' "$CONSOLE_AUTORUN")

  if [[ -n "$CONSOLE_EXPECTED_RUNS" ]]; then
    expected_runs="$CONSOLE_EXPECTED_RUNS"
  elif [[ "$CONSOLE_AUTORUN" == "all" ]]; then
    expected_runs=$(python3 - "$ROOT_DIR/Packages/TaptionEditorTestSupport/Sources/TaptionEditorTestSupport/BetaDeviceTestContracts.swift" <<'PY'
import re
import sys
from pathlib import Path

source = Path(sys.argv[1]).read_text(encoding="utf-8")
declaration = source.split("static let consolePlans:", 1)[1]
block = declaration.split("= [", 1)[1].split("\n    ]", 1)[0]
print(len(re.findall(r"(?m)^\s*\.[A-Za-z][A-Za-z0-9_]*,?\s*$", block)))
PY
)
  else
    expected_runs=1
  fi
  if [[ ! "$expected_runs" =~ ^[1-9][0-9]*$ ]]; then
    log "console: invalid expected run count ($expected_runs)"
    return 1
  fi

  BUNDLE_ID="$APP_BUNDLE_ID" "$ROOT_DIR/Scripts/pull_taption_tests_runs.sh" --list \
    >"$dir/index-baseline.log" 2>&1 || true
  baseline_count=$(grep -c '"run_id"' "$ROOT_DIR/Reports/TaptionTests/index.jsonl" 2>/dev/null || true)
  baseline_count="${baseline_count:-0}"
  target_count=$((baseline_count + expected_runs))
  log "console: baseline_runs=$baseline_count expected_new_runs=$expected_runs target_runs=$target_count"

  log "console: launching $APP_BUNDLE_ID with TAPTION_TEST_CONSOLE_AUTORUN=$CONSOLE_AUTORUN (terminating its current instance)"
  if ! xcrun devicectl device process launch --device "$DEVICE_ID" \
      --terminate-existing \
      --environment-variables "$env_json" "$APP_BUNDLE_ID" >"$dir/launch.log" 2>&1; then
    log "console: launch FAILED (see $dir/launch.log)"
    return 1
  fi

  # Wait for every catalog plan to finalize one run-store row. A stable-count
  # heuristic is unsafe because legitimate STT/device plans can take longer
  # than several poll intervals; it previously mistook an in-flight long plan
  # for suite completion.
  waited=0
  count="$baseline_count"
  while (( waited < CONSOLE_TIMEOUT )); do
    sleep "$CONSOLE_POLL_SECS"
    waited=$((waited + CONSOLE_POLL_SECS))
    BUNDLE_ID="$APP_BUNDLE_ID" "$ROOT_DIR/Scripts/pull_taption_tests_runs.sh" --list \
      >"$dir/index-poll.log" 2>&1 || true
    count=$(grep -c '"run_id"' "$ROOT_DIR/Reports/TaptionTests/index.jsonl" 2>/dev/null || true)
    count="${count:-0}"
    log "console: waited=${waited}s runs=${count}/${target_count}"
    (( count >= target_count )) && break
  done
  if (( count < target_count )); then
    log "console: TIMEOUT — completed_new_runs=$((count - baseline_count)) expected_new_runs=$expected_runs"
  fi

  log "console: pulling run store"
  BUNDLE_ID="$APP_BUNDLE_ID" "$ROOT_DIR/Scripts/pull_taption_tests_runs.sh" --all \
    >"$dir/pull.log" 2>&1 || log "console: pull returned non-zero (see $dir/pull.log)"

  python3 "$ROOT_DIR/Scripts/build_console_lane_summary.py" \
    --reports-dir "$ROOT_DIR/Reports/TaptionTests" \
    --index "$ROOT_DIR/Reports/TaptionTests/index.jsonl" \
    --last-run-count "$expected_runs" \
    --out "$REPORT_ROOT/console-lane-summary.json" >"$dir/summary.log" 2>&1
  cat "$dir/summary.log" | tee -a "$REPORT_ROOT/orchestrator.log"
}

# Repo-owned playable fixture the real-touch owner-pain tests preload on-device
# (KPD-219e). Its presence is the Lane A prerequisite — without it those tests
# would fail on a missing fixture, which must be reported as BLOCKED, not as
# product failures (DEX-198/200).
BENCH_FIXTURE="$ROOT_DIR/Taption/Resources/taption_test_sample.mp4"

# Emit a blocked lane summary so the aggregator classifies a missing prerequisite
# as blocked/unknown (never a product failure) and the 12+ minute run is skipped.
write_blocked_real_touch_summary() {
  local reason="$1"
  python3 - "$REPORT_ROOT/real-touch-lane-summary.json" "$reason" <<'PY'
import json, sys
out, reason = sys.argv[1], sys.argv[2]
json.dump({
    "lane": "real-touch",
    "status": "blocked",
    "blocked_reason": reason,
    "counts": {"passed": 0, "failed": 0, "skipped": 0, "unknown": 1},
    "per_test": [{"name": f"real-touch preflight: {reason}", "outcome": "unknown"}],
}, open(out, "w"), indent=2)
PY
}

# ---------------------------------------------------------------------------
# LANE A — real-touch XCUITest (finger/drag), full manifest
# ---------------------------------------------------------------------------
real_touch_lane() {
  local dir="$REPORT_ROOT/real-touch"
  mkdir -p "$dir"
  # Fail-fast preflight: never spend 12+ minutes on an invalid fixture contract.
  if [[ ! -f "$BENCH_FIXTURE" ]]; then
    log "real-touch: BLOCKED — bundled fixture missing at $BENCH_FIXTURE; skipping xcodebuild"
    write_blocked_real_touch_summary "bundled playable fixture missing: $BENCH_FIXTURE"
    return 0
  fi
  if [[ -n "${TAPTION_UI_TEST_BENCH_VIDEO:-}" && ! -f "${TAPTION_UI_TEST_BENCH_VIDEO}" ]]; then
    log "real-touch: BLOCKED — TAPTION_UI_TEST_BENCH_VIDEO set but unreadable: $TAPTION_UI_TEST_BENCH_VIDEO"
    write_blocked_real_touch_summary "configured bench video unreadable: $TAPTION_UI_TEST_BENCH_VIDEO"
    return 0
  fi
  # Precise selection (owner ask: "원하는 테스트를 정확하게"): TESTS is a
  # comma-separated list of -only-testing filters
  # (e.g. TaptionUITests/PlaybackMotionUITests). When set, run EXACTLY those;
  # otherwise run the full LANE A manifest.
  local -a selected_filter_args=()
  # Honor an in-app selection. When REQUEST_FROM_APP=1, pull the request saved
  # by tapping tiles in the Taption Tests app and run exactly those.
  if [[ "${REQUEST_FROM_APP:-0}" == "1" && -z "${TESTS:-}" ]]; then
    local console_bundle="${TAPTION_TESTS_BUNDLE_ID:-com.taption.tests}"
    local req="$dir/real-touch-requested.json"
    if xcrun devicectl device copy from --device "$DEVICE_ID" \
        --domain-type appDataContainer --domain-identifier "$console_bundle" \
        --source "Documents/TaptionTests/real-touch-requested.json" \
        --destination "$req" >"$dir/request-pull.log" 2>&1; then
      # Map requested tile keys (XCUITest class names) -> -only-testing filters.
      while IFS= read -r key; do
        [[ -n "$key" ]] && selected_filter_args+=(--test-filter "TaptionUITests/$key")
      done < <(python3 -c 'import json,sys; print("\n".join(json.load(open(sys.argv[1])).get("requested",[])))' "$req" 2>/dev/null)
    fi
    if (( ${#selected_filter_args[@]} )); then
      log "real-touch: honoring in-app request ($((${#selected_filter_args[@]} / 2)) test(s) selected in Taption Tests)"
    else
      log "real-touch: REQUEST_FROM_APP set but no in-app request found; falling back to full manifest"
    fi
  fi
  if (( ${#selected_filter_args[@]} )); then
    : # already populated from the in-app request
  elif [[ -n "${TESTS:-}" ]]; then
    local IFS=','
    for t in $TESTS; do
      [[ -n "$t" ]] && selected_filter_args+=(--test-filter "$t")
    done
    log "real-touch: fixture preflight OK; running SELECTED tests: $TESTS"
  else
    log "real-touch: fixture preflight OK ($BENCH_FIXTURE); running full LANE A manifest via xcodebuild test"
  fi
  if (( ${#selected_filter_args[@]} )); then
    python3 "$ROOT_DIR/Scripts/run_connected_ipad_taption_ui_tests.py" \
      --lane real-touch \
      "${selected_filter_args[@]}" \
      --device-id "$DEVICE_ID" \
      --report-dir "$dir" >"$dir/run.log" 2>&1
  else
    # macOS still ships Bash 3, where expanding an empty array under `set -u`
    # raises "unbound variable". Omit the optional filters entirely for the
    # full manifest so the real-touch lane actually reaches xcodebuild.
    python3 "$ROOT_DIR/Scripts/run_connected_ipad_taption_ui_tests.py" \
      --lane real-touch \
      --device-id "$DEVICE_ID" \
      --report-dir "$dir" >"$dir/run.log" 2>&1
  fi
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

# KPD-225: push the real-touch lane summary into the Taption Tests app container
# so its console tiles show the latest pass/fail READ IN-APP — the achievable
# half of "결과를 앱을 통해서 확인" (execution stays Mac-driven per Apple).
push_real_touch_results_to_app() {
  local summary="$REPORT_ROOT/real-touch-lane-summary.json"
  [[ -f "$summary" ]] || return 0
  local latest="$REPORT_ROOT/real-touch-latest.json"
  cp "$summary" "$latest"
  # Best-effort push into the console app's Documents/TaptionTests/.
  local console_bundle="${TAPTION_TESTS_BUNDLE_ID:-com.taption.tests}"
  if xcrun devicectl device copy to --device "$DEVICE_ID" \
      --domain-type appDataContainer --domain-identifier "$console_bundle" \
      --source "$latest" --destination "Documents/TaptionTests/real-touch-latest.json" \
      >"$REPORT_ROOT/real-touch-results-push.log" 2>&1; then
    log "real-touch: results pushed to $console_bundle — tiles will show outcomes in-app"
  else
    log "real-touch: results push skipped (see real-touch-results-push.log); summary still at $latest"
  fi
}

console_status="skipped"
realtouch_status="skipped"
if (( run_console )); then console_lane; console_status=$?; fi
if (( run_realtouch )); then real_touch_lane; realtouch_status=$?; push_real_touch_results_to_app; uninstall_runner; fi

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
