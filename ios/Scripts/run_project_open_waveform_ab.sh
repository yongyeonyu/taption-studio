#!/usr/bin/env bash
#
# Project-open waveform source-reuse device A/B PRODUCTION acceptance runner (PR19 rev18).
#
# Drives exactly 12 app launches from ONE build/install to compare the project-open
# waveform path with AISS_NLE_WAVEFORM_SOURCE_REUSE OFF vs ON, cold and warm, three
# repetitions each (off_cold x3, off_warm x3, on_cold x3, on_warm x3 = 12), then analyzes
# the collected logs. Only the first launch builds/installs; the other 11 skip build.
#
# rev18 — SINGLE PRODUCTION SUCCESS DEFINITION: current-session physical-device acceptance.
# This script is the PRODUCTION entry point ONLY. It:
#   * pins the committed device runner + remote-namespace probe (no env override),
#   * pins the canonical fixture identity (hashes / 1000 cues / durations / fps) as hard
#     literals (no env override),
#   * refuses to start if ANY synthetic-harness or canonical-override env is present, and
#   * runs the shared pipeline in harness_mode=production, so the analyzer demands raw
#     structured devicectl evidence and returns process exit 0 / report pass=true ONLY for
#     a real physical acceptance.
#
# There is NO synthetic / no-USB path in this script. Synthetic pipeline coverage lives in
# the SEPARATE test-only driver `test_project_open_waveform_ab_harness.sh`, which sources
# the same library directly and never invokes this production script. A fake DEVICE_ID plus
# a fake runner therefore cannot be selected here at all.
#
# Plan-only / dry-run mode (PLAN_ONLY=1 or --dry-run) prints the full 12-launch plan as
# JSON and exits WITHOUT building, installing, staging, or launching.

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

PLAN_ONLY="${PLAN_ONLY:-0}"
for arg in "$@"; do
  case "$arg" in
    --dry-run|--plan-only) PLAN_ONLY=1 ;;
    *) echo "Unknown argument: $arg" >&2; exit 2 ;;
  esac
done

REPETITIONS="${REPETITIONS:-3}"
if [[ "$REPETITIONS" -lt 1 ]]; then
  echo "REPETITIONS must be >= 1." >&2
  exit 2
fi

# ---- Refuse any synthetic-harness / identity-override env (rev18) ------------
# The production acceptance is defined solely by a physical run against the committed
# runner/probe and the pinned canonical fixture. Any env that could select a synthetic
# runner/probe, or override the canonical identity pins, is refused BEFORE the script does
# anything — it cannot silently degrade a production acceptance into a no-USB synthetic
# success. Synthetic coverage belongs to test_project_open_waveform_ab_harness.sh.
FORBIDDEN_PRODUCTION_ENV=(
  AB_INTERNAL_TEST_HARNESS
  AB_HARNESS_MODE
  RUN_BETA_DEVICE_TEST_BIN
  REMOTE_NAMESPACE_PROBE_BIN
  AB_RUNNER_BIN
  AB_PROBE_BIN
  AB_INVOCATION_LOG
  AB_ALLOW_DIRTY_SOURCE
  CANONICAL_MEDIA_SHA256
  CANONICAL_SUBTITLE_SHA256
  CANONICAL_DURATION_SECONDS
  CANONICAL_VIDEO_TIMELINE_DURATION_SECONDS
  CANONICAL_VIDEO_TRACK_DURATION_SECONDS
  CANONICAL_CONTAINER_DURATION_SECONDS
  CANONICAL_SUBTITLE_COUNT
  CANONICAL_SOURCE_FPS
)
for forbidden in "${FORBIDDEN_PRODUCTION_ENV[@]}"; do
  if [[ -n "${!forbidden:-}" ]]; then
    echo "Production acceptance refuses the synthetic/override env '$forbidden' (rev18)." >&2
    echo "This is the physical-acceptance entry point; synthetic pipeline coverage lives in" >&2
    echo "test_project_open_waveform_ab_harness.sh. Unset '$forbidden' and rerun." >&2
    exit 2
  fi
done

# ---- Committed device runner + probe (hard-pinned, no override) --------------
AB_HARNESS_MODE="production"
AB_SCRIPT_DIR="$SCRIPT_DIR"
AB_RUNNER_BIN="$SCRIPT_DIR/run_beta_device_test.sh"
AB_PROBE_BIN="$SCRIPT_DIR/probe_remote_cold_namespace.sh"
for committed_bin in "$AB_RUNNER_BIN" "$AB_PROBE_BIN"; do
  if [[ ! -f "$committed_bin" || ! -x "$committed_bin" ]]; then
    echo "Production acceptance requires the committed executable at: $committed_bin (rev18)." >&2
    exit 2
  fi
done

# ---- Canonical fixture identity (hard pins, no override, rev18) --------------
# The immutable canonical fixture identity. These are the acceptance truth; they are NOT
# caller-overridable. The synthetic test driver supplies its OWN synthetic constants for a
# fake fixture. Two DISTINCT durations are kept separate: video-timeline (AVURLAsset.duration,
# the acceptance gate) and container/audio (~0.018s longer, separate evidence). The
# analyzer additionally re-pins all of these as module constants and cross-checks the
# in-app measurements, so this script and the analyzer must agree.
AB_CANONICAL_MEDIA_SHA256="230239ebfb408d04ba1fae3edc15e64818448d9f606937b3742b2ff8ed350dae"
AB_CANONICAL_SUBTITLE_SHA256="24e8386eaa6b9643cb17ff4f5d46378ac7393756e408bbb5d92100a59c30c82d"
AB_CANONICAL_VIDEO_TIMELINE_DURATION_SECONDS="1800.003"
AB_CANONICAL_VIDEO_TRACK_DURATION_SECONDS="1800.002300"
AB_CANONICAL_CONTAINER_DURATION_SECONDS="1800.021333"
AB_CANONICAL_SUBTITLE_COUNT="1000"
AB_CANONICAL_SOURCE_FPS="60000/1001"

export AB_HARNESS_MODE AB_SCRIPT_DIR AB_RUNNER_BIN AB_PROBE_BIN \
  AB_CANONICAL_MEDIA_SHA256 AB_CANONICAL_SUBTITLE_SHA256 \
  AB_CANONICAL_VIDEO_TIMELINE_DURATION_SECONDS AB_CANONICAL_VIDEO_TRACK_DURATION_SECONDS \
  AB_CANONICAL_CONTAINER_DURATION_SECONDS AB_CANONICAL_SUBTITLE_COUNT AB_CANONICAL_SOURCE_FPS

# shellcheck source=lib/project_open_waveform_ab_pipeline.sh
source "$SCRIPT_DIR/lib/project_open_waveform_ab_pipeline.sh"

if [[ "$PLAN_ONLY" == "1" ]]; then
  PLAN_JSON="$(ab_emit_plan)"
  BUILD_COUNT=$(printf '%s' "$PLAN_JSON" | python3 -c 'import sys,json; p=json.load(sys.stdin); print(sum(1 for r in p if r["build"]))')
  LAUNCH_COUNT=$(printf '%s' "$PLAN_JSON" | python3 -c 'import sys,json; print(len(json.load(sys.stdin)))')
  printf '%s\n' "$PLAN_JSON"
  echo "PLAN_ONLY: launches=$LAUNCH_COUNT builds=$BUILD_COUNT repetitions=$REPETITIONS" >&2
  exit 0
fi

ab_run_live
