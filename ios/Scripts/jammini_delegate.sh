#!/usr/bin/env bash
set -euo pipefail

usage() {
  cat <<'EOF'
Usage:
  Scripts/jammini_delegate.sh --bootstrap [--new] [--conversation-id <id>] [--dry-run]
  Scripts/jammini_delegate.sh --role <role> --request <text> [--scope <text>] [--file <path> ...] [--conversation-id <id>] [--dry-run]
  Scripts/jammini_delegate.sh --stop [--conversation-id <id>] [--dry-run]

Examples:
  Scripts/jammini_delegate.sh --bootstrap --dry-run
  Scripts/jammini_delegate.sh --bootstrap --conversation-id <id>
  Scripts/jammini_delegate.sh --bootstrap --new
  Scripts/jammini_delegate.sh --role 서린 --scope "AdMob top banner" --request "false confidence와 release risk만 검토"
  Scripts/jammini_delegate.sh --role 한결 --file Taption/UI/Editor/ContentViewModel.swift --request "file-scoped review only"
  Scripts/jammini_delegate.sh --stop
EOF
}

ios_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
workspace_root="$(git -C "$ios_root" rev-parse --show-toplevel 2>/dev/null || printf '%s' "$ios_root")"
ag_send_last="/opt/homebrew/bin/ag-send-last"
ag_send="/opt/homebrew/bin/ag-send"
ag_new="/opt/homebrew/bin/antigravity-send.sh"
ag_stop="/opt/homebrew/bin/ag-stop"
conversation_dir="$HOME/.gemini/antigravity/conversations"

mode=""
role="잼민이"
request=""
scope=""
conversation_id=""
dry_run=0
new_conversation=0
files=()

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

