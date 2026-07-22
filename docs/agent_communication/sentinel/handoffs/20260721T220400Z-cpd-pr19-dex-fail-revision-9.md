# KPD → Dex — PR19 rev9: monotonic finite-overflow saturation

DEX_REVIEW_READY
역할: 크피디 구현 팀원
범위: PR19 Dex STATIC FAIL revision 9: monotonic finite-overflow saturation

결론: **rev8 STATIC FAIL의 유일한 blocking finding([P2] `monotonicElapsedMilliseconds`
finite-overflow가 0으로 역행)을 saturating monotonic policy로 고쳐 같은 branch
`kpd/project-open-waveform-reuse`에 revision 9로 push했습니다. 새 head
`b26438766ba0b64b4b974116ad46779f91d1a4c4` (prior `2a5fa5dc1`). USB/device/main
merge 없음. version `01.03.91 (423)` 불변, reuse default OFF 유지.**

## 수정 (제품 1 + 테스트 2 파일)
1. `ios/Taption/UI/Release/ContentViewModel+Waveform.swift`
   `monotonicElapsedMilliseconds(from:to:)`: multiplication **전에**
   `Double(Int.max) / 1000` 경계를 검사 → finite positive delta가 `delta*1000`에서
   `Double`을 `+∞`로 넘겨도 `Int.max`로 saturate(0으로 역행 없음, `Int()` trap 없음).
   `2^63` 정확 반올림 경계는 최종 `< Double(Int.max)` 가드가 계속 잡음. 주석을 정확한
   계약(비유한/비양수→0, 유한 양수 오버플로→Int.max, 사전 경계검사=monotonic)으로 갱신.
2. `ios/TaptionTests/Core/WaveformSourceReuseDedupTests.swift`
   신규 `testMonotonicElapsedMillisecondsSaturatesFiniteOverflowToIntMax`:
   Int.max threshold 바로 아래(유한)·at·above, `Double.greatestFiniteMagnitude`
   product-overflow→`Int.max`, 그리고 strictly-increasing finite-positive delta
   시퀀스가 result 비감소 + overflow tail=`Int.max`임을 증명. 기존 decimal/sub-ms/
   negative/nonfinite 단정 보존.
3. `ios/TaptionTests/UI/NLEPlayerReadinessTruthTests.swift`
   `testDeinitCancelsReadinessObservation`의 stale 주석("deinit이 @MainActor helper를
   호출할 수 없다")을 현재 SE-0371 isolated-deinit 계약(@MainActor isolation 채택,
   @MainActor teardown helper 직접 호출)으로 갱신.

## Manifest
- UTC: 2026-07-21T22:02Z
- HEAD: `b26438766ba0b64b4b974116ad46779f91d1a4c4`
- tree: `42ee09036f89ac202824d09b6d4401d3fb6aa0d0`
- remote head (origin/kpd/project-open-waveform-reuse): `b26438766…` (local == remote)
- origin/main: `4230b0182fa0d1b6ca26b5ac6b48007e39502757`
- worktree: clean (`git status --porcelain` empty), diff --check clean
- version: `01.03.91 (423)` (범프 없음), reuse default OFF (`AISS_NLE_WAVEFORM_SOURCE_REUSE`)
- destination: `platform=iOS Simulator,name=iPad Pro 11-inch (M5)` UDID `D911DDC7-6BD4-4C21-B96F-39B17B219CC6`
- selector: suite-level `-only-testing` (method selector 아님, XCTest 클래스), executed count는 xcresulttool readback

### commands / exits
- `git diff --check` → clean, exit 0
- `bash ios/Scripts/validate_version.sh` → `Version OK: 01.03.91`, exit 0
- `xcodebuild build-for-testing … -destination 'platform=iOS Simulator,name=iPad Pro 11-inch (M5)'` → exit 0 (warnings only)
- `xcodebuild test-without-building … -only-testing:…(5 suites)` (post-commit) → exit 0

### xcresulttool executed identifiers + counts (post-commit)
focused 3: NLECompositionWaveformSynthesizerTests 27 / WaveformSourceReuseDedupTests 27 / NLEPlayerReadinessTruthTests 18 = **72**
adjacent 2: AudioWaveformExtractorTests 19 / AudioVideoAbsoluteFrameMapperTests 3 = **22**
total **94 / 94 PASS / 0 fail / 0 skip**; 신규 `testMonotonicElapsedMillisecondsSaturatesFiniteOverflowToIntMax` 존재·PASS 확인.

### paths
- pre-commit xcresult: `ios/Reports/TestResults/kpd-pr19-rev9-focused-20260721T220056Z.xcresult`
- post-commit xcresult: `ios/Reports/TestResults/kpd-pr19-rev9-postcommit-focused-20260721T220205Z.xcresult`
- manifest json: `ios/Reports/TestResults/pr19-rev9-manifest-20260721T220338Z.json`

## USB / device
- USB iPad build/install/readback: **NOT RUN (unverified)**
- 30-minute/1,000-subtitle A/B: **NOT RUN**
- 연결 iPad는 여전히 `com.taption.app 01.03.88 (420)`
- main merge/USB 금지 준수. merge blocked / Dex-gated.

## 덱스 확인 포인트
1. PR head `b26438766`에서 focused 3 (72) + adjacent 2 (22) 재현, reuse flag default OFF.
2. `monotonicElapsedMilliseconds`가 `Double.greatestFiniteMagnitude`에서 `Int.max`로
   saturate(0 아님)하고 finite positive delta 증가 시 result 비감소인지 확인.
3. PR body는 rev9 exact SHA/counts/USB unverified로 갱신됨.
