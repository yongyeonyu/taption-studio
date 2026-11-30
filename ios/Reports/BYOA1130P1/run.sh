#!/bin/zsh
# Usage: run.sh <run name> [extra xcodebuild args]
cd "/Users/u_mo_c/Documents/taption studio/.claude/worktrees/byoa-phase1-257db0/ios"
N=${1:?run name}
R="/Users/u_mo_c/Documents/taption studio/.claude/worktrees/byoa-phase1-257db0/ios/Reports/BYOA1130P1"
[[ -e "$R/$N.xcresult" ]] && { echo "exists: $N"; exit 2; }
source Scripts/build_lock.sh
taption_build_lock_acquire || exit 1
export TMPDIR=/Volumes/QUEHDR1125/tmp LLVM_CAS_MAX_MAPPING_SIZE=4294967296
xcodebuild test -project taption.xcodeproj -scheme Taption -configuration Debug \
  -destination "platform=iOS Simulator,id=101C5741-B4CD-4A5A-862D-384638FE503C" \
  -derivedDataPath /Volumes/QUEHDR1125/dd-byoa1130 -resultBundlePath "$R/$N.xcresult" \
  -parallel-testing-enabled NO -skipPackagePluginValidation -skipMacroValidation SWIFT_VERSION=5 \
  OTHER_SWIFT_FLAGS='-Xfrontend -disable-sandbox -Xfrontend -enable-experimental-feature -Xfrontend Lifetimes -enable-bare-slash-regex' \
  COMPILER_INDEX_STORE_ENABLE=NO COMPILATION_CACHE_ENABLE_CACHING=NO SWIFT_ENABLE_COMPILE_CACHE=NO \
  -only-testing:TaptionTests/ExternalAIProviderRegistryTests \
  -only-testing:TaptionTests/ExternalAIClaudeTransportTests \
  -only-testing:TaptionTests/ExternalAICredentialKeyTests \
  -only-testing:TaptionTests/ExternalAIKeychainCredentialStoreTests \
  -only-testing:TaptionTests/ExternalAIConsentStoreTests \
  -only-testing:TaptionTests/ExternalAIConnectionCoordinatorTests \
  -only-testing:TaptionTests/ExternalAIConnectionCatalogTests \
  -only-testing:TaptionTests/AISettingsContractTests \
  -only-testing:TaptionTests/TaptionArchitectureBoundaryTests \
  -only-testing:TaptionTests/TaptionEngineImportBoundaryTests \
  ${@:2} > "$R/$N.log" 2>&1
echo "exit=$? load=$(uptime | sed 's/.*averages: //')" >> "$R/$N.log"
df -h /Volumes/QUEHDR1125 | tail -1 >> "$R/$N.log"
taption_build_lock_release
