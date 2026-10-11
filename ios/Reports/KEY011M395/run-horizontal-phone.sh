#!/bin/zsh
set -euo pipefail
cd '/Users/u_mo_c/Documents/taption studio'
source ios/Scripts/build_lock.sh
export TAPTION_BUILD_LOCK_TIMEOUT=20
taption_build_lock_acquire || exit 1
set +e
xcodebuild test-without-building -test-timeouts-enabled NO -project ios/taption.xcodeproj -scheme Taption -configuration Debug -destination 'platform=iOS Simulator,id=DBF0A437-57FB-44A4-BDCC-80A0C2A74CF8' -derivedDataPath /tmp/taption-rev007m364-sim -parallel-testing-enabled NO -collect-test-diagnostics never -resultBundlePath ios/Reports/KEY011M395/horizontal-phone.xcresult '-only-testing:TaptionUITests/RemoteControlUITests/testRemoteControlSession()' -skip-testing:TaptionTests SWIFT_VERSION=5 OTHER_SWIFT_FLAGS='-Xfrontend -disable-sandbox -Xfrontend -enable-experimental-feature -Xfrontend Lifetimes -enable-bare-slash-regex' COMPILER_INDEX_STORE_ENABLE=NO > ios/Reports/KEY011M395/horizontal-phone.log 2>&1
run_exit=$?
print "$run_exit" > ios/Reports/KEY011M395/horizontal-phone.exit
taption_build_lock_release
exit "$run_exit"
