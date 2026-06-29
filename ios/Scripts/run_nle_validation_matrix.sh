#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
REPO_ROOT="$(cd "$ROOT_DIR/.." && pwd)"
LOG_DIR="$ROOT_DIR/Reports/Logs"
MATRIX_RUN_ID="${MATRIX_RUN_ID:-nle-validation-matrix-$(date -u +%Y%m%dT%H%M%SZ)}"
REPORT_ROOT="${REPORT_ROOT:-$ROOT_DIR/Reports/NLEValidationMatrix/$MATRIX_RUN_ID}"
MANIFEST_PATH="${MANIFEST_PATH:-$REPORT_ROOT/manifest.json}"
MEDIA_PATH="${MEDIA_PATH:-/tmp/taption-heydealer-first180s.mp4}"
AV1_MEDIA_PATH="${AV1_MEDIA_PATH:-}"
RUN_NON_DEVICE_REHEARSAL="${RUN_NON_DEVICE_REHEARSAL:-0}"
RUN_DEVICE_VALIDATION="${RUN_DEVICE_VALIDATION:-0}"
RUN_AV1_DEVICE_VALIDATION="${RUN_AV1_DEVICE_VALIDATION:-0}"
DRY_RUN="${DRY_RUN:-0}"
DENSE_SUBTITLE_COUNT="${DENSE_SUBTITLE_COUNT:-48}"
DENSE_SUBTITLE_MIN_COUNT="${DENSE_SUBTITLE_MIN_COUNT:-36}"
MIN_NLE_BOUNDARY_CROSSINGS="${MIN_NLE_BOUNDARY_CROSSINGS:-6}"
RUN_DEVICE_PLANS="${RUN_DEVICE_PLANS:-}"
MIN_ACTIVE_SUBTITLE_PROJECTION_REUSE_COUNT="${MIN_ACTIVE_SUBTITLE_PROJECTION_REUSE_COUNT:-100}"
DENSE_PLAYBACK_ACTIVE_SUBTITLE_SYNCS_PER_BOUNDARY_MAX="${DENSE_PLAYBACK_ACTIVE_SUBTITLE_SYNCS_PER_BOUNDARY_MAX:-2.0}"
MIN_C127_ACTIVE_SUBTITLE_SYNC_DIAGNOSTIC_COMPACT_PAYLOAD_COUNT="${MIN_C127_ACTIVE_SUBTITLE_SYNC_DIAGNOSTIC_COMPACT_PAYLOAD_COUNT:-1}"
MIN_C128_PLAYBACK_BOUNDARY_SNAPSHOT_HIT_COUNT="${MIN_C128_PLAYBACK_BOUNDARY_SNAPSHOT_HIT_COUNT:-1}"
MIN_C128_PLAYBACK_BOUNDARY_SNAPSHOT_HIT_RATIO="${MIN_C128_PLAYBACK_BOUNDARY_SNAPSHOT_HIT_RATIO:-0.95}"
MIN_C128_PLAYBACK_BOUNDARY_SNAPSHOT_STEADY_REUSE_COUNT="${MIN_C128_PLAYBACK_BOUNDARY_SNAPSHOT_STEADY_REUSE_COUNT:-100}"
MIN_C128_PLAYBACK_BOUNDARY_SNAPSHOT_FAST_PATH_RATIO="${MIN_C128_PLAYBACK_BOUNDARY_SNAPSHOT_FAST_PATH_RATIO:-0.90}"
MAX_C128_PLAYBACK_BOUNDARY_SNAPSHOT_MISS_COUNT="${MAX_C128_PLAYBACK_BOUNDARY_SNAPSHOT_MISS_COUNT:-5}"
MIN_C128_PLAYBACK_BOUNDARY_SNAPSHOT_BOUNDARY_COUNT="${MIN_C128_PLAYBACK_BOUNDARY_SNAPSHOT_BOUNDARY_COUNT:-$MIN_NLE_BOUNDARY_CROSSINGS}"
MAX_C128_PLAYBACK_BOUNDARY_SNAPSHOT_LOOKUP_MS="${MAX_C128_PLAYBACK_BOUNDARY_SNAPSHOT_LOOKUP_MS:-8}"
BOUNDARY_STRESS_TICK_SKIP_BURST_MAX="${BOUNDARY_STRESS_TICK_SKIP_BURST_MAX:-90}"
BOUNDARY_STRESS_PLAYBACK_POSITION_PUBLISH_MAX="${BOUNDARY_STRESS_PLAYBACK_POSITION_PUBLISH_MAX:-32}"
BOUNDARY_STRESS_CPU_P95_MAX="${BOUNDARY_STRESS_CPU_P95_MAX:-80}"
C103_ANALYZER_REQUIREMENT="--require-c103-visible-range-filtering-evidence"
C104_ANALYZER_REQUIREMENT="--require-c104-retained-render-packet-evidence"
C105_ANALYZER_REQUIREMENT="--require-c105-text-layout-measurement-evidence"
C106_ANALYZER_REQUIREMENT="--require-c106-overlay-ownership-evidence"
C107_ANALYZER_REQUIREMENT="--require-c107-diagnostics-io-budget-evidence"
C107B_ANALYZER_REQUIREMENT="--require-c107b-publish-coalescing-evidence --max-c107-records-per-second 15 --max-c107-hot-event-rate 15 --max-c107b-playhead-widget-rate 15 --max-c107b-active-subtitle-sync-rate 6"
C108_ANALYZER_REQUIREMENT="--require-c108-boundary-transaction-evidence --c108-boundary-window-ms 1000 --min-c108-boundary-correlation-ratio 0.6 --max-c108-boundary-swiftui-publish-events 0"
C109_ANALYZER_REQUIREMENT="--require-c109-boundary-reducer-evidence --max-c109-boundary-playback-position-publish-count 32 --max-c109-boundary-tick-skip-burst 40"
C110_ANALYZER_REQUIREMENT="--require-c110-localized-boundary-visual-transaction-evidence --min-c110-boundary-localized-transaction-ratio 0.6 --max-c110-boundary-whole-surface-invalidation-count 0 --max-c110-boundary-localized-cell-update-count 2"
C111_ANALYZER_REQUIREMENT="--require-c111-root-active-subtitle-suppression-evidence --min-c111-boundary-near-visual-transaction-ratio 0.6 --max-c111-boundary-root-active-subtitle-publish-count 0 --max-c111-localized-playback-bus-event-count 1 --max-c111-snap-tick-budget-ms 8"
C112_ANALYZER_REQUIREMENT="--require-c112-boundary-cpu-owner-selection-evidence --min-c112-boundary-owner-selection-ratio 0.6 --max-c112-boundary-tick-skip-burst 40 --max-c112-boundary-overlay-fanout-count 2"
C113_ANALYZER_REQUIREMENT="--require-c113-visible-density-primitive-pressure-evidence --min-c113-boundary-primitive-pressure-ratio 0.6 --max-c113-boundary-primitive-pressure-violation-count 0"
C114_ANALYZER_REQUIREMENT="--require-c114-dense-subtitle-track-primitive-reducer-evidence --min-c114-boundary-primitive-reducer-ratio 0.6 --max-c114-boundary-primitive-reducer-violation-count 0"
C117_ANALYZER_REQUIREMENT="--require-c117-boundary-position-publish-reducer-evidence --min-c117-boundary-position-publish-suppressed-count 1 --max-c117-boundary-position-publish-sent-count 0 --require-c117-render-clock-surface-evidence --require-c117-compositor-attribution-evidence"
C120_ANALYZER_REQUIREMENT="--require-c120-viewport-overdraw-evidence"
C121_ANALYZER_REQUIREMENT="--require-c121-viewport-layer-clipping-evidence"
C122_ANALYZER_REQUIREMENT="--require-c122-static-canvas-paint-cache-attribution-evidence"
C123_ANALYZER_REQUIREMENT="--require-c123-viewport-static-canvas-surface-pruning-evidence"
C124_ANALYZER_REQUIREMENT="--require-c124-viewport-static-text-surface-pruning-evidence"
C125_ANALYZER_REQUIREMENT="--require-c125-viewport-static-text-source-pruning-evidence"
C128_ANALYZER_REQUIREMENT="--require-c128-playback-boundary-snapshot-evidence --min-c128-playback-boundary-snapshot-hit-count $MIN_C128_PLAYBACK_BOUNDARY_SNAPSHOT_HIT_COUNT --min-c128-playback-boundary-snapshot-hit-ratio $MIN_C128_PLAYBACK_BOUNDARY_SNAPSHOT_HIT_RATIO --min-c128-playback-boundary-snapshot-steady-reuse-count $MIN_C128_PLAYBACK_BOUNDARY_SNAPSHOT_STEADY_REUSE_COUNT --min-c128-playback-boundary-snapshot-fast-path-ratio $MIN_C128_PLAYBACK_BOUNDARY_SNAPSHOT_FAST_PATH_RATIO --max-c128-playback-boundary-snapshot-miss-count $MAX_C128_PLAYBACK_BOUNDARY_SNAPSHOT_MISS_COUNT --min-c128-playback-boundary-snapshot-boundary-count $MIN_C128_PLAYBACK_BOUNDARY_SNAPSHOT_BOUNDARY_COUNT --max-c128-playback-boundary-snapshot-lookup-ms $MAX_C128_PLAYBACK_BOUNDARY_SNAPSHOT_LOOKUP_MS"
C129_ANALYZER_REQUIREMENT="--require-c129-playback-deferral-evidence"
BOUNDARY_STRESS_ANALYZER_REQUIREMENT="--require-boundary-stress-gate --max-boundary-stress-tick-skip-burst $BOUNDARY_STRESS_TICK_SKIP_BURST_MAX --max-boundary-stress-playback-position-publish-count $BOUNDARY_STRESS_PLAYBACK_POSITION_PUBLISH_MAX --max-boundary-stress-cpu-p95 $BOUNDARY_STRESS_CPU_P95_MAX"
EXPECTED_APP_VERSION="${EXPECTED_APP_VERSION:-01.00.45}"
EXPECTED_APP_BUILD="${EXPECTED_APP_BUILD:-101}"

