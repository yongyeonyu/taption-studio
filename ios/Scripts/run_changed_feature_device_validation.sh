#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
REPO_ROOT="$(cd "$ROOT_DIR/.." && pwd)"

python3 "$ROOT_DIR/Scripts/run_changed_feature_device_validation.py" --repo-root "$REPO_ROOT" "$@"
