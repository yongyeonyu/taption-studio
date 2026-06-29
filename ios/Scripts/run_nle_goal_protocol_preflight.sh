#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
REPO_ROOT="$(cd "$ROOT_DIR/.." && pwd)"
PROJECT_PATH="$ROOT_DIR/taption.xcodeproj"
SCHEME="Taption"
LOG_DIR="$ROOT_DIR/Reports/Logs"
RUN_ID="${TAPTION_NLE_GOAL_PREFLIGHT_RUN_ID:-nle-goal-protocol-preflight}"
ALLOW_MISSING_CAFFEINATE="${ALLOW_MISSING_CAFFEINATE:-0}"
RUN_GENERIC_BUILD="${RUN_GENERIC_BUILD:-1}"
RUN_TIMELINE_REHEARSAL="${RUN_TIMELINE_REHEARSAL:-0}"
RUN_AV1_REHEARSAL="${RUN_AV1_REHEARSAL:-0}"

# shellcheck disable=SC1091
source "$ROOT_DIR/Scripts/lib/xcode_logging.sh"

mkdir -p "$LOG_DIR"

log_path() {
  printf '%s/%s-%s.log\n' "$LOG_DIR" "$RUN_ID" "$1"
}

run_logged() {
  local name="$1"
  shift
  "$@" >"$(log_path "$name")" 2>&1
}

require_doc_contains() {
  local relative_path="$1"
  local needle="$2"
  local path="$REPO_ROOT/$relative_path"

  if [[ ! -f "$path" ]]; then
    echo "Missing required protocol doc: $relative_path" >&2
    return 1
  fi
  if ! grep -Fq "$needle" "$path"; then
    echo "Missing protocol marker '$needle' in $relative_path" >&2
    return 1
  fi
}

verify_protocol_docs() {
  require_doc_contains "docs/nle_engine/NLE_GOAL_PROTOCOL.md" "GOAL_PACKET"
  require_doc_contains "docs/nle_engine/NLE_GOAL_PROTOCOL.md" "NLE_TARGET_RUN"
  require_doc_contains "docs/nle_engine/NLE_GOAL_PROTOCOL.md" "Agent Creation Protocol"
  require_doc_contains "docs/nle_engine/NLE_GOAL_PROTOCOL.md" "owner-requested"
  require_doc_contains "docs/nle_engine/NLE_GOAL_PROTOCOL.md" "120Hz"
  require_doc_contains "docs/nle_engine/NLE_GOAL_PROTOCOL.md" "MediaCodecRouteOwner"

  require_doc_contains "docs/nle_engine/NLE_EXECUTION_PROTOCOL.md" "Long-Running Operation Guard"
  require_doc_contains "docs/nle_engine/NLE_EXECUTION_PROTOCOL.md" "C0 Required Agent Set"
  require_doc_contains "docs/nle_engine/NLE_EXECUTION_PROTOCOL.md" "run_nle_timeline_playback_rehearsal.sh"
  require_doc_contains "docs/nle_engine/NLE_EXECUTION_PROTOCOL.md" "run_av1_hevc_rehearsal.sh"
  require_doc_contains "docs/nle_engine/NLE_EXECUTION_PROTOCOL.md" "AVPlayer observer cadence"
  require_doc_contains "docs/nle_engine/NLE_EXECUTION_PROTOCOL.md" "software-codec release gate"
}

verify_sleep_guard() {
  local pid_file="$REPO_ROOT/.codex_work/caffeinate.pid"
  if [[ ! -f "$pid_file" ]]; then
    if [[ "$ALLOW_MISSING_CAFFEINATE" == "1" ]]; then
      echo "caffeinate pid file missing, allowed by ALLOW_MISSING_CAFFEINATE=1"
      return 0
    fi
    echo "Missing caffeinate pid file: $pid_file" >&2
    return 1
  fi

  local pid
  pid="$(cat "$pid_file")"
  if ps -p "$pid" -o pid=,comm= >"$(log_path caffeinate)" 2>&1; then
    return 0
  fi

  if [[ "$ALLOW_MISSING_CAFFEINATE" == "1" ]]; then
    echo "caffeinate pid not alive, allowed by ALLOW_MISSING_CAFFEINATE=1"
    return 0
  fi
  echo "caffeinate pid is not alive: $pid" >&2
  return 1
}

