#!/bin/zsh
set -euo pipefail
cd '/Users/u_mo_c/Documents/taption studio'
source ios/Scripts/build_lock.sh
export TAPTION_BUILD_LOCK_TIMEOUT=20
taption_build_lock_acquire || exit 1
report=ios/Reports/LOG011R400
selectors=()
while IFS= read -r selector; do selectors+=("-only-testing:$selector"); done < "$report/checkpoint-selectors.txt"
common=(-jobs 2 -project ios/taption.xcodeproj -scheme Taption -configuration Debug -destination 'platform=iOS Simulator,id=9A9B8A89-20D0-4E44-BE25-525DEC18107B' -derivedDataPath /tmp/taption-rev007m364-sim -parallel-testing-enabled NO -collect-test-diagnostics never -skipPackagePluginValidation -skipMacroValidation SWIFT_VERSION=5 OTHER_SWIFT_FLAGS='-Xfrontend -disable-sandbox -Xfrontend -enable-experimental-feature -Xfrontend Lifetimes -enable-bare-slash-regex' COMPILER_INDEX_STORE_ENABLE=NO)
set +e
xcodebuild build-for-testing "${common[@]}" "${selectors[@]}" '-only-testing:TaptionUITests/RemoteControlUITests/testRemoteControlSession()' -resultBundlePath "$report/build-checkpoint315.xcresult" > "$report/build-checkpoint315.log" 2>&1
build_exit=$?
print "$build_exit" > "$report/build-checkpoint315.exit"
if (( build_exit != 0 )); then taption_build_lock_release; exit "$build_exit"; fi
xcodebuild test-without-building "${common[@]}" "${selectors[@]}" -skip-testing:TaptionUITests -resultBundlePath "$report/checkpoint315.xcresult" > "$report/checkpoint315.log" 2>&1
run_exit=$?
print "$run_exit" > "$report/checkpoint315.exit"
taption_build_lock_release
exit "$run_exit"