mkdir -p "$REPORT_ROOT" "$LOG_DIR"

commands_json="$REPORT_ROOT/commands.jsonl"
: >"$commands_json"

record_command() {
  local name="$1"
  local required="$2"
  local status="$3"
  local exit_code="$4"
  local command_text="$5"
  python3 - "$commands_json" "$name" "$required" "$status" "$exit_code" "$command_text" <<'PY'
import json
import sys
from pathlib import Path

path = Path(sys.argv[1])
record = {
    "name": sys.argv[2],
    "required": sys.argv[3] == "1",
    "status": sys.argv[4],
    "exit_code": None if sys.argv[5] == "" else int(sys.argv[5]),
    "command": sys.argv[6],
}
with path.open("a", encoding="utf-8") as handle:
    handle.write(json.dumps(record, sort_keys=True) + "\n")
PY
}

device_plan_requested() {
  local plan="$1"
  if [[ -z "$RUN_DEVICE_PLANS" ]]; then
    return 0
  fi
  local requested
  IFS=',' read -r -a requested <<<"$RUN_DEVICE_PLANS"
  for item in "${requested[@]}"; do
    item="${item// /}"
    if [[ "$item" == "all" || "$item" == "$plan" ]]; then
      return 0
    fi
  done
  return 1
}

run_step() {
  local name="$1"
  local required="$2"
  local log_path="$3"
  shift 3
  local command_text="$*"
  if [[ "$DRY_RUN" == "1" ]]; then
    record_command "$name" "$required" "dry_run" "" "$command_text"
    return 0
  fi
  set +e
  "$@" >"$log_path" 2>&1
  local exit_code=$?
  set -e
  if [[ "$exit_code" == "0" ]]; then
    record_command "$name" "$required" "passed" "$exit_code" "$command_text"
    return 0
  fi
  record_command "$name" "$required" "failed" "$exit_code" "$command_text"
  if [[ "$required" == "1" ]]; then
    echo "required validation step failed: $name (log: $log_path)" >&2
    return "$exit_code"
  fi
  return 0
}

