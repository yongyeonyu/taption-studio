#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
LOG_DIR="$ROOT_DIR/Reports/Logs"
mkdir -p "$LOG_DIR"

cd "$ROOT_DIR"

DESTINATION="${DESTINATION:-platform=iOS Simulator,name=iPad Air 11-inch (M4),OS=26.5}"
TEST_FILTER="${TEST_FILTER:-TaptionUITests/TaptionUITests/testEditorAutomationIdentifiersExist}"
LOG_PATH="${UI_TEST_LOG_PATH:-$LOG_DIR/ui-tests.log}"

xcodebuild test \
  -project Taption.xcodeproj \
  -scheme Taption \
  -destination "$DESTINATION" \
  -parallel-testing-enabled NO \
  -jobs 2 \
  -only-testing:"$TEST_FILTER" > "$LOG_PATH" 2>&1
