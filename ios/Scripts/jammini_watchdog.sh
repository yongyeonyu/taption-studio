#!/usr/bin/env bash
set -euo pipefail

usage() {
  cat <<'EOF'
Usage:
  Scripts/jammini_watchdog.sh --status [--conversation-id <id>]
  Scripts/jammini_watchdog.sh --ack-probe [--conversation-id <id>] [--timeout-seconds <n>]
  Scripts/jammini_watchdog.sh --once [--conversation-id <id>] [--idle-minutes <n>] [--cooldown-minutes <n>] [--dry-run]
  Scripts/jammini_watchdog.sh --watch [--conversation-id <id>] [--idle-minutes <n>] [--cooldown-minutes <n>] [--interval-seconds <n>] [--dry-run]

Examples:
  Scripts/jammini_watchdog.sh --status
  Scripts/jammini_watchdog.sh --ack-probe
  Scripts/jammini_watchdog.sh --once --dry-run
  Scripts/jammini_watchdog.sh --watch --interval-seconds 900
EOF
}

ios_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
workspace_root="$(git -C "$ios_root" rev-parse --show-toplevel 2>/dev/null || printf '%s' "$ios_root")"
conversation_dir="$HOME/.gemini/antigravity/conversations"
state_dir="$ios_root/Reports/Logs/jammini_watchdog"
state_file="$state_dir/state.env"
log_file="$state_dir/watchdog.log"
delegate_script="$ios_root/Scripts/jammini_delegate.sh"
action_items_file="$workspace_root/docs/ACTION_ITEMS.md"
ag_new="/opt/homebrew/bin/antigravity-send.sh"

mode=""
conversation_id=""
idle_minutes=10
cooldown_minutes=10
interval_seconds=30
timeout_seconds=20
dry_run=0

mkdir -p "$state_dir"

