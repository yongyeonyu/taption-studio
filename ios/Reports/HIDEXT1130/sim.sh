#!/bin/zsh
# HIDEXT1130: BUG-007 on the simulator in the Taption Tests host, with the app's automation log.
# Usage: sim.sh <name> [build]
set -uo pipefail
ROOT="/Users/u_mo_c/Documents/taption studio"; R="$ROOT/ios/Reports/HIDEXT1130"; F="$ROOT/ios/Reports/Fixtures"
SIM=$(cat "$R/sim-udid.txt"); DD=/Volumes/QUEHDR1125/dd-sim; NAME=$1
cd "$ROOT/ios"
source Scripts/build_lock.sh
export TAPTION_BUILD_LOCK_TIMEOUT=14400 TMPDIR=/Volumes/QUEHDR1125/tmp LLVM_CAS_MAX_MAPPING_SIZE=4294967296
FLAGS=(-skipPackagePluginValidation -skipMacroValidation SWIFT_VERSION=5
  OTHER_SWIFT_FLAGS='-Xfrontend -disable-sandbox -Xfrontend -enable-experimental-feature -Xfrontend Lifetimes -enable-bare-slash-regex'
  COMPILER_INDEX_STORE_ENABLE=NO)
taption_build_lock_acquire || exit 1
xcrun simctl boot "$SIM" 2>/dev/null; xcrun simctl bootstatus "$SIM" -b >/dev/null 2>&1
if [[ "${2:-}" == build ]]; then
  echo "$NAME build start $(date -u +%FT%TZ) head=$(git rev-parse --short HEAD) load=$(uptime | sed 's/.*averages: //')" | tee -a "$R/meta.txt"
  xcodebuild build-for-testing -project taption.xcodeproj -scheme TaptionPhysicalUITests -configuration Debug \
    -destination "platform=iOS Simulator,id=$SIM" -derivedDataPath $DD "${FLAGS[@]}" > "$R/$NAME-build.log" 2>&1
  rc=$?; echo "$NAME build exit=$rc $(date -u +%FT%TZ)" | tee -a "$R/meta.txt"
  grep -E "(: error:|\*\* TEST BUILD)" "$R/$NAME-build.log" | sort -u | head
  (( rc == 0 )) || { taption_build_lock_release; exit $rc; }
  xcrun simctl install "$SIM" "$DD/Build/Products/Debug-iphonesimulator/Taption Tests.app" && echo "installed" | tee -a "$R/meta.txt"
fi
C=$(xcrun simctl get_app_container "$SIM" com.taption.studio.tests data)
mkdir -p "$C/Documents/test" && cp "$F/no_audio_fallback_8s.mp4" "$F/no_audio_fallback_8s.srt" "$C/Documents/test/"
XR=$(ls -t $DD/Build/Products/TaptionPhysicalUITests*iphonesimulator*.xctestrun | head -1)
rm -rf "$R/$NAME.xcresult"
export TEST_RUNNER_UI_TEST_HOST_BUNDLE_ID=com.taption.studio.tests
export TEST_RUNNER_TAPTION_XCUI_STAGED_MEDIA_FILENAME=no_audio_fallback_8s.mp4 TEST_RUNNER_TAPTION_XCUI_STAGED_SUBTITLE_FILENAME=no_audio_fallback_8s.srt TEST_RUNNER_TAPTION_XCUI_STAGED_DURATION_SECONDS=8
echo "$NAME test start $(date -u +%FT%TZ)" | tee -a "$R/meta.txt"
xcodebuild test-without-building -xctestrun "$XR" -destination "platform=iOS Simulator,id=$SIM" -parallel-testing-enabled NO \
  -resultBundlePath "$R/$NAME.xcresult" \
  "-only-testing:TaptionUITests/TaptionUITests/testPhysicalDeviceSystemKeyboardHideExitsSubtitleEditingOnce" > "$R/$NAME.log" 2>&1
rc=$?; echo "$NAME test exit=$rc $(date -u +%FT%TZ)" | tee -a "$R/meta.txt"
C=$(xcrun simctl get_app_container "$SIM" com.taption.studio.tests data)
mkdir -p "$R/$NAME-automation"; cp -R "$C/tmp/TaptionTemporaryWorkspace/Diagnostics/Automation/." "$R/$NAME-automation/" 2>/dev/null
ls "$R/$NAME-automation" | head -3
grep -E "Test Case .*(passed|failed)|error:|\*\* TEST" "$R/$NAME.log" | cut -c1-400 | tail -6
taption_build_lock_release
echo "sim.sh finished $(date -u +%FT%TZ)"