run_beta_plan() {
  local plan="$1"
  local media_path="$2"
  local required="$3"
  local extra_name="$4"
  local force_magnet_snapping="${5:-}"
  local run_id="$MATRIX_RUN_ID-$plan$extra_name"
  local log_path="$REPORT_ROOT/$plan$extra_name.log"
  local proof_log_filename="beta-device-test-$plan$extra_name.jsonl"
  local command=(
    "$ROOT_DIR/Scripts/run_beta_device_test.sh"
  )
  local env_prefix=(
    "RUN_ID=$run_id"
    "TEST_PLAN=$plan"
    "MEDIA_PATH=$media_path"
    "PROOF_LOG_FILENAME=$proof_log_filename"
    "REPORT_DIR=$ROOT_DIR/Reports/BetaDeviceTest/$run_id"
    "SKIP_BUILD=${SKIP_BUILD_NEXT:-0}"
  )
  if [[ "$plan" == "nle_playback" ]]; then
    local expected_magnetic_snapping_args=()
    if [[ -n "$force_magnet_snapping" ]]; then
      expected_magnetic_snapping_args=(
        "--expected-magnetic-snapping"
        "$force_magnet_snapping"
      )
      env_prefix+=(
        "FORCE_MAGNET_SNAPPING=$force_magnet_snapping"
      )
    fi
    env_prefix+=(
      "STAGE_DENSE_SUBTITLE=1"
      "DENSE_SUBTITLE_COUNT=$DENSE_SUBTITLE_COUNT"
      "BETA_ANALYZER_ARGS=--min-subtitle-count $DENSE_SUBTITLE_MIN_COUNT"
      "ANALYZE_NLE_TIMELINE_LOG=1"
      "NLE_ANALYZER_ARGS=--require-fresh --expected-version $EXPECTED_APP_VERSION --expected-build $EXPECTED_APP_BUILD --require-dense-paired-subtitles --min-subtitle-count $DENSE_SUBTITLE_MIN_COUNT --min-boundary-crossings $MIN_NLE_BOUNDARY_CROSSINGS ${expected_magnetic_snapping_args[*]} --min-playback-samples 1 --min-render-packet-samples 1 --min-active-subtitle-projection-reuse-count $MIN_ACTIVE_SUBTITLE_PROJECTION_REUSE_COUNT --max-dense-playback-active-subtitle-syncs-per-boundary $DENSE_PLAYBACK_ACTIVE_SUBTITLE_SYNCS_PER_BOUNDARY_MAX --require-c127-active-subtitle-sync-diagnostic-coalescing-evidence --min-c127-active-subtitle-sync-diagnostic-compact-payload-count $MIN_C127_ACTIVE_SUBTITLE_SYNC_DIAGNOSTIC_COMPACT_PAYLOAD_COUNT $C128_ANALYZER_REQUIREMENT $C129_ANALYZER_REQUIREMENT --min-display-fps 119 --require-observer-source-bound --require-display-observer-decoupled --require-codec-route --require-frame-drop-evidence --max-frame-drop-count 0 --require-cache-rebuild-counter-evidence --max-cache-rebuild-events 1 --max-playback-cache-rebuild-events 0 --require-swiftui-publish-counter-evidence --max-swiftui-publish-events 0 $C103_ANALYZER_REQUIREMENT $C104_ANALYZER_REQUIREMENT $C105_ANALYZER_REQUIREMENT $C106_ANALYZER_REQUIREMENT $C107_ANALYZER_REQUIREMENT $C107B_ANALYZER_REQUIREMENT $C108_ANALYZER_REQUIREMENT $C109_ANALYZER_REQUIREMENT $C110_ANALYZER_REQUIREMENT $C111_ANALYZER_REQUIREMENT $C112_ANALYZER_REQUIREMENT $C113_ANALYZER_REQUIREMENT $C114_ANALYZER_REQUIREMENT $C117_ANALYZER_REQUIREMENT $C120_ANALYZER_REQUIREMENT $C121_ANALYZER_REQUIREMENT $C122_ANALYZER_REQUIREMENT $C123_ANALYZER_REQUIREMENT $C124_ANALYZER_REQUIREMENT $C125_ANALYZER_REQUIREMENT $BOUNDARY_STRESS_ANALYZER_REQUIREMENT"
    )
  fi
  if [[ "$plan" == "speech_recognition" || "$plan" == "stt_menu_actions" ]]; then
    env_prefix+=(
      "STAGE_PAIRED_SUBTITLE=1"
    )
  fi
  if [[ "$DRY_RUN" == "1" ]]; then
    record_command "device:$plan$extra_name" "$required" "dry_run" "" "${env_prefix[*]} ${command[*]}"
    return 0
  fi
  set +e
  env "${env_prefix[@]}" "${command[@]}" >"$log_path" 2>&1
  local exit_code=$?
  set -e
  if [[ "$exit_code" == "0" ]]; then
    SKIP_BUILD_NEXT=1
    record_command "device:$plan$extra_name" "$required" "passed" "$exit_code" "${env_prefix[*]} ${command[*]}"
    return 0
  fi
  record_command "device:$plan$extra_name" "$required" "failed" "$exit_code" "${env_prefix[*]} ${command[*]}"
  if [[ "$required" == "1" ]]; then
    echo "required beta-device validation step failed: $plan$extra_name (log: $log_path)" >&2
    return "$exit_code"
  fi
}