normalize_repo_locator() {
  local value="$1"
  value="${value#"${value%%[![:space:]]*}"}"
  value="${value%"${value##*[![:space:]]}"}"
  value="${value#https://}"
  value="${value#http://}"
  value="${value#ssh://}"
  value="${value#git@}"
  value="${value/:/\//}"
  value="${value%.git}"
  value="${value%/}"
  printf '%s\n' "$value" | tr '[:upper:]' '[:lower:]'
}

repo_locator_tail() {
  local value="$1"
  local parts=()
  local old_ifs="$IFS"
  IFS='/'
  read -r -a parts <<<"$value"
  IFS="$old_ifs"
  if (( ${#parts[@]} >= 2 )); then
    printf '%s/%s\n' "${parts[${#parts[@]}-2]}" "${parts[${#parts[@]}-1]}"
  fi
}

emit_repo_locator_variants() {
  local normalized tail
  normalized="$(normalize_repo_locator "$1")"
  [[ -n "$normalized" ]] || return 0
  printf '%s\n' "$normalized"
  tail="$(repo_locator_tail "$normalized")"
  if [[ -n "$tail" && "$tail" != "$normalized" ]]; then
    printf '%s\n' "$tail"
  fi
}

project_uri_candidates() {
  printf 'file://%s\n' "${workspace_root// /%20}"
  if [[ "$ios_root" != "$workspace_root" ]]; then
    printf 'file://%s\n' "${ios_root// /%20}"
  fi
}

project_repo_locator_candidates() {
  local remote_name remote_url
  for remote_name in origin upstream; do
    remote_url="$(git -C "$workspace_root" config --get "remote.${remote_name}.url" 2>/dev/null || true)"
    [[ -n "$remote_url" ]] || continue
    emit_repo_locator_variants "$remote_url"
  done | awk 'NF && !seen[$0]++'
}

recent_conversation_ids() {
  find "$conversation_dir" -maxdepth 1 -name '*.pb' -print0 2>/dev/null \
    | xargs -0 stat -f '%m %N' 2>/dev/null \
    | sort -rn \
    | sed -E 's#^[0-9]+ .*/([0-9a-fA-F-]{36})\.pb$#\1#'
}

metadata_repo_locator_candidates() {
  local metadata="$1"
  local field raw
  for field in gitOriginUrl gitUpstreamUrl computedName reportedName modelName; do
    raw="$(printf '%s\n' "$metadata" | sed -nE "s/.*\"${field}\"[[:space:]]*:[[:space:]]*\"([^\"]*)\".*/\\1/p" | head -n 1)"
    [[ -n "$raw" ]] || continue
    emit_repo_locator_variants "$raw"
  done | awk 'NF && !seen[$0]++'
}

metadata_matches_project_repo() {
  local metadata="$1"
  local project_repo meta_repo
  while IFS= read -r project_repo; do
    [[ -n "$project_repo" ]] || continue
    while IFS= read -r meta_repo; do
      [[ -n "$meta_repo" ]] || continue
      if [[ "$project_repo" == "$meta_repo" ]]; then
        return 0
      fi
    done < <(metadata_repo_locator_candidates "$metadata")
  done < <(project_repo_locator_candidates)
  return 1
}

canonical_project_conversation_id() {
  local id metadata uri workspace_uri
  while IFS= read -r id; do
    [[ -n "$id" ]] || continue
    metadata="$("$ag_new" meta "$id" 2>/dev/null || true)"
    [[ "$metadata" == *'"subagentSpec": null'* ]] || continue
    while IFS= read -r uri; do
      if grep -Fq "$uri" <<<"$metadata"; then
        printf '%s\n' "$id"
        return 0
      fi
    done < <(project_uri_candidates)
    while IFS= read -r workspace_uri; do
      [[ -n "$workspace_uri" ]] || continue
      if [[ "$workspace_uri" == "file://${workspace_root// /%20}"* ]]; then
        printf '%s\n' "$id"
        return 0
      fi
    done < <(printf '%s\n' "$metadata" | grep -oE 'file://[^"]+')
    if metadata_matches_project_repo "$metadata"; then
      printf '%s\n' "$id"
      return 0
    fi
  done < <(recent_conversation_ids)
  return 1
}

jammini_team_conversation_id() {
  local canonical_id id metadata parent_id role
  canonical_id="$(canonical_project_conversation_id)" || return 1
  while IFS= read -r id; do
    [[ -n "$id" ]] || continue
    metadata="$("$ag_new" meta "$id" 2>/dev/null || true)"
    parent_id="$(printf '%s\n' "$metadata" | sed -nE 's/.*"parentConversationId"[[:space:]]*:[[:space:]]*"([^"]*)".*/\1/p' | head -n 1)"
    role="$(printf '%s\n' "$metadata" | sed -nE 's/.*"role"[[:space:]]*:[[:space:]]*"([^"]*)".*/\1/p' | head -n 1)"
    [[ "$parent_id" == "$canonical_id" ]] || continue
    [[ "$role" == *"Teamwork Multi-Agent Team"* ]] || continue
    printf '%s\n' "$id"
    return 0
  done < <(recent_conversation_ids)
  return 1
}

brain_messages_dir() {
  local id="$1"
  printf '%s/.gemini/antigravity/brain/%s/.system_generated/messages\n' "$HOME" "$id"
}

latest_worker_handoff_details() {
  local canonical_id="$1"
  local messages_dir
  messages_dir="$(brain_messages_dir "$canonical_id")"
  [[ -d "$messages_dir" ]] || return 1

  python3 - "$messages_dir" "$canonical_id" <<'PY'
import glob
import json
import os
import re
import sys

messages_dir, canonical_id = sys.argv[1:3]
uuid_re = re.compile(r"^[0-9a-fA-F-]{36}$")
candidates = []

for path in glob.glob(os.path.join(messages_dir, "*.json")):
    base = os.path.basename(path)
    if base in {"cursor.json", "read.json"}:
        continue
    try:
        with open(path, "r", encoding="utf-8") as handle:
            data = json.load(handle)
    except Exception:
        continue
    if not isinstance(data, dict):
        continue

    sender = str(data.get("sender") or "")
    recipient = str(data.get("recipient") or canonical_id)
    if recipient != canonical_id or sender in {"", "system", canonical_id}:
        continue
    if not uuid_re.match(sender):
        continue

    tool = ((data.get("sourceMetadata") or {}).get("tool") or {})
    source_conversation_id = str(tool.get("conversationId") or "")
    message_title = str(((data.get("renderDetails") or {}).get("messageTitle")) or "")
    content = str(data.get("content") or "")

    score = 0
    if source_conversation_id == sender:
        score += 2
    if message_title == "Message from Root Agent":
        score += 2
    if content.startswith(("DEX_REVIEW_READY", "ACK", "WORKING", "DONE", "BLOCKED")):
        score += 1
    if score == 0:
        continue

    candidates.append((os.path.getmtime(path), score, sender))

if not candidates:
    raise SystemExit(1)

candidates.sort(reverse=True)
latest_mtime, _, latest_sender = candidates[0]
print(f"{latest_sender}\t{int(latest_mtime)}")
PY
}

conversation_pb_path() {
  local id="$1"
  printf '%s/%s.pb\n' "$conversation_dir" "$id"
}

conversation_last_epoch() {
  local id="$1"
  local pb_path
  pb_path="$(conversation_pb_path "$id")"
  if [[ -f "$pb_path" ]]; then
    stat -f '%m' "$pb_path"
    return 0
  fi
  return 1
}

wait_for_probe_receipts() {
  local canonical_id="$1"
  local worker_id="$2"
  local start_epoch="$3"
  local timeout="$4"

  python3 - "$canonical_id" "$worker_id" "$start_epoch" "$timeout" <<'PY'
import glob
import json
import os
import sys
import time

canonical_id, worker_id, start_epoch, timeout = sys.argv[1], sys.argv[2], int(sys.argv[3]), int(sys.argv[4])
home = os.path.expanduser("~")

def messages_dir(conversation_id):
    return os.path.join(home, ".gemini", "antigravity", "brain", conversation_id, ".system_generated", "messages")

def scan_match(directory, predicate):
    if not os.path.isdir(directory):
        return None
    best = None
    for path in glob.glob(os.path.join(directory, "*.json")):
        base = os.path.basename(path)
        if base in {"cursor.json", "read.json"}:
            continue
        try:
            mtime = int(os.path.getmtime(path))
        except OSError:
            continue
        if mtime < start_epoch:
            continue
        try:
            with open(path, "r", encoding="utf-8") as handle:
                data = json.load(handle)
        except Exception:
            continue
        if not isinstance(data, dict) or not predicate(data):
            continue
        if best is None or mtime > best[0]:
            best = (mtime, path, data)
    return best

def compact_content(data):
    return str(data.get("content") or "").replace("\n", "\\n")[:400]

root_dir = messages_dir(canonical_id)
worker_dir = messages_dir(worker_id)
root_signal = None
root_ack = None
worker_delivery = None
worker_receipt = None
worker_error = None
deadline = time.time() + timeout

while time.time() <= deadline:
    if root_signal is None:
        root_signal = scan_match(
            root_dir,
            lambda data: str(data.get("sender") or "") == worker_id
            and str(data.get("recipient") or "") == canonical_id
            and str(data.get("content") or "").startswith(("ACK |", "WORKING |")),
        )
    if root_ack is None:
        root_ack = scan_match(
            root_dir,
            lambda data: str(data.get("sender") or "") == worker_id
            and str(data.get("recipient") or "") == canonical_id
            and str(data.get("content") or "").startswith("ACK |"),
        )
    if worker_delivery is None:
        worker_delivery = scan_match(
            worker_dir,
            lambda data: str(data.get("recipient") or "") == worker_id
            and "DEX_TASK_PACKET" in str(data.get("content") or "")
            and "ACK route probe" in str(data.get("content") or ""),
        )
    if worker_id != canonical_id and worker_receipt is None:
        worker_receipt = scan_match(
            worker_dir,
            lambda data: str(data.get("recipient") or "") == worker_id
            and str(data.get("sender") or "") not in {"", "system", canonical_id}
            and str(data.get("content") or "").startswith("WORKING |"),
        )
    if worker_error is None:
        worker_error = scan_match(
            worker_dir,
            lambda data: str(data.get("sender") or "") == "system"
            and str(data.get("recipient") or "") == worker_id
            and "RESOURCE_EXHAUSTED" in str(data.get("content") or ""),
        )
    if root_signal and (worker_id == canonical_id or worker_receipt or worker_delivery):
        break
    time.sleep(1)

print(f"root_signal_visible={'yes' if root_signal else 'no'}")
if root_signal:
    print(f"root_signal_path={root_signal[1]}")
    print(f"root_signal_content={compact_content(root_signal[2])}")

print(f"root_ack_visible={'yes' if root_ack else 'no'}")
if root_ack:
    print(f"root_ack_path={root_ack[1]}")
    print(f"root_ack_content={compact_content(root_ack[2])}")

if worker_id == canonical_id:
    print("worker_chat_visible=same-conversation")
elif worker_receipt:
    print("worker_chat_visible=yes")
    print(f"worker_chat_path={worker_receipt[1]}")
    print(f"worker_chat_content={compact_content(worker_receipt[2])}")
elif worker_delivery:
    print("worker_chat_visible=yes")
    print(f"worker_chat_path={worker_delivery[1]}")
    print(f"worker_chat_content={compact_content(worker_delivery[2])}")
else:
    print("worker_chat_visible=no")

print(f"worker_receipt_visible={'yes' if worker_receipt else 'no'}")
if worker_receipt:
    print(f"worker_receipt_path={worker_receipt[1]}")
    print(f"worker_receipt_content={compact_content(worker_receipt[2])}")
elif worker_delivery:
    print(f"worker_delivery_path={worker_delivery[1]}")
    print(f"worker_delivery_content={compact_content(worker_delivery[2])}")

print(f"worker_error_visible={'yes' if worker_error else 'no'}")
if worker_error:
    print(f"worker_error_path={worker_error[1]}")
    print(f"worker_error_content={compact_content(worker_error[2])}")
PY
}

load_state() {
  last_dispatch_epoch=0
  task_index=0
  last_role=""
  last_assignment=""
  last_conversation_id=""
  if [[ -f "$state_file" ]]; then
    # shellcheck disable=SC1090
    source "$state_file"
  fi
}

save_state() {
  local quoted_role quoted_assignment quoted_conversation
  printf -v quoted_role '%q' "$last_role"
  printf -v quoted_assignment '%q' "$last_assignment"
  printf -v quoted_conversation '%q' "$last_conversation_id"
  cat >"$state_file" <<EOF
last_dispatch_epoch=${last_dispatch_epoch}
task_index=${task_index}
last_role=${quoted_role}
last_assignment=${quoted_assignment}
last_conversation_id=${quoted_conversation}
EOF
}

log_line() {
  local level="$1"
  shift
  printf '%s [%s] %s\n' "$(date '+%Y-%m-%d %H:%M:%S')" "$level" "$*" | tee -a "$log_file" >/dev/null
}

current_queue_item() {
  awk '
    /^## Current Queue/ { in_queue = 1; next }
    in_queue && /^## / { exit }
    in_queue && /^### / { in_priority_section = 1; next }
    in_priority_section && /^- / {
      line = substr($0, 3)
      if (line ~ /^No open action items\./) {
        exit
      }
      print line
      exit
    }
  ' "$action_items_file"
}

quality_scope_for_index() {
  local index="$1"
  case $(( index % 6 )) in
    0) printf '%s\n' "quality audit / long-file refactor candidates" ;;
    1) printf '%s\n' "iPhone compatibility / compact UI regression audit" ;;
    2) printf '%s\n' "import and playback performance risk audit" ;;
    3) printf '%s\n' "export / diagnostics / temp workspace regression audit" ;;
    4) printf '%s\n' "localization / help / settings wording QA" ;;
    5) printf '%s\n' "test gap / warning cleanup candidate review" ;;
  esac
}

quality_request_for_index() {
  local index="$1"
  case $(( index % 6 )) in
    0) printf '%s\n' "현재 dirty worktree와 owner 파일 기준으로 긴 파일 분리 후보, state ownership risk, rollback risk만 좁게 정리해줘. 코드 수정안은 draft 수준까지만." ;;
    1) printf '%s\n' "iPhone/iPad 공용 앱 기준으로 compact UI, memory, interaction 회귀 위험만 찾아줘. false confidence 없이 QA skeptical하게." ;;
    2) printf '%s\n' "파일 열기, 앨범 열기, 비디오 재생 시작 경로에서 느려질 수 있는 원인과 빠른 점검 포인트만 정리해줘. 구현은 하지 말고 proof plan만." ;;
    3) printf '%s\n' "subtitle export, burned video export, temp workspace, debug log 저장 경로에서 regression risk와 cleanup 누락만 좁게 점검해줘." ;;
    4) printf '%s\n' "Settings / Help / popup 문구에서 번역 품질과 immediate language apply 관점의 QA checklist를 만들어줘." ;;
    5) printf '%s\n' "현재 테스트/빌드 warning 기준으로 release quality를 올릴 수 있는 작은 follow-up 숙제 3개만 우선순위 순서로 추천해줘." ;;
  esac
}

