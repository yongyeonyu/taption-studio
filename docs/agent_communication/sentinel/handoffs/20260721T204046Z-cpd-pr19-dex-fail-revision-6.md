DEX_REVIEW_READY
SOURCE=크피디 Claude Code
RUN_ID=20260721T204046Z-cpd
TIMESTAMP=2026-07-21T20:40:46Z

역할: 크피디 구현 팀원
범위: PR19 Dex STATIC FAIL revision 6: legacy PPS fail-closed, real NTSC PCM oracle, per-attempt terminal ownership, terminal-aware lifecycle

읽은 파일:
- AGENTS.md, docs/agent_communication/README.md, docs/handoff/README.md, docs/handoff/DEX_handoff.md
- PR #19 authoritative FAIL comment (issuecomment-5038506918, exact head 50c4533ece)
- NLECompositionWaveformSynthesizer.swift, WaveformPeaks.swift, WaveformAsyncLoader.swift(disk cache),
  AudioWaveformExtractor.swift(ceil peak count + normalizing), AudioVideoAbsoluteFrameMapper.swift(pps stamp)
- ContentViewModel.swift(state/deinit), ContentViewModel+Waveform.swift(reuse engine/terminal),
  ContentViewModel+NLEMulticlip.swift(clearNLETimeline), ContentViewModel+NLERuntimeMedia.swift(cancelInFlightNLEMultisourceComposition/readiness),
  ContentViewModel+Playback.swift(close/exit funnels)
- NLECompositionWaveformSynthesizerTests.swift, WaveformSourceReuseDedupTests.swift, NLEPlayerReadinessTruthTests.swift, AudioWaveformExtractorTests.swift

결론: **PR #19 head `50c4533ece`의 4개 P1 static FAIL을 같은 branch `kpd/project-open-waveform-reuse`에서 전부
수정하고 새 head `76358ee920f468b4dc74d27041a1770e53753710`로 push했습니다. current origin/main(`4230b0182`)에 이미
based라 rebase 불필요(merge-base == origin/main). post-sync exact SHA에서 build-for-testing exit 0, 지정 focused 3 class
64/64 PASS·0 skip, 인접 2 class 22/22 PASS. main 미머지·비접촉, version 01.03.91 (423) 유지, source-reuse flag default OFF,
USB 미검증. remote head 일치, worktree clean.**

findings (수정 내용):
- **P1-1 legacy PPS fail-closed**: `synthesizeResult`가 각 source clip resolve 시 `validatedExplicitSourceDensity`
  (pps>0 · 1..100000 · peakCount≈duration×pps coherence)를 요구. 실패 시 신규 `.missingSourceDensity` reject →
  `logNLESourceReuseFallback(rejection: "missingSourceDensity")` + `scheduleWaveformLoad`(composition decode). `ResolvedClip.sourcePointsPerSecond`를
  non-optional로 바꾸고 `resolvedOutputPointsPerSecond`(round(peakCount/duration) 추론)·`sourceFrameToPeakScale`(peakCount/mediaFrameCount 스트레치)의
  legacy 분기를 success 경로에서 제거. legacy nil-PPS cache는 WaveformAsyncLoader에서 일반 표시용으로 계속 read 가능(비접촉).
  실 production load/transfer/reuse 경로 test: legacy nil source → reuse publish 0, composition decode ≥1, rejection=missingSourceDensity, extraction 1.
- **P1-2 independent PCM NTSC oracle**: fabricated peaks·floor count·min() 제거. (a) 23.976~60 matrix + 두 NTSC를
  독립 real PCM으로 만들어 production `WaveformPeaks.downsample`로 source 디코드 후 independent time-axis oracle과 FULL count 전 bucket 비교(min 없음).
  (b) `testNTSCFullPCMCompositionDecodeParityOverFullCount`: 30000/1001·60000/1001에서 독립 composition PCM을 downsample해
  full count(final endpoint 포함) 전 bucket 비교. (c) `testNTSCFractionalFinalBucketRejectsToDecodeFallbackNotMasked`:
  production-parity **ceil**-count source(AudioWaveformExtractor.waveformPointCount와 동일)에서 duration×96가 분수인 final partial
  bucket은 conservative over-read라 `.conservativeBucketsPresent`로 reject→decode fallback(마스킹/오답 endpoint publish 아님)을 증명.
  oracle는 synthesizer의 mapping/floor/ceil 식을 복사하지 않고 source time axis·peak density로 독립 계산.
- **P1-3 per-attempt terminal ownership**: `nleSourceReuseTerminalGenerations` Set + `count>16` suffix(8) prune 제거 →
  `nleSourceReuseTerminalLatches: [Int: NLEReuseTerminalLatch]`. 각 attempt가 arm 시 자기 latch 생성·map 저장·task가 캡처하므로
  acknowledgement(finalize) 전까지 terminal state가 evict되지 않음. late completion은 자기 캡처 latch로 claim → 이미 claimed면 loser(재-terminal/재-release 없음).
  winner defer의 retained-extraction release를 generation+cacheKey **identity check**로 제한 → newer global retained extraction을 절대 release 안 함.
  `nleRetainedSourceExtractionTerminalGenerations` prune도 제거. test: >17개(20개) gated late completion — 각 terminal 정확히 1회(superseded 19 + reused 1),
  publish double 0, retained release 1(double release 0), newest publish; 별도 identity test로 late winner가 gen3 소유 시 현재 gen5 retained 미release 증명.
