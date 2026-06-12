#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
LOG_DIR="$ROOT_DIR/Reports/Logs"
mkdir -p "$LOG_DIR"

cd "$ROOT_DIR"

# shellcheck disable=SC1091
source "$ROOT_DIR/Scripts/lib/xcode_logging.sh"

FIXTURE_STATUS="not_run"
BUILD_STATUS="not_run"
TEST_STATUS="not_run"
SNAPSHOT_STATUS="not_run"
VERSION_STATUS="not_run"
UI_TEST_STATUS="not_run"

if Scripts/check_local_fixtures.sh > "$LOG_DIR/local-fixtures.log" 2>&1; then
  FIXTURE_STATUS="ok"
else
  FIXTURE_STATUS="failed"
fi

if Scripts/validate_version.sh > "$LOG_DIR/version-check.log" 2>&1; then
  VERSION_STATUS="ok"
else
  VERSION_STATUS="failed"
fi

if run_xcodebuild_quiet "$LOG_DIR/unit-tests.log" \
  -project taption.xcodeproj \
  -scheme Taption \
  -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' \
  -only-testing:TaptionTests \
  test; then
  TEST_STATUS="unit_ok"
else
  TEST_STATUS="unit_failed"
fi

if Scripts/build_simulator.sh > "$LOG_DIR/simulator-build.log" 2>&1; then
  BUILD_STATUS="ok"
else
  BUILD_STATUS="failed"
fi

if Scripts/run_ui_tests.sh > "$LOG_DIR/ui-tests-runner.log" 2>&1; then
  UI_TEST_STATUS="ok"
else
  UI_TEST_STATUS="failed"
fi

if Scripts/capture_simulator_snapshot.sh > "$LOG_DIR/simulator-snapshot.log" 2>&1; then
  SNAPSHOT_STATUS="ok"
else
  SNAPSHOT_STATUS="failed"
fi

WORK_SUMMARY="${WORK_SUMMARY:-progress checkpoint}"
WORK_RESULT="version=${VERSION_STATUS}, fixture=${FIXTURE_STATUS}, test=${TEST_STATUS}, ui_test=${UI_TEST_STATUS}, build=${BUILD_STATUS}, snapshot=${SNAPSHOT_STATUS}"
NEEDS_REVIEW="${NEEDS_REVIEW:-check latest snapshot and next action item}"
BUILD_STATUS="$BUILD_STATUS"
TEST_STATUS="$TEST_STATUS"
DEVICE_STATUS="${DEVICE_STATUS:-simulator snapshot path used}"
HELP_STATUS="${HELP_STATUS:-not changed}"
MONETIZATION_STATUS="${MONETIZATION_STATUS:-not changed}"
FIXTURE_STATUS="$FIXTURE_STATUS"
SNAPSHOT_STATUS="$SNAPSHOT_STATUS"
NEXT_TASK="${NEXT_TASK:-see ACTION_ITEMS.md top unchecked item}"

export WORK_SUMMARY WORK_RESULT NEEDS_REVIEW BUILD_STATUS TEST_STATUS
export DEVICE_STATUS HELP_STATUS MONETIZATION_STATUS FIXTURE_STATUS SNAPSHOT_STATUS NEXT_TASK

Scripts/write_morning_report.sh

if [[ "$VERSION_STATUS" != "ok" || "$FIXTURE_STATUS" != "ok" || "$TEST_STATUS" != "unit_ok" || "$BUILD_STATUS" != "ok" || "$UI_TEST_STATUS" != "ok" || "$SNAPSHOT_STATUS" != "ok" ]]; then
  exit 1
fi

echo "Progress checkpoint completed."
