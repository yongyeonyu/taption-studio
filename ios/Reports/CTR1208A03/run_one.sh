#!/bin/zsh
# CTR1208A03: Cohere settings UI tests on the task's iPad simulator.
# Usage: run_one.sh <label> <TaptionTests suite or suite/test>; sets the diarizer proof flag
WT=/Volumes/CTR1208A03/wt
R="$WT/ios/Reports/CTR1208A03"
V=/Volumes/CTR1208A03
SIM=A452D181-D3E8-487A-BAD5-FAC480FB156C
PHASE="$1"; METHOD="$2"
cd "$WT/ios" || exit 1
[[ -d "$V" ]] || { echo "work volume missing"; exit 3; }
[[ -e "$R/$PHASE.xcresult" ]] && { echo "exists: $PHASE"; exit 2; }
export TMPDIR=$V/tmp TAPTION_BUILD_LOCK_TIMEOUT=28800
export TEST_RUNNER_TAPTION_DIARIZER_DOWNLOAD_PROOF=1
[[ -n "$4" ]] && export TEST_RUNNER_TAPTION_COHERE_EXPECT="$4"
source Scripts/build_lock.sh
taption_build_lock_acquire || exit 1
echo "lock acquired $(date) load=$(uptime | sed 's/.*averages: //')" > "$R/$PHASE.status"
xcodebuild test -project taption.xcodeproj -scheme Taption -configuration Debug \
  -destination "platform=iOS Simulator,id=$SIM" -derivedDataPath $V/dd \
  -onlyUsePackageVersionsFromResolvedFile -skipPackagePluginValidation -skipMacroValidation \
  -parallel-testing-enabled NO -resultBundlePath "$R/$PHASE.xcresult" \
  "-only-testing:TaptionTests/$METHOD" \
  SWIFT_VERSION=5 \
  OTHER_SWIFT_FLAGS='-Xfrontend -disable-sandbox -Xfrontend -enable-experimental-feature -Xfrontend Lifetimes -enable-bare-slash-regex' \
  COMPILER_INDEX_STORE_ENABLE=NO COMPILATION_CACHE_ENABLE_CACHING=NO \
  > "$R/$PHASE.log" 2>&1
echo "exit=$? load=$(uptime | sed 's/.*averages: //')" >> "$R/$PHASE.log"
taption_build_lock_release
grep -aE " error: |\*\* TEST|exit=|Test Case .*(passed|failed)|Executed [0-9]+ test|✘|✔ Test|Test run with|FLUIDAUDIO_PROOF|BUILTIN_COMPARISON" "$R/$PHASE.log" | cut -c1-400 | sort -u | head -40
