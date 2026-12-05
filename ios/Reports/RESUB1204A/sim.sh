#!/bin/zsh
cd "/Users/u_mo_c/Documents/taption studio/ios"; source Scripts/build_lock.sh; R=Reports/RESUB1204A
export TAPTION_BUILD_LOCK_TIMEOUT=14400 TMPDIR=/Volumes/TaptionScratch2/RESUB1204A/tmp LLVM_CAS_MAX_MAPPING_SIZE=4294967296
taption_build_lock_acquire || exit 1
n=${1:-sim1}; shift 2>/dev/null; rm -rf $R/$n.xcresult
T=-only-testing:TaptionTests
if [ $# -eq 0 ]; then set -- $T/AutomationLoggerTests $T/AppForegroundStateTests $T/HelpContentTests $T/TaptionTemporaryWorkspaceTests $T/BugReportShareTests; fi
xcodebuild test -project taption.xcodeproj -scheme Taption -configuration Debug -destination "platform=iOS Simulator,id=E71E995E-2FB2-4962-B819-04BAB4362268" -derivedDataPath /Volumes/TaptionScratch2/RVNOTE1202/dd -parallel-testing-enabled NO -onlyUsePackageVersionsFromResolvedFile -skipPackagePluginValidation -skipMacroValidation COMPILATION_CACHE_ENABLE_CACHING=NO SWIFT_ENABLE_COMPILE_CACHE=NO -collect-test-diagnostics never -resultBundlePath $R/$n.xcresult "$@" > $R/$n.log 2>&1
echo "$n exit=$? load=$(uptime | sed 's/.*averages: //')"
taption_build_lock_release
grep -E "error:|✘|Test run with|Executed" $R/$n.log | cut -c1-260 | sort -u | head -40
