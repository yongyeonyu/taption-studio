#!/usr/bin/env bash
set -euo pipefail

IOS_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
REPO_DIR="$(cd "$IOS_DIR/.." && pwd)"

required_files=(
  "$REPO_DIR/AGENTS.md"
  "$REPO_DIR/docs/README.md"
  "$REPO_DIR/docs/workflow_operations/AGENT_HARNESS.md"
  "$REPO_DIR/docs/planning_queue/ACTION_ITEMS.md"
  "$REPO_DIR/docs/quality_validation/VALIDATION.md"
  "$REPO_DIR/docs/workflow_operations/HANDOFF.md"
  "$REPO_DIR/docs/quality_validation/test_result.md"
  "$REPO_DIR/docs/nle_engine/optimize.md"
)

for file in "${required_files[@]}"; do
  if [[ ! -f "$file" ]]; then
    echo "Missing harness file: ${file#$REPO_DIR/}" >&2
    exit 1
  fi
done

require_reference() {
  local file="$1"
  local pattern="$2"
  local label="$3"

  if ! grep -Fq "$pattern" "$file"; then
    echo "Missing $label reference in ${file#$REPO_DIR/}: $pattern" >&2
    exit 1
  fi
}

require_reference "$REPO_DIR/docs/README.md" "AGENT_HARNESS.md" "docs hub"
require_reference "$REPO_DIR/AGENTS.md" "docs/workflow_operations/AGENT_HARNESS.md" "bootstrap"
require_reference "$REPO_DIR/docs/quality_validation/VALIDATION.md" "check_agent_harness.sh" "validation"
require_reference "$REPO_DIR/docs/workflow_operations/HANDOFF.md" "docs/workflow_operations/AGENT_HARNESS.md" "handoff"
require_reference "$REPO_DIR/docs/workflow_operations/AGENT_HARNESS.md" "Completion Contract" "harness completion contract"
require_reference "$REPO_DIR/docs/workflow_operations/AGENT_HARNESS.md" "Source Boundary" "harness source boundary"

echo "Agent harness wiring OK"
