#!/bin/zsh
set -euo pipefail
cd '/Users/u_mo_c/Documents/taption studio'
source ios/Scripts/build_lock.sh
export TAPTION_BUILD_LOCK_TIMEOUT=20
taption_build_lock_acquire || exit 1
set +e
xcodebuild test-without-building -test-timeouts-enabled NO -project ios/taption.xcodeproj -scheme Taption -configuration Debug -destination 'platform=iOS Simulator,id=9A9B8A89-20D0-4E44-BE25-525DEC18107B' -derivedDataPath /tmp/taption-rev007m364-sim -parallel-testing-enabled NO -collect-test-diagnostics never -resultBundlePath ios/Reports/KEY011M395/horizontal-ipad.xcresult '-only-testing:TaptionUITests/RemoteControlUITests/testRemoteControlSession()' -skip-testing:TaptionTests SWIFT_VERSION=5 OTHER_SWIFT_FLAGS='-Xfrontend -disable-sandbox -Xfrontend -enable-experimental-feature -Xfrontend Lifetimes -enable-bare-slash-regex' COMPILER_INDEX_STORE_ENABLE=NO > ios/Reports/KEY011M395/horizontal-ipad.log 2>&1
run_exit=$?
print "$run_exit" > ios/Reports/KEY011M395/horizontal-ipad.exit
taption_build_lock_release
exit "$run_exit"
