#!/usr/bin/env bash
set -euo pipefail

usage() {
  cat <<'EOF'
Usage:
  docs/agent_communication/scripts/cpd_delegate.sh --status
  docs/agent_communication/scripts/cpd_delegate.sh --bootstrap [--dry-run]
  docs/agent_communication/scripts/cpd_delegate.sh --probe [--dry-run]
  docs/agent_communication/scripts/cpd_delegate.sh --role <role> --request <text> [--scope <text>] [--file <path> ...] [--dry-run]

Examples:
  docs/agent_communication/scripts/cpd_delegate.sh --status
  docs/agent_communication/scripts/cpd_delegate.sh --role 크피디 --scope "changed files" --request "false confidence risk만 검토" --file "path/to/file"
  docs/agent_communication/scripts/cpd_delegate.sh --probe  # explicit connectivity diagnostic only

Environment:
  CLAUDE_CODE_BIN            Override Claude Code executable path.
  KPD_ALLOWED_TOOLS          Comma-separated Claude Code tools to allow. Default: Read,Grep,Glob
  KPD_DISALLOWED_TOOLS       Comma-separated Claude Code tools to deny. Default: Bash,Edit,Write
EOF
}

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
agent_root="$(cd "$script_dir/.." && pwd)"
workspace_root="$(git -C "$script_dir" rev-parse --show-toplevel 2>/dev/null || printf '%s' "$(cd "$agent_root/../.." && pwd)")"
handoff_root="$workspace_root/docs/agent_communication/sentinel"
handoffs_dir="$handoff_root/handoffs"
handoff_index="$handoff_root/handoff.md"
runtime_dir="$workspace_root/docs/agent_communication/runtime/cpd"

mode=""
role="크피디"
request=""
scope=""
dry_run=0
files=()

claude_bin() {
  if [[ -n "${CLAUDE_CODE_BIN:-}" && -x "${CLAUDE_CODE_BIN:-}" ]]; then
    printf '%s\n' "$CLAUDE_CODE_BIN"
    return 0
  fi
  if command -v claude >/dev/null 2>&1; then
    command -v claude
    return 0
  fi
  if [[ -x "$HOME/.local/bin/claude" ]]; then
    printf '%s\n' "$HOME/.local/bin/claude"
    return 0
  fi
  return 1
}

json_result_to_stdout() {
  local json_path="$1"
  python3 - "$json_path" <<'PY'
import json
import sys
from pathlib import Path

path = Path(sys.argv[1])
payload = json.loads(path.read_text(encoding="utf-8"))
if payload.get("is_error") or payload.get("subtype") != "success":
    print(payload.get("result") or payload.get("error") or "Claude Code returned an error.", file=sys.stderr)
    sys.exit(2)
print(payload.get("result", ""))
PY
}

slugify() {
  local value="$1"
  printf '%s' "$value" \
    | tr '[:upper:]' '[:lower:]' \
    | sed -E 's/[^a-z0-9가-힣._-]+/-/g; s/^-+//; s/-+$//; s/-{2,}/-/g' \
    | cut -c 1-48
}

