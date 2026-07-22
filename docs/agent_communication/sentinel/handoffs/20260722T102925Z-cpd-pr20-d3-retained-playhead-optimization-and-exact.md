DEX_REVIEW_READY
SOURCE=크피디 Claude Code
RUN_ID=20260722T102925Z-cpd
TIMESTAMP=2026-07-22T10:48:39Z
JSON_RESULT=/Users/u_mo_c/Documents/taption/docs/agent_communication/runtime/cpd/20260722T102925Z-cpd.json

Everything is committed and verified. Here is the handoff.

DEX_REVIEW_READY
역할: 크피디
범위: PR20 D3 retained-playhead optimization and exact 22-step USB benchmark harness

읽은 파일:
- AGENTS.md · docs/agent_communication/README.md · docs/handoff/README.md · docs/handoff/DEX_handoff.md
- TimelineViewportCanvas.swift · TimelineRenderClock.swift · ContentViewModel+PlaybackTimeline.swift · ContentViewModel(+Playback).swift · SubtitleGlobalCanvasView.swift · TimelineZoomState.swift · EditingLatencyTierBProbe.swift · NLEReactiveBodyInstrumentationPolicy.swift · BetaDeviceTestRunner+{InteractionPerformance,EditingLatencyMatrixCases}.swift · TimelineZoomStateTests.swift

결론: **깨끗한 main `a2e732fac`에서 시작해 격리 브랜치 `codex/kpd-pr20-d3-retained-playhead`에 후보를 커밋했습니다 — SHA `ac190a8108d0323b2af36da4d627f662d6deea1e`. D3 소스 최적화(리테인드 스파인 리프 라우팅), 정확히 22-step zoomIn() 벤치 레인, 포커스 테스트를 구현했고, simulator build-for-testing + generic build 통과, 신규 2 테스트 실행·PASS(스위트 22/22)입니다. 버전 범프·기기설치·main 변경·PR19 웨이브폼 비접촉입니다.**

**(1) 노멀모드 드래그 경로 cost-map (핸드오프 보존):**
오버뷰 드래그는 `SubtitleGlobalCanvasView` 자체 `DragGesture`→`navigate()`→`onScrubFrame`→(ContentView)→`scrubTimelineNavigation(usesGlobalCanvasOverviewSeekThrottle:true)`. 인터미디어트 틱당:
- `PlaybackTimeline:376` `activeTimelineScrubPreviewFrame=target`(non-@Published) → `previewTimelinePosition` → `Playback:1160` **`silentVideoState=target`(비-루트)** + `publishLivePlaybackPosition`→`playTimePublisher.send`. **`videoState`(루트 @Published)는 릴리즈에서만(`:1168`) 기록** → mid-scrub 루트 퍼블리시 0.
- 리프 구독자: `SubtitleGlobalCanvasView.onReceive`(픽셀버킷 게이트), **`TimelineViewportCanvas.onReceive:1474` `localPlayheadFrame=@State` ← D3 per-tick 풀 body eval의 근원**, `spineRenderClock.updateViewport(isPlaying:false)`가 이미 리테인드 CALayer 리프를 움직임.
- 시크: `shouldSeek`(frame-delta+interval), 오버뷰 첫 프리뷰 defer, `exact`는 finished만.
- finished 차이: `activeTimelineScrubPreviewFrame=nil` → `videoState=target`(단일 루트 커밋) → `onChange(videoState.currentFrame):1372`가 `localPlayheadFrame` 1회 커밋 + `syncTimelineNavigationSelection` 실행.

**(2) D3 소스 변경:** 신규 순수 `TimelineScrubPlayheadRoutePolicy`(retainedSpineLeaf/localStateCommit). `TimelineViewportCanvas.onReceive`에서 스파인 ON + non-interpolating이면 `localPlayheadFrame` 기록을 **스킵**(리테인드 리프가 플레이헤드 표시), 스파인 OFF는 레거시 @State 유지. 릴리즈 커밋은 기존 videoState onChange 경로가 1회 수행. D2 셀렉션(`syncTimelineNavigationSelection`)·VAD·mid-scrub 루트 퍼블리시 0·단일 릴리즈 커밋 계약 불변. 순수 감산 변경이라 D1/D2 지연 회귀 없음.

