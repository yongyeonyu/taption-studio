# KPD → Dex — PR #19 rev7 (synchronous timing / independent NTSC oracle / terminal-aware deinit)

DEX_REVIEW_READY
역할: 크피디 구현 팀원
범위: PR19 Dex STATIC FAIL revision 7 — synchronous reuse timing, independent NTSC composition-PCM oracle, terminal-aware deinit, exact-SHA evidence + PR body

결론: **rev6 STATIC FAIL의 4개 blocking finding을 같은 branch `kpd/project-open-waveform-reuse`에서 수정하고 새 head `d0ec501a085a041b4afa9d065d9fda5d4ea4c899`로 push했습니다. version 01.03.91 (423) 유지, reuse feature default OFF 유지. 최종 commit 이후에만 exact 증거를 수집했고 worktree는 증거 수집 전·후 모두 clean, local == remote PR head == d0ec501a입니다. USB/device/main merge는 하지 않았습니다 — physical open-delay는 UNVERIFIED.**

## 수정 내용 (finding별)

- **[P1-1] synchronous cancel/supersede 실 timing** — `ContentViewModel+Waveform.swift`
  - `NLEReuseTimingState`(lock-guarded, `@unchecked Sendable`)를 arm 시 생성해 `nleSourceReuseTimingStates[gen]`에 저장하고 그 generation의 task가 캡처. task가 off-main에서 source-await start/elapsed·synthesis start/elapsed를 stage마다 stamp.
  - synchronous winner(in-arm supersede + `cancelInFlightNLESourceReuse`)가 main에서 live snapshot을 읽어 `source_await_elapsed_ms`/`synthesis_elapsed_ms`(미시작이면 0 + `*_stage_started=false`)/`end_to_end_elapsed_ms`를 terminal log에 남김. terminal을 winner가 claim하므로 late finalizer는 double-log 안 함, timing state 회수.
  - pure `nleReuseSynchronousTiming` seam(nonnegative/ordered/stage-aware) + production supersede test로 증명.
- **[P1-2] 독립 NTSC composition-PCM oracle** — `NLECompositionWaveformSynthesizerTests.swift`
  - 기존 동일 PCM 양쪽 downsample oracle(`testNTSCFullPCMCompositionDecodeParityOverFullCount`)을 삭제/대체. 서로 구분되는 source PCM 2개(A/B, 각자 used region 안에 global-max 1.0 배치)를 만들고, trim/reorder/gap interval을 sample domain에서 독립 구성한 composition PCM을 별도 production `WaveformPeaks.downsample`로 expected 생성. source PCM 각각 별도 downsample한 peaks에서 synthesizer output과 **FULL count / every bucket / final endpoint** 비교. `30000/1001`·`60000/1001` 각각. synthesizer floor/ceil/interval mapping 복사 없음, `min(count)` 없음.
  - speed는 exact parity 불가 → `testNTSCFractionalSpeedClipRejectsToDecodeFallback`가 fractional-speed clip이 두 NTSC rate 모두 deterministic `conservativeBucketsPresent` reject → decode fallback임을 별도 증명.
- **[P2] terminal-aware deinit** — `ContentViewModel.swift` + `ContentViewModel+NLERuntimeMedia.swift`
  - deinit이 main-actor일 때 `performNLEDeinitTerminalTeardown()`(clear/close/exit와 동일 supersede path)로 funnel: composition terminal 1, source-reuse terminal 1(P1-1 timing 포함), retained extraction release(캡처된 30분 decode/AVAsset ref drop), 45s readiness observation cancel, 모든 handle nil. off-main deinit은 direct cancel fallback.
  - `testDeinitIsTerminalAwareForCompositionReuseRetainedAndReadiness`가 composition+reuse+retained+readiness 전부 세팅 후 모델 release로 composition terminal 1 / source-reuse terminal 1 / retained release 1 / 4개 task 전부 cancel 증명.

## 신규 test (5)
- `WaveformSourceReuseDedupTests.testSynchronousReuseTimingIsNonnegativeOrderedAndStageAware()`
- `WaveformSourceReuseDedupTests.testSynchronousSupersedeTerminalCarriesRealAttemptTiming()`
- `NLECompositionWaveformSynthesizerTests.testNTSCIndependentCompositionPCMTrimReorderGapParityOverFullCount()`
- `NLECompositionWaveformSynthesizerTests.testNTSCFractionalSpeedClipRejectsToDecodeFallback()`
- `NLEPlayerReadinessTruthTests.testDeinitIsTerminalAwareForCompositionReuseRetainedAndReadiness()`

## Exact 증거 (최종 commit d0ec501a 이후에만 실행)
- `git diff --check origin/main..HEAD`: PASS (exit 0)
- `bash ios/Scripts/validate_version.sh`: PASS (`Version OK: 01.03.91`)
- `build-for-testing` (iPad Pro 11-inch M5, iOS 26.5, UDID `D911DDC7-6BD4-4C21-B96F-39B17B219CC6`): exit 0 SUCCEEDED
- focused (괄호 selector 보존) **68 executed / 68 passed / 0 failed / 0 skipped**
  - `-only-testing:TaptionTests/NLECompositionWaveformSynthesizerTests -only-testing:TaptionTests/WaveformSourceReuseDedupTests -only-testing:TaptionTests/NLEPlayerReadinessTruthTests`
  - xcresult `ios/Reports/TestResults/pr19-rev7-postcommit-focused-20260721T212139Z.xcresult`
- adjacent **22 executed / 22 passed / 0 failed / 0 skipped**
  - `-only-testing:TaptionTests/AudioWaveformExtractorTests -only-testing:TaptionTests/AudioVideoAbsoluteFrameMapperTests`
  - xcresult `ios/Reports/TestResults/pr19-rev7-postcommit-adjacent-20260721T212208Z.xcresult`
