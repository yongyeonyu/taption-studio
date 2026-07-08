DEX_REVIEW_READY
SOURCE=크피디 Claude Code
RUN_ID=20260706T122855Z-cpd
TIMESTAMP=2026-07-06T12:30:50Z
JSON_RESULT=/Users/u_mo_c/Documents/taption/docs/agent_communication/runtime/cpd/20260706T122855Z-cpd.json

역할: 크피디
범위: NLE slice-0 waveform vDSP extractor

읽은 파일:
- `AGENTS.md`
- `docs/agent_communication/cooperation.md`
- `ios/Taption/Core/Release/Media/AudioWaveformExtractor.swift`
- `ios/TaptionTests/Core/AudioWaveformExtractorTests.swift`
- (grep) callers of `appendLinearPCMSamples` across `ios/**/*.swift`

결론:
가장 좁은 non-UI 변경은 **`AudioWaveformExtractor.appendLinearPCMSamples(_:channelCount:into:sampleIndex:samplesPerPoint:frameStride:)` (line 190–229) 하나만** 손대는 것입니다. 이 함수가 유일한 bucket-extraction 퍼널이라, waveform-only 경로(line 178)와 waveform+speech 경로(line 548) 두 곳이 동시에 이득을 봅니다. 시그니처·반환·`sampleIndex` in-out 계약을 그대로 유지하면 두 호출부와 4개 테스트 모두 무변경으로 통과합니다.

핵심: 이 추출기는 실제로 **min/max가 아니라 "프레임별 채널 max → 버킷 max"의 절댓값 최대(peak-of-magnitude)만** 계산합니다(min 트래킹 없음). 따라서 semantics를 정확히 보존하는 vDSP primitive는 `vDSP_maxmgv`(vector 최대 크기)입니다. max는 결합·교환법칙을 만족하므로 "채널 먼저 max 후 버킷 max"와 "버킷 구간 전체(interleaved)에서 한 번에 maxmg"는 **비트 단위로 동일한 결과**를 냅니다 — 단 `frameStride == 1`일 때만. stride>1이면 버킷 구간이 interleaved 상에서 비연속(프레임 건너뜀)이라 단일 연속 벡터로 처리 불가.

findings:
- **f1 (narrowest change / 권장):** `frameStride == 1` 일 때만 vDSP fast-path, 그 외(stride>1)는 기존 scalar loop fallback 유지.
  - fast-path 절차: (1) `import Accelerate` 추가. (2) 버킷 처리 루프에서 `framesInCurrentPoint`/`currentPeakIndex` carry-over 상태는 그대로 유지하고, 버킷당 연속 구간 `[frameStart*ch, (frameStart+chunkFrames)*ch)` 의 Int16을 `vDSP_vflt16`로 Float 변환 후 `vDSP_maxmgv`로 max magnitude를 구해 `Float(Int16.max)`로 나눠 `peaks[i] = max(peaks[i], normalized)` 적용. (3) `currentPeakIndex < peaks.count` break 조건, 최종 `sampleIndex` 증가량, 부분 채운 첫 버킷 처리(`framesInCurrentPoint`)를 scalar 경로와 정확히 일치시켜야 함(테스트1이 `sampleIndex==4`, 정확히 4버킷 채움을 검증).
  - test1(stereo, stride 기본=1) → vDSP path, test2(mono, stride=2) → scalar path. 둘 다 보존됨.
- **f2 (동치성 근거):** `Int16 → Float`는 항상 finite 이므로 현재의 `normalized.isFinite` 가드는 Int16 입력에서 no-op → vDSP path에서 생략 안전. `-32768 → |x|=32768, /32767 = 1.0000305` 는 scalar와 vDSP 양쪽 동일.
- **f3 (스코프 이점):** 단일 함수 수정이 `readPeaks`(line 178)와 `readWaveformAndSpeech`(line 548) 둘 다 커버. `speechResultForCombinedWaveform`/`downmixInterleavedInt16ToMono`는 별개 경로라 무변경.
- **f4 (비용 노트):** vDSP path는 sample buffer당 Int16-count 크기의 Float scratch가 필요(전체 변환 1회 또는 버킷별 변환). `autoreleasepool` 안이라 수명은 짧지만 per-buffer 할당이 생김 — `[Float](unsafeUninitializedCapacity:)` 재사용 또는 버킷 단위 소량 변환으로 완화 가능. 실제 이득은 outer per-frame 루프의 벡터화에서 나옴(inner 채널 루프는 1~2ch라 작음).

defer:
- stride>1 경로의 vDSP화 (deinterleave 또는 strided access 필요 — 별도 slice).
- `WaveformPeaks.normalize` 및 speech downmix의 vDSP화 (요청 범위 밖).
- 실제 device/simulator perf 측정 및 fixture 기반 vDSP↔scalar 동치 회귀 테스트 추가 (구현 후 Dex 검증 게이트).
- 파일 수정은 하지 않음 — dirty worktree 보존, Read/Grep/Glob only.

덱스 확인 포인트:
1. `frameStride==1` fast-path + stride>1 scalar fallback 분기 채택 여부 (테스트 2개 다 보존되는 최소 형태).
2. `vDSP_maxmgv`가 semantics-exact primitive라는 판단 동의 여부(현 코드는 min 미추적, magnitude-max only).
3. Float scratch 할당 전략(전체 1회 vs 버킷별) — f4 완화안 중 선택.
4. 동치 검증: 구현 후 `AudioWaveformExtractorTests` 4개 + 신규 vDSP/scalar 동치 fixture test를 focused로 돌릴지.
5. `import Accelerate` 추가가 이 파일 한정으로 허용되는지(대상 파일 owner 경계 확인).
