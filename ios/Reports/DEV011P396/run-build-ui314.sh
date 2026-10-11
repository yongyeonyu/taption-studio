#!/bin/zsh
set -euo pipefail
cd '/Users/u_mo_c/Documents/taption studio'
source ios/Scripts/build_lock.sh
export TAPTION_BUILD_LOCK_TIMEOUT=300
taption_build_lock_acquire || exit 1
set +e
xcodebuild build-for-testing -project ios/taption.xcodeproj -scheme Taption -configuration Debug -destination 'platform=iOS,id=00008112-000964980E45401E' -derivedDataPath /tmp/taption-dev010p372-device -jobs 2 -parallel-testing-enabled NO -collect-test-diagnostics never -skipPackagePluginValidation -skipMacroValidation -resultBundlePath ios/Reports/DEV011P396/build-ui314.xcresult '-only-testing:TaptionUITests/RemoteControlUITests/testRemoteControlSession()' -skip-testing:TaptionTests SWIFT_VERSION=5 OTHER_SWIFT_FLAGS='-Xfrontend -disable-sandbox -Xfrontend -enable-experimental-feature -Xfrontend Lifetimes -enable-bare-slash-regex' COMPILER_INDEX_STORE_ENABLE=NO > ios/Reports/DEV011P396/build-ui314.log 2>&1
build_exit=$?
print "$build_exit" > ios/Reports/DEV011P396/build-ui314.exit
taption_build_lock_release
exit "$build_exit"