role_for_index() {
  local index="$1"
  case $(( index % 3 )) in
    0) printf '%s\n' "한결" ;;
    1) printf '%s\n' "서린" ;;
    2) printf '%s\n' "유진" ;;
  esac
}

assign_task_once() {
  local resolved_conversation_id="$1"
  local now_epoch="$2"
  local queue_item role scope request assignment_summary

  queue_item="$(current_queue_item || true)"
  role="$(role_for_index "$task_index")"

  if [[ -n "$queue_item" ]]; then
    scope="top live queue item"
    request="현재 ACTION_ITEMS.md 최상단 live queue 1개만 support slice로 분석해줘: ${queue_item}. owner files, regression risk, proof plan만 정리하고 DEX_REVIEW_READY로 멈춰."
    assignment_summary="queue:${queue_item}"
  else
    scope="$(quality_scope_for_index "$task_index")"
    request="$(quality_request_for_index "$task_index")"
    assignment_summary="quality:${scope}"
  fi

  local cmd=(
    "$delegate_script"
    --conversation-id "$resolved_conversation_id"
    --role "$role"
    --scope "$scope"
    --request "$request"
  )

  if (( dry_run )); then
    cmd+=(--dry-run)
  fi

  if (( dry_run )); then
    log_line "DRYRUN" "dispatching role=${role} conversation=${resolved_conversation_id} assignment=${assignment_summary}"
  else
    log_line "INFO" "dispatching role=${role} conversation=${resolved_conversation_id} assignment=${assignment_summary}"
  fi
  "${cmd[@]}"

  if (( dry_run )); then
    return 0
  fi

  last_dispatch_epoch="$now_epoch"
  last_role="$role"
  last_assignment="$assignment_summary"
  last_conversation_id="$resolved_conversation_id"
  task_index=$((task_index + 1))
  save_state
}

