#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
MODE="${1:-basic}"
CONFIGURATION="${CONFIGURATION:-Debug}"

case "$MODE" in
  basic)
    TEST_PLAN="${TEST_PLAN:-real_device_basic_validation}"
    PROOF_LOG_FILENAME="${PROOF_LOG_FILENAME:-real-device-basic-validation.jsonl}"
    PROOF_TIMEOUT_SECONDS="${PROOF_TIMEOUT_SECONDS:-210}"
    ;;
  full)
    TEST_PLAN="${TEST_PLAN:-real_device_full_validation}"
    PROOF_LOG_FILENAME="${PROOF_LOG_FILENAME:-real-device-full-validation.jsonl}"
    PROOF_TIMEOUT_SECONDS="${PROOF_TIMEOUT_SECONDS:-270}"
    ;;
  -h|--help|help)
    cat <<'USAGE'
Usage:
  DEVICE_ID=<device-id> Scripts/run_real_device_validation.sh basic
  DEVICE_ID=<device-id> Scripts/run_real_device_validation.sh full

Modes:
  basic  Loads a video+SRT pair, checks core playback/editor/timeline UI state,
         captures snapshots, copies logs back to Reports/BetaDeviceTest.
  full   Runs basic validation, then validates subtitle segment edit operations.

Optional env:
  MEDIA_PATH=/path/to/video.mp4
  SUBTITLE_PATH=/path/to/subtitles.srt
  REPORT_DIR=/path/to/report
  SKIP_BUILD=1
USAGE
    exit 0
    ;;
  *)
    echo "Unknown mode: $MODE (expected basic or full)" >&2
    exit 2
    ;;
esac

if [[ "$CONFIGURATION" == "Release" ]]; then
  echo "real-device validation is Debug/Beta-only and must not run with CONFIGURATION=Release." >&2
  exit 2
fi

RUN_ID="${RUN_ID:-$(date -u +%Y%m%dT%H%M%SZ)-real-device-$MODE-validation}"
VISUAL_SNAPSHOTS="${VISUAL_SNAPSHOTS:-1}"
STAGE_PAIRED_SUBTITLE="${STAGE_PAIRED_SUBTITLE:-1}"
ANALYZE_BETA_DEVICE_TEST="${ANALYZE_BETA_DEVICE_TEST:-1}"
ANALYZE_NLE_TIMELINE_LOG="${ANALYZE_NLE_TIMELINE_LOG:-1}"
TERMINATE_AFTER_TEST="${TERMINATE_AFTER_TEST:-1}"

export CONFIGURATION
export TEST_PLAN
export PROOF_LOG_FILENAME
export PROOF_TIMEOUT_SECONDS
export RUN_ID
export VISUAL_SNAPSHOTS
export STAGE_PAIRED_SUBTITLE
export ANALYZE_BETA_DEVICE_TEST
export ANALYZE_NLE_TIMELINE_LOG
export TERMINATE_AFTER_TEST

exec "$ROOT_DIR/Scripts/run_beta_device_test.sh"
