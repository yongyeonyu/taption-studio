#!/usr/bin/env bash
set -euo pipefail

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
if workspace_root="$(git -C "$script_dir" rev-parse --show-toplevel 2>/dev/null)"; then
  :
else
  workspace_root="$(cd "$script_dir/../.." && pwd)"
fi

exec "$workspace_root/docs/agent_communication/scripts/jammini_watchdog.sh" "$@"