run_ack_probe() {
  local resolved_conversation_id canonical_conversation_id
  if [[ -n "$conversation_id" ]]; then
    resolved_conversation_id="$conversation_id"
  elif resolved_conversation_id="$(jammini_team_conversation_id)"; then
    :
  elif resolved_conversation_id="$(canonical_project_conversation_id)"; then
    :
  else
    printf 'status=no-conversation\n'
    return 0
  fi

  canonical_conversation_id="$(canonical_project_conversation_id || true)"
  if [[ -z "$canonical_conversation_id" ]]; then
    printf 'status=no-canonical-conversation\n'
    return 0
  fi

  local probe_start_epoch
  probe_start_epoch="$(date +%s)"
  "$delegate_script" \
    --conversation-id "$resolved_conversation_id" \
    --role "잼민이" \
    --scope "ACK route probe" \
    --request "이 패킷은 통신 확인용입니다. root conversation에는 ACK | 잼민이 | ACK route probe 한 줄을 남기고, 현재 worker conversation에는 WORKING | 잼민이 | packet received 한 줄을 남긴 뒤 추가 작업 없이 멈춰."

  printf 'canonical_conversation_id=%s\n' "$canonical_conversation_id"
  printf 'conversation_id=%s\n' "$resolved_conversation_id"
  printf 'probe_start_epoch=%s\n' "$probe_start_epoch"
  wait_for_probe_receipts "$canonical_conversation_id" "$resolved_conversation_id" "$probe_start_epoch" "$timeout_seconds"
}

