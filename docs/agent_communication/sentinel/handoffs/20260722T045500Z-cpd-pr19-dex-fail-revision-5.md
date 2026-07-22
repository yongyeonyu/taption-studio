DEX_REVIEW_READY
SOURCE=크피디 Claude Code
RUN_ID=20260722T045500Z-cpd
TIMESTAMP=2026-07-22T04:55:00Z

역할: 크피디 구현 팀원
범위: PR19 Dex FAIL revision 5: provenance, terminal lifecycle, exact time mapping, bounded cache

읽은 파일:
- AGENTS.md, docs/handoff/DEX_handoff.md
- PR #19 authoritative FAIL comment (issuecomment-5037992726, exact head 19c863585)
- NLECompositionWaveformSynthesizer.swift, WaveformPeaks.swift, WaveformAsyncLoader.swift(+disk cache),
  AudioWaveformExtractor.swift, AISSProjectFieldMapping.swift(AISSProjectMappedClip)
- ContentViewModel.swift(state/deinit), ContentViewModel+Waveform.swift(reuse engine),
  ContentViewModel+Playback.swift(close/exit), ContentViewModel+NLEMulticlip.swift(clearNLETimeline),
  ContentViewModel+ProjectPhotoLibraryRestore.swift(primary key)
- NLECompositionWaveformSynthesizerTests.swift, WaveformSourceReuseDedupTests.swift, AudioWaveformExtractorTests.swift

결론: **PR #19 head `19c863585`의 10개 static FAIL(P1×8/P2×2)을 같은 branch `kpd/project-open-waveform-reuse`
에서 전부 수정하고 current origin/main(`4230b0182`)으로 rebase(충돌 0, 앞선 2커밋은 docs-only)한 뒤,
post-sync exact SHA `50c4533ece8adfadeb00e3ba96494baef87c80f1`에서 최종 build/test를 재실행했습니다.
build-for-testing exit 0, 지정 focused 3 class 55/55 PASS·0 skip, 인접 owner 2 class 22/22 PASS,
변경 파일 신규 warning/error 0. main 미머지·비접촉, 버전 01.03.91 (423) 유지, USB 미검증. remote head 일치.**

findings (수정 내용):
- **F1 task provenance**: `nleActiveWaveformTaskProvenance`(requestID/sourceID/cacheKey/kind: primarySource·composition·file·other)를 waveformLoadTask와 함께 start/apply/cancel/transfer에서 일관 set/clear. `transferPrimarySourceExtractionOwnershipForReuseIfNeeded`는 kind==primarySource && cacheKey==nlePrimarySourceWaveformCacheKey && requestID 일치일 때만 transfer; composition/file 태스크는 거부하고 `..._transfer_skipped` 로그. reuse-miss 뒤 composition decode in-flight → 다음 rebuild가 이를 source로 transfer하지 않는 실제 ContentViewModel regression 추가.
- **F2 terminal-once**: generation-scoped `claimNLESourceReuseTerminal` + 단일 main-actor finalizer `completeNLESourceReuse`. success/fallback/rejected/cancel-before-start/cancel-mid-source-await/cancel-during-synthesis/project-switch/supersede 전부 정확히 한 번 terminal claim/log. early `Task.isCancelled` return이 main-actor finalizer로 라우팅되어 terminal 0 불가. `cancelInFlightNLESourceReuse`는 synchronous 하게 active generation terminal claim 후 task/retained/asset ref release(detached orphan 없음).
- **F3 lifecycle**: `clearNLETimeline`(video close/editor exit가 funnel)에서 `cancelInFlightNLESourceReuse` + primary key/provenance clear; deinit은 owned handle(`nleSourceReuseTask`/`nleRetainedSourceExtractionTask`) 직접 cancel. actual `closeCurrentVideo` 호출 테스트로 refs nil·terminal exactly-once 증명.
- **F4 production wiring tests**: `beginNLEMultisourceWaveformPlaceholder`(실제 placeholder) → delayed reload/attempt → extraction 1·composition decode 0·publish 1 terminal 증명 + provenance mismatch regression.
- **F5 exact time mapping**: source frame→peak를 `sourceDuration*pps/sourceMediaFrameCount`(explicit pps 시)로 매핑, peakCount는 clamp upper bound만. legacy nil은 peakCount stretch fallback. synthesized WaveformPeakResult에 pointsPerSecond 보존. independent oracle을 production formula 복사가 아닌 source time axis + peak density로 재작성. 23.976/24/25/29.97/30/50/59.94/60 +96pps ceil-rounded duration에서 impulse가 정확한 source index에 매핑되는지 real per-peak decode와 비교.
- **F6 conservative gate**: same source instance·timeline-adjacent·source-adjacent·동일 rational speed인 contiguous split을 synthesis 전 coalesce(internal cut 제거) → canonical 14-clip arbitrary-boundary split이 exact full-source(0 conservative, reusedClipCount 14). 남은 conservative bucket >0이면 `.conservativeBucketsPresent`로 reject·decode fallback(phantom spike 없음). fractional trim/speed/slow-motion은 reject 증명.
- **F7 bounded cancellable synthesis**: 명시적 child(`Task.detached`+`withTaskCancellationHandler`)로 부모 취소 전파, synthesis loop에 stride(0x3FFF) `isCancelled` 체크 → project switch 뒤 즉시 `.cancelled` 반환 test로 증명.
- **F8 measurable timing + bounded memory**: reuseStarted/sourceAwait/synthesis/end-to-end elapsed_ms를 monotonic timing으로 log하고 `WaveformAsyncLoadResult.elapsedMilliseconds`에 real end-to-end 전달(0 제거). 50,000,000 guard를 realistic 4,000,000-point cap으로 낮추고 normalize를 in-place로 전환(전체 복사 제거).
- **F9**: synthesized WaveformPeakResult가 pointsPerSecond 보존(NLECompositionWaveformSynthesizer.swift 성공 경로).
- **F10 persistent cache**: WaveformPeakDiskCache per-file cap을 96,000(display cap 결합)에서 524,288으로 분리, 96MB global budget 안에서 canonical 172,800 저장/재로딩. PPS header validity(range 1..100000 + peakCount≈duration×pps coherence) 추가, legacy missing PPS·new PPS roundtrip·corruption/incoherent reject·30m 172800 persistent hit 테스트. old/new reader 호환 유지.

