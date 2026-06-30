#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
RUN_ID="${RUN_ID:-$(date -u +%Y%m%dT%H%M%SZ)-stt-large-document-picker-repro}"

export TEST_PLAN="stt_large_document_picker_repro"
export RUN_ID
export PROOF_LOG_FILENAME="${PROOF_LOG_FILENAME:-beta-device-test-stt_large_document_picker_repro.jsonl}"
export STAGE_PAIRED_SUBTITLE="${STAGE_PAIRED_SUBTITLE:-0}"
export SUBTITLE_FILENAME="${SUBTITLE_FILENAME:-}"
export DURATION_SECONDS="${DURATION_SECONDS:-60}"
export PROOF_TIMEOUT_SECONDS="${PROOF_TIMEOUT_SECONDS:-1200}"
export VISUAL_SNAPSHOTS="${VISUAL_SNAPSHOTS:-1}"

DEFAULT_BETA_ANALYZER_ARGS=(
  --require-whisper-menu-prepare-proof
  --expected-whisper-menu-prepare-model-id large_multilingual
  --require-whisper-menu-recognition-progress-visible
  --require-whisper-model-version-info
  --require-whisper-progressive-live-snapshot
  --require-whisper-progressive-one-line-clean
  --require-whisper-progressive-live-editable
  --require-stt-large-post-completion-playback
  --max-stt-large-playback-start-latency-ms 250
  --max-stt-large-playback-heartbeat-p95-ms 50
  --max-stt-large-playback-heartbeat-max-ms 120
)

if [[ "${REQUIRE_WHISPER_MODEL_INSTALLED_BEFORE_TEST:-0}" == "1" ]]; then
  DEFAULT_BETA_ANALYZER_ARGS+=(--require-whisper-model-installed-before-test)
fi

if [[ -n "${BETA_ANALYZER_ARGS:-}" ]]; then
  BETA_ANALYZER_ARGS="${DEFAULT_BETA_ANALYZER_ARGS[*]} ${BETA_ANALYZER_ARGS}"
else
  BETA_ANALYZER_ARGS="${DEFAULT_BETA_ANALYZER_ARGS[*]}"
fi
export BETA_ANALYZER_ARGS

exec "$SCRIPT_DIR/run_beta_device_test.sh"