watchdog_cycle() {
  load_state

  local resolved_conversation_id
  if [[ -n "$conversation_id" ]]; then
    resolved_conversation_id="$conversation_id"
  elif resolved_conversation_id="$(jammini_team_conversation_id)"; then
    :
  elif resolved_conversation_id="$(canonical_project_conversation_id)"; then
    :
  else
    log_line "WARN" "no Antigravity project conversation found for $workspace_root"
    printf 'status=no-conversation\n'
    return 0
  fi

  local now_epoch last_activity_epoch idle_for cooldown_for
  local canonical_conversation_id worker_handoff_conversation_id worker_handoff_last_message_epoch worker_handoff_details
  now_epoch="$(date +%s)"
  canonical_conversation_id="$(canonical_project_conversation_id || true)"
  worker_handoff_conversation_id=""
  worker_handoff_last_message_epoch=0
  if [[ -n "$canonical_conversation_id" ]]; then
    worker_handoff_details="$(latest_worker_handoff_details "$canonical_conversation_id" || true)"
    if [[ -n "$worker_handoff_details" ]]; then
      IFS=$'\t' read -r worker_handoff_conversation_id worker_handoff_last_message_epoch <<<"$worker_handoff_details"
    fi
  fi
  last_activity_epoch="$(conversation_last_epoch "$resolved_conversation_id" || printf '0')"
  idle_for=$(( now_epoch - last_activity_epoch ))
  cooldown_for=$(( now_epoch - last_dispatch_epoch ))
  (( idle_for < 0 )) && idle_for=0
  (( cooldown_for < 0 )) && cooldown_for=0

  if [[ "$mode" == "status" ]]; then
    printf 'canonical_conversation_id=%s\n' "$canonical_conversation_id"
    printf 'conversation_id=%s\n' "$resolved_conversation_id"
    printf 'worker_handoff_conversation_id=%s\n' "$worker_handoff_conversation_id"
    printf 'worker_handoff_last_message_epoch=%s\n' "$worker_handoff_last_message_epoch"
    printf 'last_activity_epoch=%s\n' "$last_activity_epoch"
    printf 'idle_seconds=%s\n' "$idle_for"
    printf 'last_dispatch_epoch=%s\n' "$last_dispatch_epoch"
    printf 'cooldown_seconds=%s\n' "$cooldown_for"
    printf 'last_role=%s\n' "$last_role"
    printf 'last_assignment=%s\n' "$last_assignment"
    return 0
  fi

  if (( last_activity_epoch == 0 )); then
    log_line "WARN" "conversation exists but last activity timestamp is unavailable; dispatching guarded packet"
  elif (( idle_for < idle_minutes * 60 )); then
    log_line "INFO" "jammini still active idle_seconds=${idle_for}; no new assignment"
    return 0
  fi

  if (( cooldown_for < cooldown_minutes * 60 )); then
    log_line "INFO" "cooldown active cooldown_seconds=${cooldown_for}; no new assignment"
    return 0
  fi

  assign_task_once "$resolved_conversation_id" "$now_epoch"
}

