DEX_REVIEW_READY
SOURCE=크피디 Claude Code
RUN_ID=20260706T024721Z-cpd
TIMESTAMP=2026-07-06T02:50:28Z
JSON_RESULT=/Users/u_mo_c/Documents/taption/docs/agent_communication/runtime/cpd/20260706T024721Z-cpd.json

역할: 크피디
범위: post-C153 simulator-feasible NLE/app/subtitle-generation performance next slice (구현 없음, 추천/리뷰 기준만)

읽은 파일:
- AGENTS.md
- docs/agent_communication/cooperation.md
- docs/planning_queue/ACTION_ITEMS.md (Current Context, live order, P0 NLE/Whisper 항목)
- docs/planning_queue/complete_action_item.md (C149–C153 closeout rows: 210–281)
- ios/Taption/UI/Release/WaveformPanelView.swift (전체)
- ios/Taption/UI/Release/SubtitleFrameTrackView.swift (1–1002 / 2425; 캐시 owner 정의 + body 전반부)
- ios/Taption/UI/Release/TimelineViewportCanvas.swift (1–1297 / 1657; frameX 캐시·render clock·body)
- ios/Taption/Core/Release/Speech/Whisper/WhisperRecognitionModelCatalogStore.swift (구조 grep)
- ios/Taption/UI/Release/ContentViewModel+WhisperProgressiveRecognition.swift (구조 grep)

