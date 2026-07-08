DEX_REVIEW_READY
SOURCE=크피디 Claude Code
RUN_ID=20260706T010523Z-cpd
TIMESTAMP=2026-07-06T01:10:33Z
JSON_RESULT=/Users/u_mo_c/Documents/taption/docs/agent_communication/runtime/cpd/20260706T010523Z-cpd.json

역할: 크피디
범위: post-C148 simulator-feasible NLE responsiveness next slice

읽은 파일:
- AGENTS.md
- docs/agent_communication/cooperation.md
- docs/planning_queue/ACTION_ITEMS.md (Current Context, live order, P0 touch-latency rows 1–16)
- ios/Scripts/analyze_nle_perceived_delay.py (required-event/alias contract 헤드)
- ios/Taption/UI/Release/SubtitleGlobalCanvasView.swift:38–107 (per-tick make + revision nudge 확인)
- ios/Taption/UX/Release/SubtitleGlobalCanvasSnapshot.swift:40–79 (make 입력/geometry 경계 확인)
- (survey) TimelineViewportCanvas / SubtitleFrameTrackView(+Layout) / DetailedWaveformView / ContentViewModel / TaptionTests 트리 / ios/Scripts NLE analyzer 게이트

결론:
- 다음 slice 1순위 추천: **C149 — Global-canvas snapshot을 "playhead-independent geometry(캐시) + per-frame overlay(playhead/viewport/selectedClip)"로 분리**. 이것이 post-C148 남은 후보 중 유일하게 재생 tick 마다 O(subtitle 수) geometry를 통째로 재계산하며, 순수(deterministic)해서 iPad 없이 simulator unit test로 닫힌다. 이미 끝난 clipStripBlockCache / waveform·VAD disk cache와 겹치지 않는다.
- 근거(확인됨): `SubtitleGlobalCanvasView.body`가 `previewFrame` 변할 때마다 `SubtitleGlobalCanvasSnapshot.make(...)`를 호출해 `segmentsByLane`(전 자막 loop, `FrameClockSync.segmentFrameRange` 클램프·start/end fraction 계산)과 `clipOverlays`를 매 tick 재빌드한다(SubtitleGlobalCanvasView.swift:38, Snapshot.swift:53/79). geometry는 사실상 `(subtitles, fps, totalFrames, overlappingSubtitleIDs, clips)`에만 의존하고, tick 마다 실제로 바뀌는 건 playhead fraction·viewport fractions·selectedClipID 뿐이다. 게다가 프레임이 동일할 때도 `livePlaybackRefreshRevision &+= 1`(:83)로 같은 rebuild를 강제한다.
- 이 경로는 do-not-touch 리스트(TimelineTrackpad*, SubtitleBoundary*, PairedFileResolver, split/popup 렌더)에 걸리지 않는다. Global canvas의 gesture는 `snapshot.frame(atViewportX:)` 읽기뿐이라 main-timeline snapping과 분리돼 있다.

findings:
- [F1 / 1순위 · risk Low-Med] Global-canvas per-frame geometry rebuild.
  - owner: ios/Taption/UI/Release/SubtitleGlobalCanvasView.swift (:38–55, :80–105), ios/Taption/UX/Release/SubtitleGlobalCanvasSnapshot.swift (make :53, segmentsByLane ~:159–211, clipOverlays ~:245–266).
  - 제안: geometry(segmentsByLane/clipOverlays box)를 `(subtitles revision, fps, totalFrames, overlappingSubtitleIDs, clips)` 서명으로 memoize + playhead/viewport/selected 만 per-frame overlay로 합성. 동일 프레임 revision-nudge는 no-geometry 경로로.
  - purity: `SubtitleGlobalCanvasSnapshot`은 `Sendable`/static/결정적. 기존 `SubtitleGlobalCanvasSnapshotTests` 존재 → parity + 캐시 재사용 케이스 추가로 닫힘.
  - risk: geometry 캐시 무효화(자막/clip 변경) 누락 시 stale mini-map. 캐시 서명에 subtitle identity revision과 clip 배열 포함으로 방어. gesture 좌표 매핑 불변.
