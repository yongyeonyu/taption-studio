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
MEDIA_PATH="${MEDIA_PATH:-$ROOT_DIR/Reports/Fixtures/Performance/taption-perf-30m.mp4}"
RUN_ID="${RUN_ID:-nle-retained-engine-playhead-$(date -u +%Y%m%dT%H%M%SZ)}"
REPORT_DIR="${REPORT_DIR:-$ROOT_DIR/Reports/BetaDeviceTest/$RUN_ID}"
RUN_FLAG_OFF_BASELINE="${RUN_FLAG_OFF_BASELINE:-1}"
BASELINE_RUN_ID="${BASELINE_RUN_ID:-${RUN_ID}-flag-off}"
CANDIDATE_RUN_ID="${CANDIDATE_RUN_ID:-${RUN_ID}-flag-on}"
BASELINE_REPORT_DIR="${BASELINE_REPORT_DIR:-$REPORT_DIR/flag-off}"
CANDIDATE_REPORT_DIR="${CANDIDATE_REPORT_DIR:-$REPORT_DIR/flag-on}"
EXPECTED_APP_VERSION="${EXPECTED_APP_VERSION:-$DEFAULT_EXPECTED_APP_VERSION}"
EXPECTED_APP_BUILD="${EXPECTED_APP_BUILD:-$DEFAULT_EXPECTED_APP_BUILD}"
TEXT_VISIBLE_PLAYBACK_ZOOM_SCALE="${TEXT_VISIBLE_PLAYBACK_ZOOM_SCALE:-100}"
DENSE_SUBTITLE_COUNT="${DENSE_SUBTITLE_COUNT:-48}"
DENSE_SUBTITLE_MIN_COUNT="${DENSE_SUBTITLE_MIN_COUNT:-36}"
MIN_NLE_BOUNDARY_CROSSINGS="${MIN_NLE_BOUNDARY_CROSSINGS:-6}"
FORCE_MAGNET_SNAPPING="${FORCE_MAGNET_SNAPPING:-1}"
RETAINED_ENGINE_MIN_DISPLAY_FPS="${RETAINED_ENGINE_MIN_DISPLAY_FPS:-119}"
RETAINED_ENGINE_CPU_P95_MAX="${RETAINED_ENGINE_CPU_P95_MAX:-80}"
# The logged frame interval is an AVPlayer time-observer callback interval,
# not a display frame duration. An explicit caller may still inspect it.
RETAINED_ENGINE_FRAME_TIME_P95_MAX_MS="${RETAINED_ENGINE_FRAME_TIME_P95_MAX_MS:-}"
RETAINED_ENGINE_CPU_BASELINE_TOLERANCE_PERCENT="${RETAINED_ENGINE_CPU_BASELINE_TOLERANCE_PERCENT:-0}"
RETAINED_ENGINE_BASELINE_GATE_PROFILE="${RETAINED_ENGINE_BASELINE_GATE_PROFILE:-legacy-c1xx-v1}"
RETAINED_ENGINE_CANDIDATE_GATE_PROFILE="${RETAINED_ENGINE_CANDIDATE_GATE_PROFILE:-retained-engine-v1}"
AUTOMATION_LOG_COPY_TIMEOUT_SECONDS="${AUTOMATION_LOG_COPY_TIMEOUT_SECONDS:-60}"
AUTOMATION_LOG_COPY_RETRIES="${AUTOMATION_LOG_COPY_RETRIES:-3}"
AUTOMATION_LOG_STABLE_COPY="${AUTOMATION_LOG_STABLE_COPY:-1}"
AUTOMATION_LOG_STABLE_COPY_DELAY_SECONDS="${AUTOMATION_LOG_STABLE_COPY_DELAY_SECONDS:-1}"
DRY_RUN="${DRY_RUN:-0}"
SKIP_BUILD="${SKIP_BUILD:-0}"

NLE_DEVICE_ANALYZER_COMMON_ARGS=(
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
  --require-frame-drop-evidence
  --max-frame-drop-count 0
)

NLE_DEVICE_ANALYZER_BASELINE_ARGS=(
  "${NLE_DEVICE_ANALYZER_COMMON_ARGS[@]}"
)

NLE_DEVICE_ANALYZER_CANDIDATE_ARGS=(
  "${NLE_DEVICE_ANALYZER_COMMON_ARGS[@]}"
  --require-observer-source-bound
  --require-display-observer-decoupled
  --max-cpu-p95 "$RETAINED_ENGINE_CPU_P95_MAX"
)

