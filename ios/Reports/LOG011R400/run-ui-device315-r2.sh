#!/bin/zsh
set -euo pipefail
cd '/Users/u_mo_c/Documents/taption studio'
device_id=$(python3 -c 'import json; print(json.load(open("ios/Reports/LOG011R400/device.json"))["udid"])')
source ios/Scripts/build_lock.sh
export TAPTION_BUILD_LOCK_TIMEOUT=300
taption_build_lock_acquire || exit 1
set +e
xcodebuild test-without-building -test-timeouts-enabled NO -xctestrun '/tmp/taption-dev010p372-device/Build/Products/Taption_Taption_iphoneos27.0-arm64.xctestrun' -destination "platform=iOS,id=$device_id" -parallel-testing-enabled NO -collect-test-diagnostics never -resultBundlePath ios/Reports/LOG011R400/ui-readback315-r2.xcresult '-only-testing:TaptionUITests/RemoteControlUITests/testRemoteControlSession()' -skip-testing:TaptionTests SWIFT_VERSION=5 OTHER_SWIFT_FLAGS='-Xfrontend -disable-sandbox -Xfrontend -enable-experimental-feature -Xfrontend Lifetimes -enable-bare-slash-regex' COMPILER_INDEX_STORE_ENABLE=NO > ios/Reports/LOG011R400/ui-readback315-r2.log 2>&1
run_exit=$?
print "$run_exit" > ios/Reports/LOG011R400/ui-readback315-r2.exit
taption_build_lock_release
exit "$run_exit"
