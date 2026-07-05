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
RUN_ID="${RUN_ID:-c124-static-text-surface-pruning-text-visible-$(date -u +%Y%m%dT%H%M%SZ)}"
REPORT_DIR="${REPORT_DIR:-$ROOT_DIR/Reports/BetaDeviceTest/$RUN_ID}"
EXPECTED_APP_VERSION="${EXPECTED_APP_VERSION:-$DEFAULT_EXPECTED_APP_VERSION}"
EXPECTED_APP_BUILD="${EXPECTED_APP_BUILD:-$DEFAULT_EXPECTED_APP_BUILD}"
TEXT_VISIBLE_PLAYBACK_ZOOM_SCALE="${TEXT_VISIBLE_PLAYBACK_ZOOM_SCALE:-100}"
TEXT_VISIBLE_CPU_P95_MAX="${TEXT_VISIBLE_CPU_P95_MAX:-80}"
FORCE_MAGNET_SNAPPING="${FORCE_MAGNET_SNAPPING:-1}"
DENSE_SUBTITLE_COUNT="${DENSE_SUBTITLE_COUNT:-48}"
DENSE_SUBTITLE_MIN_COUNT="${DENSE_SUBTITLE_MIN_COUNT:-36}"
MIN_NLE_BOUNDARY_CROSSINGS="${MIN_NLE_BOUNDARY_CROSSINGS:-6}"
DRY_RUN="${DRY_RUN:-0}"
SKIP_BUILD="${SKIP_BUILD:-0}"

NLE_ANALYZER_ARGS=(
  --require-fresh
  --expected-version "$EXPECTED_APP_VERSION"
  --expected-build "$EXPECTED_APP_BUILD"
  --require-dense-paired-subtitles
  --min-subtitle-count "$DENSE_SUBTITLE_MIN_COUNT"
  --expected-magnetic-snapping "$FORCE_MAGNET_SNAPPING"
  --min-boundary-crossings "$MIN_NLE_BOUNDARY_CROSSINGS"
  --min-playback-samples 1
  --min-render-packet-samples 1
  --min-display-fps 119
  --require-observer-source-bound
  --require-display-observer-decoupled
  --require-codec-route
  --require-frame-drop-evidence
  --max-frame-drop-count 0
  --max-cpu-p95 "$TEXT_VISIBLE_CPU_P95_MAX"
  --require-cache-rebuild-counter-evidence
  --max-playback-cache-rebuild-events 3
  --require-swiftui-publish-counter-evidence
  --max-swiftui-publish-events 0
  --require-c103-visible-range-filtering-evidence
  --max-visible-subtitle-render-node-count 72
  --min-subtitle-render-node-skipped-count 48
  --require-c104-retained-render-packet-evidence
  --require-c105-text-layout-measurement-evidence
  --min-c105-text-measurement-static-block-count 1
  --min-c105-text-measurement-line-count 1
  --min-c105-text-measurement-character-count 1
  --require-c115-text-measurement-cache-evidence
  --min-c115-text-measurement-cache-hit-count 1
  --min-c115-playback-text-measurement-cache-hit-count 1
  --require-c116-retained-static-text-layer-evidence
  --min-c116-retained-static-text-layer-primitive-count 1
  --max-c116-swiftui-static-text-body-count 0
  --min-c116-playback-static-text-raster-layer-cache-hit-count 1
  --max-c116-playback-static-text-raster-layer-cache-miss-count 0
  --max-c116-playback-static-text-raster-layer-rebuild-count 0
  --max-c116-playback-static-text-raster-layer-fallback-render-count 0
  --max-c116-playback-static-text-raster-layer-stability-key-changes 8
  --require-c117-boundary-position-publish-reducer-evidence
  --min-c117-boundary-position-publish-suppressed-count 1
  --max-c117-boundary-position-publish-sent-count 0
  --require-c117-render-clock-surface-evidence
  --require-c117-compositor-attribution-evidence
  --require-c118-high-zoom-render-clock-budget-evidence
  --min-c118-high-zoom-scale 50
  --max-c118-render-clock-publish-rate-hz 45
  --require-c119-static-text-surface-cache-evidence
  --max-c119-static-text-composited-draw-count 24
  --min-c119-static-text-tile-draw-reduction-count 20
  --min-c119-static-text-tile-draw-reduction-ratio 0.5
  --max-c119-playback-static-text-surface-cache-miss-count 0
  --max-c119-playback-static-text-surface-cache-rebuild-count 0
  --max-c119-playback-static-text-surface-cache-fallback-render-count 0
  --max-c119-static-text-surface-stability-key-changes 8
  --require-c120-viewport-overdraw-evidence
  --min-c120-content-to-viewport-width-ratio 20
  --min-c120-full-width-layer-draw-area-ratio 60
  --require-c121-viewport-layer-clipping-evidence
  --min-c121-layer-width-reduction-ratio 0.9
  --min-c121-full-width-draw-area-reduction-ratio 0.9
  --max-c121-full-width-timeline-layer-count-after 0
  --max-c121-viewport-layer-draw-area-ratio 8
  --min-c121-visible-content-coverage-ratio 0.99
  --min-c121-viewport-layer-clipping-active-record-ratio 0.8
  --require-c122-static-canvas-paint-cache-attribution-evidence
  --min-c122-playback-static-canvas-source-fill-primitive-count 60
  --max-c122-playback-static-canvas-painted-fill-primitive-count 24
  --min-c122-static-canvas-fill-paint-reduction-count 60
  --min-c122-static-canvas-fill-paint-reduction-ratio 0.75
  --min-c122-playback-static-canvas-cache-hit-count 1
  --max-c122-playback-static-canvas-cache-miss-count 0
  --max-c122-playback-static-canvas-cache-rebuild-count 0
  --max-c122-playback-static-canvas-cache-fallback-render-count 0
  --max-c122-static-canvas-cache-stability-key-changes 3
  --min-c122-static-canvas-paint-cache-active-record-ratio 0.8
  --require-c123-viewport-static-canvas-surface-pruning-evidence
  --min-c123-playback-static-canvas-resolved-surface-count 16
  --min-c123-playback-static-canvas-drawn-surface-count 1
  --max-c123-playback-static-canvas-drawn-surface-count 4
  --min-c123-static-canvas-pruned-surface-count 14
  --min-c123-static-canvas-surface-pruned-ratio 0.75
  --min-c123-viewport-static-canvas-surface-pruning-active-record-ratio 0.5
  --require-c124-viewport-static-text-surface-pruning-evidence
  --min-c124-playback-static-text-resolved-surface-count 2
  --min-c124-playback-static-text-drawn-surface-count 1
  --max-c124-playback-static-text-drawn-surface-count 2
  --min-c124-static-text-pruned-surface-count 1
  --min-c124-static-text-surface-pruned-ratio 0.25
  --min-c124-viewport-static-text-surface-pruning-active-record-ratio 0.5
  --require-c125-viewport-static-text-source-pruning-evidence
  --min-c125-playback-static-text-baseline-source-block-count 20
  --max-c125-playback-static-text-prepared-source-block-count 24
  --min-c125-static-text-source-block-skipped-count 10
  --min-c125-static-text-source-block-skipped-ratio 0.3
  --min-c125-viewport-static-text-source-pruning-active-record-ratio 0.8
  --require-c132-retained-visible-window-layout-cache-evidence
  --min-c132-retained-visible-window-layout-cache-active-record-ratio 0.8
  --min-c132-playback-retained-visible-window-layout-cache-lookup-count 1
  --min-c132-playback-retained-visible-window-layout-cache-hit-count 1
  --min-c132-playback-retained-visible-window-layout-cache-block-count 1
  --min-c132-playback-retained-visible-window-layout-cache-frame-span 1
  --require-c106-overlay-ownership-evidence
  --require-c107-diagnostics-io-budget-evidence
  --require-c107b-publish-coalescing-evidence
  --max-c107-records-per-second 15
  --max-c107-hot-event-rate 15
  --max-c107b-playhead-widget-rate 15
  --require-playhead-widget-position-source-contract
  --max-c107b-active-subtitle-sync-rate 6
)

