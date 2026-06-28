#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
RUN_ID="${RUN_ID:-$(date -u +%Y%m%dT%H%M%SZ)-stt-installed-small-prewarm}"

export TEST_PLAN="stt_installed_small_prewarm"
export RUN_ID
export PROOF_LOG_FILENAME="${PROOF_LOG_FILENAME:-beta-device-test-stt_installed_small_prewarm.jsonl}"
export STAGE_PAIRED_SUBTITLE="${STAGE_PAIRED_SUBTITLE:-1}"
export PROOF_TIMEOUT_SECONDS="${PROOF_TIMEOUT_SECONDS:-900}"
export VISUAL_SNAPSHOTS="${VISUAL_SNAPSHOTS:-0}"

DEFAULT_BETA_ANALYZER_ARGS=(
  --require-whisper-menu-prepare-proof
  --expected-whisper-menu-prepare-source prewarm_task
  --require-whisper-menu-prepare-cache-hit
  --expected-whisper-menu-prepare-model-id small_multilingual
  --max-whisper-menu-prepare-wait-sec 0.5
  --require-whisper-menu-recognition-progress-visible
  --require-whisper-menu-prewarm-ui-responsiveness
  --max-whisper-menu-prewarm-heartbeat-p95-ms 50
  --max-whisper-menu-prewarm-heartbeat-max-ms 120
  --require-whisper-progressive-live-snapshot
  --require-whisper-progressive-one-line-clean
  --require-whisper-progressive-live-editable
)

if [[ -n "${BETA_ANALYZER_ARGS:-}" ]]; then
  BETA_ANALYZER_ARGS="${DEFAULT_BETA_ANALYZER_ARGS[*]} ${BETA_ANALYZER_ARGS}"
else
  BETA_ANALYZER_ARGS="${DEFAULT_BETA_ANALYZER_ARGS[*]}"
fi
export BETA_ANALYZER_ARGS

exec "$SCRIPT_DIR/run_beta_device_test.sh"