- [F2 / 2순위 · risk Low] Waveform speech-overlay slice re-slice per playback frame.
  - owner: ios/Taption/UI/Release/DetailedWaveformView.swift `drawSpeechOverlayBands`(:113–124).
  - 관찰: `mergedSpeechRanges`는 `speechOverlayMergeCache`로 캐시되고 컬럼은 `.id(renderSignature)`(:93)로 게이트되지만, signature가 `selectedClipRange`/`playheadClipRange`를 빼서 재생 중 Canvas 클로저가 매 프레임 재실행되며 `WaveformSpeechOverlayLayout.slices`를 다시 자른다.
  - 제안: `slices`를 `(mergedSpeechRanges, visibleStart, visibleEnd)` 키로 memoize하고 컬럼과 같은 signature 안으로 편입.
  - purity: `WaveformSpeechOverlayLayout.slices`는 nonisolated/결정적, `WaveformSpeechOverlayLayoutTests` 존재. draw-only, gesture 무관.
  - 주의: waveform/VAD **disk** cache 제외 지시와 겹치지 않음 — 이건 in-memory render-slice memoize지 disk cache가 아님. 덱스가 범위 판단 요망.
- [F3 / 3순위 · risk Med] `SubtitleFrameTrackView` state-publish 상단 재빌드.
  - owner: ios/Taption/UI/Release/SubtitleFrameTrackView.swift(body :606), +Layout.swift `timelineBlocks`(:408–468), `SubtitleSegmentSplitPreview.rows`(:584), `attachedBoundaryHandleKeys`(:613).
  - 관찰: visible-window는 이미 `visibleLayoutCache`/`retainedRenderWindowCache`로 캐시되나, 상단 full block 구성/sort와 split-preview rows는 매 body eval 재계산. splitPreview==nil fast-path + `(displaySubtitles revision, totalFrames, fps, displayFrameRanges)` memoize 여지.
  - risk: block이 hit-test/drag/boundary-handle에 급전 → do-not-touch 경계 인접. F1/F2 이후 별도 slice로만.

defer:
- attachedBoundaryHandleKeys memoize(F3의 boundary-handle 부분): SubtitleBoundary* do-not-touch 경계, connected-device 검증 없이 닫기 위험 → 후속.
- connected-iPad NLE playback/touch proof: 본 slice 범위 밖(시뮬 게이트와 별개). live P0 `touch-latency-procreate-class-input-pipeline`의 physical UITouch 게이트는 이 slice로 닫히지 않음 — 별건 유지.
- 순위 4~5(다른 survey 후보: 없음 신규) — F1로 최대 이득 확보 후 재평가.

최소 테스트(iPad 불필요, simulator/source/build):
- git diff --check
- 초점 unit(swift-testing): `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Pro 11-inch (M5)' -only-testing:TaptionTests/SubtitleGlobalCanvasSnapshotTests -quiet` (F2면 `-only-testing:TaptionTests/WaveformSpeechOverlayLayoutTests` 추가)
- parity 케이스 추가: 캐시 hit(동일 subtitles·다른 playhead) 시 geometry 동일, 자막/clip 변경 시 재계산 — 신규 test method
- 분석기 게이트: `python3 -m unittest ios/Scripts/test_analyze_nle_perceived_delay.py`
- generic 빌드: `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet`

덱스 확인 포인트:
1. 범위 판정: F1(C149 global-canvas geometry split)을 다음 slice로 채택할지. 추천은 F1 단독 착수(가장 큰 per-frame 이득·최저 risk·기존 test 존재).
2. F2를 "waveform/VAD disk cache 제외" 범위에 포함되는 것으로 볼지 여부. 크피디 판단은 in-memory render-slice memoize라 별개지만 owner 확인 필요.
3. **owner-map 경로 불일치(중요)**: AGENTS.md 「빠른 owner 지도」와 do-not-touch 목록은 `Taption/UI/Editor/*`, `Taption/UX/Editor/*`로 적혀 있으나 실제 현행 파일은 `ios/Taption/UI/Release/*`, `ios/Taption/UX/Release/*`에 있음(위 findings의 실제 경로). 문서 갱신 대상 — 착수 전 현행 트리 기준 고정 요망.
4. 크피디는 파일 미수정·dirty worktree 보존. 구현/최종검증/문서갱신은 덱스 owner. 이 packet은 제안(support)만.
