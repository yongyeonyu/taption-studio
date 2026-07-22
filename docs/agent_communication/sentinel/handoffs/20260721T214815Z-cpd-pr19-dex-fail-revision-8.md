DEX_REVIEW_READY
SOURCE=크피디 Claude Code
TIMESTAMP=2026-07-21T21:48Z

PR19 Dex STATIC FAIL revision 8을 같은 branch `kpd/project-open-waveform-reuse`에서 수정하고 새 head를 push했습니다. All three rev7 blocking findings + PR body를 처리했고, 최종 commit 이후에만 exact 증거를 수집했습니다.

역할: 크피디 구현 팀원
범위: PR19 Dex STATIC FAIL revision 8 — real NTSC frame/sample oracle, isolated deinit, rounded monotonic timing

읽은 파일:
- AGENTS.md, docs/agent_communication/README.md, docs/handoff/README.md, docs/handoff/DEX_handoff.md
- rev8 authoritative FAIL (#issuecomment-5039209033)
- ContentViewModel.swift, ContentViewModel+Waveform.swift, ContentViewModel+NLERuntimeMedia.swift, NLECompositionWaveformSynthesizer.swift, WaveformPeaks.swift, 3 target test files

결론: prior head d0ec501a의 rev7 STATIC FAIL 3건(P1 oracle 독립성, P2 deinit, P2 timing) + PR body를 수정, 새 head **2a5fa5dc1e5a799c0b2401f76662b6c0c2c7f062**로 push. version **01.03.91 (423)** 유지, reuse feature **default OFF** 유지(testSourceReuseFeatureGateDefaultsOff PASS). worktree 전·후 clean, local == remote == PR head. USB/device/main merge 없음.

findings (수정):
- **P1 (real NTSC PCM oracle)**: `testNTSCIndependentCompositionPCMTrimReorderGapParityOverFullCount()`와 `testNTSCFractionalSpeedClipRejectsToDecodeFallback()`를 real 48 kHz PCM + video-frame 좌표계로 재작성. fabricated 20-samples/bucket·default 2 kHz reducer·forced duration·frames-as-peaks·sourceMediaFrameCount==peakCount 전부 제거. 1875 real NTSC frames, distinct A/B 48 kHz PCM, sample-domain composition(gap+trim B+reorder trim A) 별도 downsample, FULL count/every bucket/final endpoint parity, min() 없음. 625/fps가 48 kHz/96 pps에서 정수(unitSamples 1001000/500500, unitBuckets 2002/1001)임을 독립 증명. 30000/1001·60000/1001. speed는 real time-stretch full-decode oracle로 aggregate-peak exact parity 불가(impulse source-peak 800 vs decode bucket 500)를 증명 → deterministic conservativeBucketsPresent rejection → decode fallback. synthesizer floor/ceil/interval 식 미복사.
- **P2 (isolated deinit)**: ContentViewModel이 `isolated deinit`(SE-0371) 사용 — main/off-main 어느 executor가 마지막 참조를 해제해도 shared terminal-aware teardown이 MainActor에서 정확히 1회 실행. Thread.isMainThread 가정·off-main direct-cancel fallback·MainActor.assumeIsolated 제거. main 해제 test + off-main 마지막 해제 test 둘 다: composition terminal 1 / source-reuse terminal 1 / retained release 1 / readiness·source·composition·retained cancel / late duplicate 0.
- **P2 (rounded timing)**: 모든 monotonic delta→ms를 `monotonicElapsedMilliseconds(from:to:)` 하나로 통일, nearest rounding, finite/nonnegative. Int(delta*1000) truncation 제거. 100.02−100.0==20ms decimal boundary·sub-ms·negative·nonfinite·recorded/in-progress stage·stage≤endToEnd test 복원. 기존 4ms real-clock supersede test 유지(flaky threshold 없음, exactly-one terminal 보존).

증거 (post-commit, exact SHA 2a5fa5dc1, worktree clean):
- git diff --check PASS
- validate_version PASS (01.03.91)
- build-for-testing exit 0 (iPad Pro 11" M5 / iOS 26.5 / UDID D911DDC7-6BD4-4C21-B96F-39B17B219CC6)
- focused **71/71** (NLECompositionWaveformSynthesizerTests 27 / WaveformSourceReuseDedupTests 26 / NLEPlayerReadinessTruthTests 18), 0 fail / 0 skip
- adjacent **22/22** (AudioWaveformExtractorTests / AudioVideoAbsoluteFrameMapperTests), 0 fail / 0 skip
- suite-level -only-testing selector; executed count는 xcresulttool로 readback(0-test false pass 아님)
- manifest: ios/Reports/TestResults/pr19-rev8-manifest-20260721T214607Z.json (HEAD/tree/origin main/remote head/clean/UTC/commands/selector note/destination/executed identifiers+counts/paths/exits)
- PR body: revision 8로 갱신 — exact head 2a5fa5dc1 / current base 4230b0182 / exact counts 71+22 / USB unverified.

defer: physical open-delay 측정(reuse ON, USB iPad build/install/readback + 30m/1000 A/B) — 남은 유일한 gate, KPD 범위 밖. 연결 iPad는 여전히 com.taption.app 01.03.88 (420).

덱스 확인 포인트:
1. `git ls-remote origin kpd/project-open-waveform-reuse` == 2a5fa5dc1 (PR head exact) 재확인.
2. focused 3 suites 71/71 + adjacent 2 suites 22/22 재현, reuse flag default OFF.
3. isolated deinit off-main last-release 경로 실기기/시뮬 재현(선택), reuse ON physical open-delay 측정.
