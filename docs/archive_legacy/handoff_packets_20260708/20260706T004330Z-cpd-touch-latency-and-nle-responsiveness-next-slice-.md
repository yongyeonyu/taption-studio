DEX_REVIEW_READY
SOURCE=크피디 Claude Code
RUN_ID=20260706T004330Z-cpd
TIMESTAMP=2026-07-06T00:45:36Z
JSON_RESULT=/Users/u_mo_c/Documents/taption/docs/agent_communication/runtime/cpd/20260706T004330Z-cpd.json

역할: 크피디
범위: touch latency and NLE responsiveness next slice review (read-only, 구현 없음)

읽은 파일:
- AGENTS.md
- docs/agent_communication/cooperation.md
- docs/planning_queue/ACTION_ITEMS.md (Current Context / Live Order / P0 touch-latency / P0 waveform-VAD)
- ios/Taption/UI/Release/TimelineTrackpadView.swift
- ios/Taption/UI/Release/TimelineViewportCanvas.swift (1–1297; render-clock + layout/frameXCache 경로)
- ios/Taption/UI/Release/ContentViewModel+Waveform.swift
- ios/Taption/UI/Release/WaveformPanelView.swift
- ios/Taption/Core/Common/Project/NLEMulticlipTimelinePlanner.swift (ClipStripBlock / clipStripBlocks 시그니처만)

