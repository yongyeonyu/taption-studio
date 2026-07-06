#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

read_project_setting() {
  local key="$1"
  sed -nE "s/^[[:space:]]*$key = ([^;]+);/\\1/p" "$ROOT_DIR/taption.xcodeproj/project.pbxproj" | head -1
}

DEFAULT_EXPECTED_APP_VERSION="$(read_project_setting MARKETING_VERSION)"
DEFAULT_EXPECTED_APP_BUILD="$(read_project_setting CURRENT_PROJECT_VERSION)"
if [[ -z "$DEFAULT_EXPECTED_APP_VERSION" || -z "$DEFAULT_EXPECTED_APP_BUILD" ]]; then
  echo "unable to read app version from $ROOT_DIR/taption.xcodeproj/project.pbxproj" >&2
  exit 2
fi

DEVICE_ID="${DEVICE_ID:-}"
MEDIA_PATH="${MEDIA_PATH:-/Users/u_mo_c/Downloads/ai_subtitle_studio/.codex_work/bench/subtitle_bench_60s_1080p.mp4}"
RUN_ID="${RUN_ID:-nle-retained-engine-playhead-$(date -u +%Y%m%dT%H%M%SZ)}"
REPORT_DIR="${REPORT_DIR:-$ROOT_DIR/Reports/BetaDeviceTest/$RUN_ID}"
EXPECTED_APP_VERSION="${EXPECTED_APP_VERSION:-$DEFAULT_EXPECTED_APP_VERSION}"
EXPECTED_APP_BUILD="${EXPECTED_APP_BUILD:-$DEFAULT_EXPECTED_APP_BUILD}"
TEXT_VISIBLE_PLAYBACK_ZOOM_SCALE="${TEXT_VISIBLE_PLAYBACK_ZOOM_SCALE:-100}"
DENSE_SUBTITLE_COUNT="${DENSE_SUBTITLE_COUNT:-48}"
DENSE_SUBTITLE_MIN_COUNT="${DENSE_SUBTITLE_MIN_COUNT:-36}"
MIN_NLE_BOUNDARY_CROSSINGS="${MIN_NLE_BOUNDARY_CROSSINGS:-6}"
FORCE_MAGNET_SNAPPING="${FORCE_MAGNET_SNAPPING:-1}"
RETAINED_ENGINE_MIN_DISPLAY_FPS="${RETAINED_ENGINE_MIN_DISPLAY_FPS:-119}"
RETAINED_ENGINE_CPU_P95_MAX="${RETAINED_ENGINE_CPU_P95_MAX:-80}"
RETAINED_ENGINE_FRAME_TIME_P95_MAX_MS="${RETAINED_ENGINE_FRAME_TIME_P95_MAX_MS:-16.7}"
DRY_RUN="${DRY_RUN:-0}"
SKIP_BUILD="${SKIP_BUILD:-0}"

NLE_DEVICE_ANALYZER_ARGS=(
  --require-fresh
  --expected-version "$EXPECTED_APP_VERSION"
  --expected-build "$EXPECTED_APP_BUILD"
  --require-dense-paired-subtitles
  --min-subtitle-count "$DENSE_SUBTITLE_MIN_COUNT"
  --expected-magnetic-snapping "$FORCE_MAGNET_SNAPPING"
  --min-boundary-crossings "$MIN_NLE_BOUNDARY_CROSSINGS"
  --min-playback-samples 1
  --min-render-packet-samples 1
  --min-display-fps "$RETAINED_ENGINE_MIN_DISPLAY_FPS"
  --require-observer-source-bound
  --require-display-observer-decoupled
  --require-frame-drop-evidence
  --max-frame-drop-count 0
  --max-cpu-p95 "$RETAINED_ENGINE_CPU_P95_MAX"
)

PERCEIVED_ANALYZER_ARGS=(
  --log "$REPORT_DIR/automation-latest.jsonl"
  --gate-profile retained-engine-v1
  --max-frame-time-p95-ms "$RETAINED_ENGINE_FRAME_TIME_P95_MAX_MS"
  --summary "$REPORT_DIR/retained-engine-playhead-analysis.json"
)

COMMAND_ENV=(
  "DEVICE_ID=$DEVICE_ID"
  "RUN_ID=$RUN_ID"
  "TEST_PLAN=nle_playback"
  "MEDIA_PATH=$MEDIA_PATH"
  "REPORT_DIR=$REPORT_DIR"
  "PROOF_LOG_FILENAME=beta-device-test-nle-retained-engine-playhead.jsonl"
  "STAGE_DENSE_SUBTITLE=1"
  "DENSE_SUBTITLE_COUNT=$DENSE_SUBTITLE_COUNT"
  "FORCE_MAGNET_SNAPPING=$FORCE_MAGNET_SNAPPING"
  "TEXT_VISIBLE_PLAYBACK_ZOOM_SCALE=$TEXT_VISIBLE_PLAYBACK_ZOOM_SCALE"
  "AISS_NLE_RENDER_SPINE=1"
  "ANALYZE_NLE_TIMELINE_LOG=1"
  "SKIP_BUILD=$SKIP_BUILD"
  "BETA_ANALYZER_ARGS=--min-subtitle-count $DENSE_SUBTITLE_MIN_COUNT"
  "NLE_ANALYZER_ARGS=${NLE_DEVICE_ANALYZER_ARGS[*]}"
)

if [[ "$DRY_RUN" == "1" ]]; then
  printf '%s ' "${COMMAND_ENV[@]}"
  printf '%s\n' "$ROOT_DIR/Scripts/run_beta_device_test.sh"
  printf 'python3 %s/Scripts/analyze_nle_perceived_delay.py ' "$ROOT_DIR"
  printf '%q ' "${PERCEIVED_ANALYZER_ARGS[@]}"
  printf '\n'
  exit 0
fi

if [[ -z "$DEVICE_ID" ]]; then
  echo "DEVICE_ID is required unless DRY_RUN=1." >&2
  exit 2
fi

env "${COMMAND_ENV[@]}" "$ROOT_DIR/Scripts/run_beta_device_test.sh"
python3 "$ROOT_DIR/Scripts/analyze_nle_perceived_delay.py" "${PERCEIVED_ANALYZER_ARGS[@]}"