**(3) 하네스:** `interactionPerformanceZoomInButtonScales()`가 실제 `zoomIn()`을 fit→max 반복해 22 스케일(표시 0,5,…,100) 산출. `runD3RetainedPlayheadZoomSweepBenchmark`가 스케일마다 실제 글로벌캔버스 인터미디어트 스크럽(36틱+릴리즈)을 구동, 스케일별 로깅: request wall p50/p95/max, input-to-leaf p50/p95/max, dropped intervals, body evals by surface(+`timeline_viewport_canvas_body_eval_count`), root publishes(mid-scrub 포함), seek decision/completion(신규 DEBUG 카운터), CPU/RSS/thermal, max FPS. 이벤트 `interaction_performance_d3_retained_playhead_zoom_sweep` + 어서션. bounded 샘플링, DEBUG 전용.

**(4) 테스트(PASS):** `zoomInButtonSequenceFromFitToMaximumProducesExactDisplayedPercents`(22 스케일·정확 퍼센트 리스트), `retainedSpineRoutesIntermediateScrubToLeafWithoutStateCommit`(라우트 결정 4케이스).

**(5) 검증:** simulator build-for-testing `EXIT=0` errors 0 · generic iOS build `EXIT=0` errors 0 · `TaptionTests/TimelineZoomStateTests` 22/22 PASS(신규 2건 실행 확인) · `git diff --check` PASS · `validate_version.sh` `01.03.93`(범프 0). full 스위트/XCUI 미실행(Dex 소유).

findings:
- 변경 파일 6(신규 1): TimelineScrubPlayheadRoutePolicy.swift(+47), TimelineViewportCanvas.swift(+15/-1 onReceive), ContentViewModel.swift(+5 DEBUG 카운터), ContentViewModel+PlaybackTimeline.swift(+8 시크 카운터), BetaDeviceTestRunner+InteractionPerformance.swift(+236), TimelineZoomStateTests.swift(+47). 357 insertions.
- 빌드가 생성한 `project.pbxproj` 프레임워크-ref 정규화 churn은 무관하므로 revert(신규 파일은 synchronized folders로 자동 컴파일).

defer:
- **≥50% Canvas body-eval 감소는 A/B 게이트**: Dex가 interaction-performance 워크플로를 스파인 ON(기본) vs `AISS_NLE_RENDER_SPINE=0` 두 번 실행해 스케일별 `timeline_viewport_canvas_body_eval_count`를 비교. (한 런 내 자동 비교는 실 SwiftUI body 카운팅 특성상 불가.)
- D3 warm p95≤16.67/max≤33.33, D1/D2 ≤10% 회귀, 22 스케일 전수는 실기기 런타임 증거 필요(빌드 PASS로 닫지 않음).
- 마커(zIndex101 SwiftUI 서클)는 스크럽 중 리테인드 라인만 라이브, 마커는 릴리즈에 캐치업 — 계약이 명시 요청한 동작. 실기기 시각 확인 요망.

덱스 확인 포인트:
1. `codex/kpd-pr20-d3-retained-playhead@ac190a810` 체크아웃 → generic + device build → iPad 설치(범프는 오너 결정) → interaction-performance 워크플로.
2. **A/B**: 기본 실행과 `AISS_NLE_RENDER_SPINE=0` 실행의 `interaction_performance_d3_retained_playhead_zoom_sweep` 로그 22행 비교 — `timeline_viewport_canvas_body_eval_count` ≥50% 감소, `input_to_leaf_p95_ms≤16.67`·`max≤33.33`, `mid_scrub_root_publish_count==0` 전 스케일.
3. D1/D2(EditingLatencyMatrix D1/D2) p95 ≤10% 회귀 확인, D4 단일 릴리즈 커밋(≤1) 회귀 없음.
4. focused: `TaptionTests/TimelineZoomStateTests`(괄호 셀렉터 22) 재확인.
5. 아키텍처가 게이트를 못 채우면 약화 대신 측정 blocker로 회신.
