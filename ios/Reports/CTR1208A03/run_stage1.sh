#!/bin/zsh
# CTR1208A03 stage 1: baseline (0.15.5) proof, then 0.18.6 resolve + focused speaker suites.
# Usage: run_stage1.sh <phase: baseline|bump>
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
RESOLVE_FLAG=()
[[ "$PHASE" == baseline ]] && RESOLVE_FLAG=(-onlyUsePackageVersionsFromResolvedFile)
if [[ "$PHASE" == bump ]]; then
  # Opt out of the TTS and NemoTextProcessing traits: only Diarizer (+ always-on ASR/VAD).
  python3 - <<'PY'
p='taption.xcodeproj/project.pbxproj'
s=open(p).read()
a='\t\t\trepositoryURL = "https://github.com/FluidInference/FluidAudio.git";\n\t\t\trequirement = {\n\t\t\t\tkind = exactVersion;\n\t\t\t\tversion = 0.18.6;\n\t\t\t};\n'
assert s.count(a)==1
if 'traits = (' not in s:
    s=s.replace(a,a+'\t\t\ttraits = (\n\t\t\t\tDiarizer,\n\t\t\t);\n')
    open(p,'w').write(s)
PY
  xcodebuild -resolvePackageDependencies -project taption.xcodeproj -scheme Taption \
    -derivedDataPath $V/dd > "$R/$PHASE.resolve.log" 2>&1
  echo "resolve exit=$?" >> "$R/$PHASE.status"
  git -C "$WT" diff --stat -- '*Package.resolved' >> "$R/$PHASE.status"
  RESOLVE_FLAG=(-onlyUsePackageVersionsFromResolvedFile)
fi
SUITES=(-only-testing:TaptionTests/FluidAudioEngineDownloadProofTests)
if [[ "$PHASE" == bump ]]; then
  SUITES+=(
    -only-testing:TaptionTests/SpeakerDiarizationTests
    -only-testing:TaptionTests/SpeakerDiarizationEngineSelectionTests
    -only-testing:TaptionTests/SpeakerDiarizationOverlapAndRerunTests
    -only-testing:TaptionTests/SpeakerDiarizationSpeakerCapTests
    -only-testing:TaptionTests/SpeakerDiarizationProjectAssetStoreTests
    -only-testing:TaptionTests/SpeakerRecognitionSettingGateTests
    -only-testing:TaptionTests/HelpContentTests
    -only-testing:TaptionTests/TaptionArchitectureBoundaryTests
    -only-testing:TaptionTests/TaptionVADRuntimeBoundaryTests
  )
fi
TEST_RUNNER_TAPTION_DIARIZER_DOWNLOAD_PROOF=1 \
xcodebuild test -project taption.xcodeproj -scheme Taption -configuration Debug \
  -destination "platform=iOS Simulator,id=$SIM" \
  -derivedDataPath $V/dd \
  "${RESOLVE_FLAG[@]}" -skipPackagePluginValidation -skipMacroValidation \
  -parallel-testing-enabled NO -resultBundlePath "$R/$PHASE.xcresult" \
  "${SUITES[@]}" \
  SWIFT_VERSION=5 \
  OTHER_SWIFT_FLAGS='-Xfrontend -disable-sandbox -Xfrontend -enable-experimental-feature -Xfrontend Lifetimes -enable-bare-slash-regex' \
  COMPILER_INDEX_STORE_ENABLE=NO COMPILATION_CACHE_ENABLE_CACHING=NO \
  > "$R/$PHASE.log" 2>&1
echo "exit=$? load=$(uptime | sed 's/.*averages: //')" >> "$R/$PHASE.log"
APP=$V/dd/Build/Products/Debug-iphonesimulator/Taption.app
A="$R/$PHASE.appsize.txt"
du -sk "$APP" | cut -f1 | sed "s/^/app_kb=/" > "$A" 2>&1
stat -f "exe_bytes=%z" "$APP/Taption" >> "$A" 2>&1
find "$APP" -maxdepth 2 \( -name "*.bundle" -o -name "*.framework" \) -exec du -sk {} + >> "$A" 2>&1
ls "$APP" | head -80 >> "$A" 2>&1
df -h $V | tail -1 >> "$R/$PHASE.log"
taption_build_lock_release
grep -E "error:|\*\* TEST|exit=|✘|Test run with|FLUIDAUDIO_PROOF|BUILTIN_COMPARISON" "$R/$PHASE.log" | cut -c1-700 | sort -u | head -40
