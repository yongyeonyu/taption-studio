#!/bin/zsh
# FREREL1201: full TaptionTests suite on the free-launch tree before the 00.03.77 cut on the simulator (dd-sim lane, IPDGAT1130 flags).
set -uo pipefail
ROOT="/Users/u_mo_c/Documents/taption studio"; R="$ROOT/ios/Reports/FREREL1201"
SIM=E71E995E-2FB2-4962-B819-04BAB4362268
cd "$ROOT/ios"
source Scripts/build_lock.sh
export TAPTION_BUILD_LOCK_TIMEOUT=14400 TMPDIR=/Volumes/QUEHDR1125/tmp LLVM_CAS_MAX_MAPPING_SIZE=4294967296
taption_build_lock_acquire || exit 1
xcrun simctl boot "$SIM" 2>/dev/null; xcrun simctl bootstatus "$SIM" -b >/dev/null 2>&1
rm -rf "$R/full1.xcresult"
xcodebuild test -project taption.xcodeproj -scheme Taption -configuration Debug -destination "platform=iOS Simulator,id=$SIM" \
  -derivedDataPath /Volumes/QUEHDR1125/dd-sim -parallel-testing-enabled NO -skipPackagePluginValidation -skipMacroValidation SWIFT_VERSION=5 \
  OTHER_SWIFT_FLAGS='-Xfrontend -disable-sandbox -Xfrontend -enable-experimental-feature -Xfrontend Lifetimes -enable-bare-slash-regex' \
  COMPILER_INDEX_STORE_ENABLE=NO -resultBundlePath "$R/full1.xcresult" \
  -only-testing:TaptionTests > "$R/full1.log" 2>&1
rc=$?
echo "exit=$rc" >> "$R/full1.log"
taption_build_lock_release
grep -E "Test run with|Suite .*(passed|failed)|✘|error:" "$R/full1.log" | cut -c1-250 | tail -20
exit $rc