증거 (post-sync exact SHA 50c4533ec):
- build status: `ios/Reports/Logs/pr19-rev5-build-status.txt` (build_for_testing_exit=0, changed_file_warnings/errors=0), log `ios/Reports/Logs/pr19-rev5-build-postsync-20260722T0455.log`
- focused xcresult `ios/Reports/TestResults/pr19-rev5-focused-postsync-20260722T0455.xcresult` — **55 passed / 0 failed / 0 skipped** (NLECompositionWaveformSynthesizerTests 24 + WaveformSourceReuseDedupTests 19 + NLEPlayerReadinessTruthTests 12)
- adjacent xcresult `ios/Reports/TestResults/pr19-rev5-adjacent-postsync-20260722T0455.xcresult` — **22 passed / 0 failed / 0 skipped** (AudioWaveformExtractorTests + AudioVideoAbsoluteFrameMapperTests)
- `git diff origin/main...HEAD --check` clean, `validate_version.sh` PASS(01.03.91)
- new head `50c4533ece8adfadeb00e3ba96494baef87c80f1`(was 19c863585), remote `refs/heads/kpd/project-open-waveform-reuse` 일치
- 변경 파일 7개: source 5(synthesizer/asyncloader/CVM+Waveform/CVM+NLEMulticlip/CVM) + 테스트 2
- 참고: ContentViewModel.swift 라인 1212 `userInfo @Sendable` warning은 base(HEAD 1170-1193 waveform progress observer) 기존 warning이며 이번 변경 영역 밖. 변경 라인 신규 warning 0.
- 증거 아티팩트는 `**/Reports/` gitignore로 로컬 전용(브랜치 커밋에는 source+test만 포함), rev4와 동일.

defer:
- USB iPad build/install/readback + owner-visible 30m/1000 A/B (역할상 Dex 소유; 미실행). shipping flag `AISS_NLE_WAVEFORM_SOURCE_REUSE`는 default OFF 유지(candidate launch에서 ON/OFF `nle_multisource_waveform_source_reuse_flag` 로그로 구분). device A/B PASS 후 별도 revision에서 default-enable 준비.
- main 미머지·미범프(요청대로 423 유지). 랜딩/버전 결정은 오너.

덱스 확인 포인트:
1. exact head `50c4533ece8adfadeb00e3ba96494baef87c80f1`에서 focused 3 class(class 셀렉터) 재실행 → 55/55, 인접 2 class 22/22.
2. `AISS_NLE_WAVEFORM_SOURCE_REUSE=1` 실기기 Photos cold-open A/B: `..._source_extraction_ownership_transferred` → `..._source_reused`(extraction 1/decode 0) + reuse_started/source_await/synthesis/end_to_end elapsed_ms·conservative_ratio_per_mille 측정.
3. project switch(A→B)·close/exit·no-audio 시 retained extraction terminal 정확히 1회, provenance mismatch 시 composition 태스크 미transfer 로그 확인.
4. warm-reopen: 30m 172800 source가 disk cache에서 재로딩되어 재-decode 없이 reuse되는지 A/B.