build_command_env() {
  local run_id="$1"
  local report_dir="$2"
  local render_spine="$3"
  local proof_log_filename="$4"
  local analyzer_args
  if [[ "$render_spine" == "1" ]]; then
    analyzer_args="${NLE_DEVICE_ANALYZER_CANDIDATE_ARGS[*]}"
  else
    analyzer_args="${NLE_DEVICE_ANALYZER_BASELINE_ARGS[*]}"
  fi
  COMMAND_ENV=(
    "DEVICE_ID=$DEVICE_ID"
    "SCHEME=Taption Tests"
    "BUNDLE_ID=com.taption.studio.tests"
    "RUN_ID=$run_id"
    "TEST_PLAN=nle_playback"
    "MEDIA_PATH=$MEDIA_PATH"
    "REPORT_DIR=$report_dir"
    "PROOF_LOG_FILENAME=$proof_log_filename"
    "STAGE_DENSE_SUBTITLE=1"
    "DENSE_SUBTITLE_COUNT=$DENSE_SUBTITLE_COUNT"
    "FORCE_MAGNET_SNAPPING=$FORCE_MAGNET_SNAPPING"
    "TEXT_VISIBLE_PLAYBACK_ZOOM_SCALE=$TEXT_VISIBLE_PLAYBACK_ZOOM_SCALE"
    "AISS_NLE_RENDER_SPINE=$render_spine"
    "ANALYZE_NLE_TIMELINE_LOG=1"
    "AUTOMATION_LOG_COPY_TIMEOUT_SECONDS=$AUTOMATION_LOG_COPY_TIMEOUT_SECONDS"
    "AUTOMATION_LOG_COPY_RETRIES=$AUTOMATION_LOG_COPY_RETRIES"
    "AUTOMATION_LOG_STABLE_COPY=$AUTOMATION_LOG_STABLE_COPY"
    "AUTOMATION_LOG_STABLE_COPY_DELAY_SECONDS=$AUTOMATION_LOG_STABLE_COPY_DELAY_SECONDS"
    "SKIP_BUILD=$SKIP_BUILD"
    "BETA_ANALYZER_ARGS=--min-subtitle-count $DENSE_SUBTITLE_MIN_COUNT"
    "NLE_ANALYZER_ARGS=$analyzer_args"
  )
}

build_perceived_analyzer_args() {
  local report_dir="$1"
  local gate_profile="$2"
  PERCEIVED_ANALYZER_ARGS=(
    --log "$report_dir/automation-current-session.jsonl"
    --gate-profile "$gate_profile"
    --summary "$report_dir/retained-engine-playhead-analysis.json"
  )
  if [[ -n "$RETAINED_ENGINE_FRAME_TIME_P95_MAX_MS" ]]; then
    PERCEIVED_ANALYZER_ARGS+=(--max-frame-time-p95-ms "$RETAINED_ENGINE_FRAME_TIME_P95_MAX_MS")
  fi
}

scope_automation_log_to_proof_session() {
  local report_dir="$1"
  local proof_log_filename="$2"
  python3 - "$report_dir/$proof_log_filename" \
    "$report_dir/automation-latest.jsonl" \
    "$report_dir/automation-current-session.jsonl" <<'PY'
import json
import sys
from pathlib import Path

proof_path, input_path, output_path = map(Path, sys.argv[1:])
proof_records = [json.loads(line) for line in proof_path.open(encoding="utf-8") if line.strip()]
sessions = {record.get("automation_session_id") for record in proof_records}
sessions.discard(None)
sessions.discard("")
if len(sessions) != 1:
    raise SystemExit(f"expected one proof session, found {sorted(sessions)}")
session_id = sessions.pop()
with input_path.open(encoding="utf-8") as source, output_path.open("w", encoding="utf-8") as output:
    for line in source:
        if line.strip() and json.loads(line).get("automation_session_id") == session_id:
            output.write(line)
PY
}

print_probe_command() {
  local run_id="$1"
  local report_dir="$2"
  local render_spine="$3"
  local proof_log_filename="$4"
  local gate_profile="$5"
  build_command_env "$run_id" "$report_dir" "$render_spine" "$proof_log_filename"
  printf '%s ' "${COMMAND_ENV[@]}"
  printf '%s\n' "$ROOT_DIR/Scripts/run_beta_device_test.sh"
  build_perceived_analyzer_args "$report_dir" "$gate_profile"
  printf 'python3 %s/Scripts/analyze_nle_perceived_delay.py ' "$ROOT_DIR"
  printf '%q ' "${PERCEIVED_ANALYZER_ARGS[@]}"
  printf '\n'
}

