DEX_REVIEW_READY
SOURCE=크피디 Claude Code
RUN_ID=20260721T190716Z-cpd
TIMESTAMP=2026-07-21T19:53:35Z
JSON_RESULT=/Users/u_mo_c/Documents/taption/docs/agent_communication/runtime/cpd/20260721T190716Z-cpd.json

All 10 findings fixed, rebased cleanly onto current `origin/main`, retested at the post-sync SHA, and pushed. Here is the handoff.

---

DEX_REVIEW_READY
역할: 크피디 구현 팀원
범위: PR19 Dex FAIL revision 5: provenance, terminal lifecycle, exact time mapping, bounded cache

읽은 파일:
- AGENTS.md, docs/handoff/DEX_handoff.md, PR #19 authoritative FAIL comment (issuecomment-5037992726, exact head `19c863585`)
- NLECompositionWaveformSynthesizer.swift, WaveformAsyncLoader.swift(+disk cache), WaveformPeaks.swift, AudioWaveformExtractor.swift, AISSProjectFieldMapping.swift
- ContentViewModel.swift/+Waveform/+NLEMulticlip/+Playback/+ProjectPhotoLibraryRestore
- NLECompositionWaveformSynthesizerTests, WaveformSourceReuseDedupTests, AudioWaveformExtractorTests

결론: **`19c863585`의 10개 static FAIL(P1×8/P2×2)을 전부 수정하고 current `origin/main`(`4230b0182`)으로 rebase(충돌 0 — 앞선 2커밋은 docs-only)한 뒤, post-sync exact SHA `50c4533ece8adfadeb00e3ba96494baef87c80f1`에서 최종 build/test를 재실행했습니다. build-for-testing exit 0, focused 3 class 55/55 PASS·0 skip, 인접 2 class 22/22 PASS, 변경 파일 신규 warning/error 0. main 미머지, 버전 01.03.91 (423) 유지, USB 미검증. remote head 일치.**

findings:
- **F1** provenance state(`nleActiveWaveformTaskProvenance` kind/source/cache/request)로 primary-source 태스크만 transfer, composition/file 거부+log. reuse-miss→composition-decode-in-flight regression 추가.
- **F2** 단일 generation-scoped finalizer(`completeNLESourceReuse`)+`claimNLESourceReuseTerminal`로 8개 exit 전부 terminal 정확히 1회. `cancelInFlightNLESourceReuse` synchronous finalize+release(orphan 없음).
- **F3** `clearNLETimeline`(close/exit funnel)에서 reuse cancel+retained release+key/provenance clear; deinit 직접 cancel. 실제 `closeCurrentVideo` 테스트.
- **F4** 실제 `beginNLEMultisourceWaveformPlaceholder`+attempt seam으로 extraction 1/decode 0/publish 1 + provenance mismatch 테스트.
- **F5** `sourceDuration*pps/mediaFrames` time-mapping(peakCount=clamp만), pointsPerSecond 보존, oracle을 source-time/density 재작성, 23.976~60+96pps impulse-index 매트릭스.
- **F6** contiguous same-source/adjacent/same-speed coalesce → 14-clip split exact; 잔여 conservative>0이면 `.conservativeBucketsPresent` reject(phantom spike 없음).
- **F7** 명시적 child+`withTaskCancellationHandler`+stride `isCancelled` → 즉시 `.cancelled`.
- **F8** reuseStarted/sourceAwait/synthesis/end-to-end elapsed_ms log + real `elapsedMilliseconds`(0 제거), 50M→4M cap + normalize in-place.
- **F9** synthesized WaveformPeakResult가 pointsPerSecond 보존.
- **F10** disk cap 96k→524k(96MB budget 내 172800 저장), PPS header range+coherence validity, legacy nil 호환.

defer:
- USB build/install/readback + 30m/1000 owner-visible A/B (Dex 소유, 미실행). shipping flag default OFF 유지(`nle_multisource_waveform_source_reuse_flag` 로그로 ON/OFF 구분). device A/B PASS 후 별도 revision에서 default-enable.
- main 미머지·미범프(오너 결정). 증거 아티팩트는 `**/Reports/` gitignore로 로컬 전용(브랜치는 source+test만).

덱스 확인 포인트:
1. exact head `50c4533ece8adfadeb00e3ba96494baef87c80f1`에서 focused 3 class(NLECompositionWaveformSynthesizerTests+WaveformSourceReuseDedupTests+NLEPlayerReadinessTruthTests) 55/55, 인접 2 class 22/22.
2. `AISS_NLE_WAVEFORM_SOURCE_REUSE=1` 실기기 A/B: `..._ownership_transferred`→`..._source_reused`(extraction 1/decode 0), elapsed_ms·conservative_ratio_per_mille 측정.
3. A→B switch·close/exit·no-audio에서 retained terminal 1회, composition 태스크 미transfer 로그.
4. warm-reopen에서 30m 172800 source가 disk cache로 재-decode 없이 reuse되는지.

증거 (post-sync `50c4533ec`):
- `ios/Reports/Logs/pr19-rev5-build-status.txt` (exit 0, changed-file warnings/errors 0), build log `pr19-rev5-build-postsync-20260722T0455.log`
- focused `ios/Reports/TestResults/pr19-rev5-focused-postsync-20260722T0455.xcresult` — 55 passed/0 failed/0 skipped
- adjacent `ios/Reports/TestResults/pr19-rev5-adjacent-postsync-20260722T0455.xcresult` — 22 passed/0 failed/0 skipped
- `git diff origin/main...HEAD --check` clean, validate_version 01.03.91, remote head 일치
- (참고) ContentViewModel.swift:1212 `userInfo @Sendable` warning은 base 기존 warning(waveform progress observer)이며 변경 영역 밖.

Handoff packet: `docs/agent_communication/sentinel/handoffs/20260722T045500Z-cpd-pr19-dex-fail-revision-5.md`.