run_step \
  "coverage:audit_nle_validation_matrix" \
  "1" \
  "$REPORT_ROOT/coverage-audit.log" \
  python3 "$ROOT_DIR/Scripts/audit_nle_validation_matrix.py" --repo-root "$REPO_ROOT" --require-covered

if [[ "$RUN_NON_DEVICE_REHEARSAL" == "1" ]]; then
  run_step \
    "non_device:goal_rehearsal" \
    "1" \
    "$REPORT_ROOT/non-device-rehearsal.log" \
    env TAPTION_NLE_FULL_NON_DEVICE_RUN_ID="$MATRIX_RUN_ID-non-device" RUN_UI_DRIFT=1 \
      "$ROOT_DIR/Scripts/run_nle_goal_protocol_non_device_rehearsal.sh"
else
  record_command "non_device:goal_rehearsal" "0" "skipped" "" "RUN_NON_DEVICE_REHEARSAL=1 $ROOT_DIR/Scripts/run_nle_goal_protocol_non_device_rehearsal.sh"
fi

SKIP_BUILD_NEXT=0
if [[ "$RUN_DEVICE_VALIDATION" == "1" ]]; then
  if [[ -z "${DEVICE_ID:-}" ]]; then
    echo "DEVICE_ID is required when RUN_DEVICE_VALIDATION=1" >&2
    exit 2
  fi
  for plan in basic_features editor_workflow speech_recognition stt_menu_actions; do
    if device_plan_requested "$plan"; then
      run_beta_plan "$plan" "$MEDIA_PATH" "1" ""
    else
      record_command "device:$plan" "0" "skipped" "" "RUN_DEVICE_VALIDATION=1 RUN_DEVICE_PLANS=$RUN_DEVICE_PLANS TEST_PLAN=$plan $ROOT_DIR/Scripts/run_beta_device_test.sh"
    fi
  done
  if device_plan_requested "nle_playback"; then
    run_beta_plan "nle_playback" "$MEDIA_PATH" "1" "_snap_on" "1"
    run_beta_plan "nle_playback" "$MEDIA_PATH" "1" "_snap_off" "0"
  else
    record_command "device:nle_playback_snap_on" "0" "skipped" "" "RUN_DEVICE_VALIDATION=1 RUN_DEVICE_PLANS=$RUN_DEVICE_PLANS TEST_PLAN=nle_playback FORCE_MAGNET_SNAPPING=1 STAGE_DENSE_SUBTITLE=1 DENSE_SUBTITLE_COUNT=$DENSE_SUBTITLE_COUNT BETA_ANALYZER_ARGS=--min-subtitle-count $DENSE_SUBTITLE_MIN_COUNT NLE_ANALYZER_ARGS=--require-dense-paired-subtitles --min-subtitle-count $DENSE_SUBTITLE_MIN_COUNT --expected-magnetic-snapping 1 --min-boundary-crossings $MIN_NLE_BOUNDARY_CROSSINGS --min-active-subtitle-projection-reuse-count $MIN_ACTIVE_SUBTITLE_PROJECTION_REUSE_COUNT --max-dense-playback-active-subtitle-syncs-per-boundary $DENSE_PLAYBACK_ACTIVE_SUBTITLE_SYNCS_PER_BOUNDARY_MAX --require-c127-active-subtitle-sync-diagnostic-coalescing-evidence --min-c127-active-subtitle-sync-diagnostic-compact-payload-count $MIN_C127_ACTIVE_SUBTITLE_SYNC_DIAGNOSTIC_COMPACT_PAYLOAD_COUNT $C128_ANALYZER_REQUIREMENT $C129_ANALYZER_REQUIREMENT $C103_ANALYZER_REQUIREMENT $C104_ANALYZER_REQUIREMENT $C105_ANALYZER_REQUIREMENT $C106_ANALYZER_REQUIREMENT $C107_ANALYZER_REQUIREMENT $C107B_ANALYZER_REQUIREMENT $C108_ANALYZER_REQUIREMENT $C109_ANALYZER_REQUIREMENT $C110_ANALYZER_REQUIREMENT $C111_ANALYZER_REQUIREMENT $C112_ANALYZER_REQUIREMENT $C113_ANALYZER_REQUIREMENT $C114_ANALYZER_REQUIREMENT $C117_ANALYZER_REQUIREMENT $C120_ANALYZER_REQUIREMENT $C121_ANALYZER_REQUIREMENT $C122_ANALYZER_REQUIREMENT $C123_ANALYZER_REQUIREMENT $C124_ANALYZER_REQUIREMENT $C125_ANALYZER_REQUIREMENT $BOUNDARY_STRESS_ANALYZER_REQUIREMENT $ROOT_DIR/Scripts/run_beta_device_test.sh"
    record_command "device:nle_playback_snap_off" "0" "skipped" "" "RUN_DEVICE_VALIDATION=1 RUN_DEVICE_PLANS=$RUN_DEVICE_PLANS TEST_PLAN=nle_playback FORCE_MAGNET_SNAPPING=0 STAGE_DENSE_SUBTITLE=1 DENSE_SUBTITLE_COUNT=$DENSE_SUBTITLE_COUNT BETA_ANALYZER_ARGS=--min-subtitle-count $DENSE_SUBTITLE_MIN_COUNT NLE_ANALYZER_ARGS=--require-dense-paired-subtitles --min-subtitle-count $DENSE_SUBTITLE_MIN_COUNT --expected-magnetic-snapping 0 --min-boundary-crossings $MIN_NLE_BOUNDARY_CROSSINGS --min-active-subtitle-projection-reuse-count $MIN_ACTIVE_SUBTITLE_PROJECTION_REUSE_COUNT --max-dense-playback-active-subtitle-syncs-per-boundary $DENSE_PLAYBACK_ACTIVE_SUBTITLE_SYNCS_PER_BOUNDARY_MAX --require-c127-active-subtitle-sync-diagnostic-coalescing-evidence --min-c127-active-subtitle-sync-diagnostic-compact-payload-count $MIN_C127_ACTIVE_SUBTITLE_SYNC_DIAGNOSTIC_COMPACT_PAYLOAD_COUNT $C128_ANALYZER_REQUIREMENT $C129_ANALYZER_REQUIREMENT $C103_ANALYZER_REQUIREMENT $C104_ANALYZER_REQUIREMENT $C105_ANALYZER_REQUIREMENT $C106_ANALYZER_REQUIREMENT $C107_ANALYZER_REQUIREMENT $C107B_ANALYZER_REQUIREMENT $C108_ANALYZER_REQUIREMENT $C109_ANALYZER_REQUIREMENT $C110_ANALYZER_REQUIREMENT $C111_ANALYZER_REQUIREMENT $C112_ANALYZER_REQUIREMENT $C113_ANALYZER_REQUIREMENT $C114_ANALYZER_REQUIREMENT $C117_ANALYZER_REQUIREMENT $C120_ANALYZER_REQUIREMENT $C121_ANALYZER_REQUIREMENT $C122_ANALYZER_REQUIREMENT $C123_ANALYZER_REQUIREMENT $C124_ANALYZER_REQUIREMENT $C125_ANALYZER_REQUIREMENT $BOUNDARY_STRESS_ANALYZER_REQUIREMENT $ROOT_DIR/Scripts/run_beta_device_test.sh"
  fi
