#!/usr/bin/env bash
# Physical Apple-recognition lane (owner-confirmed): runs REAL Apple
# SpeechTranscriber recognition through the product entry path on the staged
# proxy (or the current iPad video with USE_CURRENT_IPAD_VIDEO=1 — the 663
# staged-proxy fallback still applies on a fresh install), then gates on
# recognition completion, recognized subtitles, the recognized-subtitles/ SRT
# copy, and `engine=apple` window-accuracy probe records.
# `confidence_sample_count` is reported (>0 proves Apple provides confidence;
# 0 is recorded as fact for the owner — not a failure).
# On a device below iOS 26 / without SpeechAnalyzer / without speech
# permission the plan records an honest `skipped` precondition-unmet terminal.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
RUN_ID="${RUN_ID:-$(date -u +%Y%m%dT%H%M%SZ)-stt-apple-recognition}"

export TEST_PLAN="stt_apple_recognition"
export RUN_ID
export PROOF_LOG_FILENAME="${PROOF_LOG_FILENAME:-beta-device-test-stt_apple_recognition.jsonl}"
export STAGE_PAIRED_SUBTITLE="${STAGE_PAIRED_SUBTITLE:-0}"
# Apple long-form recognition may install language assets first.
export PROOF_TIMEOUT_SECONDS="${PROOF_TIMEOUT_SECONDS:-1200}"
export VISUAL_SNAPSHOTS="${VISUAL_SNAPSHOTS:-1}"

DEFAULT_BETA_ANALYZER_ARGS=(
  --require-apple-recognition
)

if [[ -n "${BETA_ANALYZER_ARGS:-}" ]]; then
  BETA_ANALYZER_ARGS="${DEFAULT_BETA_ANALYZER_ARGS[*]} ${BETA_ANALYZER_ARGS}"
else
  BETA_ANALYZER_ARGS="${DEFAULT_BETA_ANALYZER_ARGS[*]}"
fi
export BETA_ANALYZER_ARGS

exec "$SCRIPT_DIR/run_beta_device_test.sh"
