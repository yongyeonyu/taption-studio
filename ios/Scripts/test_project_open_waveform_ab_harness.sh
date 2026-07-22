#!/usr/bin/env bash
#
# TEST-ONLY synthetic driver for the project-open waveform A/B pipeline (PR19 rev18).
#
# This is NOT a production entry point and MUST NOT be used for any acceptance decision.
# It exists so the shared pipeline library can be exercised end-to-end with NO connected
# device: it injects a fake per-launch runner + fake remote-namespace probe and a synthetic
# fixture identity, then runs the SAME library the production script runs, stamped
# harness_mode=test.
#
# Crucially, this driver sources the shared library DIRECTLY; it never invokes the
# production script `run_project_open_waveform_ab.sh`. The production script has no
# synthetic path at all, so there is no way to inject a fake device/runner into a
# production acceptance. And because harness_mode=test, the analyzer marks the run
# non-production: report pass=false and a nonzero exit — the single production success
# (physical acceptance) is unreachable from here (rev18).
#
# Required env:
#   RUN_BETA_DEVICE_TEST_BIN    fake per-launch device runner (test double)
#   REMOTE_NAMESPACE_PROBE_BIN  fake remote cold-namespace probe (test double)
#   CANONICAL_MEDIA_PATH / CANONICAL_SUBTITLE_PATH   synthetic fixtures
#   CANONICAL_MEDIA_SHA256 / CANONICAL_SUBTITLE_SHA256   synthetic fixture hashes
# Optional synthetic identity constants default to the canonical measurements the fake
# runner emits (durations / cue count / fps), so only the fixture hashes must be supplied.

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

: "${RUN_BETA_DEVICE_TEST_BIN:?RUN_BETA_DEVICE_TEST_BIN (fake runner) is required for the test harness}"
: "${REMOTE_NAMESPACE_PROBE_BIN:?REMOTE_NAMESPACE_PROBE_BIN (fake probe) is required for the test harness}"
: "${CANONICAL_MEDIA_SHA256:?CANONICAL_MEDIA_SHA256 (synthetic fixture hash) is required}"
: "${CANONICAL_SUBTITLE_SHA256:?CANONICAL_SUBTITLE_SHA256 (synthetic fixture hash) is required}"

AB_HARNESS_MODE="test"
AB_SCRIPT_DIR="$SCRIPT_DIR"
AB_RUNNER_BIN="$RUN_BETA_DEVICE_TEST_BIN"
AB_PROBE_BIN="$REMOTE_NAMESPACE_PROBE_BIN"

AB_CANONICAL_MEDIA_SHA256="$CANONICAL_MEDIA_SHA256"
AB_CANONICAL_SUBTITLE_SHA256="$CANONICAL_SUBTITLE_SHA256"
AB_CANONICAL_VIDEO_TIMELINE_DURATION_SECONDS="${CANONICAL_VIDEO_TIMELINE_DURATION_SECONDS:-1800.003}"
AB_CANONICAL_VIDEO_TRACK_DURATION_SECONDS="${CANONICAL_VIDEO_TRACK_DURATION_SECONDS:-1800.002300}"
AB_CANONICAL_CONTAINER_DURATION_SECONDS="${CANONICAL_CONTAINER_DURATION_SECONDS:-1800.021333}"
AB_CANONICAL_SUBTITLE_COUNT="${CANONICAL_SUBTITLE_COUNT:-1000}"
AB_CANONICAL_SOURCE_FPS="${CANONICAL_SOURCE_FPS:-60000/1001}"

export AB_HARNESS_MODE AB_SCRIPT_DIR AB_RUNNER_BIN AB_PROBE_BIN \
  AB_CANONICAL_MEDIA_SHA256 AB_CANONICAL_SUBTITLE_SHA256 \
  AB_CANONICAL_VIDEO_TIMELINE_DURATION_SECONDS AB_CANONICAL_VIDEO_TRACK_DURATION_SECONDS \
  AB_CANONICAL_CONTAINER_DURATION_SECONDS AB_CANONICAL_SUBTITLE_COUNT AB_CANONICAL_SOURCE_FPS

# shellcheck source=lib/project_open_waveform_ab_pipeline.sh
source "$SCRIPT_DIR/lib/project_open_waveform_ab_pipeline.sh"

if [[ "${PLAN_ONLY:-0}" == "1" ]]; then
  ab_emit_plan
  exit 0
fi

ab_run_live
