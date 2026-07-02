#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
RUN_ID="${RUN_ID:-$(date -u +%Y%m%dT%H%M%SZ)-stt-medium-manifest-gate}"

export TEST_PLAN="stt_installed_small_prewarm"
export RUN_ID
export WHISPER_MODEL_ID="medium_multilingual"
export USE_CURRENT_IPAD_VIDEO="${USE_CURRENT_IPAD_VIDEO:-1}"
export PROOF_LOG_FILENAME="${PROOF_LOG_FILENAME:-beta-device-test-stt_medium_manifest_gate.jsonl}"
export STAGE_PAIRED_SUBTITLE="${STAGE_PAIRED_SUBTITLE:-0}"
export PROOF_TIMEOUT_SECONDS="${PROOF_TIMEOUT_SECONDS:-180}"
export VISUAL_SNAPSHOTS="${VISUAL_SNAPSHOTS:-0}"
export BETA_ANALYZER_ARGS="${BETA_ANALYZER_ARGS:---require-medium-manifest-download-rejection}"

exec "$SCRIPT_DIR/run_beta_device_test.sh"
