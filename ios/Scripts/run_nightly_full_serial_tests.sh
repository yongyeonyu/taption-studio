#!/usr/bin/env bash
set -euo pipefail

# Nightly full-serial TaptionTests runner (DEX-135 lane contract).
#
# Runs the complete unit-test target with parallel testing disabled so the
# result reproduces the KPD-094 closure baseline (serial, single worker),
# writes a dedicated timestamped xcresult bundle, and keeps stdout bounded
# (full xcodebuild output goes to the log file; only the tail is echoed).
# Standalone by design: not wired into any recurring agent runner. Invoke it
# explicitly or from an independently approved nightly scheduler.
#
# Env overrides:
#   SCHEME            (default Taption)
#   DESTINATION       (default iPad Air 11-inch (M4) simulator)
#   TEST_TARGET       (default TaptionTests)
#   LOG_TAIL_LINES    (default 400; bounded stdout tail on completion)
#   NIGHTLY_STAMP     (default UTC now; injectable for deterministic tests)
#   PRINT_NIGHTLY_COMMAND=1  print the resolved command contract as JSON
#                            and exit without running xcodebuild.

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

SCHEME="${SCHEME:-Taption}"
DESTINATION="${DESTINATION:-platform=iOS Simulator,name=iPad Air 11-inch (M4)}"
TEST_TARGET="${TEST_TARGET:-TaptionTests}"
LOG_TAIL_LINES="${LOG_TAIL_LINES:-400}"
NIGHTLY_STAMP="${NIGHTLY_STAMP:-$(date -u +%Y%m%dT%H%M%SZ)}"

RESULT_DIR="$ROOT_DIR/Reports/TestResults"
LOG_DIR="$ROOT_DIR/Reports/Logs"
RESULT_BUNDLE="$RESULT_DIR/nightly-full-serial-$NIGHTLY_STAMP.xcresult"
LOG_FILE="$LOG_DIR/nightly-full-serial-$NIGHTLY_STAMP.log"

XCODEBUILD_ARGS=(
  -project taption.xcodeproj
  -scheme "$SCHEME"
  -destination "$DESTINATION"
  -only-testing:"$TEST_TARGET"
  -parallel-testing-enabled NO
  -resultBundlePath "$RESULT_BUNDLE"
  test
)

if [[ "${PRINT_NIGHTLY_COMMAND:-0}" == "1" ]]; then
  printf '{"command":"xcodebuild'
  for arg in "${XCODEBUILD_ARGS[@]}"; do
    printf ' %s' "$arg"
  done
  printf '","result_bundle":"%s","log_file":"%s","log_tail_lines":%s}\n' \
    "$RESULT_BUNDLE" "$LOG_FILE" "$LOG_TAIL_LINES"
  exit 0
fi

mkdir -p "$RESULT_DIR" "$LOG_DIR"
cd "$ROOT_DIR"

STATUS="ok"
if ! xcodebuild "${XCODEBUILD_ARGS[@]}" > "$LOG_FILE" 2>&1; then
  STATUS="failed"
fi

echo "--- nightly full-serial tail (last $LOG_TAIL_LINES lines) ---"
tail -n "$LOG_TAIL_LINES" "$LOG_FILE"
echo "--- nightly full-serial summary ---"
echo "status=$STATUS"
echo "result_bundle=$RESULT_BUNDLE"
echo "log_file=$LOG_FILE"

[[ "$STATUS" == "ok" ]]