while (( $# > 0 )); do
  case "$1" in
    -h|--help)
      usage
      exit 0
      ;;
    --status)
      mode="status"
      shift
      ;;
    --ack-probe)
      mode="ack-probe"
      shift
      ;;
    --once)
      mode="once"
      shift
      ;;
    --watch)
      mode="watch"
      shift
      ;;
    --conversation-id)
      (( $# >= 2 )) || { echo "--conversation-id requires a value" >&2; exit 1; }
      conversation_id="$2"
      shift 2
      ;;
    --idle-minutes)
      (( $# >= 2 )) || { echo "--idle-minutes requires a value" >&2; exit 1; }
      idle_minutes="$2"
      shift 2
      ;;
    --cooldown-minutes)
      (( $# >= 2 )) || { echo "--cooldown-minutes requires a value" >&2; exit 1; }
      cooldown_minutes="$2"
      shift 2
      ;;
    --interval-seconds)
      (( $# >= 2 )) || { echo "--interval-seconds requires a value" >&2; exit 1; }
      interval_seconds="$2"
      shift 2
      ;;
    --timeout-seconds)
      (( $# >= 2 )) || { echo "--timeout-seconds requires a value" >&2; exit 1; }
      timeout_seconds="$2"
      shift 2
      ;;
    --dry-run)
      dry_run=1
      shift
      ;;
    *)
      echo "unknown argument: $1" >&2
      usage >&2
      exit 1
      ;;
  esac
done

case "$mode" in
  ack-probe)
    run_ack_probe
    ;;
  status)
    watchdog_cycle
    ;;
  once)
    watchdog_cycle
    ;;
  watch)
    while true; do
      watchdog_cycle
      sleep "$interval_seconds"
    done
    ;;
  *)
    usage >&2
    exit 1
    ;;
esac
