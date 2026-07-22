DEX_REVIEW_READY
SOURCE=크피디 Claude Code
RUN_ID=20260721T181747Z-cpd
TIMESTAMP=2026-07-21T18:57:32Z
JSON_RESULT=/Users/u_mo_c/Documents/taption/docs/agent_communication/runtime/cpd/20260721T181747Z-cpd.json

역할: 크피디 구현 팀원
범위: PR19 Dex FAIL revision 4: real production ownership transfer and boundary-correct waveform synthesis

읽은 파일:
- AGENTS.md, docs/agent_communication/README.md, docs/handoff/README.md, docs/handoff/DEX_handoff.md
- PR #19 authoritative FAIL comment (issuecomment-5037506631)
- NLECompositionWaveformSynthesizer.swift, WaveformPeaks.swift, AudioWaveformExtractor.swift, WaveformAsyncLoader.swift(+memoizer/disk cache), AudioVideoAbsoluteFrameMapper.swift
- ContentViewModel.swift, ContentViewModel+Waveform.swift, ContentViewModel+NLERuntimeMedia.swift, ContentViewModel+ProjectPhotoLibraryRestore.swift, VideoPreviewPerformancePolicy.swift
- NLECompositionWaveformSynthesizerTests.swift, WaveformSourceReuseDedupTests.swift, NLEPlayerReadinessTruthTests.swift

결론: **PR #19 head `51fae31dd`의 6개 static FAIL을 같은 branch `kpd/project-open-waveform-reuse`에서 전부 수정해 새 head `19c863585b2a7e8d66c546d9d0dea7f724afcd53`로 push했습니다. main은 미머지·비접촉(`ea61e1194`), 버전은 01.03.91 (423) 유지. build-for-testing PASS(exit 0), 지정 3개 focused class 43/43 PASS·0 skip, 인접 owner 2 class 22/22 PASS, 변경 파일 warning/error 0. USB build/install/readback·behavior A/B는 미실행입니다.**

findings (수정 내용):
- **F1 (ownership transfer)**: placeholder(`beginNLEMultisourceWaveformPlaceholder`)가 `cancelWaveformLoad` 전에 `transferPrimarySourceExtractionOwnershipForReuseIfNeeded`로 in-flight source 추출 Task를 **취소하지 않고** generation-scoped 보관소(`nleRetainedSourceExtractionTask`)로 소유권 이전. reuse는 이 retained task를 `await`(없으면 resident/in-flight fallback)하여 synthesize→publish. 실제 ContentViewModel 통합 테스트 `testProductionOrderReuseSynthesizesFromRetainedSourceExtractionOnceDecodeZero`가 source start→transfer/placeholder cancel→delayed composition→reuse publish 순서에서 **extraction count 1, composition decode 0**(`waveform_load_started`=0) 증명. 가짜 join-before-cancel 테스트 교체.
- **F2 (terminal-once + cleanup)**: `releaseRetainedNLESourceExtraction`가 task cancel+asset ref/waiter 즉시 release하고 generation별 terminal을 **정확히 한 번** claim/log. project switch(`cancelInFlightNLESourceReuse`)·new source·failure·no-audio·consume 경계 모두 release. reuse Task에 매 경계 `Task.isCancelled` guard(source await 전/detached synthesis 전). 테스트: A→B switch, no-audio cleanup+fallback, supersede-exactly-one-terminal.
- **F3 (interval sweep)**: nearest-center 단일 clip 선택 제거 → 각 bucket half-open interval과 교차하는 **모든 clip을 monotonic sweep**, 각 기여 source sub-interval max를 aggregate max, gap=0, zero-width 강제 read 금지. near-integer edge snap으로 aligned=exact(strict), fractional=conservative flag. `conservative_ratio_per_mille`+latency 입력을 log(30분/1000자막 A/B 측정 가능). 정직한 partial-PCM parity 한계 주석 명시.
- **F4 (oracle + tests)**: reference oracle을 center-selection 복사 대신 **명백한 brute-force interval-intersection(전 clip 스캔)**으로 재작성. 신규: straddling-cut 양 clip aggregate, 이전/다음 impulse 한 bucket, adjacent-cut/gap, one-frame clip, fractional-speed conservative, **실제 PCM composition decode parity fixture**(`WaveformPeaks.downsample`로 재배열 PCM 실디코드 대비 aligned bit-exact).
- **F5 (explicit PPS)**: `WaveformPeakResult.pointsPerSecond`(optional) 추가, mapper `normalizing` 전 branch·downsample·disk-cache Header에 보존(legacy nil 안전 fallback). synthesizer가 explicit pps 사용, 없을 때만 round-inference. canonical 30분 high-tier=172800 유지. `testExplicitSourcePointsPerSecondOverridesRoundInference`가 1frame@96pps에서 96(정정) vs legacy 120(문서화된 오류) 증명.
- **F6 (Swift 6 isolation)**: `AudioWaveformExtractor.waveformPointCount`를 `nonisolated`로. synthesizer:254 changed-source warning 제거, 변경 파일 신규 warning 0.

증거:
- build status artifact: `ios/Reports/Logs/pr19-rev4-build-status.txt` (exit_code=0, BUILD SUCCEEDED, changed_files_warnings/errors=0), log `pr19-rev4-build-20260722T034205.log`
- focused xcresult `ios/Reports/TestResults/pr19-rev4-focused-20260722T035215.xcresult` — **43 executed / 43 passed / 0 failed / 0 skipped** (NLECompositionWaveformSynthesizerTests 21 + WaveformSourceReuseDedupTests 10 + NLEPlayerReadinessTruthTests 12)
- 인접 owner xcresult `pr19-rev4-adjacent-*.xcresult` — 22/22 PASS (AudioWaveformExtractorTests + AudioVideoAbsoluteFrameMapperTests, 회귀 없음)
- `git diff --check` PASS, `validate_version.sh` PASS (01.03.91)
- new head SHA: `19c863585b2a7e8d66c546d9d0dea7f724afcd53` (was `51fae31dd`), remote `refs/heads/kpd/project-open-waveform-reuse` 일치
- 변경 파일 9개: 소스 7(synthesizer/peaks/extractor/asyncloader/mapper/CVM+Waveform/CVM) + 테스트 2

defer:
- USB iPad build/install/readback + owner-visible behavior A/B (역할상 Dex 소유; 미실행).
- feature flag `AISS_NLE_WAVEFORM_SOURCE_REUSE`는 여전히 default OFF(shipping 무변경). 실기기 측정은 flag ON A/B 필요. 테스트는 process-env를 못 바꾸므로 `nleSourceReuseEnabledOverride`(test-only) seam으로 enabled 경로를 결정적으로 구동.
- main 미머지·미범프(요청대로 423 유지). 랜딩/버전 결정은 오너.

덱스 확인 포인트:
1. exact head `19c863585b2a7e8d66c546d9d0dea7f724afcd53`에서 focused 3 class(괄호 셀렉터 아님, class 셀렉터) 재실행 → 43/43, 인접 2 class 22/22.
2. `AISS_NLE_WAVEFORM_SOURCE_REUSE=1`로 실기기 Photos cold-open A/B: `nle_multisource_waveform_source_extraction_ownership_transferred` → `nle_multisource_waveform_source_reused`(extraction 1/decode 0) 로그 확인, `conservative_ratio_per_mille`·latency 측정.
3. generic/device build → iPad 설치 → readback(버전 미변경 01.03.91/423 재설치 여부는 오너 판단; 요청상 범프 없음).
4. project switch(A→B)·새 소스·no-audio 시 retained extraction terminal이 정확히 1회인지 로그 확인.