COMMAND_ENV=(
  "DEVICE_ID=$DEVICE_ID"
  "RUN_ID=$RUN_ID"
  "TEST_PLAN=nle_playback"
  "MEDIA_PATH=$MEDIA_PATH"
  "REPORT_DIR=$REPORT_DIR"
  "PROOF_LOG_FILENAME=beta-device-test-nle_text_visible_playback.jsonl"
  "STAGE_DENSE_SUBTITLE=1"
  "DENSE_SUBTITLE_COUNT=$DENSE_SUBTITLE_COUNT"
  "FORCE_MAGNET_SNAPPING=$FORCE_MAGNET_SNAPPING"
  "TEXT_VISIBLE_PLAYBACK_ZOOM_SCALE=$TEXT_VISIBLE_PLAYBACK_ZOOM_SCALE"
  "ANALYZE_NLE_TIMELINE_LOG=1"
  "SKIP_BUILD=$SKIP_BUILD"
  "BETA_ANALYZER_ARGS=--min-subtitle-count $DENSE_SUBTITLE_MIN_COUNT"
  "NLE_ANALYZER_ARGS=${NLE_ANALYZER_ARGS[*]}"
)

if [[ "$DRY_RUN" == "1" ]]; then
  printf '%s ' "${COMMAND_ENV[@]}"
  printf '%s\n' "$ROOT_DIR/Scripts/run_beta_device_test.sh"
  exit 0
fi

if [[ -z "$DEVICE_ID" ]]; then
  echo "DEVICE_ID is required unless DRY_RUN=1." >&2
  exit 2
fi

env "${COMMAND_ENV[@]}" "$ROOT_DIR/Scripts/run_beta_device_test.sh"