결론:
- 물리 two-finger UITouch proof는 `touch-latency` item의 외부 게이트(host Automation Mode + 실제 same-direction 제스처)로 남아 있고, evidence rows #5~#14가 이미 반복 확인했다. 이걸 기다리는 slice는 지금 전진 불가다.
- 대신 **physical UITouch 없이 focused unit + generic build로 닫을 수 있는** render-path 최적화를 P0 "Complete NLE / Playback Speed" 방향으로 좁게 하나 추천한다. 최근 landed slice(#15 frameXCache 공유, #17 clipStripBlocks 중복 제거)의 자연스러운 다음 단계다.
- 추천 slice: **WaveformPanelView의 `NLEMulticlipTimelinePlanner.clipStripBlocks(...)`를 render-pass마다 재계산하지 말고, (clips signature, totalFrames, selectedNLEClipID) 키로 memoize**. 이 값은 재생 tick/scrub frame 중에는 구조적으로 불변인데, 현재는 content closure(`{ layout, size in ... }`, WaveformPanelView.swift:108-113)가 playTime/render-clock 재평가마다 실행되어 filter/sort/map을 매 프레임 다시 돈다. #17은 overlay↔segment-box 간 중복만 제거했지 프레임 간 재계산은 그대로다.

findings:
1. `clipStripBlocks` 재계산 위치 (WaveformPanelView.swift:109). content closure는 재생 중 `.transaction { _ = livePlaybackRevision }`(145-147) + TimelineViewportCanvas의 render-clock body 재평가로 고빈도 실행됨. `ClipStripBlock`은 `Equatable/Identifiable/Sendable` 순수 함수 결과(planner.swift:61-69, 311-315)라 memoize 안전.
   - 제안 변경(좁게):
     - `WaveformPanelView`에 기존 `TimelineFrameXCoordinateCacheOwner` 패턴을 따르는 소형 `@StateObject` cache owner(예: `NLEClipStripBlockCacheOwner`) 추가, 또는 planner 옆에 `nonisolated struct` 시그니처+store를 두고 owner가 보유.
     - 키(signature): clip별 `(id, timelineStartFrame, timelineEndFrame)` 시퀀스 + `totalFrames` + `selectedNLEClipID`. 이 셋이 동일하면 캐시 블록 반환, 다르면 재계산+저장.
     - 호출부는 `NLEMulticlipTimelinePlanner.clipStripBlocks(...)` 직접 호출을 owner.resolve(...)로 교체만. 반환 blocks는 overlay/segment-box/`nleClipWidgetSegmentBoxes` 모두 그대로 공유(현 구조 유지).
   - 예상 규모: WaveformPanelView 1곳 호출부 교체 + 소형 cache owner 1개(신규 40~70줄) + focused test. Core 로직/저장 포맷/타이밍 semantics 변경 없음.

2. 관측 gap: `timeline_playback_tick_coalescing_budget` 로그(TimelineViewportCanvas.swift:770-816)는 publish/skip는 재지만, layout/clip-strip 재계산 횟수는 세지 않는다. 이 slice가 유효했는지 device log로 보이려면 `clip_strip_block_cache_hit/rebuild_count` 같은 필드가 필요(선택). ACTION_ITEMS remaining action #6의 "layout count per interaction" budget과 정합.

defer (이번 slice에 넣지 말 것):
- 물리 UITouch two-finger slice proof: 외부 게이트, 별도 TimelineInteractionOwner row 유지(evidence #1과 병합 금지).
- retained CALayer/Metal-backed timeline surfaces (remaining action #6): 범위 큼, post-C148 fresh proof 필요 — 이번 좁은 slice 밖.
- 두 곳(TimelineTrackpadView:45, TimelineViewportCanvas:861)의 `TimelineFrameXCoordinateCacheOwner` 통합: cross-view라 environment 배선 필요 → 별도 slice.
- 대안 slice(더 안전하지만 responsiveness 직접 이득은 아님): per-interaction frame-budget diagnostics aggregator(p95 frame time / publish / layout / AVPlayer rebuild count). physical UITouch 없이 internal replay+playback으로 채워짐. "느리다"를 측정 가능하게 만들지만 체감 속도 개선은 아님 → 1순위로는 위 memoize를 권장.

focused tests (physical device 불필요):
- 신규 `NLEClipStripBlockCache`(또는 owner) unit: 동일 signature 재요청 시 rebuild=0(캐시 히트), `selectedNLEClipID`/`totalFrames`/clip frame 변경 각각에서 rebuild 발생, 반환 blocks가 `clipStripBlocks` 직접 호출과 완전 동일(Equatable) 검증.
- 기존 `NLEClipStripTimelineLayoutTests`(특히 `unifiedClipOverlayUsesWhiteLabelsGrayBoxesAndSelectedWaveformTint`) regression — overlay/segment-box 공유 blocks 불변 확인.
- 기존 `TimelineViewportLayoutTests`, `NLEDragSkimmingPolicyTests` — layout/skim 경로 무회귀.
- `cd ios && xcodebuild ... -destination 'platform=iOS Simulator,name=iPad Pro 11-inch (M5)'` focused test + generic iOS build. broad simulator regression은 owner 요청 시에만.

risk:
- 중(correctness): 캐시 signature가 불완전하면 clip trim/move/delete/select 후 stale 블록으로 waveform 하이라이트·segment box가 어긋날 수 있음 → signature에 clip frame 3-tuple + selectedID 반드시 포함, 빈/단일 clip(`blocks.count <= 1`) 경로는 기존과 동일하게 skip.
- 저(성능 역효과): clip 수가 작으면 이득이 marginal일 수 있음. rebuild-count 로그로 히트율 확인 권장(선택 필드).
- 저(범위): source-space/timeline-space 캐시 불변식(remaining action #8)과 무관 — 이 slice는 순수 뷰 layout memoize이며 disk cache/VAD/source 미접촉.
- UI/UX baseline 변경 없음(AGENTS 규칙 준수): 시각 결과 동일해야 하고, 다르면 캐시 버그.

덱스 확인 포인트:
1. 이 slice를 `채택/수정채택/보류/폐기`로 판정 — 1순위(clipStripBlocks memoize) vs 대안(frame-budget diagnostics) 중 택1.
2. cache owner 배치 위치 결정: WaveformPanelView 내부 `@StateObject` vs NLEMulticlipTimelinePlanner 인접 `nonisolated` store(다른 timeline 뷰 재사용 여지). Owner files는 `WaveformPanelView.swift` + (신규) cache 파일; planner는 시그니처 참조만.
3. 관측 필드(`clip_strip_block_cache_hit/rebuild_count`) 추가 여부 — 추가 시 remaining action #6 budget과 연결되나 로그 스키마 확장이므로 owner 승인 필요.
4. dirty worktree 보존 확인: 현재 `docs/agent_communication/sentinel/handoff.md` 수정 + 신규 handoff 파일만 dirty, 이 slice는 코드 미변경(읽기 전용 결과). 물리 handoff는 덱스 wrapper가 저장.
5. 물리 UITouch proof는 이 slice와 분리된 별도 게이트로 계속 open 유지.
