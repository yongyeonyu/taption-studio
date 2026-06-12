#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
LOG_DIR="$ROOT_DIR/Reports/Logs"
mkdir -p "$LOG_DIR"

# shellcheck disable=SC1091
source "$ROOT_DIR/Scripts/lib/xcode_logging.sh"

cd "$ROOT_DIR"

DESTINATION="${DESTINATION:-platform=iOS Simulator,name=iPad Air 11-inch (M4),OS=26.5}"
TEST_FILTER="${TEST_FILTER:-TaptionUITests/TaptionUITests/testEditorAutomationIdentifiersExist}"
LOG_PATH="${UI_TEST_LOG_PATH:-$LOG_DIR/ui-tests.log}"

run_xcodebuild_quiet "$LOG_PATH" \
  -project taption.xcodeproj \
  -scheme Taption \
  -destination "$DESTINATION" \
  -parallel-testing-enabled NO \
  -jobs 2 \
  -only-testing:"$TEST_FILTER" \
  test