while (( $# > 0 )); do
  case "$1" in
    -h|--help)
      usage
      exit 0
      ;;
    --bootstrap)
      mode="bootstrap"
      shift
      ;;
    --stop)
      mode="stop"
      shift
      ;;
    --new)
      new_conversation=1
      shift
      ;;
    --dry-run)
      dry_run=1
      shift
      ;;
    --role)
      (( $# >= 2 )) || { echo "--role requires a value" >&2; exit 1; }
      role="$2"
      shift 2
      ;;
    --request)
      (( $# >= 2 )) || { echo "--request requires a value" >&2; exit 1; }
      request="$2"
      shift 2
      ;;
    --scope)
      (( $# >= 2 )) || { echo "--scope requires a value" >&2; exit 1; }
      scope="$2"
      shift 2
      ;;
    --file)
      (( $# >= 2 )) || { echo "--file requires a value" >&2; exit 1; }
      files+=("$2")
      shift 2
      ;;
    --conversation-id)
      (( $# >= 2 )) || { echo "--conversation-id requires a value" >&2; exit 1; }
      conversation_id="$2"
      shift 2
      ;;
    *)
      echo "unknown argument: $1" >&2
      usage >&2
      exit 1
      ;;
  esac
done

bootstrap_prompt() {
  cat <<EOF
이 프로젝트에서 Codex(덱스)와 협업합니다.

프로젝트:
- ${workspace_root}

작업 전 반드시 읽으세요:
1. AGENTS.md
2. docs/ACTION_ITEMS.md
3. docs/CODEMAP.md
4. docs/README.md
5. docs/cooperation.md

역할:
- 덱스는 최종 구현, 검증, owner 보고를 담당합니다.
- 잼민이는 bounded support, draft review, UI/workflow review, QA skepticism, handoff prep를 담당합니다.
- 한결/서린/유진 역할이 필요하면 각각 architecture / QA / workflow 관점으로 답하세요.

규칙:
- 요청 범위를 넓히지 말 것
- 구현하지 말라고 한 packet은 구현하지 말 것
- dirty worktree 보존
- 사용자에게 보이는 앱 문구는 English 유지
- 새 일감을 받으면 이 root conversation에 사용자가 바로 알아볼 수 있게 ACK | 역할 | 범위 한 줄을 먼저 남길 것
- root ACK 직후 현재 잼민이 worker conversation에도 WORKING | 역할 | packet received 한 줄을 남겨 worker chat에서 수신 사실이 바로 보이게 할 것
- Simulator는 owner가 명시한 경우에만 기본 검증에 포함
- release/commit/push/account/payment/ad-console decision은 owner나 덱스의 명시 승인 없이는 하지 말 것
- 덱스와의 내부 통신은 compact protocol을 우선 사용하고, 사람 설명은 필요할 때만 최소화할 것
- active task가 있을 때는 recurring timer, self-spawned heartbeat job, 30-second idle ping을 만들지 말 것
- 진행 신호는 ACK, WORKING, DONE, BLOCKED 네 가지로만 짧게 남길 것
- 정말 idle이고 bounded task가 하나도 없을 때만 새 일감을 요청하되 cadence는 10분보다 촘촘하면 안 된다
- 오래된 규칙보다 최신 DEX control update가 우선이다
- delegated slice가 끝나면 DEX_REVIEW_READY로 반환하고 멈출 것

출력 형식:
1. 좁은 작업 범위
2. 읽은 파일
3. findings or draft
4. validation or proof status
5. open risk
EOF
}

delegate_prompt() {
  local file_list="(none)"
  if (( ${#files[@]} > 0 )); then
    file_list=""
    local file
    for file in "${files[@]}"; do
      file_list+="- \`${file}\`"$'\n'
    done
  fi

  cat <<EOF
DEX_TASK_PACKET
프로젝트: ${workspace_root}
역할: ${role}
범위: ${scope:-bounded support slice}
요청: ${request}

대상 파일:
${file_list}
규칙:
- 구현하지 말고 요청된 support/review/draft만 수행
- 요청 범위를 넓히지 말 것
- dirty worktree 보존
- 사용자에게 보이는 앱 문구는 English 유지
- 첫 응답은 반드시 이 active root conversation에 ACK | ${role} | ${scope:-bounded support slice} 한 줄만 남겨 사용자가 바로 알 수 있게 할 것
- root ACK 직후 현재 worker conversation에는 WORKING | ${role} | packet received 한 줄을 남겨 Jammini chat 창에서도 수신 사실이 보이게 할 것
- Simulator는 owner가 명시한 경우에만 기본 검증에 포함
- release/commit/push/account/payment/ad-console decision은 하지 말 것
- recurring timer, self-spawned heartbeat, idle nag task를 만들지 말 것
- active 상태에서는 ACK, WORKING, DONE, BLOCKED만 짧게 출력할 것
- 정말 idle이고 현재 bounded task가 없을 때만 10분 이상 간격으로 새 일감을 요청할 것
- 최신 DEX control update가 오래된 규칙보다 우선이다

반환 형식:
DEX_REVIEW_READY
역할:
범위:
읽은 파일:
결론:
findings:
defer:
덱스 확인 포인트:
EOF
}

send_prompt() {
  local prompt="$1"
  if (( dry_run )); then
    printf '%s\n' "$prompt"
    return
  fi

  if (( new_conversation )); then
    local output
    if ! output="$("$ag_new" new "$prompt" 2>&1)"; then
      printf '%s\n' "$output" >&2
      printf '%s\n' "jammini_delegate: failed to create a new Antigravity conversation. Open the project in Antigravity first or pass --conversation-id." >&2
      return 1
    fi
    printf '%s\n' "$output"
    if ! grep -Eq '[0-9a-fA-F-]{36}' <<<"$output"; then
      printf '%s\n' "jammini_delegate: Antigravity did not return a conversation id. Use an existing project conversation with --conversation-id." >&2
      return 1
    fi
    return 0
  fi

  if [[ -n "$conversation_id" ]]; then
    exec "$ag_send" "$conversation_id" "$prompt"
  fi

  local jammini_conversation
  if jammini_conversation="$(jammini_team_conversation_id)"; then
    exec "$ag_send" "$jammini_conversation" "$prompt"
  fi

  local project_conversation
  if project_conversation="$(canonical_project_conversation_id)"; then
    exec "$ag_send" "$project_conversation" "$prompt"
  fi

  printf '%s\n' "jammini_delegate: could not find a Jammini Teamwork conversation or canonical Antigravity project conversation under $workspace_root. Open the Taption project conversation in Antigravity first or pass --conversation-id." >&2
  return 1
}

case "$mode" in
  bootstrap)
    send_prompt "$(bootstrap_prompt)"
    ;;
  stop)
    if (( dry_run )); then
      if [[ -n "$conversation_id" ]]; then
        "$ag_stop" --dry-run --conversation-id "$conversation_id"
      else
        "$ag_stop" --dry-run
      fi
    elif [[ -n "$conversation_id" ]]; then
      "$ag_stop" --conversation-id "$conversation_id"
    else
      "$ag_stop"
    fi
    ;;
  "")
    [[ -n "$request" ]] || { usage >&2; exit 1; }
    send_prompt "$(delegate_prompt)"
    ;;
  *)
    echo "unknown mode: $mode" >&2
    exit 1
    ;;
esac