else
  for plan in basic_features editor_workflow speech_recognition stt_menu_actions; do
    skipped_env="RUN_DEVICE_VALIDATION=1 TEST_PLAN=$plan"
    if [[ "$plan" == "speech_recognition" || "$plan" == "stt_menu_actions" ]]; then
      skipped_env="$skipped_env STAGE_PAIRED_SUBTITLE=1"
    fi
    record_command "device:$plan" "0" "skipped" "" "$skipped_env $ROOT_DIR/Scripts/run_beta_device_test.sh"
  done
  record_command "device:nle_playback_snap_on" "0" "skipped" "" "RUN_DEVICE_VALIDATION=1 TEST_PLAN=nle_playback FORCE_MAGNET_SNAPPING=1 STAGE_DENSE_SUBTITLE=1 DENSE_SUBTITLE_COUNT=$DENSE_SUBTITLE_COUNT BETA_ANALYZER_ARGS=--min-subtitle-count $DENSE_SUBTITLE_MIN_COUNT NLE_ANALYZER_ARGS=--require-dense-paired-subtitles --min-subtitle-count $DENSE_SUBTITLE_MIN_COUNT --expected-magnetic-snapping 1 --min-boundary-crossings $MIN_NLE_BOUNDARY_CROSSINGS --min-active-subtitle-projection-reuse-count $MIN_ACTIVE_SUBTITLE_PROJECTION_REUSE_COUNT --max-dense-playback-active-subtitle-syncs-per-boundary $DENSE_PLAYBACK_ACTIVE_SUBTITLE_SYNCS_PER_BOUNDARY_MAX --require-c127-active-subtitle-sync-diagnostic-coalescing-evidence --min-c127-active-subtitle-sync-diagnostic-compact-payload-count $MIN_C127_ACTIVE_SUBTITLE_SYNC_DIAGNOSTIC_COMPACT_PAYLOAD_COUNT $C128_ANALYZER_REQUIREMENT $C129_ANALYZER_REQUIREMENT $C103_ANALYZER_REQUIREMENT $C104_ANALYZER_REQUIREMENT $C105_ANALYZER_REQUIREMENT $C106_ANALYZER_REQUIREMENT $C107_ANALYZER_REQUIREMENT $C107B_ANALYZER_REQUIREMENT $C108_ANALYZER_REQUIREMENT $C109_ANALYZER_REQUIREMENT $C110_ANALYZER_REQUIREMENT $C111_ANALYZER_REQUIREMENT $C112_ANALYZER_REQUIREMENT $C113_ANALYZER_REQUIREMENT $C114_ANALYZER_REQUIREMENT $C117_ANALYZER_REQUIREMENT $C120_ANALYZER_REQUIREMENT $C121_ANALYZER_REQUIREMENT $C122_ANALYZER_REQUIREMENT $C123_ANALYZER_REQUIREMENT $C124_ANALYZER_REQUIREMENT $C125_ANALYZER_REQUIREMENT $BOUNDARY_STRESS_ANALYZER_REQUIREMENT $ROOT_DIR/Scripts/run_beta_device_test.sh"
  record_command "device:nle_playback_snap_off" "0" "skipped" "" "RUN_DEVICE_VALIDATION=1 TEST_PLAN=nle_playback FORCE_MAGNET_SNAPPING=0 STAGE_DENSE_SUBTITLE=1 DENSE_SUBTITLE_COUNT=$DENSE_SUBTITLE_COUNT BETA_ANALYZER_ARGS=--min-subtitle-count $DENSE_SUBTITLE_MIN_COUNT NLE_ANALYZER_ARGS=--require-dense-paired-subtitles --min-subtitle-count $DENSE_SUBTITLE_MIN_COUNT --expected-magnetic-snapping 0 --min-boundary-crossings $MIN_NLE_BOUNDARY_CROSSINGS --min-active-subtitle-projection-reuse-count $MIN_ACTIVE_SUBTITLE_PROJECTION_REUSE_COUNT --max-dense-playback-active-subtitle-syncs-per-boundary $DENSE_PLAYBACK_ACTIVE_SUBTITLE_SYNCS_PER_BOUNDARY_MAX --require-c127-active-subtitle-sync-diagnostic-coalescing-evidence --min-c127-active-subtitle-sync-diagnostic-compact-payload-count $MIN_C127_ACTIVE_SUBTITLE_SYNC_DIAGNOSTIC_COMPACT_PAYLOAD_COUNT $C128_ANALYZER_REQUIREMENT $C129_ANALYZER_REQUIREMENT $C103_ANALYZER_REQUIREMENT $C104_ANALYZER_REQUIREMENT $C105_ANALYZER_REQUIREMENT $C106_ANALYZER_REQUIREMENT $C107_ANALYZER_REQUIREMENT $C107B_ANALYZER_REQUIREMENT $C108_ANALYZER_REQUIREMENT $C109_ANALYZER_REQUIREMENT $C110_ANALYZER_REQUIREMENT $C111_ANALYZER_REQUIREMENT $C112_ANALYZER_REQUIREMENT $C113_ANALYZER_REQUIREMENT $C114_ANALYZER_REQUIREMENT $C117_ANALYZER_REQUIREMENT $C120_ANALYZER_REQUIREMENT $C121_ANALYZER_REQUIREMENT $C122_ANALYZER_REQUIREMENT $C123_ANALYZER_REQUIREMENT $C124_ANALYZER_REQUIREMENT $C125_ANALYZER_REQUIREMENT $BOUNDARY_STRESS_ANALYZER_REQUIREMENT $ROOT_DIR/Scripts/run_beta_device_test.sh"
