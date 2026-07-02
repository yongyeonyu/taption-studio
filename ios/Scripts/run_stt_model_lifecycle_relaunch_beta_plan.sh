#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
RUN_ID="${RUN_ID:-$(date -u +%Y%m%dT%H%M%SZ)-stt-model-lifecycle-relaunch}"

export TEST_PLAN="stt_model_lifecycle_relaunch"
export RUN_ID
export USE_CURRENT_IPAD_VIDEO="${USE_CURRENT_IPAD_VIDEO:-1}"
export PROOF_LOG_FILENAME="${PROOF_LOG_FILENAME:-beta-device-test-stt_model_lifecycle_relaunch.jsonl}"
export STAGE_PAIRED_SUBTITLE="${STAGE_PAIRED_SUBTITLE:-0}"
export PROOF_TIMEOUT_SECONDS="${PROOF_TIMEOUT_SECONDS:-180}"
export VISUAL_SNAPSHOTS="${VISUAL_SNAPSHOTS:-0}"

exec "$SCRIPT_DIR/run_beta_device_test.sh"
