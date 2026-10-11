#!/bin/zsh
set -euo pipefail
cd '/Users/u_mo_c/Documents/taption studio'
source ios/Scripts/build_lock.sh
export TAPTION_BUILD_LOCK_TIMEOUT=20
taption_build_lock_acquire || exit 1
selectors=()
while IFS= read -r selector; do selectors+=("-only-testing:$selector"); done < ios/Reports/KEY011M395/selectors-resume-r2.txt
(( ${#selectors[@]} == 58 )) || exit 1
set +e
xcodebuild build-for-testing -jobs 2 -project ios/taption.xcodeproj -scheme Taption -configuration Debug -destination 'platform=iOS Simulator,id=9A9B8A89-20D0-4E44-BE25-525DEC18107B' -derivedDataPath /tmp/taption-rev007m364-sim -parallel-testing-enabled NO -collect-test-diagnostics never -skipPackagePluginValidation -skipMacroValidation -resultBundlePath ios/Reports/KEY011M395/build-resume-r2.xcresult "${selectors[@]}" -skip-testing:TaptionUITests SWIFT_VERSION=5 OTHER_SWIFT_FLAGS='-Xfrontend -disable-sandbox -Xfrontend -enable-experimental-feature -Xfrontend Lifetimes -enable-bare-slash-regex' COMPILER_INDEX_STORE_ENABLE=NO > ios/Reports/KEY011M395/build-resume-r2.log 2>&1
build_exit=$?
print "$build_exit" > ios/Reports/KEY011M395/build-resume-r2.exit
if (( build_exit == 0 )); then
  xcodebuild test-without-building -project ios/taption.xcodeproj -scheme Taption -configuration Debug -destination 'platform=iOS Simulator,id=9A9B8A89-20D0-4E44-BE25-525DEC18107B' -derivedDataPath /tmp/taption-rev007m364-sim -parallel-testing-enabled NO -collect-test-diagnostics never -resultBundlePath ios/Reports/KEY011M395/focused-resume-r2.xcresult "${selectors[@]}" -skip-testing:TaptionUITests SWIFT_VERSION=5 OTHER_SWIFT_FLAGS='-Xfrontend -disable-sandbox -Xfrontend -enable-experimental-feature -Xfrontend Lifetimes -enable-bare-slash-regex' COMPILER_INDEX_STORE_ENABLE=NO > ios/Reports/KEY011M395/focused-resume-r2.log 2>&1
  test_exit=$?
  print "$test_exit" > ios/Reports/KEY011M395/focused-resume-r2.exit
else
  test_exit=$build_exit
fi
taption_build_lock_release
exit "$test_exit"
