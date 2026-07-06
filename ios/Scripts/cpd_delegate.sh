#!/usr/bin/env bash
set -euo pipefail

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
workspace_root="$(cd "$script_dir/../.." && pwd)"

exec "$workspace_root/docs/agent_communication/scripts/cpd_delegate.sh" "$@"
