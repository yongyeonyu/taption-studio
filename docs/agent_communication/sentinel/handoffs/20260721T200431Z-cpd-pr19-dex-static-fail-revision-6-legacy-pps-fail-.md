DEX_REVIEW_READY
SOURCE=크피디 Claude Code
RUN_ID=20260721T200431Z-cpd
TIMESTAMP=2026-07-21T20:43:40Z
JSON_RESULT=/Users/u_mo_c/Documents/taption/docs/agent_communication/runtime/cpd/20260721T200431Z-cpd.json

All four P1 findings are fixed, verified, committed, and pushed. Final response:

---

DEX_REVIEW_READY
역할: 크피디 구현 팀원
범위: PR19 Dex STATIC FAIL revision 6: legacy PPS fail-closed, real NTSC PCM oracle, per-attempt terminal ownership, terminal-aware lifecycle

읽은 파일:
- AGENTS.md, docs/agent_communication/README.md, docs/handoff/README.md, docs/handoff/DEX_handoff.md
- PR #19 authoritative FAIL comment (issuecomment-5038506918, exact head `50c4533ece`)
- NLECompositionWaveformSynthesizer / WaveformPeaks / WaveformAsyncLoader(disk cache) / AudioWaveformExtractor(ceil count + normalizing) / AudioVideoAbsoluteFrameMapper(pps stamp)
- ContentViewModel(state/deinit) / +Waveform(reuse·terminal) / +NLEMulticlip(clearNLETimeline) / +NLERuntimeMedia(cancelInFlightNLEMultisourceComposition·readiness) / +Playback(close/exit funnel)
- NLECompositionWaveformSynthesizerTests / WaveformSourceReuseDedupTests / NLEPlayerReadinessTruthTests / AudioWaveformExtractorTests

결론: **4개 P1 static FAIL을 같은 branch에서 전부 수정하고 새 head `76358ee920f468b4dc74d27041a1770e53753710`로 push했습니다. current origin/main(`4230b0182`)에 이미 based라 rebase 불필요(merge-base==origin/main). post-sync exact SHA에서 build-for-testing exit 0, focused 3 class 64/64 PASS·0 skip, 인접 2 class 22/22 PASS. main 미머지, version 01.03.91 (423) 유지, reuse flag default OFF, USB 미검증. remote==local, worktree clean.**

findings:
- **P1-1**: reuse resolve 시 `validatedExplicitSourceDensity`(pps>0·범위·peakCount≈duration×pps coherence) 요구 → 실패 시 신규 `.missingSourceDensity` reject→composition decode fallback. legacy round-inference/array-stretch를 success 경로에서 제거(`sourcePointsPerSecond` non-optional). legacy nil-PPS cache는 일반 표시용으로 계속 read. 실 production 경로 test로 reuse publish 0·decode 1·extraction 1 증명.
- **P1-2**: fabricated peaks·floor count·min() 제거. 독립 real PCM→production `WaveformPeaks.downsample`→independent time-axis/real-PCM oracle과 FULL count 전 bucket 비교(23.976~60 + 두 NTSC integer-count). ceil-count 분수 final partial bucket은 `.conservativeBucketsPresent`로 reject→fallback(마스킹/오답 endpoint 아님) 별도 증명. oracle는 synthesizer 식 미복사.
- **P1-3**: `count>16 suffix(8)` prune 제거→`nleSourceReuseTerminalLatches` per-attempt latch(task가 캡처, ack 전 미evict). late completion은 자기 latch로 loser 인식. winner의 retained release를 generation+cacheKey identity-check로 제한(newer global retained 미release). >17(20) gated late completion test: terminal 정확히 1회씩, publish/double-release 0, newest publish + 별도 identity test.
- **P1-4**: `clearNLETimeline`(close/exit funnel)이 registry/state reset 전에 `cancelInFlightNLEMultisourceComposition`로 composition/readiness/source-reuse terminal-aware teardown. deinit도 readiness observation cancel+nil. 실 clear/close/exit/deinit seam test로 composition terminal 1회·handle nil·readiness `.isCancelled` 증명.

defer:
- USB iPad build/install/readback + 30m/1000 A/B (Dex 소유, 미실행). flag `AISS_NLE_WAVEFORM_SOURCE_REUSE` default OFF. main 미머지·미범프(423 유지, 랜딩은 오너).

덱스 확인 포인트:
1. exact head `76358ee92`에서 focused 3 class → 64/64, 인접 2 class → 22/22 (xcresulttool로 executed count 확인).
2. `AISS_NLE_WAVEFORM_SOURCE_REUSE=1` Photos cold-open A/B: legacy nil-PPS→`reuse_fallback rejection=missingSourceDensity`, explicit-PPS→`source_reused`(extraction 1/decode 0)+elapsed_ms.
3. rapid supersede(>17)/project-switch 후 각 terminal 1회·newest retained만 release·publish/double-release 0.
4. close/exit/switch/deinit 뒤 composition terminal 1회 + 45s readiness observer 미잔존.

핸드오프: `docs/agent_communication/sentinel/handoffs/20260721T204046Z-cpd-pr19-dex-fail-revision-6.md` (+ index Latest 갱신). 증거 아티팩트는 `**/Reports/` 로컬 전용(`pr19-rev6-focused/adjacent-postsync-*.xcresult`, `pr19-rev6-build-status.txt`).
