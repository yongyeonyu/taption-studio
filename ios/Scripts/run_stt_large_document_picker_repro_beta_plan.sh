#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
RUN_ID="${RUN_ID:-$(date -u +%Y%m%dT%H%M%SZ)-stt-large-document-picker-repro}"

export TEST_PLAN="stt_large_document_picker_repro"
export RUN_ID
export WHISPER_MODEL_ID="${WHISPER_MODEL_ID:-${TAPTION_BETA_DEVICE_TEST_MODEL_ID:-large_multilingual}}"
export PROOF_LOG_FILENAME="${PROOF_LOG_FILENAME:-beta-device-test-stt_large_document_picker_repro.jsonl}"
export STAGE_PAIRED_SUBTITLE="${STAGE_PAIRED_SUBTITLE:-0}"
export SUBTITLE_FILENAME="${SUBTITLE_FILENAME:-}"
export DURATION_SECONDS="${DURATION_SECONDS:-60}"
export PROOF_TIMEOUT_SECONDS="${PROOF_TIMEOUT_SECONDS:-1200}"
export VISUAL_SNAPSHOTS="${VISUAL_SNAPSHOTS:-1}"
export REQUIRED_MEDIA_FILENAME_PREFIX="${REQUIRED_MEDIA_FILENAME_PREFIX:-${DOWNLOADS_MEDIA_FILENAME_PREFIX:-디자인_주행성능_안정성까지}}"

if [[ "${USE_CURRENT_IPAD_VIDEO:-${TAPTION_BETA_DEVICE_TEST_USE_CURRENT_VIDEO:-0}}" != "1" && -z "${MEDIA_PATH:-}" ]]; then
  media_candidate=""
  while IFS= read -r -d '' candidate; do
    media_candidate="$candidate"
    break
  done < <(
    find "$HOME/Downloads" "$HOME/Library/Mobile Documents" \
      -type f \
      -name "${REQUIRED_MEDIA_FILENAME_PREFIX}*" \
      -print0 2>/dev/null
  )
  if [[ -n "$media_candidate" ]]; then
    export MEDIA_PATH="$media_candidate"
  else
    echo "MEDIA_PATH is required and must point to the iPad Downloads STT fixture prefix: $REQUIRED_MEDIA_FILENAME_PREFIX" >&2
    echo "No matching local/iCloud copy was found under \$HOME/Downloads or iCloud Drive." >&2
    exit 2
  fi
fi

DEFAULT_BETA_ANALYZER_ARGS=(
  --require-whisper-menu-prepare-proof
  --expected-whisper-menu-prepare-model-id "$WHISPER_MODEL_ID"
  --required-media-filename-prefix "$REQUIRED_MEDIA_FILENAME_PREFIX"
  --require-whisper-menu-recognition-progress-visible
  --require-whisper-model-version-info
  --require-whisper-runtime-metrics
  --require-whisper-vad-runtime
  --require-whisper-background-lane-priority
  --expected-whisper-background-task-priority utility_heavy_model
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

if [[ "${STT_PLAYBACK_DURING_RECOGNITION:-${TAPTION_BETA_DEVICE_TEST_STT_PLAYBACK_DURING_RECOGNITION:-0}}" == "1" ]]; then
  DEFAULT_BETA_ANALYZER_ARGS+=(--require-whisper-resource-governor-throttle)
fi

if [[ -n "${BETA_ANALYZER_ARGS:-}" ]]; then
  BETA_ANALYZER_ARGS="${DEFAULT_BETA_ANALYZER_ARGS[*]} ${BETA_ANALYZER_ARGS}"
else
  BETA_ANALYZER_ARGS="${DEFAULT_BETA_ANALYZER_ARGS[*]}"
fi
export BETA_ANALYZER_ARGS

exec "$SCRIPT_DIR/run_beta_device_test.sh"
