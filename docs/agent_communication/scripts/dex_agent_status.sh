#!/usr/bin/env bash
set -euo pipefail

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
workspace_root="$(git -C "$script_dir" rev-parse --show-toplevel)"
cd "$workspace_root"

section() {
  printf '\n== %s ==\n' "$1"
}

section "git"
git status --short --branch

section "communication mode"
cat <<'EOF'
transport=repository-script-one-shot
recurring_automation=disabled
heartbeat=disabled
git_outbox=legacy-read-only
request_command=docs/agent_communication/scripts/cpd_delegate.sh --role <role> --scope <scope> --request <request> [--file <path>]
kpd_authority=implementation,merge/rebase,branch-lifecycle,version-bump,main-commit-push,worktree-clean
dex_authority=download,compile,test,device-verification,evidence-reporting
EOF

section "KPD route"
if [[ -x docs/agent_communication/scripts/cpd_delegate.sh ]]; then
  docs/agent_communication/scripts/cpd_delegate.sh --status || true
else
  printf 'status=missing-cpd-delegate\n'
fi

section "Codex worker route"
cat <<'EOF'
send_tool=codex_app.send_message_to_thread
read_tool=codex_app.read_thread
root_integration=019f3344-fd33-7af2-87e6-2ac8d4eec0b7
action_item_intake=019f37a6-0064-7c30-bba8-96b003c42d72
worker_1=019f3489-ba76-7c53-8feb-1084f2e33c5f
worker_2=019f3738-cb43-7b43-a899-4530b889c3d5
worker_3=019f376a-328e-7d11-98d2-d63453af7e09
note=Codex worker send/read is an app-level tool call, not a shell command.
EOF

section "latest handoffs"
handoffs_dir="docs/agent_communication/sentinel/handoffs"
if [[ -d "$handoffs_dir" ]]; then
  find "$handoffs_dir" -maxdepth 1 -type f -name '*.md' -print0 \
    | xargs -0 ls -t 2>/dev/null \
    | head -10 || true
else
  printf 'status=missing-handoffs-dir\n'
fi

section "handoff index"
handoff_index="docs/agent_communication/sentinel/handoff.md"
if [[ -f "$handoff_index" ]]; then
  rg -n "Latest|Previous" "$handoff_index" | head -12 || true
else
  printf 'status=missing-handoff-index\n'
fi

section "Chronicle screen freshness"
chronicle_dir="${TMPDIR:-/tmp}/chronicle/screen_recording"
if [[ -d "$chronicle_dir" ]]; then
  latest_screen="$(find "$chronicle_dir" -maxdepth 1 -type f \( -name '*.jpg' -o -name '*.png' \) -print0 2>/dev/null | xargs -0 ls -t 2>/dev/null | head -1 || true)"
  if [[ -n "$latest_screen" ]]; then
    printf 'latest_screen=%s\n' "$latest_screen"
    stat -f 'latest_screen_mtime=%Sm' "$latest_screen" 2>/dev/null || true
  else
    printf 'status=no-screen-capture-found\n'
  fi
else
  printf 'status=no-chronicle-dir\n'
fi