prompt_file_list() {
  if (( ${#files[@]} == 0 )); then
    printf '(none)\n'
    return
  fi
  local file
  for file in "${files[@]}"; do
    printf -- '- `%s`\n' "$file"
  done
}

delegate_prompt() {
  cat <<EOF
DEX_TASK_PACKET
프로젝트: ${workspace_root}
역할: ${role}
범위: ${scope:-bounded support slice}
요청: ${request}

너의 로컬 이름은 크피디(KPD)다. 너는 Claude Code CLI로 실행되는 구현·통합 delegate다.

HANDOFF_CONTRACT:
1. 요청 범위 안에서 source 수정, branch 관리, merge/rebase, version bump,
   main commit/push와 worktree clean을 수행할 수 있다.
2. 반환 첫 줄은 반드시 DEX_REVIEW_READY 로 시작한다.
3. 요청 범위를 넓히지 말고, 기존 dirty worktree는 owner-approved scope 밖에서
   보존한다.
5. 사용자에게 보이는 앱 문구는 English 유지한다.
6. release 판단은 오너가 맡고, KPD는 요청된 버전 범프와 main integration만 수행한다.
7. recurring timer, background watcher, idle ping을 만들지 않는다.

먼저 읽을 파일:
1. AGENTS.md
2. docs/agent_communication/README.md
3. docs/handoff/README.md
4. docs/handoff/DEX_handoff.md

대상 파일:
$(prompt_file_list)

반환 형식:
DEX_REVIEW_READY
역할: ${role}
범위: ${scope:-bounded support slice}
읽은 파일:
결론:
findings:
defer:
덱스 확인 포인트:
EOF
}

bootstrap_prompt() {
  cat <<EOF
너의 로컬 이름은 크피디(KPD)다.
Taption 프로젝트에서 Codex(덱스)의 구현·통합 delegate로 동작할 수 있는지 확인한다.
AGENTS.md, docs/agent_communication/README.md, docs/handoff/README.md,
docs/handoff/DEX_handoff.md를 읽고, 파일 수정 없이 stdout으로만 답한다.
반환 첫 줄은 DEX_REVIEW_READY 로 시작한다.
결론에는 Claude Code CLI 통신 가능 여부와 읽은 파일을 한 줄로 요약한다.
EOF
}

probe_prompt() {
  delegate_prompt
}

call_claude_json() {
  local prompt="$1"
  local bin="$2"
  local json_path="$3"
  local err_path="$4"
  local allowed_tools="${KPD_ALLOWED_TOOLS:-Read,Grep,Glob,Bash,Edit,Write}"
  local disallowed_tools="${KPD_DISALLOWED_TOOLS:-}"
  local args=(-p --output-format json --add-dir "$workspace_root")
  if [[ -n "$allowed_tools" ]]; then
    args+=(--allowedTools "$allowed_tools")
  fi
  if [[ -n "$disallowed_tools" ]]; then
    args+=(--disallowedTools "$disallowed_tools")
  fi
  printf '%s' "$prompt" | "$bin" "${args[@]}" >"$json_path" 2>"$err_path"
}

write_handoff() {
  local result="$1"
  local run_id="$2"
  local rel_path="$3"
  local out_path="$4"
  local json_path="$5"
  local markerless="$result"
  if [[ "$markerless" == DEX_REVIEW_READY* ]]; then
    markerless="${markerless#DEX_REVIEW_READY}"
    markerless="${markerless#$'\n'}"
  fi

  {
    printf 'DEX_REVIEW_READY\n'
    printf 'SOURCE=크피디 Claude Code\n'
    printf 'RUN_ID=%s\n' "$run_id"
    printf 'TIMESTAMP=%s\n' "$(date -u +%Y-%m-%dT%H:%M:%SZ)"
    printf 'JSON_RESULT=%s\n' "$json_path"
    printf '\n'
    printf '%s\n' "$markerless"
  } >"$out_path"

  python3 - "$handoff_index" "$rel_path" "$workspace_root" "$scope" <<'PY'
from pathlib import Path
import sys
from datetime import datetime, timezone

index = Path(sys.argv[1])
rel_path = sys.argv[2]
workspace_root = sys.argv[3]
scope = sys.argv[4] or "bounded support slice"
text = index.read_text(encoding="utf-8") if index.exists() else "# Sentinel Handoffs Index\n\n"
stamp = datetime.now(timezone.utc).strftime("%Y-%m-%d %H:%M UTC")
entry = f"- **Latest KPD Handoff**: [{rel_path}](file://{workspace_root}/{rel_path}) ({stamp} - {scope}; DEX_REVIEW_READY)\n"
lines = text.splitlines(keepends=True)
lines = [
    line.replace("- **Latest KPD Handoff**:", "- **Previous KPD Handoff**:", 1)
    if line.startswith("- **Latest KPD Handoff**:")
    else line
    for line in lines
]
insert_at = 0
for idx, line in enumerate(lines):
    if line.startswith("- "):
        insert_at = idx
        break
else:
    insert_at = len(lines)
if insert_at > 0 and lines[insert_at - 1].strip():
    entry = "\n" + entry
lines.insert(insert_at, entry)
index.write_text("".join(lines), encoding="utf-8")
PY
}

run_status() {
  local bin
  if ! bin="$(claude_bin)"; then
    printf 'status=no-claude-code\n'
    printf 'expected_path=%s\n' "$HOME/.local/bin/claude"
    return 1
  fi
  printf 'status=ready\n'
  printf 'agent_name=크피디\n'
  printf 'transport=repository-script-one-shot\n'
  printf 'recurring_automation=disabled\n'
  printf 'legacy_outbox=read-only\n'
  printf 'claude_path=%s\n' "$bin"
  printf 'claude_version=%s\n' "$("$bin" --version 2>/dev/null | head -n 1)"
  printf 'workspace_root=%s\n' "$workspace_root"
  printf 'handoffs_dir=%s\n' "$handoffs_dir"
}

run_prompt() {
  local prompt="$1"
  local bin
  if ! bin="$(claude_bin)"; then
    printf 'cpd_delegate: Claude Code executable not found. Set CLAUDE_CODE_BIN or add ~/.local/bin to PATH.\n' >&2
    return 1
  fi

  mkdir -p "$handoffs_dir" "$runtime_dir"
  local run_id slug json_path err_path result rel_path out_path
  run_id="$(date -u +%Y%m%dT%H%M%SZ)-cpd"
  slug="$(slugify "${scope:-${role:-cpd}}")"
  [[ -n "$slug" ]] || slug="handoff"
  json_path="$runtime_dir/$run_id.json"
  err_path="$runtime_dir/$run_id.err"
  rel_path="docs/agent_communication/sentinel/handoffs/$run_id-$slug.md"
  out_path="$workspace_root/$rel_path"

  if (( dry_run )); then
    printf '%s\n' "$prompt"
    return 0
  fi

  if ! call_claude_json "$prompt" "$bin" "$json_path" "$err_path"; then
    printf 'cpd_delegate: Claude Code call failed. stderr=%s json=%s\n' "$err_path" "$json_path" >&2
    return 1
  fi
  if ! result="$(json_result_to_stdout "$json_path")"; then
    printf 'cpd_delegate: Claude Code returned an error. stderr=%s json=%s\n' "$err_path" "$json_path" >&2
    return 1
  fi
  write_handoff "$result" "$run_id" "$rel_path" "$out_path" "$json_path"
  printf 'handoff=%s\n' "$out_path"
  printf 'json_result=%s\n' "$json_path"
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
    --bootstrap)
      mode="bootstrap"
      shift
      ;;
    --probe)
      mode="probe"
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
    *)
      echo "unknown argument: $1" >&2
      usage >&2
      exit 1
      ;;
  esac
done

case "$mode" in
  status)
    run_status
    ;;
  bootstrap)
    scope="cpd bootstrap"
    request="Claude Code communication bootstrap"
    run_prompt "$(bootstrap_prompt)"
    ;;
  probe)
    scope="cpd handoff probe"
    request="통신 확인용 handoff probe. 코드/앱 파일은 수정하지 말고 AGENTS.md 첫 부분만 확인한 뒤 DEX_REVIEW_READY 형식으로 반환."
    run_prompt "$(probe_prompt)"
    ;;
  "")
    [[ -n "$request" ]] || { usage >&2; exit 1; }
    run_prompt "$(delegate_prompt)"
    ;;
  *)
    echo "unknown mode: $mode" >&2
    exit 1
    ;;
esac