verify_jammini_route() {
  run_logged jammini-status "$ROOT_DIR/Scripts/jammini_watchdog.sh" --status
  if ! grep -Eq '^canonical_conversation_id=[0-9a-f-]+' "$(log_path jammini-status)"; then
    echo "Jammini canonical_conversation_id missing" >&2
    return 1
  fi
}

verify_protocol_docs >"$(log_path protocol-docs)" 2>&1
verify_sleep_guard
verify_jammini_route

run_logged git-diff-check git -C "$REPO_ROOT" diff --check
run_logged validate-version "$ROOT_DIR/Scripts/validate_version.sh"
run_logged device-log-analyzer-tests python3 "$ROOT_DIR/Scripts/test_analyze_device_timeline_log.py"
run_logged nle-current-snapshot-audit python3 "$ROOT_DIR/Scripts/audit_nle_current_snapshot.py" --repo-root "$REPO_ROOT"
run_logged nle-goal-completion-audit-tests python3 "$ROOT_DIR/Scripts/test_audit_nle_goal_completion.py"
run_logged nle-goal-completion-audit python3 "$ROOT_DIR/Scripts/audit_nle_goal_completion.py" --repo-root "$REPO_ROOT"
run_logged nle-device-launch-precondition-tests python3 "$ROOT_DIR/Scripts/test_audit_nle_device_launch_precondition.py"
run_logged nle-real-device-visual-proof-tests python3 "$ROOT_DIR/Scripts/test_audit_nle_real_device_visual_proof.py"
run_logged nle-real-device-proof-gate-tests python3 "$ROOT_DIR/Scripts/test_run_nle_real_device_proof_gate.py"
run_logged av1-current-path-tests python3 "$ROOT_DIR/Scripts/test_audit_av1_current_path.py"
run_logged software-codec-release-gate-tests python3 "$ROOT_DIR/Scripts/test_audit_software_codec_release_gate.py"
run_logged software-codec-release-approval-packet-tests python3 "$ROOT_DIR/Scripts/test_write_software_codec_release_approval_packet.py"

if [[ "$RUN_GENERIC_BUILD" == "1" ]]; then
  run_xcodebuild_quiet "$(log_path generic-ios-build)" \
    -project "$PROJECT_PATH" \
    -scheme "$SCHEME" \
    -destination 'generic/platform=iOS' \
    build
fi

if [[ "$RUN_TIMELINE_REHEARSAL" == "1" ]]; then
  TAPTION_NLE_TIMELINE_REHEARSAL_RUN_ID="$RUN_ID-timeline" \
    "$ROOT_DIR/Scripts/run_nle_timeline_playback_rehearsal.sh" \
    >"$(log_path timeline-rehearsal)" 2>&1
fi

if [[ "$RUN_AV1_REHEARSAL" == "1" ]]; then
  TAPTION_AV1_REHEARSAL_RUN_ID="$RUN_ID-av1" \
    "$ROOT_DIR/Scripts/run_av1_hevc_rehearsal.sh" \
    >"$(log_path av1-rehearsal)" 2>&1
fi

echo "NLE goal protocol preflight passed"
echo "run_id: $RUN_ID"
echo "generic_build: $RUN_GENERIC_BUILD"
echo "timeline_rehearsal: $RUN_TIMELINE_REHEARSAL"
echo "av1_rehearsal: $RUN_AV1_REHEARSAL"
echo "logs: $LOG_DIR/$RUN_ID-*"
