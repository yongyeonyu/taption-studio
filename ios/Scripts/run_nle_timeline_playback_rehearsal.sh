#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
PROJECT_PATH="$ROOT_DIR/taption.xcodeproj"
SCHEME="Taption"
LOG_DIR="$ROOT_DIR/Reports/Logs"
RUN_ID="${TAPTION_NLE_TIMELINE_REHEARSAL_RUN_ID:-nle-timeline-playback-rehearsal}"
RUN_UI_DRIFT="${RUN_UI_DRIFT:-0}"
SUITE_MANIFEST_PATH="${TAPTION_NLE_TIMELINE_REHEARSAL_MANIFEST_PATH:-$LOG_DIR/$RUN_ID-suite-manifest.json}"

# shellcheck disable=SC1091
source "$ROOT_DIR/Scripts/lib/xcode_logging.sh"

mkdir -p "$LOG_DIR"

owner_selectors=(
  "-only-testing:TaptionTests/PlaybackRefreshClockTests"
  "-only-testing:TaptionTests/VideoPlaybackUXControllerTests"
  "-only-testing:TaptionTests/PlaybackPerformanceMonitorTests"
  "-only-testing:TaptionTests/PlayheadVisualStateTests"
  "-only-testing:TaptionTests/TimelinePlaybackRenderClockPublishPolicyTests"
  "-only-testing:TaptionTests/TimelineRenderSurfaceStaticCacheTests"
  "-only-testing:TaptionTests/TimelineViewportLayoutTests"
  "-only-testing:TaptionTests/TimelineViewportStateTests"
  "-only-testing:TaptionTests/TimelineRulerRenderDataCacheTests"
  "-only-testing:TaptionTests/WaveformColumnRenderCacheTests"
  "-only-testing:TaptionTests/WaveformSpeechOverlayMergeCacheTests"
)

ui_drift_selectors=(
  "-only-testing:TaptionUITests/TaptionUITests/testTrackpadDragKeepsMovedFrameAfterRelease"
  "-only-testing:TaptionUITests/PlayheadSnapInteractionUITests/testDragEndArrowToCenteredPlayheadKeepsSnapTouchingTail"
  "-only-testing:TaptionUITests/PlayheadSnapInteractionUITests/testDragEndDiamondToCenteredPlayheadKeepsSnapTouchingTail"
  "-only-testing:TaptionUITests/TaptionUITests/testLandscapeTimelineEditInteractionSmokeKeepsKeyboardForCursorDiamondAndRapidNext"
  "-only-testing:TaptionUITests/TaptionUITests/testTimelineInlineEditPlaybackKeepsLiveTextInputOwnerStableAcrossBoundaries"
)

run_owner_suite() {
  local destination="$1"
  local label="$2"
  run_xcodebuild_quiet "$LOG_DIR/$RUN_ID-$label-owner-suite.log" \
    -project "$PROJECT_PATH" \
    -scheme "$SCHEME" \
    -destination "$destination" \
    -parallel-testing-enabled NO \
    "${owner_selectors[@]}" \
    test
}

run_ui_drift_guard() {
  local destination="$1"
  local label="$2"
  local result_bundle="$LOG_DIR/$RUN_ID-$label-ui-drift.xcresult"
  rm -rf "$result_bundle"
  run_xcodebuild_quiet "$LOG_DIR/$RUN_ID-$label-ui-drift.log" \
    -project "$PROJECT_PATH" \
    -scheme "$SCHEME" \
    -destination "$destination" \
    -parallel-testing-enabled NO \
    -resultBundlePath "$result_bundle" \
    "${ui_drift_selectors[@]}" \
    test
}

run_analyzer_rehearsal() {
  python3 "$ROOT_DIR/Scripts/test_analyze_device_timeline_log.py" \
    >"$LOG_DIR/$RUN_ID-device-analyzer-fixture.log" 2>&1
}

run_generic_build() {
  run_xcodebuild_quiet "$LOG_DIR/$RUN_ID-generic-ios-build.log" \
    -project "$PROJECT_PATH" \
    -scheme "$SCHEME" \
    -destination 'generic/platform=iOS' \
    build
}

destinations=(
  "platform=iOS Simulator,name=iPad Air 11-inch (M4)"
  "platform=iOS Simulator,name=iPad Air 13-inch (M4)"
)
labels=("11inch" "13inch")

write_suite_manifest() {
  local git_sha
  git_sha="$(git -C "$ROOT_DIR/.." rev-parse HEAD)"

  python3 - "$SUITE_MANIFEST_PATH" "$RUN_ID" "$RUN_UI_DRIFT" "$git_sha" \
    --destinations "${destinations[@]}" \
    --labels "${labels[@]}" \
    --owner-selectors "${owner_selectors[@]}" \
    --ui-drift-selectors "${ui_drift_selectors[@]}" <<'PY'
import json
import pathlib
import sys

manifest_path = pathlib.Path(sys.argv[1])
run_id = sys.argv[2]
run_ui_drift = sys.argv[3] == "1"
git_sha = sys.argv[4]
args = sys.argv[5:]

sections = {
    "destinations": [],
    "labels": [],
    "owner_selectors": [],
    "ui_drift_selectors": [],
}
current = None
name_map = {
    "--destinations": "destinations",
    "--labels": "labels",
    "--owner-selectors": "owner_selectors",
    "--ui-drift-selectors": "ui_drift_selectors",
}
for value in args:
    if value in name_map:
        current = name_map[value]
        continue
    if current is not None:
        sections[current].append(value)

manifest = {
    "run_id": run_id,
    "git_sha": git_sha,
    "suite_kind": "focused_owner_suite",
    "is_full_regression": False,
    "run_ui_drift": run_ui_drift,
    "destinations": sections["destinations"],
    "labels": sections["labels"],
    "owner_selectors": sections["owner_selectors"],
    "ui_drift_selectors": sections["ui_drift_selectors"],
    "generic_build": True,
    "device_analyzer_fixture": True,
}
manifest_path.parent.mkdir(parents=True, exist_ok=True)
manifest_path.write_text(json.dumps(manifest, indent=2, sort_keys=True) + "\n", encoding="utf-8")
PY
}

write_suite_manifest

for index in "${!destinations[@]}"; do
  run_owner_suite "${destinations[$index]}" "${labels[$index]}"
done

run_analyzer_rehearsal

if [[ "$RUN_UI_DRIFT" == "1" ]]; then
  for index in "${!destinations[@]}"; do
    run_ui_drift_guard "${destinations[$index]}" "${labels[$index]}"
  done
fi

run_generic_build

echo "NLE timeline playback rehearsal passed"
echo "run_id: $RUN_ID"
echo "ui_drift: $RUN_UI_DRIFT"
echo "logs: $LOG_DIR/$RUN_ID-*"
echo "suite_manifest: $SUITE_MANIFEST_PATH"