fi

if [[ "$RUN_AV1_DEVICE_VALIDATION" == "1" ]]; then
  if [[ -z "${DEVICE_ID:-}" ]]; then
    echo "DEVICE_ID is required when RUN_AV1_DEVICE_VALIDATION=1" >&2
    exit 2
  fi
  if [[ -z "$AV1_MEDIA_PATH" || ! -f "$AV1_MEDIA_PATH" ]]; then
    echo "AV1_MEDIA_PATH must point to an AV1 fixture when RUN_AV1_DEVICE_VALIDATION=1" >&2
    exit 2
  fi
  run_beta_plan "av1_route" "$AV1_MEDIA_PATH" "1" ""
  run_beta_plan "av1_cancel_cleanup" "$AV1_MEDIA_PATH" "1" ""
else
  for plan in av1_route av1_cancel_cleanup; do
    record_command "device:$plan" "0" "skipped" "" "RUN_AV1_DEVICE_VALIDATION=1 AV1_MEDIA_PATH=<av1-fixture> TEST_PLAN=$plan $ROOT_DIR/Scripts/run_beta_device_test.sh"
  done
fi

python3 - "$MANIFEST_PATH" "$commands_json" "$MATRIX_RUN_ID" "$REPO_ROOT" "$DRY_RUN" <<'PY'
import json
import subprocess
import sys
from pathlib import Path