run_probe() {
  local run_id="$1"
  local report_dir="$2"
  local render_spine="$3"
  local proof_log_filename="$4"
  local gate_profile="$5"
  build_command_env "$run_id" "$report_dir" "$render_spine" "$proof_log_filename"
  env "${COMMAND_ENV[@]}" "$ROOT_DIR/Scripts/run_beta_device_test.sh"
  scope_automation_log_to_proof_session "$report_dir" "$proof_log_filename"
  build_perceived_analyzer_args "$report_dir" "$gate_profile"
  python3 "$ROOT_DIR/Scripts/analyze_nle_perceived_delay.py" "${PERCEIVED_ANALYZER_ARGS[@]}"
}

if [[ "$DRY_RUN" == "1" ]]; then
  if [[ "$RUN_FLAG_OFF_BASELINE" == "1" ]]; then
    print_probe_command \
      "$BASELINE_RUN_ID" \
      "$BASELINE_REPORT_DIR" \
      "0" \
      "beta-device-test-nle-retained-engine-playhead-flag-off.jsonl" \
      "$RETAINED_ENGINE_BASELINE_GATE_PROFILE"
    print_probe_command \
      "$CANDIDATE_RUN_ID" \
      "$CANDIDATE_REPORT_DIR" \
      "1" \
      "beta-device-test-nle-retained-engine-playhead-flag-on.jsonl" \
      "$RETAINED_ENGINE_CANDIDATE_GATE_PROFILE"
    printf 'python3 %s/Scripts/compare_nle_retained_engine_playhead_proof.py ' "$ROOT_DIR"
    printf '%q ' \
      --baseline-device-summary "$BASELINE_REPORT_DIR/nle-device-timeline-analysis.txt" \
      --candidate-device-summary "$CANDIDATE_REPORT_DIR/nle-device-timeline-analysis.txt" \
      --cpu-tolerance-percent "$RETAINED_ENGINE_CPU_BASELINE_TOLERANCE_PERCENT" \
      --summary "$REPORT_DIR/retained-engine-playhead-comparison.json"
    printf '\n'
  else
    print_probe_command \
      "$RUN_ID" \
      "$REPORT_DIR" \
      "1" \
      "beta-device-test-nle-retained-engine-playhead.jsonl" \
      "$RETAINED_ENGINE_CANDIDATE_GATE_PROFILE"
  fi
  exit 0
fi

if [[ -z "$DEVICE_ID" ]]; then
  echo "DEVICE_ID is required unless DRY_RUN=1." >&2
  exit 2
fi

if [[ "$RUN_FLAG_OFF_BASELINE" == "1" ]]; then
  run_probe \
    "$BASELINE_RUN_ID" \
    "$BASELINE_REPORT_DIR" \
    "0" \
    "beta-device-test-nle-retained-engine-playhead-flag-off.jsonl" \
    "$RETAINED_ENGINE_BASELINE_GATE_PROFILE"
  run_probe \
    "$CANDIDATE_RUN_ID" \
    "$CANDIDATE_REPORT_DIR" \
    "1" \
    "beta-device-test-nle-retained-engine-playhead-flag-on.jsonl" \
    "$RETAINED_ENGINE_CANDIDATE_GATE_PROFILE"
  python3 "$ROOT_DIR/Scripts/compare_nle_retained_engine_playhead_proof.py" \
    --baseline-device-summary "$BASELINE_REPORT_DIR/nle-device-timeline-analysis.txt" \
    --candidate-device-summary "$CANDIDATE_REPORT_DIR/nle-device-timeline-analysis.txt" \
    --cpu-tolerance-percent "$RETAINED_ENGINE_CPU_BASELINE_TOLERANCE_PERCENT" \
    --summary "$REPORT_DIR/retained-engine-playhead-comparison.json"
else
  run_probe \
    "$RUN_ID" \
    "$REPORT_DIR" \
    "1" \
    "beta-device-test-nle-retained-engine-playhead.jsonl" \
    "$RETAINED_ENGINE_CANDIDATE_GATE_PROFILE"
fi
