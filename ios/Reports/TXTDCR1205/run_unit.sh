#!/bin/zsh
# TXTDCR1205 focused unit run. Usage: run_unit.sh <label> <only-testing ids...>
cd /Volumes/TaptionScratch2/TXTDCR1205/wt/ios || exit 1
LABEL="$1"; shift
R="Reports/TXTDCR1205"; SIM=$(cat $R/simulator.udid)
export TMPDIR=/Volumes/TaptionScratch2/TXTDCR1205/tmp
ONLY=()
for id in "$@"; do ONLY+=("-only-testing:$id"); done
source Scripts/build_lock.sh
taption_build_lock_acquire || exit 1
rm -rf "$R/$LABEL.xcresult"
xcodebuild test -project taption.xcodeproj -scheme Taption \
  -destination "platform=iOS Simulator,id=$SIM" \
  -derivedDataPath /Volumes/TaptionScratch2/TXTDCR1205/dd \
  -onlyUsePackageVersionsFromResolvedFile -skipPackagePluginValidation -skipMacroValidation \
  -parallel-testing-enabled NO -resultBundlePath "$R/$LABEL.xcresult" \
  ENABLE_USER_SCRIPT_SANDBOXING=NO SWIFT_VERSION=5 COMPILER_INDEX_STORE_ENABLE=NO \
  'OTHER_SWIFT_FLAGS=$(inherited) -Xfrontend -disable-sandbox -Xfrontend -enable-experimental-feature -Xfrontend Lifetimes -enable-bare-slash-regex' \
  "${ONLY[@]}" > "$R/$LABEL.log" 2>&1
echo "exit=$?" >> "$R/$LABEL.log"
taption_build_lock_release
grep -E "error:|\*\* TEST|exit=|Test run with|✘" "$R/$LABEL.log" | sort -u | head -60
