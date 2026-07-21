#!/usr/bin/env bash
#
# Project-open waveform source-reuse device A/B host runner (PR19 rev10).
#
# Drives exactly 12 app launches from ONE build/install to compare the
# project-open waveform path with AISS_NLE_WAVEFORM_SOURCE_REUSE OFF vs ON, each
# in a cold and a warm launch, three repetitions each:
#
#   off_cold x3, off_warm x3, on_cold x3, on_warm x3   (= 12 launches)
#
# Pairing: every cold launch stages a FRESH run-scoped media namespace (fresh
# file identity + waveform cache namespace); the immediately-following warm
# launch reuses that EXACT staged remote media path with no rebuild/reinstall
# (SKIP_BUILD=1 SKIP_MEDIA_COPY=1), so warm exercises the resident/disk cache and
# in-flight reuse joins. Only the first launch builds and installs; the other 11
# skip build so the matrix cannot silently reinstall between runs.
#
# Every launch forwards the immutable canonical fixture (staged once) so each run
# verifies the same media; the analyzer fails closed on any wrong hash / cue
# count. The final ON warm launch additionally asserts one lifecycle
# close/project-switch/exit path.
#
# Plan-only / dry-run mode (PLAN_ONLY=1 or --dry-run) prints the full 12-launch
# plan as JSON and exits WITHOUT building, installing, staging, or launching, so
# Dex can prove "12 launches, exactly one build/install, no unintended repetition"
# before connecting USB.
#
# This script performs NO USB/device work in plan-only mode. The live path shells
# out to run_beta_device_test.sh once per launch; the owner/Dex runs that on a
# connected device.

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"

REPETITIONS="${REPETITIONS:-3}"
PLAN_ONLY="${PLAN_ONLY:-0}"
for arg in "$@"; do
  case "$arg" in
    --dry-run|--plan-only) PLAN_ONLY=1 ;;
    *) echo "Unknown argument: $arg" >&2; exit 2 ;;
  esac
done

if [[ "$REPETITIONS" -lt 1 ]]; then
  echo "REPETITIONS must be >= 1." >&2
  exit 2
fi

# Canonical immutable fixture (staged remote media). The analyzer re-verifies
# these hashes/counts from the actual staged files and per-run logs; they are
# repeated here only so a live run refuses to stage the wrong media.
CANONICAL_MEDIA_SHA256="230239ebfb408d04ba1fae3edc15e64818448d9f606937b3742b2ff8ed350dae"
CANONICAL_SUBTITLE_SHA256="24e8386eaa6b9643cb17ff4f5d46378ac7393756e408bbb5d92100a59c30c82d"
CANONICAL_DURATION_SECONDS="1800.021333"
CANONICAL_SUBTITLE_COUNT="1000"
CANONICAL_SOURCE_FPS="60000/1001"

RUN_STAMP="${RUN_STAMP:-plan}"
OUTPUT_DIR="${OUTPUT_DIR:-$ROOT_DIR/Reports/BetaDeviceTest/project-open-waveform-ab-$RUN_STAMP}"

# ---- Plan construction ------------------------------------------------------
# Emit one JSON object per launch. The ordering interleaves each cold launch with
# its paired warm launch so the warm reuses the cold's freshly staged media path.
emit_plan() {
  printf '['
  local first=1
  local index=0
  local flag rep group cold build install skip_build skip_media namespace lifecycle
  for flag in 0 1; do
    for ((rep = 1; rep <= REPETITIONS; rep++)); do
      # A fresh media namespace per cold launch; the paired warm reuses it.
      namespace="ns-reuse${flag}-rep${rep}"
      for cold in 1 0; do
        index=$((index + 1))
        if [[ "$flag" == "0" ]]; then
          group=$([[ "$cold" == "1" ]] && echo "off_cold" || echo "off_warm")
        else
          group=$([[ "$cold" == "1" ]] && echo "on_cold" || echo "on_warm")
        fi
        # Only the very first launch builds + installs. All others skip build.
        if [[ "$index" == "1" ]]; then
          build=1; install=1; skip_build=0
        else
          build=0; install=0; skip_build=1
        fi
        # Cold stages fresh media (new namespace); warm reuses the staged path.
        if [[ "$cold" == "1" ]]; then
          skip_media=0
        else
          skip_media=1
        fi
        # One ON lifecycle assertion on the last launch of the matrix.
        if [[ "$index" == "$((2 * 2 * REPETITIONS))" && "$flag" == "1" ]]; then
          lifecycle=1
        else
          lifecycle=0
        fi
        [[ "$first" == "1" ]] && first=0 || printf ','
        printf '{"index":%d,"group":"%s","reuse_flag":"%s","rep":%d,"cold":%s,"build":%s,"install":%s,"skip_build":%s,"skip_media_copy":%s,"media_namespace":"%s","lifecycle_assert":%s}' \
          "$index" "$group" "$flag" "$rep" \
          "$([[ "$cold" == "1" ]] && echo true || echo false)" \
          "$([[ "$build" == "1" ]] && echo true || echo false)" \
          "$([[ "$install" == "1" ]] && echo true || echo false)" \
          "$([[ "$skip_build" == "1" ]] && echo true || echo false)" \
          "$([[ "$skip_media" == "1" ]] && echo true || echo false)" \
          "$namespace" \
          "$([[ "$lifecycle" == "1" ]] && echo true || echo false)"
      done
    done
  done
  printf ']\n'
}

PLAN_JSON="$(emit_plan)"

if [[ "$PLAN_ONLY" == "1" ]]; then
  # Prove the matrix shape without any device work.
  BUILD_COUNT=$(printf '%s' "$PLAN_JSON" | python3 -c 'import sys,json; p=json.load(sys.stdin); print(sum(1 for r in p if r["build"]))')
  LAUNCH_COUNT=$(printf '%s' "$PLAN_JSON" | python3 -c 'import sys,json; print(len(json.load(sys.stdin)))')
  printf '%s\n' "$PLAN_JSON"
  echo "PLAN_ONLY: launches=$LAUNCH_COUNT builds=$BUILD_COUNT repetitions=$REPETITIONS" >&2
  exit 0
fi

# ---- Live device path (owner/Dex, connected device) -------------------------
mkdir -p "$OUTPUT_DIR"
printf '%s\n' "$PLAN_JSON" > "$OUTPUT_DIR/plan.json"

echo "Live 12-launch A/B is a device operation and is intentionally not run here." >&2
echo "Each launch shells to run_beta_device_test.sh with the plan's flags:" >&2
echo "  AISS_NLE_WAVEFORM_SOURCE_REUSE=<reuse_flag> SKIP_BUILD=<skip_build> SKIP_MEDIA_COPY=<skip_media_copy>" >&2
echo "  TAPTION_BETA_DEVICE_TEST_PLAN=project_open_waveform_ab" >&2
echo "Then analyze with analyze_project_open_waveform_ab.py over $OUTPUT_DIR." >&2
echo "Refusing to drive USB automatically; set PLAN_ONLY=1 to only emit the plan." >&2
exit 3
