#!/bin/zsh
# Fails when the Release app overflows the device main stack on opening media.
#
# A device main thread has about 1 MB of stack and the simulator has 8 MB, so a
# simulator UI test cannot show this overflow. Build 360 reached TestFlight that
# way and crashed on opening any media. This gate runs the Release app on a
# simulator with its LC_MAIN stack size lowered, under the owner-aware build lock.
#
# TaptionEditorTestSupport does not compile in Release, so the UI test runner is
# built in Debug and pointed at the Release app.
#
# Usage: ios/Scripts/check_release_stack.sh [--stack-kb N] [--simulator UDID] [--only-testing ID]...
# Exit codes: 0 pass, 1 build or setup failure, 2 usage, 3 lock, 30 app crashed, 31 test failed or did not run.

set -uo pipefail

SCRIPT_DIR="${0:A:h}"
IOS_DIR="${SCRIPT_DIR:h}"
# 1008 KB is the device stack. The 112 KB gap is the required headroom.
STACK_KB=896
SIMULATOR="${TAPTION_STACK_GATE_SIMULATOR:-}"
SIMULATOR_SET="${TAPTION_STACK_GATE_SIMULATOR_SET:-}"
SIMCTL=(xcrun simctl)
XCODE_SIM_SET_FLAGS=()
if [[ -n "$SIMULATOR_SET" ]]; then
  if [[ "$SIMULATOR_SET" != /Volumes/* || ! -d "$SIMULATOR_SET" ]]; then
    echo "TAPTION_STACK_GATE_SIMULATOR_SET must be an existing external directory." >&2
    exit 1
  fi
  SIMCTL=(xcrun simctl --set "$SIMULATOR_SET")
  XCODE_SIM_SET_FLAGS=("-DVTSimulatorSetLocation=$SIMULATOR_SET")
fi
TESTS=()
while [[ $# -gt 0 ]]; do
  case "$1" in
    --stack-kb) STACK_KB="$2"; shift 2 ;;
    --simulator) SIMULATOR="$2"; shift 2 ;;
    --only-testing) TESTS+=("$2"); shift 2 ;;
    -h|--help) sed -n '2,13p' "${0:A}"; exit 0 ;;
    *) echo "unknown option: $1" >&2; exit 2 ;;
  esac
done
(( ${#TESTS} )) || TESTS=(TaptionUITests/HelpPracticeUITests/testAFirstStartGoesFromWelcomeToTheFirstRunSteps)

if [[ -z "$SIMULATOR" ]]; then
  SIMULATOR="$("${SIMCTL[@]}" list devices available -j | /usr/bin/python3 -I -c '
import json, sys
runtimes = json.load(sys.stdin)["devices"]
for runtime in sorted((r for r in runtimes if "iOS" in r), reverse=True):
    for device in runtimes[runtime]:
        if device["name"].startswith("iPad"):  # app target is iPad-only (00.03.63)
            print(device["udid"]); raise SystemExit
')"
fi
if [[ -z "$SIMULATOR" ]]; then
  echo "No available iPad simulator." >&2
  exit 1
fi

DERIVED_DATA="${TAPTION_STACK_GATE_DERIVED_DATA:-}"
source "$SCRIPT_DIR/lib/work_volume.sh"
taption_require_external_dir TAPTION_STACK_GATE_DERIVED_DATA "$DERIVED_DATA" || exit 1
mkdir -p "$DERIVED_DATA"
WORK_DIR="$(mktemp -d "${DERIVED_DATA%/}-run.XXXXXX")"
LOG_DIR="${TAPTION_LOG_DIR:-$IOS_DIR/Reports/Logs}"
mkdir -p "$LOG_DIR"
BUILD_LOG="$LOG_DIR/release-stack-gate-build.log"
TEST_LOG="$LOG_DIR/release-stack-gate-test.log"
RESULT="$WORK_DIR/result.xcresult"
COMMON_FLAGS=(
  -project taption.xcodeproj -scheme Taption
  -destination "platform=iOS Simulator,id=$SIMULATOR"
  -derivedDataPath "$DERIVED_DATA"
  -skipPackagePluginValidation -skipMacroValidation
  -onlyUsePackageVersionsFromResolvedFile
  SWIFT_VERSION=5 COMPILER_INDEX_STORE_ENABLE=NO
  "OTHER_SWIFT_FLAGS=-Xfrontend -disable-sandbox -Xfrontend -enable-experimental-feature -Xfrontend Lifetimes -enable-bare-slash-regex"
)

source "$SCRIPT_DIR/build_lock.sh"
taption_build_lock_acquire || exit 3
cd "$IOS_DIR"
# INCBLD1212: the Debug build-for-testing below is incremental; clear a stale
# build before reusing the lane.
python3 "$SCRIPT_DIR/incremental_build_guard.py" --derived-data "$DERIVED_DATA" || exit 1

echo "Release stack gate: ${STACK_KB} KB on simulator $SIMULATOR"
if ! xcodebuild build "${COMMON_FLAGS[@]}" "${XCODE_SIM_SET_FLAGS[@]}" -configuration Release > "$BUILD_LOG" 2>&1; then
  echo "Release build failed (log: $BUILD_LOG)" >&2
  exit 1
fi
if ! xcodebuild build-for-testing "${COMMON_FLAGS[@]}" "${XCODE_SIM_SET_FLAGS[@]}" -configuration Debug >> "$BUILD_LOG" 2>&1; then
  echo "UI test runner build failed (log: $BUILD_LOG)" >&2
  exit 1
fi

APP="$WORK_DIR/Taption.app"
cp -R "$DERIVED_DATA/Build/Products/Release-iphonesimulator/Taption.app" "$APP"
XCTESTRUN="$DERIVED_DATA/Build/Products/release-stack-gate.xctestrun"
SOURCE_XCTESTRUN="$(ls -t "$DERIVED_DATA"/Build/Products/Taption_*.xctestrun | head -1)"
if ! /usr/bin/python3 -I "$SCRIPT_DIR/lib/release_stack_gate.py" \
     "$APP/Taption" "$((STACK_KB * 1024))" "$SOURCE_XCTESTRUN" "$XCTESTRUN" "$APP"; then
  echo "Could not prepare the stack-limited app." >&2
  exit 1
fi
codesign --force --sign - --preserve-metadata=entitlements "$APP/Taption" >/dev/null 2>&1

"${SIMCTL[@]}" boot "$SIMULATOR" 2>/dev/null
"${SIMCTL[@]}" bootstatus "$SIMULATOR" -b >/dev/null
"${SIMCTL[@]}" uninstall "$SIMULATOR" com.taption.studio 2>/dev/null

ONLY_TESTING=()
for test in "${TESTS[@]}"; do ONLY_TESTING+=("-only-testing:$test"); done
xcodebuild test-without-building -xctestrun "$XCTESTRUN" \
  -destination "platform=iOS Simulator,id=$SIMULATOR" \
  -resultBundlePath "$RESULT" "${XCODE_SIM_SET_FLAGS[@]}" "${ONLY_TESTING[@]}" > "$TEST_LOG" 2>&1
TEST_STATUS=$?
taption_build_lock_release

if grep -q 'com.taption.studio crashed in' "$TEST_LOG"; then
  grep -E 'com.taption.studio crashed in' "$TEST_LOG" | sed 's/^.*error: //' | sort -u | head -8 >&2
  echo "FAILED: the Release app crashed under a ${STACK_KB} KB main stack (log: $TEST_LOG)." >&2
  rm -rf "$WORK_DIR"
  exit 30
fi
PASSED="$(grep -cE "^Test Case .* passed" "$TEST_LOG")"
if [[ "$TEST_STATUS" -ne 0 || "$PASSED" -lt "${#TESTS}" ]]; then
  echo "FAILED: no crash, but the tests did not all pass (${PASSED}/${#TESTS}, log: $TEST_LOG)." >&2
  rm -rf "$WORK_DIR"
  exit 31
fi
rm -rf "$WORK_DIR"
echo "Release stack gate passed: ${PASSED} test(s) at ${STACK_KB} KB."