manifest_path = Path(sys.argv[1])
commands_path = Path(sys.argv[2])
run_id = sys.argv[3]
repo_root = Path(sys.argv[4])
dry_run = sys.argv[5] == "1"
records = [
    json.loads(line)
    for line in commands_path.read_text(encoding="utf-8").splitlines()
    if line.strip()
]
failed = [record for record in records if record["status"] == "failed"]
required_failed = [record for record in failed if record["required"]]
git_sha = subprocess.run(
    ["git", "-C", str(repo_root), "rev-parse", "HEAD"],
    check=False,
    text=True,
    capture_output=True,
).stdout.strip()
payload = {
    "schema_version": 1,
    "run_id": run_id,
    "git_sha": git_sha,
    "dry_run": dry_run,
    "status": "failed" if required_failed else "planned" if dry_run else "passed",
    "command_count": len(records),
    "required_failed_count": len(required_failed),
    "commands": records,
    "proof_boundary": [
        "matrix runner manifest",
        "device plans run only when RUN_DEVICE_VALIDATION or RUN_AV1_DEVICE_VALIDATION is enabled",
        "App Store/legal/release approvals remain outside this runner",
    ],
}
manifest_path.parent.mkdir(parents=True, exist_ok=True)
manifest_path.write_text(json.dumps(payload, indent=2, sort_keys=True) + "\n", encoding="utf-8")
print(json.dumps(payload, indent=2, sort_keys=True))
if required_failed:
    raise SystemExit(5)
PY

echo "NLE validation matrix manifest: $MANIFEST_PATH"