- **P1-4 terminal-aware lifecycle**: `clearNLETimeline`(close/exit funnel)이 registry/state reset **전에**
  `cancelInFlightNLEMultisourceComposition`로 composition build/readiness observation/source reuse를 terminal-aware하게 teardown
  (직접 nil이던 이전 방식은 terminal 미기록·45s readiness observer 잔존). deinit도 `nleMultisourceReadinessObservationTask` cancel+nil.
  actual `clearNLETimeline`/`closeCurrentVideo`/`exitEditorSession`/deinit production seam test: composition terminal 정확히 1회,
  composition/readiness handle nil, in-flight request nil, readiness observation `.isCancelled`.

증거 (post-sync exact SHA `76358ee920f468b4dc74d27041a1770e53753710`, iPad Pro 11-inch (M5) sim, iOS 26.5):
- build status: `ios/Reports/Logs/pr19-rev6-build-status.txt`(build_for_testing_exit=0), log `ios/Reports/Logs/pr19-rev6-build-postsync-*.log`
  - 변경 파일 신규 error 0. 유일 warning은 base 기존 `ContentViewModel.swift` userInfo @Sendable(라인 1212→1220, 신규 field 추가로 shift, 변경 라인 밖).
- focused xcresult `ios/Reports/TestResults/pr19-rev6-focused-postsync-*.xcresult` — **64 passed / 0 failed / 0 skipped**
  (NLECompositionWaveformSynthesizerTests + WaveformSourceReuseDedupTests + NLEPlayerReadinessTruthTests). 신규 핵심 test 전부 executed PASS:
  testNTSCFullPCMCompositionDecodeParityOverFullCount, testNTSCFractionalFinalBucketRejectsToDecodeFallbackNotMasked,
  testExplicitPPSFrameRateMatrixMapsImpulseFromRealPCMOverFullCount, testLegacyNoPPSSourcePeaksRejectReuseAndFallBackToCompositionDecode,
  testManyGatedLateCompletionsTerminalizeExactlyOnceNewestPublishesDoubleReleaseZero, testLateWinnerNeverReleasesNewerRetainedExtractionItDoesNotOwn,
  testClearNLETimelineRecordsOneCompositionTerminalAndCancelsReadiness, testCloseCurrentVideoFunnelsThroughTerminalAwareTeardown,
  testExitEditorSessionFunnelsThroughTerminalAwareTeardown, testDeinitCancelsReadinessObservation.
- adjacent xcresult `ios/Reports/TestResults/pr19-rev6-adjacent-postsync-*.xcresult` — **22 passed / 0 failed / 0 skipped**
  (AudioWaveformExtractorTests + AudioVideoAbsoluteFrameMapperTests).
- `git diff --check` clean, `validate_version.sh` PASS(01.03.91). 변경 파일 7개: source 4(synthesizer / CVM+NLEMulticlip / CVM+Waveform / CVM) + 테스트 3.
- new head `76358ee920f468b4dc74d27041a1770e53753710`(was 50c4533ece), remote `refs/heads/kpd/project-open-waveform-reuse` 일치, worktree clean.
- 증거 아티팩트는 `**/Reports/` gitignore로 로컬 전용(브랜치 커밋에는 source+test만 포함).

defer:
- USB iPad build/install/readback + owner-visible 30m/1000 A/B (역할상 Dex 소유; 미실행). shipping flag `AISS_NLE_WAVEFORM_SOURCE_REUSE`
  default OFF 유지. device A/B PASS 후 별도 revision에서 default-enable 준비.
- main 미머지·미범프(요청대로 423 유지). 랜딩/버전 결정은 오너.

덱스 확인 포인트:
1. exact head `76358ee920f468b4dc74d27041a1770e53753710`에서 focused 3 class(class 셀렉터) 재실행 → 64/64, 인접 2 class 22/22.
   xcresulttool로 executed identifier/count 확인(0-test false pass 배제).
2. `AISS_NLE_WAVEFORM_SOURCE_REUSE=1` 실기기 Photos cold-open A/B: legacy nil-PPS source가 있으면 `..._reuse_fallback rejection=missingSourceDensity`로
   decode fallback, explicit-PPS source면 `..._source_reused`(extraction 1/decode 0) + reuse_started/source_await/synthesis/end_to_end elapsed_ms 측정.
3. project switch / rapid supersede(>17) 후 각 terminal 1회, newest retained extraction만 release, publish/double-release 0.
4. close/exit/project switch/deinit 뒤 composition terminal 1회 + readiness 45s observer 미잔존(teardown 후 살아있지 않음).