결론:
- 딱 1개 추천: **C154 — `SubtitleFrameTrackView` pre-canvas timeline block-collection 메모이제이션** (앱 반응속도 = NLE100 계열, simulator-only 안전, C149–C153 비중복).
- 근거: C149(global-canvas geometry)·C150(waveform signature)·C151(synced clip lookup + tick leaf isolation)·C152(retained waveform window)·C153(clip availability)는 모두 "hot SwiftUI body 재계산을 signature 캐시로 감싸고 focused simulator unit test + generic build로 증명"하는 동일 패턴이다. C151이 playback-tick를 leaf로 격리한 뒤 남는 churn은 **scroll/pan/selection 시 부모 body 재평가**이며, `SubtitleFrameTrackView.body`는 canvas에 들어가기 전에 `timelineBlocks(...)`(line 606, blockCollection)과 `attachedDiamondHandleKeys`(613)를 **전체 display subtitle에 대해 매 body마다 O(n)로 재구성**한다. 이 full block 배열이 이미 캐시된 `visibleLayoutCache`(552)의 입력으로 매번 새로 만들어져 들어간다 — 즉 visible subset은 캐시되지만 full 재구성은 캐시 밖이다. 여기에 in-file 기존 캐시 패턴(`SubtitleFrameTrackVisibleLayoutCache`)을 그대로 미러링해 signature 캐시를 붙이는 것이 위험 대비 효과가 가장 크다.
- 왜 launch/자막생성이 아닌가(요청대로 비교):
  - 앱 실행속도: simulator cold-start는 device를 대표하지 못한다(APFS 실제 I/O·ANE·모델 hydration·에셋 디코드 부재, host CPU≠device). simulator에서 측정한 launch 개선은 false confidence이고, 대상 파일 밖 app-entry(TaptionApp/ContentView)까지 range가 넓어진다 → device proof 필요, 이번 slice 부적합.
  - 자막 생성속도: 실제 throughput은 Whisper 추론(ANE/CPU)에 지배되며 simulator가 이를 재현 못 한다. simulator로 안전한 부분은 progressive publish/coalesce **순수 로직**뿐인데 그건 C-series에서 이미 하드닝됨(applyWhisperProgressiveSnapshot 계열). 추가 tweak은 perceived-speed 이득이 marginal하고 진짜 gate는 device WER/CER·latency(ACTION_ITEMS recognition-lifecycle #6/#7)라 simulator-only로 "빨라졌다" 주장 불가 → defer.
  - NLE100/반응속도 메모이제이션만이 "캐시 correctness"를 simulator unit test + generic build로 device 없이 증명 가능 → 여기서 고른다.

findings (C154 추천 상세 — 구현은 덱스):
1. Owner map (수정 대상은 1파일 유지 권장):
   - 주 owner: `ios/Taption/UI/Release/SubtitleFrameTrackView.swift` — 새 `@StateObject` 캐시 owner 1개 + `timelineBlocks/attachedDiamondHandleKeys` 호출부(606–617) 교체. 기존 `SubtitleFrameTrackVisibleLayoutCache`(176–388)를 참조 패턴으로 복제.
   - 인접 확인(수정 아님): `timelineBlocks(...)` 정의부, `SubtitleBoundaryAdjustment.attachedBoundaryHandleKeys`, `SubtitleSegmentSplitPreview.rows` — signature 입력 완전성 확인용.
   - test owner: 기존 `SubtitleFrameTrackVisibleLayoutTests`/track 계열 옆에 `SubtitleFrameTrackBlockCollectionCacheTests` 추가.
2. Code review 기준: (a) 캐시 signature가 blockCollection의 **모든** 입력을 덮는가 — displaySubtitles(id/text/start/end 순서), fps, totalFrames, `displayFrameRanges`(boundary drag preview), `splitPreview`/`forcedSelectionMovePreviewFrameRanges`, magnetSnappingStrengthStep. (b) hit 시 반환 객체가 miss와 bit-identical(순서·pinned 포함). (c) source-space/timeline-space invariant 불변(ACTION_ITEMS remaining #8): 이 slice는 순수 view-layout 캐시이므로 disk cache write 경로를 건드리지 않아야 함.
3. False-confidence risks (서린 관점):
   - R1: signature 누락 → drag/split/merge preview가 **stale block**으로 그려지는 visible 회귀. 가장 큰 risk. drag preview·split preview·forced selection move 입력을 signature에서 하나라도 빼면 조용히 깨진다.
   - R2: `displayFrameRanges`는 매 프레임 값이 바뀌는 드래그 중엔 hit가 안 나므로, "드래그 중 이득"으로 오해 금지 — 이 slice의 이득은 **정지/스크롤/선택 중 subtitles 불변 구간**이다. 완료문서에 이득 범위를 정확히 적을 것.
   - R3: simulator unit/build 통과는 캐시 correctness 증명일 뿐, physical UITouch 반응속도 closure가 아님 — 반드시 "does not close physical two-finger UITouch proof / device cache_hit proof"로 명시(C153 row와 동일 문구).
   - R4: `visibleLayoutCache`와 이중 캐시가 되므로, 새 캐시 miss가 visibleLayoutCache miss를 강제하지 않는지(불필요한 재계산 유발) 확인.
4. Focused tests (cheapest-first, device 불요):
   - `git diff --check`
   - focused simulator: 신규 `SubtitleFrameTrackBlockCollectionCacheTests` (hit/miss/부분입력 변경 시 invalidate) + 회귀 `SubtitleFrameTrackVisibleLayoutTests`, boundary/split preview 관련 track test, `iPad (A16)` 우선(에어 M4는 최근 `Busy`/`FBSOpenApplication` 환경오류 이력 — C151 row).
5. Generic build gate:
   - `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet` (Scripts/build_simulator.sh 병행).
6. ACTION_ITEMS / 완료문서 기준:
   - ACTION_ITEMS: `touch-latency-...` 항목 Remaining actions #6 "post-C153 fresh proof에서 시작" 흐름에 C154를 landed 목록에 추가하고, 다음 optional slice로 "retained CALayer/Metal timeline surface 또는 또 다른 dense primitive reduction"을 유지(이미 명시됨). live queue 순서/카운트는 바꾸지 말 것(문서-only 요청 아님).
   - complete_action_item.md: C149–C153 row와 동일 포맷으로 "KPD post-C153 review selected C154 … source/simulator/build proof only; physical UITouch·device cache_hit proof 미포함" 한 줄 추가.

defer (이번 slice로 안 가는 후보 + 이유):
- D1 `WaveformPanelView.nleClipSegmentBoxes/nleClipOverlay` startX/endX geometry 캐시: content-space 좌표라 scroll 중 불변인데 매 body 재계산 — 안전·저위험이나 **>1 clip(multiclip)에서만 활성**이라 단일클립 편집(최다 경로) 이득 없음. C154보다 effect 작음 → 다음 순번 fallback으로 보관.
- D2 자막 생성속도(Whisper progressive/shared clip audio cache): 실추론 지배 + device WER/latency gate → simulator-only false confidence. defer.
- D3 앱 실행속도: simulator cold-start 비대표 + app-entry range 확장 → device proof 필요. defer.
- D4 physical two-finger UITouch / device cache_hit(waveform·VAD disk) closure: packet 지시대로 closure 후보에서 제외(연결 iPad·물리 proof 필요).

덱스 확인 포인트:
1. **핵심**: `SubtitleFrameTrackView.body`의 `timelineBlocks(...)`(606)가 정말 매 body 재구성되고 상위에서 이미 memoize되어 있지 않은지 확정(내가 읽은 1–1002 범위 기준으로는 캐시 밖). 이미 캐시돼 있으면 C154를 D1(clip segment-box geometry 캐시)로 대체 추천.
2. C154 캐시 signature 입력 집합 최종 확정 — 특히 drag preview(`displayFrameRanges`)·`splitPreview`·`forcedSelectionMovePreviewFrameRanges`·`magnetSnappingStrengthStep` 포함 여부(R1 correctness).
3. 이득 범위 문구를 완료문서에 "정지/스크롤/선택 중 subtitles 불변 구간 한정, 드래그 중 아님"으로 정확히 적을지(R2) 승인.
4. `iPad (A16)` 우선 focused test 대상 확정(에어 M4 환경오류 회피).
5. dirty worktree는 현재 clean 유지 — 이 handoff는 advisory이며 파일 미수정. 채택 시 덱스가 직접 구현/검증/문서 갱신.

덱스 판정:
- 수정채택. C154를 `SubtitleFrameTrackView` pre-canvas block collection / attached boundary-diamond key cache로 구현했고, signature에는 display subtitle rows, fps, total frames, display override ranges, split preview, forced selection-move preview ranges, and magnet snapping strength를 포함했다.
- 검증은 source/simulator/build proof로 한정한다: `git diff --check`, targeted simulator `SubtitleFrameTrackBlockCollectionCacheTests`, source guard `NLEClipStripTimelineLayoutTests` on `iPad (A16)`, and generic iOS build. Current-HEAD connected-iPad runtime, physical UITouch, and device `cache_hit=true` proof는 청구하지 않는다.
