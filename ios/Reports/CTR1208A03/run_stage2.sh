#!/bin/zsh
# CTR1208A03 stage 2: build with the Cohere engine and run its mock tests plus
# the suites that pin the files it edits. Usage: run_stage2.sh <label>
WT=/Volumes/CTR1208A03/wt
R="$WT/ios/Reports/CTR1208A03"
V=/Volumes/CTR1208A03
SIM=EF24336D-D780-4554-B241-7AB75F3ACD8D
PHASE="$1"
cd "$WT/ios" || exit 1
[[ -d "$V" ]] || { echo "work volume missing"; exit 3; }
[[ -e "$R/$PHASE.xcresult" ]] && { echo "exists: $PHASE"; exit 2; }
export TMPDIR=$V/tmp TAPTION_BUILD_LOCK_TIMEOUT=28800
source Scripts/build_lock.sh
taption_build_lock_acquire || exit 1
echo "lock acquired $(date) load=$(uptime | sed 's/.*averages: //')" > "$R/$PHASE.status"
SUITES=()
for s in CohereTranscribeTests CartesiaInkRecognitionTests HelpContentTests \
  TaptionArchitectureBoundaryTests AISettingsContractTests MenuStyleConsistencyTests \
  SubtitleLearningEntryPointTests AutoCaptionMergedMenuTests AutoCaptionMenuRunTimingPolicyTests \
  AutoCaptionMenuOwnerBatchTests AutoCaptionMenuOwnerBuild38Tests \
  AutoCaptionPanelUnifiedModelListSourceTests NLEClipStripTimelineLayoutTests \
  SpeakerDiarizationEngineSelectionTests ${=EXTRA_SUITES}; do
  SUITES+=(-only-testing:TaptionTests/$s)
done
xcodebuild test -project taption.xcodeproj -scheme Taption -configuration Debug \
  -destination "platform=iOS Simulator,id=$SIM" -derivedDataPath $V/dd \
  -onlyUsePackageVersionsFromResolvedFile -skipPackagePluginValidation -skipMacroValidation \
  -parallel-testing-enabled NO -resultBundlePath "$R/$PHASE.xcresult" \
  "${SUITES[@]}" \
  SWIFT_VERSION=5 \
  OTHER_SWIFT_FLAGS='-Xfrontend -disable-sandbox -Xfrontend -enable-experimental-feature -Xfrontend Lifetimes -enable-bare-slash-regex' \
  COMPILER_INDEX_STORE_ENABLE=NO COMPILATION_CACHE_ENABLE_CACHING=NO \
  > "$R/$PHASE.log" 2>&1
echo "exit=$? load=$(uptime | sed 's/.*averages: //')" >> "$R/$PHASE.log"
APP=$V/dd/Build/Products/Debug-iphonesimulator/Taption.app
du -sk "$APP" | cut -f1 | sed "s/^/app_kb=/" > "$R/$PHASE.appsize.txt" 2>&1
taption_build_lock_release
grep -aE " error: |\*\* TEST|exit=|✘|Test run with" "$R/$PHASE.log" | cut -c1-500 | sort -u | head -60
