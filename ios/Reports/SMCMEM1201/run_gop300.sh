#!/bin/zsh
cd "/Users/u_mo_c/Documents/taption studio/ios"
D=00008112-000964980E45401E
R="/Users/u_mo_c/Documents/taption studio/ios/Reports/SMCMEM1201"
source Scripts/build_lock.sh
taption_build_lock_acquire || exit 1
export TMPDIR=/Volumes/QUEHDR1125/tmp
rm -rf "$R/device300.xcresult"
COMMON=(-skipPackagePluginValidation -skipMacroValidation -onlyUsePackageVersionsFromResolvedFile SWIFT_VERSION=5 SWIFT_OPTIMIZATION_LEVEL=-O TARGETED_DEVICE_FAMILY=1,2
  OTHER_SWIFT_FLAGS='-Xfrontend -disable-sandbox -Xfrontend -enable-experimental-feature -Xfrontend Lifetimes -enable-bare-slash-regex'
  COMPILER_INDEX_STORE_ENABLE=NO)
xcodebuild build-for-testing -project taption.xcodeproj -scheme Taption -configuration Debug \
  -destination "generic/platform=iOS" -derivedDataPath /Volumes/QUEHDR1125/dd-dev "${COMMON[@]}" > "$R/device300-build.log" 2>&1
bst=$?
echo "build exit=$bst" >> "$R/device300-build.log"
st=$bst
if [[ $bst == 0 ]]; then
  XR=$(ls -t /Volumes/QUEHDR1125/dd-dev/Build/Products/*iphoneos*.xctestrun | head -1)
  echo "$(date -u +%FT%TZ) iPad Pro $D SMCMEM1201 smart-cut memory keyint-300 test-without-building (Debug test host over existing FINALiER, data backed up to TaptionScratch2/FINBAK1201 2026-12-01 with sha256 manifest; tests write only their own tmp folders), ~10 min (start)" >> /tmp/device-queue.md
  xcrun devicectl device copy to --device $D --domain-type appDataContainer --domain-identifier com.taption.studio --source /Volumes/QUEHDR1125/media/PRF1125B08/gop300.mov --destination tmp/SMCMEM1201/gop300.mov > "$R/stage300.log" 2>&1
  echo "stage exit=$?" >> "$R/stage300.log"
  xcodebuild test-without-building -xctestrun "$XR" -destination "platform=iOS,id=$D" \
    -resultBundlePath "$R/device300.xcresult" -test-timeouts-enabled YES \
    -default-test-execution-time-allowance 600 -maximum-test-execution-time-allowance 900 \
    "-only-testing:TaptionTests/SMCMEM1201DeviceSmartCutMemoryTemp/smartCutPeakFootprintOnGOP300Fixture()" > "$R/device300.log" 2>&1
  st=$?
  echo "test exit=$st" >> "$R/device300.log"
  echo "$(date -u +%FT%TZ) iPad Pro $D SMCMEM1201 done (test exit=$st)" >> /tmp/device-queue.md
fi
taption_build_lock_release
exit $st