- worktree clean 증거 전·후 동일, HEAD 불변 `d0ec501a085a041b4afa9d065d9fda5d4ea4c899`, remote head 동일, merge-base == current origin/main `4230b0182`.
- manifest: `<worktree>/ios/Reports/TestResults/pr19-rev7-manifest-20260721T212323Z.json` (gitignored artifact; 아래 전문 첨부)
- **device NOT RUN** — USB iPad build/install/readback·30m/1000 A/B 미실행, physical open-delay UNVERIFIED, 연결 iPad는 `com.taption.app 01.03.88 (420)` 유지.

## PR body update proof
- PR #19 body를 rev7로 갱신: exact head `d0ec501a`, current base `origin/main@4230b0182`, authoritative acceptance(rev6 comment #issuecomment-5038899917), exact focused 68/68·adjacent 22/22 증거, USB unverified 명시. (stale rev1/base714/13count 제거.)

## 덱스 확인 포인트
1. `git ls-remote origin kpd/project-open-waveform-reuse` == `d0ec501a085a041b4afa9d065d9fda5d4ea4c899` (PR head exact) 재확인.
2. main 최신에서 focused 3 suites(괄호 selector) 68/68 + adjacent 2 suites 22/22 재현, feature flag default OFF.
3. reuse ON에서 USB iPad build/install/readback + 30m/1000 A/B(project-open decode-avoidance)로 physical open-delay 측정 — 이 부분이 남은 유일한 gate.

## Manifest 전문
```json
{
  "packet": "PR19 Dex STATIC FAIL revision 7",
  "utc_start": "2026-07-21T21:21:20Z",
  "utc_end": "2026-07-21T21:23:23Z",
  "git": {
    "head_full_sha": "d0ec501a085a041b4afa9d065d9fda5d4ea4c899",
    "tree_sha": "87b06db2d65a016cce0f778c63f930e058b9d04c",
    "origin_main_sha": "4230b0182fa0d1b6ca26b5ac6b48007e39502757",
    "remote_head_sha": "d0ec501a085a041b4afa9d065d9fda5d4ea4c899",
    "branch": "kpd/project-open-waveform-reuse",
    "merge_base_with_origin_main": "4230b0182fa0d1b6ca26b5ac6b48007e39502757",
    "worktree_clean": true,
    "version": "01.03.91 (423)",
    "feature_flag_default": "AISS_NLE_WAVEFORM_SOURCE_REUSE=off"
  },
  "simulator": {
    "name": "iPad Pro 11-inch (M5)",
    "udid": "D911DDC7-6BD4-4C21-B96F-39B17B219CC6",
    "runtime": "iOS 26.5"
  },
  "commands": [
    {"step": "git_diff_check", "cmd": "git diff --check origin/main..HEAD", "exit": 0, "result": "PASS"},
    {"step": "validate_version", "cmd": "bash ios/Scripts/validate_version.sh", "exit": 0, "result": "Version OK: 01.03.91"},
    {"step": "build_for_testing", "cmd": "xcodebuild build-for-testing -project ios/Taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,id=D911DDC7-6BD4-4C21-B96F-39B17B219CC6' -quiet", "exit": 0, "log": "ios/Reports/Logs/pr19-rev7-postcommit-buildfortesting-20260721T212128Z.log"},
    {"step": "focused", "cmd": "xcodebuild test-without-building -project ios/Taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,id=D911DDC7-6BD4-4C21-B96F-39B17B219CC6' -only-testing:TaptionTests/NLECompositionWaveformSynthesizerTests -only-testing:TaptionTests/WaveformSourceReuseDedupTests -only-testing:TaptionTests/NLEPlayerReadinessTruthTests -quiet", "exit": 0, "log": "ios/Reports/Logs/pr19-rev7-postcommit-focused-20260721T212139Z.log", "xcresult": "ios/Reports/TestResults/pr19-rev7-postcommit-focused-20260721T212139Z.xcresult", "executed": 68, "passed": 68, "failed": 0, "skipped": 0},
    {"step": "adjacent", "cmd": "xcodebuild test-without-building -project ios/Taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,id=D911DDC7-6BD4-4C21-B96F-39B17B219CC6' -only-testing:TaptionTests/AudioWaveformExtractorTests -only-testing:TaptionTests/AudioVideoAbsoluteFrameMapperTests -quiet", "exit": 0, "log": "ios/Reports/Logs/pr19-rev7-postcommit-adjacent-20260721T212208Z.log", "xcresult": "ios/Reports/TestResults/pr19-rev7-postcommit-adjacent-20260721T212208Z.xcresult", "executed": 22, "passed": 22, "failed": 0, "skipped": 0}
  ],
  "new_tests": [
    "TaptionTests/WaveformSourceReuseDedupTests/testSynchronousReuseTimingIsNonnegativeOrderedAndStageAware()",
    "TaptionTests/WaveformSourceReuseDedupTests/testSynchronousSupersedeTerminalCarriesRealAttemptTiming()",
    "TaptionTests/NLECompositionWaveformSynthesizerTests/testNTSCIndependentCompositionPCMTrimReorderGapParityOverFullCount()",
    "TaptionTests/NLECompositionWaveformSynthesizerTests/testNTSCFractionalSpeedClipRejectsToDecodeFallback()",
    "TaptionTests/NLEPlayerReadinessTruthTests/testDeinitIsTerminalAwareForCompositionReuseRetainedAndReadiness()"
  ],
  "device_behavior": "NOT RUN — no USB iPad build/install/readback or 30m/1000 A/B; physical open-delay improvement UNVERIFIED (reuse default-off)"
}
```
